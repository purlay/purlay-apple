import SwiftUI

/// The shell: scenes and the composition root. What the app does lives in the packages.
@main
struct PurlayApp: App {
    @UIApplicationDelegateAdaptor(PushAppDelegate.self) private var pushDelegate
    @State private var sessions: WorkspaceSessions

    init() {
        let sessions = Self.makeSessions()
        PushNotices.shared.sessions = sessions
        _sessions = State(initialValue: sessions)
    }

    private static func makeSessions() -> WorkspaceSessions {
        #if DEBUG && targetEnvironment(simulator)
        if DemoEnvironment.isEnabled { return WorkspaceSessions(DemoEnvironment.make()) }
        #endif
        let environment = RealEnvironment.make()
        #if DEBUG
        RealEnvironment.seedDevelopmentSession(environment)
        #endif
        return WorkspaceSessions(environment)
    }

    var body: some Scene {
        WindowGroup {
            RootView(sessions: sessions)
                .task { await sessions.launch() }
                .onOpenURL { url in
                    Task { await sessions.handleOpenURL(url) }
                }
        }
        .commands { WorkspaceCommands() }
    }
}
