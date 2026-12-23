#if os(macOS)
import AppKit
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The window's content: one screen for each phase the model can be in, and no other.
public struct RootView<ProjectsContent: View, WorkItemInspectorContent: View>: View {
    private let model: AppModel
    private let projectsContent: () -> ProjectsContent
    private let workItemInspector: (WorkItem) -> WorkItemInspectorContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        model: AppModel,
        @ViewBuilder projectsContent: @escaping () -> ProjectsContent,
        @ViewBuilder workItemInspector: @escaping (WorkItem) -> WorkItemInspectorContent
    ) {
        self.model = model
        self.projectsContent = projectsContent
        self.workItemInspector = workItemInspector
    }

    /// The phase as a plain value, without what a problem carries, so a new problem does not replay the fade.
    private var phaseKey: Int {
        switch model.phase {
        case .launching, .checking, .loading: 0
        case .problem: 2
        case .signedOut, .signingIn: 3
        case .ready: 5
        }
    }

    /// What the window says while it waits, or nil when there is a screen to show.
    private var waitingLabel: LocalizedStringResource? {
        switch model.phase {
        case .launching, .checking: EngineWords.connecting
        case .loading: EngineWords.loadingWorkspace
        default: nil
        }
    }

    @ViewBuilder private var screen: some View {
        switch model.phase {
        case .launching, .checking, .loading: EmptyView()
        case .problem(let problem): ProblemView(model: model, problem: problem)
        case .signedOut: SignInView(model: model, busy: false)
        case .signingIn: SignInView(model: model, busy: true)
        case .ready:
            if model.showsMainView {
                MainView(model: model, projectsContent: projectsContent, workItemInspector: workItemInspector)
            } else {
                ChatOffView(model: model)
            }
        }
    }

    public var body: some View {
        Group {
            if let wait = waitingLabel {
                LaunchView(label: wait)
            } else {
                screen
            }
        }
        .transition(.opacity)
        .animation(reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationStep), value: phaseKey)
        .frame(minWidth: WindowLayout.minimumWidth, minHeight: WindowLayout.minimumHeight)
        .tint(Colors.accent.color)
        .modifier(AppearancePreference())
        .modifier(ActivityReporter(model: model))
        .focusedSceneValue(\.purlayModel, model)
    }
}

extension RootView where ProjectsContent == EmptyView, WorkItemInspectorContent == EmptyView {
    public init(model: AppModel) {
        self.init(model: model, projectsContent: { EmptyView() }, workItemInspector: { _ in EmptyView() })
    }
}

extension AppModel {
    /// Whether the window holds `MainView`, whose sidebar switches workspaces.
    public var showsMainView: Bool { phase == .ready && (chatAvailable || projectsAvailable) }
}

/// A workspace without chat still offers its core settings and administration pages.
struct ChatOffView: View {
    let model: AppModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label("Chat Isn’t Turned On", systemImage: "bubble.left.and.exclamationmark.bubble.right")
        } description: {
            Text(
                "This workspace doesn’t have chat. Ask whoever runs the server to turn it on, or open the workspace in your browser."
            )
        } actions: {
            VStack(spacing: Spacing.space2) {
                ForEach(
                    model.availableSettingsPages.filter {
                        [.profile, .workspace, .members, .invitations, .data].contains($0)
                    }
                ) { page in
                    if let destination = page.webPage, let url = model.webURL(destination) {
                        Button {
                            openURL(url)
                        } label: {
                            Label(page.title, systemImage: page.image)
                        }
                        .purlayActionButton(page == .workspace ? .primary : .secondary)
                    }
                }
            }
            Button("Sign Out") { Task { await model.signOut(.thisDevice) } }
                .purlayActionButton(.ghost)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.surface100)
    }
}

private struct ActivityReporter: ViewModifier {
    let model: AppModel
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(
                    matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .mouseMoved, .scrollWheel]
                ) { [model] event in
                    MainActor.assumeIsolated { model.noteActivity() }
                    return event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}
#endif
