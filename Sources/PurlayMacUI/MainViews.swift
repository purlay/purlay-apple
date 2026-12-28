#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The signed-in window: the sidebar, the active workspace surface (Chat or Projects), and the right-hand inspector drawer.
struct MainView<ProjectsContent: View, WorkItemInspectorContent: View>: View {
    let model: AppModel
    let projectsContent: () -> ProjectsContent
    let workItemInspector: (WorkItem) -> WorkItemInspectorContent
    @State private var selection: SidebarSelection?
    @State private var sheet: ChannelSheet?
    @State private var leaving: Channel?
    @State private var confirmingSignOut = false
    @State private var detailsOpen = false
    @State private var detailsTab = ChannelDetailTab.about
    @State private var inspectorPresented = false
    @State private var columns = NavigationSplitViewVisibility.automatic
    @State private var widths = WindowLayout.Widths()
    /// Kept with the window, so a sidebar folded for room comes back after a relaunch, as the split view restores the fold:
    /// the window's width when it folded (none below zero), and whether an inspector was open then.
    @SceneStorage("sidebar.foldedAtWidth") private var sidebarFoldedAtWidth = -1.0
    @SceneStorage("sidebar.foldedWithInspector") private var sidebarFoldedWithInspector = false
    /// The window is being resized by the person: a sidebar hidden meanwhile is the split view's doing.
    @State private var liveResizing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.desktopSessions) private var sessions
    @Environment(\.requestCreateProject) private var requestCreateProject
    @Environment(\.requestCreateWorkItem) private var requestCreateWorkItem

    init(
        model: AppModel,
        @ViewBuilder projectsContent: @escaping () -> ProjectsContent,
        @ViewBuilder workItemInspector: @escaping (WorkItem) -> WorkItemInspectorContent
    ) {
        self.model = model
        self.projectsContent = projectsContent
        self.workItemInspector = workItemInspector
    }

    private var shouldShowInspector: Bool {
        model.selectedWorkItem != nil || model.thread != nil || detailsOpen
    }

    var body: some View {
        splitView
            .toolbar {
                // The sidebar's header switches workspaces; folded away, its place is taken here.
                if columns == .detailOnly, let sessions {
                    ToolbarItem(placement: .navigation) { DesktopSwitcher(sessions: sessions) }
                }
                // What New makes is the open module's: a Projects screen does not offer chat's conversations (D-438).
                if showingProjects {
                    if requestCreateWorkItem != nil || requestCreateProject != nil {
                        ToolbarItem(placement: .navigation) {
                            projectsNewMenu
                        }
                    }
                } else if model.chatAvailable {
                    ToolbarItem(placement: .navigation) {
                        newMenu
                    }
                }
            }
            .modifier(MainSheets(model: model, sheet: $sheet, leaving: $leaving))
            .focusedSceneValue(\.windowActions, windowActions)
            .modifier(SignOutConfirmation(model: model, isPresented: $confirmingSignOut))
            .onExitCommand { handleExitCommand() }
            .modifier(
                MainViewLifecycle(
                    model: model,
                    shown: shown,
                    shouldShowInspector: shouldShowInspector,
                    selection: $selection,
                    detailsOpen: $detailsOpen,
                    inspectorPresented: $inspectorPresented,
                    onSelectionChange: handleSelectionChange
                )
            )
    }

    /// The window's own width is read from the window: the split view's would be the width of its columns, wider than the
    /// window when they do not fit.
    private var splitView: some View {
        columnsView
            .background {
                WindowWidthReader { width in
                    if widths.window != width { widths.window = width }
                } onLiveResize: { resizing in
                    liveResizing = resizing
                }
            }
            .onChange(of: WindowLayout.Fold(widths: widths, inspector: inspectorPresented), initial: true) { _, fold in
                foldSidebarIfNeeded(fold)
            }
            .onChange(of: columns) { previous, visibility in
                var decision = sidebarFold
                decision.columnsChanged(from: previous, to: visibility, fold: fold, resizing: liveResizing)
                sidebarFold = decision
            }
    }

    private var fold: WindowLayout.Fold { WindowLayout.Fold(widths: widths, inspector: inspectorPresented) }

    /// The fold decision, as the scene keeps it.
    private var sidebarFold: WindowLayout.SidebarFold {
        get {
            WindowLayout.SidebarFold(
                foldedAt: sidebarFoldedAtWidth >= 0 ? sidebarFoldedAtWidth : nil,
                withInspector: sidebarFoldedWithInspector)
        }
        nonmutating set {
            sidebarFoldedAtWidth = newValue.foldedAt ?? -1
            sidebarFoldedWithInspector = newValue.withInspector
        }
    }

    private var columnsView: some View {
        NavigationSplitView(columnVisibility: $columns) {
            // A column's width is said last, outermost, where the split view reads it.
            SidebarView(model: model, selection: $selection, sheet: $sheet, leaving: $leaving)
                .onGeometryChange(for: Double.self) { proxy in
                    proxy.size.width
                } action: { width in
                    if width > 0 { widths.sidebar = width }
                }
                .navigationSplitViewColumnWidth(
                    min: WindowLayout.sidebarMinimum, ideal: Size.sizeSidebar + Spacing.space4,
                    max: Size.sizeField
                )
        } detail: {
            detail
                .purlayWindowToolbarSeamless()
                .inspector(isPresented: $inspectorPresented) {
                    inspectorContent
                        .onGeometryChange(for: Double.self) { proxy in
                            proxy.size.width
                        } action: { width in
                            if width > 0 { widths.inspector = width }
                        }
                        .inspectorColumnWidth(
                            min: WindowLayout.inspectorMinimum, ideal: WindowLayout.inspectorIdeal,
                            max: WindowLayout.inspectorMaximum
                        )
                }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: inspectorPresented)
        }
        .purlayWindowToolbarSeamless()
    }

    /// A window too narrow for the sidebar, the conversation and the inspector together folds the sidebar away while the
    /// inspector is open, and brings it back after, rather than clipping one column under the next; a sidebar the split view
    /// folded itself comes back with the room too. One the person hid stays hidden (`WindowLayout.SidebarFold`).
    private func foldSidebarIfNeeded(_ fold: WindowLayout.Fold) {
        var decision = sidebarFold
        let next = decision.roomChanged(fold, visibility: columns)
        sidebarFold = decision
        if let next { columns = next }
    }

    private var newMenu: some View {
        PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 210, inToolbar: true) { _ in
            Label("New", systemImage: "square.and.pencil")
        } content: { dismiss in
            PurlayDropdownItem(systemImage: "square.and.pencil") {
                sheet = .conversation
                dismiss()
            } label: {
                Text("New Conversation…")
            }
            PurlayDropdownItem(systemImage: "number") {
                sheet = .newChannel
                dismiss()
            } label: {
                Text("New Channel…")
            }
            PurlayDropdownItem(systemImage: "rectangle.stack") {
                sheet = .browse
                dismiss()
            } label: {
                Text("Browse Channels…")
            }
        }
        .help("New conversation or channel")
        .accessibilityLabel("New")
    }

    /// The project on screen, if one is: a new work item starts in it.
    private var shownProjectID: Uuid? {
        if case .project(let id) = model.projectSection { return id }
        return nil
    }

    private var projectsNewMenu: some View {
        PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 210, inToolbar: true) { _ in
            Label("New", systemImage: "square.and.pencil")
        } content: { dismiss in
            if let requestCreateWorkItem {
                PurlayDropdownItem(systemImage: "plus.square") {
                    requestCreateWorkItem(shownProjectID)
                    dismiss()
                } label: {
                    Text(ProjectsWords.newItem)
                }
            }
            if let requestCreateProject {
                PurlayDropdownItem(systemImage: "folder.badge.plus") {
                    requestCreateProject()
                    dismiss()
                } label: {
                    Text(ProjectsWords.newProject)
                }
            }
        }
        .help("New item or project")
        .accessibilityLabel("New")
    }

    /// The window's title on a Projects screen: the page or the project shown, never the app's name.
    private var projectsTitle: Text {
        switch model.projectSection {
        case .overview: Text(ProjectsWords.overview)
        case .myWork: Text(ProjectsWords.myWork)
        case .noProject: Text(ProjectsWords.noProject)
        case .project(let id):
            if let name = model.projects.first(where: { $0.id == id })?.name {
                Text(name)
            } else {
                Text(ProjectsWords.projects)
            }
        }
    }

    @ViewBuilder private var inspectorContent: some View {
        if let item = model.selectedWorkItem {
            WorkItemInspectorContainer(
                model: model,
                item: item,
                onClose: { model.selectedWorkItem = nil }
            ) {
                workItemInspector(item)
            }
            .id(item.id)
        } else if model.thread != nil {
            ThreadPanel(model: model)
        } else if let id = model.selectedChannel, let channel = model.chat.channels[id] {
            ChannelDetails(model: model, channel: channel, tab: $detailsTab) { detailsOpen = false }
                .id(id)
        }
    }

    private var windowActions: WindowActions {
        WindowActions(
            newConversation: { sheet = .conversation },
            newChannel: { sheet = .newChannel },
            browse: { sheet = .browse },
            showDetails: { tab in
                model.selectedWorkItem = nil
                model.closeThread()
                detailsTab = tab
                detailsOpen = true
            },
            leave: { leaving = $0 },
            signOut: { confirmingSignOut = true })
    }

    private func handleExitCommand() {
        if model.paletteOpen {
            model.paletteOpen = false
        } else if model.searchOpen {
            model.searchOpen = false
        } else if model.selectedWorkItem != nil {
            model.selectedWorkItem = nil
        } else if detailsOpen {
            detailsOpen = false
        } else if model.pinsOpen {
            // The pinned page is the channel's: Escape goes back to the channel.
            model.pinsOpen = false
        } else {
            model.dismissTopmost()
        }
    }

    private func handleSelectionChange(_ new: SidebarSelection?) {
        guard let new, new != shown else { return }
        switch new {
        case .inbox: Task { await model.openInboxPlace() }
        case .unresolved: Task { await model.openUnresolved() }
        case .channel(let id): Task { await model.showChannel(id) }
        }
    }

    /// What the window shows, as the sidebar would name it.
    private var shown: SidebarSelection? {
        if model.projectsOpen { return nil }
        if model.inboxOpen { return .inbox }
        if model.unresolvedOpen { return .unresolved }
        if model.remindersOpen || model.scheduledOpen || model.savedOpen || model.draftsOpen || model.pinsOpen {
            return nil
        }
        return model.selectedChannel.map(SidebarSelection.channel)
    }

    /// What the detail holds, as far as moving from one to another is a change of page.
    private struct Place: Equatable {
        let projects: Bool
        let selection: SidebarSelection?
    }

    private var showingProjects: Bool {
        model.projectsOpen || (!model.chatAvailable && model.projectsAvailable)
    }

    @ViewBuilder private var detail: some View {
        Group {
            if model.mustEnrolTwoFactor && model.workspace == nil {
                TwoFactorRequiredView(model: model)
            } else if showingProjects {
                projectsContent()
                    .navigationTitle(projectsTitle)
                    .navigationSubtitle(Text(ProjectsWords.projects))
            } else if model.inboxOpen {
                InboxPage(model: model)
            } else if model.unresolvedOpen {
                UnresolvedPageView(model: model)
            } else if model.remindersOpen {
                RemindersSheet(model: model).environment(\.isPage, true)
            } else if model.scheduledOpen {
                ScheduledSheet(model: model).environment(\.isPage, true)
            } else if model.savedOpen {
                SavedSheet(model: model).environment(\.isPage, true)
            } else if model.draftsOpen {
                DraftsSheet(model: model).environment(\.isPage, true)
            } else if model.pinsOpen, let id = model.selectedChannel, let channel = model.chat.channels[id] {
                PinsSheet(model: model, place: Words.channelLabel(channel)).environment(\.isPage, true)
            } else if let id = model.selectedChannel, let channel = model.chat.channels[id] {
                ChannelView(model: model, channel: channel)
                    .id(id)
                    .navigationTitle(Words.channelLabel(channel))
                    .navigationSubtitle(channel.topic ?? "")
                    .toolbar {
                        ChannelToolbar(
                            model: model, channel: channel, detailsOpen: $detailsOpen,
                            detailsTab: $detailsTab, leaving: $leaving)
                    }
            } else {
                ContentUnavailableView {
                    Label {
                        Text(SharedWords.noChannelOpen)
                    } icon: {
                        Image(systemName: "bubble.left.and.bubble.right")
                    }
                } description: {
                    Text(SharedWords.noChannelOpenDetail)
                } actions: {
                    Button {
                        sheet = .browse
                    } label: {
                        Text(SharedWords.browseChannels)
                    }
                    .purlayActionButton(.secondary)
                    Button("New Conversation") { sheet = .conversation }
                        .purlayActionButton(.primary)
                }
            }
        }
        .id(showingProjects ? nil : shown)
        .fadesIn(on: Place(projects: showingProjects, selection: shown), over: Colors.surface100)
        .safeAreaBar(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                ConnectionBar(status: model.connection, degradedCount: model.degraded.count) { model.retryDegraded() }
                DeepWorkBar(model: model)
                if let id = model.selectedChannel, !showingProjects, !model.inboxOpen, !model.unresolvedOpen,
                    !model.remindersOpen, !model.scheduledOpen, !model.savedOpen, !model.draftsOpen, !model.pinsOpen,
                    let channel = model.chat.channels[id]
                {
                    IncidentBar(model: model, channel: channel)
                }
                AccountNoticeBars(model: model)
                ForEach(model.notices) { notice in
                    NoticeBanner(notice: notice) { model.dismiss(notice) }
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(
                reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationOverlay),
                value: BarState(
                    notices: model.notices.map(\.id), connection: "\(model.connection)",
                    degraded: model.degraded.count, deepWork: model.deepWorkEnds))
        }
        .background(Brand.surface100)
        .frame(minWidth: WindowLayout.detailMinimum)
    }
}

/// The window's columns and how wide they may be. The window is never narrower than the conversation and the widest inspector,
/// and where the sidebar does not fit beside them it folds away while the inspector is open (`Fold`), rather than one column
/// clipping the next.
enum WindowLayout {
    static let sidebarMinimum: Double = Size.sizeMembers + Spacing.space12
    static let detailMinimum: Double = Size.sizeField
    static let inspectorMinimum: Double = 340
    static let inspectorIdeal: Double = 380
    static let inspectorMaximum: Double = 420
    static let minimumWidth: Double = detailMinimum + inspectorMaximum
    /// Tall enough for the toolbar, a bar of links, a few messages and the message box.
    static let minimumHeight: Double = 600

    /// The widths last measured: the window's, and the sidebar's and the inspector's as the person left them.
    struct Widths: Equatable {
        var window: Double = 0
        var sidebar: Double = Size.sizeSidebar + Spacing.space4
        var inspector: Double = inspectorIdeal
    }

    /// Whether the sidebar has room beside the conversation and the inspector.
    struct Fold: Equatable {
        let widths: Widths
        let inspector: Bool

        /// Each column at least at its minimum: the split view squeezes an inspector under its own rather than clip it.
        private var needed: Double {
            max(widths.sidebar, sidebarMinimum) + detailMinimum
                + (inspector ? max(widths.inspector, inspectorMinimum) : 0)
        }

        /// The columns shown do not fit beside the sidebar.
        var crowded: Bool { widths.window > 0 && widths.window < needed }
        /// The inspector is open and the three do not fit: the sidebar folds.
        var foldsSidebar: Bool { inspector && crowded }
        /// The inspector closed, or the window grew wide enough: a sidebar folded for room comes back.
        var unfolds: Bool { !crowded }
    }

    /// Who hid the sidebar, so the window brings back only a sidebar hidden for want of room: one this window folded for an
    /// inspector, or one the split view folded itself as the window narrowed. A sidebar the person hid stays hidden.
    struct SidebarFold: Equatable {
        /// The window's width when the sidebar was folded for room; nil when it was not (shown, or hidden by the person).
        private(set) var foldedAt: Double?
        /// The inspector was open when it was folded: closing it gives the room back.
        private(set) var withInspector = false

        init(foldedAt: Double? = nil, withInspector: Bool = false) {
            self.foldedAt = foldedAt
            self.withInspector = withInspector
        }

        var foldedForRoom: Bool { foldedAt != nil }

        /// The split view's columns changed. Hidden while there is no room for it, or while the window is being resized
        /// (when no one can press the sidebar button), the sidebar was folded for room; hidden while it fits, the person
        /// hid it. Shown, by anyone, nothing is waiting to come back.
        mutating func columnsChanged(
            from previous: NavigationSplitViewVisibility, to visibility: NavigationSplitViewVisibility, fold: Fold,
            resizing: Bool
        ) {
            guard visibility != previous else { return }
            if visibility == .detailOnly {
                if foldedAt == nil, fold.crowded || resizing { mark(fold) }
            } else {
                foldedAt = nil
                withInspector = false
            }
        }

        /// The room changed: the columns the window should now show, or nil to leave them. A sidebar folded for room comes
        /// back once the columns fit and the window is wider than where it folded (the split view's own fold happens at a
        /// width of its choosing, so a width merely not crowded by this reckoning is not yet room), or once the inspector
        /// it was folded for has closed.
        mutating func roomChanged(
            _ fold: Fold, visibility: NavigationSplitViewVisibility
        ) -> NavigationSplitViewVisibility? {
            if fold.foldsSidebar {
                guard visibility != .detailOnly else { return nil }
                mark(fold)
                return .detailOnly
            }
            guard let width = foldedAt, fold.unfolds,
                fold.widths.window > width || (withInspector && !fold.inspector)
            else { return nil }
            foldedAt = nil
            withInspector = false
            return .all
        }

        private mutating func mark(_ fold: Fold) {
            foldedAt = fold.widths.window
            withInspector = fold.inspector
        }
    }
}

/// Tells the width of the window it is in, as the window has it, when it opens and at each resize, and when the person starts
/// and ends resizing it.
private struct WindowWidthReader: NSViewRepresentable {
    let onChange: (Double) -> Void
    let onLiveResize: (Bool) -> Void

    func makeNSView(context: Context) -> WidthView {
        let view = WidthView()
        view.onChange = onChange
        view.onLiveResize = onLiveResize
        return view
    }

    func updateNSView(_ view: WidthView, context: Context) {
        view.onChange = onChange
        view.onLiveResize = onLiveResize
    }

    final class WidthView: NSView {
        var onChange: ((Double) -> Void)?
        var onLiveResize: ((Bool) -> Void)?
        private var observers: [any NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            onChange?(window.contentLayoutRect.width)
            observers = [
                listen(NSWindow.didResizeNotification, of: window) { view, window in
                    view.onChange?(window.contentLayoutRect.width)
                },
                listen(NSWindow.willStartLiveResizeNotification, of: window) { view, _ in view.onLiveResize?(true) },
                listen(NSWindow.didEndLiveResizeNotification, of: window) { view, _ in view.onLiveResize?(false) },
            ]
        }

        private func listen(
            _ name: NSNotification.Name, of window: NSWindow, _ act: @escaping @MainActor (WidthView, NSWindow) -> Void
        ) -> any NSObjectProtocol {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
                [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    if let self, let window { act(self, window) }
                }
            }
        }
    }
}

extension MainView where ProjectsContent == EmptyView, WorkItemInspectorContent == EmptyView {
    init(model: AppModel) {
        self.init(model: model, projectsContent: { EmptyView() }, workItemInspector: { _ in EmptyView() })
    }
}

private struct MainViewLifecycle: ViewModifier {
    let model: AppModel
    let shown: SidebarSelection?
    let shouldShowInspector: Bool
    @Binding var selection: SidebarSelection?
    @Binding var detailsOpen: Bool
    @Binding var inspectorPresented: Bool
    let onSelectionChange: (SidebarSelection?) -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.controlActiveState) private var controlActiveState
    @Environment(\.desktopSessions) private var sessions

    func body(content: Content) -> some View {
        content
            .onAppear {
                selection = shown
                inspectorPresented = shouldShowInspector
                if !model.chatAvailable && model.projectsAvailable && !model.projectsOpen {
                    Task { await model.openProjects() }
                }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                model.setActive(phase == .active && controlActiveState == .key)
            }
            .onChange(of: controlActiveState, initial: true) { _, state in
                model.setActive(scenePhase == .active && state == .key)
                // Settings… shows the settings of the workspace whose window was last in front, as the menu item did.
                if state == .key { sessions?.prepareSettings(for: model) }
            }
            .onDisappear { model.setActive(false) }
            .onChange(of: selection) { _, new in onSelectionChange(new) }
            .onChange(of: shown) { _, new in
                if new != selection { selection = new }
                if model.inboxOpen || model.unresolvedOpen || model.projectsOpen { detailsOpen = false }
            }
            .onChange(of: model.selectedWorkItem?.id) { _, new in
                if new != nil { detailsOpen = false }
                inspectorPresented = shouldShowInspector
            }
            .onChange(of: model.thread?.root) { _, new in
                if new != nil {
                    detailsOpen = false
                    model.selectedWorkItem = nil
                }
                inspectorPresented = shouldShowInspector
            }
            .onChange(of: detailsOpen) { _, new in
                if new {
                    model.selectedWorkItem = nil
                    model.closeThread()
                }
                inspectorPresented = shouldShowInspector
            }
            .onChange(of: inspectorPresented) { _, presented in
                if !presented {
                    model.selectedWorkItem = nil
                    model.closeThread()
                    detailsOpen = false
                }
            }
    }
}

/// The channel's controls in the toolbar, grouped as the system groups them on glass: what this channel is to the person, then
/// what is in it, then where else to look.
private struct ChannelToolbar: ToolbarContent {
    let model: AppModel
    let channel: Channel
    @Binding var detailsOpen: Bool
    @Binding var detailsTab: ChannelDetailTab
    @Binding var leaving: Channel?
    @Environment(\.openURL) private var openURL

    var body: some ToolbarContent {
        ToolbarSpacer(.flexible, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 230, inToolbar: true) { _ in
                // One name for one thing: the menu bar and the bar under the toolbar call it Deep Work too; the filled moon is on.
                // The moon alone, as the toolbar's other buttons are icons: with a thread open beside the conversation the
                // toolbar is narrow, and a word here would take the room the channel's title needs.
                Label {
                    Text(SharedWords.deepWork)
                } icon: {
                    Image(systemName: model.deepWorkEnds == nil ? "moon" : "moon.fill")
                }
            } content: { dismiss in
                DeepWorkDropdownItems(model: model, dismiss: dismiss)
            }
            .help("Deep Work  ⇧⌘D")
            .accessibilityLabel(Text(SharedWords.deepWork))
            .accessibilityValue(model.deepWorkEnds == nil ? Text("") : Text("\(model.deepWorkMinutesLeft) min left"))
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.closeThread()
                detailsTab = .members
                detailsOpen = true
            } label: {
                Label("\(channel.memberCount)", systemImage: "person.2")
            }
            .help("Channel members")
            .accessibilityLabel("Channel members, \(channel.memberCount)")
            Button {
                Task { await model.setStarred(!channel.starred, channel) }
            } label: {
                Label {
                    channel.starred ? Text("Unstar") : Text(SharedWords.star)
                } icon: {
                    Image(systemName: channel.starred ? "star.fill" : "star")
                }
            }
            .help(channel.starred ? "Remove from Starred" : "Add to Starred")
            Button {
                model.pinsOpen = true
            } label: {
                Label("Pinned", systemImage: "pin")
            }
            .help("Pinned messages")
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                Task { await model.openInboxPlace() }
            } label: {
                Label {
                    Text(SharedWords.inbox)
                } icon: {
                    Image(systemName: model.attentionCount > 0 ? "tray.full" : "tray")
                }
            }
            .badge(model.attentionCount)
            .help("Inbox  ⇧⌘I")
            Button {
                model.openChannelSearch(channel.id)
            } label: {
                Label {
                    Text(SharedWords.search)
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            }
            .help("Search this conversation")
            Button {
                model.closeThread()
                detailsTab = .about
                detailsOpen.toggle()
            } label: {
                Label("Channel Details", systemImage: "sidebar.right")
            }
            .help("Channel details, members and files")
            Menu {
                ChannelMenu(model: model, channel: channel, leaving: $leaving) { tab in
                    model.closeThread()
                    detailsTab = tab
                    detailsOpen = true
                }
            } label: {
                Label("More", systemImage: "ellipsis")
            }
            .menuIndicator(.hidden)
            .help("More for this channel")
        }
    }
}

/// The sheets and the confirmation the window can show, kept apart from the layout.
private struct MainSheets: ViewModifier {
    let model: AppModel
    @Binding var sheet: ChannelSheet?
    @Binding var leaving: Channel?

    func body(content: Content) -> some View {
        content
            .floatingPanel(isPresented: Binding(get: { model.paletteOpen }, set: { model.paletteOpen = $0 })) {
                PaletteSheet(model: model)
            }
            .floatingPanel(isPresented: Binding(get: { model.searchOpen }, set: { model.searchOpen = $0 })) {
                SearchSheet(model: model)
            }
            .sheet(
                isPresented: Binding(
                    get: { model.reminderTarget != nil }, set: { if !$0 { model.reminderTarget = nil } })
            ) {
                if let message = model.reminderTarget { ReminderSheet(model: model, message: message) }
            }
            .sheet(
                isPresented: Binding(
                    get: { model.addingBookmark != nil }, set: { if !$0 { model.addingBookmark = nil } })
            ) {
                if let channel = model.addingBookmark { AddBookmarkSheet(model: model, channel: channel) }
            }
            .sheet(isPresented: Binding(get: { model.shortcutsOpen }, set: { model.shortcutsOpen = $0 })) {
                ShortcutsSheet()
                    .dismissOnOutsidePress { model.shortcutsOpen = false }
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .newChannel: NewChannelSheet(model: model)
                case .browse:
                    BrowseChannelsSheet(model: model).dismissOnOutsidePress { self.sheet = nil }
                case .conversation: NewConversationSheet(model: model)
                }
            }
            .modifier(MessageDeletionDialog(model: model))
            .modifier(
                BlockDialog(model: model, person: Binding(get: { model.blockTarget }, set: { model.blockTarget = $0 }))
            )
            .sheet(item: Binding(get: { model.reportTarget }, set: { model.reportTarget = $0 })) { target in
                ReportSheet(model: model, target: target)
            }
            .confirmationDialog(
                "Leave this channel?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
                presenting: leaving
            ) { channel in
                Button("Leave", role: .destructive) { Task { await model.leave(channel) } }
            } message: { channel in
                Text(
                    channel.type == .private
                        ? "You will need an invitation to come back to \(Words.channelLabel(channel))."
                        : "You can join \(Words.channelLabel(channel)) again from Browse Channels.")
            }
    }
}

/// Shared by the context menu, hover actions and the keyboard's Message menu.
private struct MessageDeletionDialog: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Delete this message?",
            isPresented: Binding(get: { model.deletionTarget != nil }, set: { if !$0 { model.deletionTarget = nil } }),
            titleVisibility: .visible, presenting: model.deletionTarget
        ) { message in
            if model.canDeleteForMe(message) {
                Button("Delete for Me", role: .destructive) { Task { await model.deleteForMe(message) } }
            }
            if model.canDeleteForEveryone(message) {
                Button("Delete for Everyone", role: .destructive) { Task { await model.delete(message) } }
            }
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: { message in
            if model.canDeleteForMe(message) && model.canDeleteForEveryone(message) {
                Text(
                    "Delete for Me removes it from your account on all devices. Delete for Everyone removes it for all participants. This can't be undone."
                )
            } else if model.canDeleteForMe(message) {
                Text(
                    "This removes the message from your account on all devices. Other participants will still see it. This can't be undone."
                )
            } else {
                Text("This removes the message for all participants. This can't be undone.")
            }
        }
    }
}

/// The rows of a channel's feed. Equatable on what it draws from, so the day and continuation layout is worked out again only
/// when the messages or the marks change, not at every change of the chat state (someone typing, someone coming online): each
/// row still follows what it reads of the model by itself.
private struct FeedRows: View, @MainActor Equatable {
    let model: AppModel
    let messages: [Message]
    let newAfter: Uuid?
    let me: Uuid?
    let marked: Uuid?
    let keyboard: Uuid?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.model === rhs.model && lhs.newAfter == rhs.newAfter && lhs.me == rhs.me && lhs.marked == rhs.marked
            && lhs.keyboard == rhs.keyboard && lhs.messages == rhs.messages
    }

    var body: some View {
        ForEach(FeedLayout.items(messages, newAfter: newAfter, me: me)) { item in
            switch item {
            case .day(let date): DayDivider(date: date)
            case .new: NewDivider()
            case .message(let message, let continuation):
                MessageRow(
                    message: message, model: model, continuation: continuation, highlighted: marked == message.id,
                    keyboard: keyboard == message.id
                )
                .id(message.id)
            }
        }
    }
}

/// Under a window that stops short of the present: the way back to it.
private struct JumpToPresent: View {
    let action: () async -> Void
    @State private var busy = false

    var body: some View {
        Button {
            busy = true
            Task {
                await action()
                busy = false
            }
        } label: {
            if busy {
                ProgressView().controlSize(.small)
            } else {
                Label("Jump to Present", systemImage: "arrow.down.to.line")
            }
        }
        .purlayActionButton(.secondary, compact: true, shape: .capsule)
        .disabled(busy)
        .padding(Spacing.space3)
        .frame(maxWidth: .infinity)
    }
}

/// What the bars over the feed show, as one value: a change to any of them animates the bars in and out together.
private struct BarState: Equatable {
    let notices: [Int]
    let connection: String
    let degraded: Int
    let deepWork: Date?
}

/// A channel's messages, newest at the bottom, with the composer floating over the feed's foot so the feed scrolls under it.
struct ChannelView: View {
    let model: AppModel
    let channel: Channel
    @State private var marked: Uuid?
    @State private var atBottom = true
    /// The last message read when the channel was opened: the "New" rule stays there while the channel is open (UX §6.4).
    @State private var newAfter: Uuid?
    /// A search is taking the reader to what it found: a new message does not pull them down meanwhile.
    @State private var revealing = false
    /// The most lines the message box grows to, changed only when the height it allows changes, so the feed is not drawn
    /// again at every step of a resize.
    @State private var rowLimit = ComposerRows.most
    @FocusState private var feedFocused: Bool

    var body: some View {
        let keyboardFocus = model.keyboardFocus
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let window = model.window, !window.reachesOldest {
                        Button {
                            Task { await model.loadOlder() }
                        } label: {
                            if model.loadingOlder {
                                ProgressView().controlSize(.small)
                            } else {
                                Text(SharedWords.loadEarlier)
                            }
                        }
                        .purlayActionButton(.secondary, compact: true, shape: .capsule)
                        .disabled(model.loadingOlder)
                        .padding(Spacing.space3)
                        .frame(maxWidth: .infinity)
                    }
                    if let window = model.window {
                        if window.reachesOldest {
                            ChannelIntro(channel: channel, empty: window.isEmpty && model.selectedPending.isEmpty)
                        }
                        FeedRows(
                            model: model, messages: window.messages, newAfter: newAfter, me: model.me?.user.id,
                            marked: marked, keyboard: keyboardFocus
                        )
                        .equatable()
                        if !window.reachesNewest {
                            JumpToPresent { await jumpToPresent(proxy) }
                        }
                    } else if model.channelLoadFailed.contains(channel.id) {
                        FeedLoadFailed { Task { await model.open(channel.id) } }
                    } else {
                        FeedPlaceholder()
                    }
                    ForEach(model.selectedPending) { pending in
                        PendingRow(
                            pending: pending, failure: model.failure(of: pending), me: model.me?.user,
                            retry: model.canRetry(pending) ? { model.retry(pending.id) } : nil,
                            discard: { model.discard(pending.id) }, edit: { model.editUnsent(pending.id) }
                        )
                        .id("pending-" + pending.id.value)
                    }
                    Color.clear.frame(height: Stroke.strokeHairline).id("bottom")
                }
                .padding(.vertical, Spacing.space2)
                .frame(maxWidth: Size.sizeFeedMax, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.top, for: .alignment)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollIndicators(.automatic)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .focusable()
            .focused($feedFocused)
            .focusEffectDisabled()
            // A click in the feed is how the keyboard comes to it; the rows' own buttons still get theirs.
            .simultaneousGesture(TapGesture().onEnded { feedFocused = true })
            .onKeyPress(phases: .down) { press in feedKey(press) }
            .onChange(of: channel.id) { _, _ in atBottom = true }
            .onChange(of: model.keyboardFocus) { _, row in
                if let row { withAnimation(scrollAnimation) { proxy.scrollTo(row) } }
            }
            // Reading what is not seen is not reading: the model is told whether the newest message is in view.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                let visibleHeight =
                    geometry.visibleRect.height > 0 ? geometry.visibleRect.height : geometry.containerSize.height
                return ScrollBottom.isAtBottom(
                    visibleMaxY: geometry.visibleRect.maxY,
                    contentHeight: geometry.contentSize.height,
                    visibleHeight: visibleHeight
                )
            } action: { _, bottom in
                atBottom = bottom
                model.setAtBottom(bottom)
            }
            .task(id: model.focus) {
                // A message that a search went to: scrolled to once the feed has laid out, and marked for a moment.
                guard let focus = model.focus,
                    model.window?.messages.contains(where: { $0.id == focus.message }) == true
                else { return }
                revealing = true
                defer { revealing = false }
                try? await Task.sleep(for: .milliseconds(150))
                withAnimation(scrollAnimation) { proxy.scrollTo(focus.message, anchor: .center) }
                marked = focus.message
                try? await Task.sleep(for: .seconds(2))
                if marked == focus.message { marked = nil }
            }
            .onChange(of: model.window?.messages.last?.id) { _, _ in
                // A new message takes the reader down only if they were already there (UX §6.2), and not while a search is
                // taking them up to what it found.
                if atBottom && !revealing {
                    withAnimation(scrollAnimation) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
            // Only a message the person just sent takes them down; a confirmation or a discard leaves them where they read.
            .onChange(of: model.selectedPending.count) { old, new in
                guard new > old else { return }
                withAnimation(scrollAnimation) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .overlay(alignment: .bottom) {
                if !atBottom || model.window?.reachesNewest == false {
                    Button {
                        if model.window?.reachesNewest == false {
                            Task { await jumpToPresent(proxy) }
                        } else {
                            withAnimation(scrollAnimation) { proxy.scrollTo("bottom", anchor: .bottom) }
                        }
                    } label: {
                        Label {
                            Text(SharedWords.jumpToLatest)
                        } icon: {
                            Image(systemName: "arrow.down")
                        }
                    }
                    .purlayActionButton(.secondary, shape: .capsule)
                    .purlayTokenShadow(Shadows.shadowRaised, intensity: 0.3)
                    .padding(.bottom, Spacing.space3)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationOverlay), value: atBottom)
            .safeAreaBar(edge: .top, spacing: 0) {
                ChannelBar(model: model, channel: channel)
            }
            .safeAreaBar(edge: .bottom) {
                // An announcement channel's feed is its owners' and admins'; a thread stays everybody's (D-243).
                if let blocked = model.blockedPeer(in: channel.id) {
                    BlockedConversationNote(model: model, user: blocked)
                } else if model.canPostRoot(in: channel.id) {
                    ComposerView(model: model, channel: channel.id, placeholder: placeholder)
                        .environment(\.composerRowLimit, rowLimit)
                        .id(channel.id)
                } else {
                    AnnouncementNote()
                }
            }
        }
        .onAppear {
            newAfter = channel.isUnread ? channel.state?.lastReadMessageId : nil
        }
        // The box grows with what is written up to a share of the height, so a short window still shows the conversation.
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            let limit = ComposerRows.limit(forHeight: newHeight)
            if limit != rowLimit { rowLimit = limit }
        }
        // Handoff: the conversation in front can be picked up in a browser on another device, at the same place.
        .userActivity(NSUserActivityTypeBrowsingWeb, element: model.webURL(.channel(channel.id))) { url, activity in
            activity.webpageURL = url
            activity.title = Words.channelLabel(channel)
        }
        // Marked unread from a message here: the "New" rule moves to where reading starts again.
        .onChange(of: channel.state?.lastReadMessageId) { _, read in
            if model.isHeldUnread { newAfter = read }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A window opened around a message (a search, a link) stops short of the present: live messages do not land in it, and
    /// nothing is marked read from it. The present is read again, which is what opening the channel does.
    private func jumpToPresent(_ proxy: ScrollViewProxy) async {
        await model.open(channel.id)
        withAnimation(scrollAnimation) { proxy.scrollTo("bottom", anchor: .bottom) }
    }

    private var scrollAnimation: Animation? {
        reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationStep)
    }

    /// The feed's keys, when the feed has the keyboard: ↑ ↓ Home End move, T and R open the thread, E edits, Escape closes. A key with a
    /// modifier is somebody else's (a menu's), and so is one that has nothing to do.
    private func feedKey(_ press: KeyPress) -> KeyPress.Result {
        // The arrow keys carry the numeric-pad and function flags; only the keys a menu would want count as a modifier.
        let modifiers = press.modifiers.intersection([.command, .option, .control, .shift])
        // A shifted character (a capital, a symbol) is a message begun; shift with anything else is a menu's.
        if modifiers == [.shift] { return beginMessage(with: press) }
        guard modifiers.isEmpty else { return .ignored }
        switch press.key {
        case .upArrow: model.moveMessageFocus(.up)
        case .downArrow: model.moveMessageFocus(.down)
        case .home: model.moveMessageFocus(.first)
        case .end: model.moveMessageFocus(.last)
        case .escape: return model.dismissTopmost() ? .handled : .ignored
        default:
            switch press.characters.lowercased() {
            case "t" where model.keyboardFocus != nil, "r" where model.keyboardFocus != nil:
                Task { await model.openFocusedThread() }
            case "e" where model.keyboardFocus != nil: return model.editFocused() ? .handled : .ignored
            default:
                return beginMessage(with: press)
            }
        }
        return .handled
    }

    /// A character written in the feed is a message begun: the box takes the keyboard, with what was typed. Keys that write nothing
    /// (arrows, function keys, Return, Escape) are left to whoever wants them.
    private func beginMessage(with press: KeyPress) -> KeyPress.Result {
        let typed = press.characters
        let writes =
            !typed.isEmpty
            && typed.unicodeScalars.allSatisfy { scalar in
                !CharacterSet.controlCharacters.contains(scalar) && !(0xE000...0xF8FF).contains(scalar.value)
            }
        guard writes else { return .ignored }
        model.requestComposerFocus(typing: typed)
        return .handled
    }

    private var placeholder: String { String(localized: "Message \(Words.channelLabel(channel))") }
}

/// The start of a channel, above its first message once the feed reaches it: what it is, and, while nothing has been said,
/// an invitation to begin.
private struct ChannelIntro: View {
    let channel: Channel
    let empty: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            HStack(alignment: .center, spacing: Spacing.space3) {
                ChannelEmblem(channel: channel, size: Size.sizeAvatarLg)
                Text(Words.nameBesideEmblem(channel))
                    .typeStyle(Typography.display)
                    .foregroundStyle(Brand.ink)
            }
            if let topic = channel.topic, !topic.isEmpty {
                Text(topic).typeStyle(Typography.body).foregroundStyle(Brand.inkMuted)
            }
            if empty {
                Text("A good conversation starts with a hello.")
                    .typeStyle(Typography.body)
                    .foregroundStyle(Brand.inkSubtle)
            }
        }
        .padding(Spacing.space6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// While a channel's first page is on its way: rows the shape of messages, so the window does not jump when they land.
/// The newest messages of a channel could not be read: said where they would be, with the way to ask again.
private struct FeedLoadFailed: View {
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Could Not Load Messages", systemImage: "wifi.exclamationmark")
        } description: {
            Text("Check your connection and try again.")
        } actions: {
            Button(action: retry) { Text(EngineWords.tryAgain) }
                .purlayActionButton(.primary)
        }
        .frame(maxWidth: .infinity, minHeight: 280)
        .padding(.top, Spacing.space12)
    }
}

private struct FeedPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            ForEach(0..<6, id: \.self) { index in
                HStack(alignment: .top, spacing: Spacing.space3) {
                    Circle().fill(Brand.skeleton).frame(width: Size.sizeAvatarLg, height: Size.sizeAvatarLg)
                    VStack(alignment: .leading, spacing: Spacing.space2) {
                        RoundedRectangle(cornerRadius: Radius.radiusSm).fill(Brand.skeleton)
                            .frame(width: Size.sizeAvatarLg * 3, height: Spacing.space3)
                        RoundedRectangle(cornerRadius: Radius.radiusSm).fill(Brand.skeleton)
                            .frame(
                                maxWidth: index.isMultiple(of: 2) ? .infinity : Size.sizeAttachment,
                                minHeight: Spacing.space3)
                    }
                }
            }
        }
        .padding(Spacing.space4)
        .redacted(reason: .placeholder)
        .accessibilityLabel(Text("Loading messages"))
    }
}

/// A message the person sent that the server has not yet confirmed: drawn as their message, with where it stands, and what can
/// be done if it did not arrive.
struct PendingRow: View {
    let pending: PendingMessage
    /// Why it did not go, as it stands now (`AppModel.failure(of:)`).
    let failure: SendFailure?
    var me: CurrentUser?
    /// Sends it again; nil where that is not offered.
    let retry: (() -> Void)?
    let discard: () -> Void
    /// Gives the words back to the box they were written in, to be changed.
    let edit: () -> Void
    @State private var confirmingDiscard = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            Avatar(current: me).opacity(0.6)
            VStack(alignment: .leading, spacing: Spacing.space1) {
                if !pending.content.isEmpty {
                    Text(pending.content)
                        .typeStyle(Typography.body)
                        .foregroundStyle(
                            pending.delivery == .failed ? Brand.dangerText : Brand.inkMuted
                        )
                        .textSelection(.enabled)
                }
                ForEach(pending.attachments, id: \.id) { attachment in
                    Label(attachment.fileName, systemImage: attachment.kind == .image ? "photo" : "doc")
                        .typeStyle(Typography.label)
                        .foregroundStyle(Brand.inkMuted)
                }
                switch pending.delivery {
                case .sending:
                    Label {
                        Text(SharedWords.sending)
                    } icon: {
                        Image(systemName: "clock")
                    }
                    .typeStyle(Typography.caption).foregroundStyle(Brand.inkSubtle)
                case .sent:
                    Label {
                        Text(SharedWords.sent)
                    } icon: {
                        Image(systemName: "checkmark")
                    }
                    .typeStyle(Typography.caption).foregroundStyle(Brand.inkSubtle)
                case .failed:
                    HStack(spacing: Spacing.space3) {
                        Label(failureText, systemImage: "exclamationmark.circle")
                            .typeStyle(Typography.caption).foregroundStyle(Colors.dangerText.style)
                        if editable {
                            Button("Edit", action: edit)
                                .purlayActionButton(.secondary, compact: true)
                        } else if let retry {
                            Button("Retry", action: retry)
                                .purlayActionButton(.secondary, compact: true)
                        }
                        Button(role: .destructive) {
                            confirmingDiscard = true
                        } label: {
                            Text(SharedWords.delete)
                        }
                        .purlayActionButton(.destructive, compact: true)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if pending.delivery == .failed {
                if editable { Button("Edit", action: edit) } else if let retry { Button("Retry", action: retry) }
                Button {
                    confirmingDiscard = true
                } label: {
                    Text(SharedWords.delete)
                }
            }
        }
        .confirmationDialog(
            Text(SharedWords.deleteUnsent), isPresented: $confirmingDiscard, titleVisibility: .visible
        ) {
            Button(role: .destructive, action: discard) { Text(SharedWords.delete) }
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: {
            Text(SharedWords.deleteUnsentDetail)
        }
    }

    /// The words are what was refused, so changing them is what helps; the same words sent again would be refused again.
    private var editable: Bool { if case .forbiddenWord? = failure { true } else { false } }

    /// Its words say it goes on its own when the connection is back, where that is true (UX §8).
    private var failureText: String {
        if let refusal = SharedWords.sendRefusal(failure) { return String(localized: refusal) }
        switch failure {
        case .network: return String(localized: "Not sent. It will send when you're back online.")
        case .timeout:
            return String(localized: "No answer from the server. It may have arrived; Retry sends it again safely.")
        case .code(let code) where code == .rateLimited:
            return String(localized: "You're sending too fast. Retry in a moment.")
        case .code(let code) where code == .notAChannelMember:
            return String(localized: "Join this channel to write in it.")
        case .code(let code) where code == .onlyAdminsPost:
            return String(localized: "Only owners and admins post in this channel. You can still reply in a thread.")
        default: return String(localized: "Not sent.")
        }
    }
}

/// Determines whether a scroll view is effectively at the bottom, accounting for safe-area bars and short feeds.
enum ScrollBottom {
    static func isAtBottom(
        visibleMaxY: CGFloat,
        contentHeight: CGFloat,
        visibleHeight: CGFloat,
        threshold: CGFloat = 80
    ) -> Bool {
        guard contentHeight > visibleHeight else { return true }
        return visibleMaxY >= contentHeight - threshold
    }
}

/// The pasteboard, written once in one place.
enum Clipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
#endif
