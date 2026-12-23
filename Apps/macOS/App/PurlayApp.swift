import AppIntents
import AppKit
import FeatureProjects
import PurlayContract
import PurlayKit
import PurlayMacUI
import SwiftUI

/// The shell: scenes, commands and the app delegate. What the app does lives in the packages.
@main
struct PurlayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var updates = UpdateController()
    @State private var sessions: DesktopSessions
    private let attention = SystemAttention(log: RealEnvironment.log.attention)
    private let mainWindow = MainWindowOpener()

    init() {
        #if DEBUG
        let environment: AppEnvironment
        if MacDemoEnvironment.isEnabled {
            environment = MacDemoEnvironment.make(attention: attention)
        } else {
            let real = RealEnvironment.make(attention: attention)
            RealEnvironment.seedDevelopmentSession(real)
            environment = real
        }
        #else
        let environment = RealEnvironment.make(attention: attention)
        #endif
        let sessions = DesktopSessions(environment)
        attention.open = { channel, source in
            Task { await sessions.openNotification(channel: channel, sourceID: source) }
        }
        attention.openLink = { url in Task { await sessions.openLink(url) } }
        let attention = attention
        attention.reply = { channel, source, text in
            guard !(await sessions.reply(text, to: channel, sourceID: source)) else { return }
            // Not sent (signed out, or no longer in the conversation): the words wait in its box, and the person is shown it.
            attention.bringForward?()
            NSApp.activate()
            await sessions.openNotification(channel: channel, sourceID: source)
        }
        _sessions = State(initialValue: sessions)
        // What Shortcuts and Spotlight act on: the same sessions the windows show.
        let mainWindow = mainWindow
        AppDependencyManager.shared.add(dependency: sessions)
        AppDependencyManager.shared.add(dependency: mainWindow)
    }

    var body: some Scene {
        Window("Purlay", id: "main") {
            DesktopMainScene(sessions: sessions, delegate: delegate, attention: attention, mainWindow: mainWindow)
        }
        .defaultSize(width: 1_180, height: 780)
        .windowToolbarStyle(.unified)
        .commands {
            PurlayCommands(model: sessions.active, sessions: sessions)
            CommandGroup(after: .appInfo) {
                UpdateMenuItem(updates: updates)
            }
        }
        WindowGroup("Conversation", id: "conversation", for: ConversationWindowRequest.self) { $request in
            if let request {
                ConversationScene(sessions: sessions, request: request)
            }
        }
        .defaultSize(width: 1_040, height: 720)
        .windowToolbarStyle(.unified)
        Settings {
            TabView {
                Tab("Settings", systemImage: "gearshape") { SettingsView(model: sessions.settingsModel) }
                Tab("Updates", systemImage: "arrow.triangle.2.circlepath") { UpdateSettings(updates: updates) }
            }
            .frame(width: 840, height: 640)
        }
    }
}

private struct DesktopMainScene: View {
    let sessions: DesktopSessions
    let delegate: AppDelegate
    let attention: SystemAttention
    let mainWindow: MainWindowOpener
    @State private var showCreateProject = false
    @State private var newWorkItem: NewWorkItemRequest?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let model = sessions.active
        RootView(model: model) {
            ProjectsRootView(
                model: model,
                showCreateProject: $showCreateProject,
                onOpenInspector: { model.selectedWorkItem = $0 }
            )
        } workItemInspector: { item in
            WorkItemDetailView(model: model, item: item, embeddedInInspector: true) {
                model.selectedWorkItem = nil
            }
        }
        .id(sessions.selectedID)
        .environment(\.desktopSessions, sessions)
        .environment(\.requestCreateProject) {
            showCreateProject = true
        }
        .environment(\.requestCreateWorkItem) { projectID in
            newWorkItem = NewWorkItemRequest(projectID: projectID)
        }
        .sheet(item: $newWorkItem) { request in
            CreateWorkItemSheet(model: model, defaultProjectID: request.projectID)
        }
        .toolbar {
            // Signed out, there is no workspace to be in, let alone to switch between. The main view switches them itself.
            if model.me != nil, !model.showsMainView {
                ToolbarItem(placement: .navigation) { DesktopSwitcher(sessions: sessions) }
            }
        }
        .modifier(DesktopLinkPresentation(sessions: sessions))
        .task {
            attention.bringForward = { openWindow(id: "main") }
            mainWindow.open = { openWindow(id: "main") }
            delegate.install(sessions: sessions, openMain: { openWindow(id: "main") })
            delegate.model = sessions.active
            await sessions.launch()
        }
        .onChange(of: sessions.selectedID) { _, _ in delegate.model = sessions.active }
    }
}

/// The toolbar's New Item, asked for in a project (or none): each ask is a sheet of its own.
private struct NewWorkItemRequest: Identifiable {
    let id = UUID()
    let projectID: Uuid?
}

private struct ConversationScene: View {
    let sessions: DesktopSessions
    let request: ConversationWindowRequest
    @State private var model: AppModel?
    @State private var unavailable = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if let model {
                RootView(model: model)
                    .onChange(of: model.phase) { _, phase in
                        if phase != .ready { dismiss() }
                    }
            } else if unavailable {
                ContentUnavailableView {
                    Label("Conversation Unavailable", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                } description: {
                    Text("Open Purlay and sign in to the workspace that owns this conversation.")
                } actions: {
                    Button("Open Purlay") { openWindow(id: "main") }
                }
            } else {
                ProgressView("Opening conversation…")
            }
        }
        .frame(minWidth: 520, minHeight: 360)
        .environment(\.desktopSessions, sessions)
        .task { await sessions.launch() }
        .task(id: sessions.revision) {
            guard model == nil else { return }
            if let owner = sessions.owner(for: request) {
                model = await owner.makeConversationWindow(request)
                unavailable = model == nil
            } else {
                unavailable = sessions.sessions.allSatisfy {
                    switch $0.model.phase {
                    case .launching, .checking, .loading, .signingIn: false
                    default: true
                    }
                }
            }
        }
        .onDisappear { model?.closeConversationWindow() }
    }
}

/// The app lives on when the last window closes, so the socket stays open and a notification can still arrive.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by the app once its model exists; the Dock menu reads it when it is opened.
    var model: AppModel?
    private var dockActions: [() -> Void] = []
    private var sessions: DesktopSessions?
    private var openMain: (() -> Void)?
    private var pendingURL: URL?

    func install(sessions: DesktopSessions, openMain: @escaping () -> Void) {
        self.sessions = sessions
        self.openMain = openMain
        if let url = pendingURL {
            pendingURL = nil
            open(url)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.last(where: { !NativeRedirect.isCallback($0) }) else { return }
        open(url)
    }

    private func open(_ url: URL) {
        guard let sessions else {
            pendingURL = url
            return
        }
        openMain?()
        NSApp.activate()
        Task { await sessions.openLink(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// The Dock menu: the inbox, the channels with something unread, and Deep Work, as Mail lists its mailboxes there.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        dockActions = []
        guard let model, model.phase == .ready, model.chatAvailable else { return nil }
        let menu = NSMenu()
        add(
            to: menu,
            model.attentionCount > 0 ? String(localized: "Inbox (\(model.attentionCount))") : AttentionWords.inbox
        ) {
            Task { await model.openInbox() }
        }
        let unread = model.sidebar.flatMap(\.channels).filter { $0.isUnread && !$0.isMuted }.prefix(8)
        if !unread.isEmpty {
            menu.addItem(.separator())
            for channel in unread {
                add(to: menu, AttentionWords.place(channel)) { Task { await model.showChannel(channel.id) } }
            }
        }
        menu.addItem(.separator())
        add(
            to: menu,
            model.deepWorkEnds == nil
                ? String(localized: "Start Deep Work for an Hour") : String(localized: "End Deep Work")
        ) {
            Task { await model.toggleDeepWork() }
        }
        return menu
    }

    private func add(to menu: NSMenu, _ title: String, action: @escaping () -> Void) {
        let item = NSMenuItem(title: title, action: #selector(dockItem(_:)), keyEquivalent: "")
        item.target = self
        item.tag = dockActions.count
        dockActions.append(action)
        menu.addItem(item)
    }

    @objc private func dockItem(_ item: NSMenuItem) {
        guard let model, model.phase == .ready, model.chatAvailable, dockActions.indices.contains(item.tag) else {
            return
        }
        // The main window, opened again if it was closed: a conversation window in front is not where the inbox is shown.
        openMain?()
        NSApp.activate()
        dockActions[item.tag]()
    }
}
