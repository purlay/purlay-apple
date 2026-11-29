import Foundation
import Observation
import PurlayContract
import PurlayKit

/// iOS presents one of the connections owned by the Kit at a time. The Kit verifies workspace membership before
/// selecting it and keeps each connection's account and workspace scope.
@MainActor @Observable
final class WorkspaceSessions {
    private let sessions: DesktopSessions
    private var previous: AppModel?
    private var isSelecting = false
    private(set) var isSigningOut = false
    /// A channel a tapped notice asked for: the shell opens it in Chat and clears it.
    var requestedChannel: Uuid?

    var isChangingSession: Bool { isSelecting || isSigningOut }

    var active: AppModel { sessions.active }

    init(_ environment: AppEnvironment) {
        sessions = DesktopSessions(environment)
    }

    func launch() async {
        await sessions.launch()
    }

    /// A tapped push notice: its workspace is brought in front, and its channel is asked of the shell.
    func open(push path: String) async {
        guard let place = PushPlace.parse(path) else { return }
        if active.workspace?.slug != place.workspaceSlug,
            let workspace = choices.first(where: { $0.slug == place.workspaceSlug })
        {
            await select(workspace.id)
        }
        guard active.workspace?.slug == place.workspaceSlug else { return }
        requestedChannel = place.channel
    }

    /// A reply typed into a push notice, sent where the notice points (a draft there when it cannot be sent).
    func reply(_ text: String, toPush path: String) async -> Bool {
        await sessions.reply(text, toPush: path)
    }

    var choices: [Workspace] {
        guard active.phase == .ready, let me = active.me, !me.mustEnrolTwoFactor else { return [] }
        return me.memberships.map(\.workspace).sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.slug < $1.slug : order == .orderedAscending
        }
    }

    var returnWorkspace: Workspace? {
        guard case .problem = active.phase, let previous, previous.phase == .ready else { return nil }
        return previous.workspace
    }

    func select(_ id: Uuid) async {
        let source = active
        guard !isChangingSession, source.workspace?.id != id, choices.contains(where: { $0.id == id }) else { return }
        previous = source
        isSelecting = true
        await sessions.selectWorkspace(id, from: source)
        isSelecting = false
    }

    func signOut(_ scope: SignOutScope) async {
        let source = active
        guard !isChangingSession, source.phase == .ready else { return }
        isSigningOut = true
        defer { isSigningOut = false }
        // A signed-out phone is told nothing more: its registration goes before the session does.
        await source.removePushDevice(token: PushNotices.shared.deviceToken)
        switch await RootActions.signOut(source, everywhere: scope == .everywhere) {
        case .done?, .serverNotTold?:
            previous = nil
        case .notDone?, .credentialKept?, nil:
            break
        }
    }

    func returnToPreviousWorkspace() async {
        guard !isChangingSession, let id = returnWorkspace?.id, let previous else { return }
        isSelecting = true
        await sessions.selectWorkspace(id, from: previous)
        self.previous = nil
        isSelecting = false
    }
}
