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
    /// A channel a tapped notice or deep link asked for: the shell opens it in Chat and clears it.
    var requestedChannel: Uuid?
    /// A projects section requested by a deep link.
    var requestedProjectSection: ProjectSection?
    /// A work item requested by a deep link (`id` or `KEY-123`).
    var requestedWorkItem: WorkItemReferenceHit.Target?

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
        await selectWorkspace(slug: place.workspaceSlug)
        guard active.workspace?.slug == place.workspaceSlug else { return }
        requestedChannel = place.channel
    }

    /// Handles incoming universal links and custom app-scheme deep links while preserving browser sign-in callbacks.
    func handleOpenURL(_ url: URL) async {
        if NativeRedirect.isCallback(url) { return }

        if let link = ConversationLink.parse(url, allowsLocalHTTP: false) {
            await selectWorkspace(slug: link.workspaceSlug)
            guard active.workspace?.slug == link.workspaceSlug else { return }
            if let messageID = link.message {
                _ = await active.revealMessage(messageID, in: link.channel)
            }
            requestedChannel = link.channel
            return
        }

        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let scheme = components.scheme?.lowercased()
        else { return }

        if scheme == NativeRedirect.scheme {
            let host = components.host?.lowercased()
            let segments = components.path.split(separator: "/").map(String.init)
            if host == "open",
                let targetString = components.queryItems?.first(where: { $0.name == "url" })?.value,
                let targetURL = URL(string: targetString)
            {
                await handleWebPath(targetURL)
                return
            }
            switch host {
            case "workspace":
                if let slug = segments.first { await selectWorkspace(slug: slug) }
            case "channel":
                if let raw = segments.first, let channelID = Uuid(raw) {
                    requestedChannel = channelID
                }
            case "projects":
                switch segments.first {
                case "my-work": requestedProjectSection = .myWork
                case "no-project": requestedProjectSection = .noProject
                case let raw? where Uuid(raw) != nil:
                    if let projectID = Uuid(raw) { requestedProjectSection = .project(projectID) }
                default: requestedProjectSection = .overview
                }
            case "work-item":
                if let raw = segments.first, !raw.isEmpty {
                    requestedWorkItem = Uuid(raw) != nil ? .itemID(raw.lowercased()) : .key(raw.uppercased())
                }
            default:
                await handleWebPath(url)
            }
            return
        }

        if scheme == "https" || scheme == "http" {
            await handleWebPath(url)
        }
    }

    private func handleWebPath(_ url: URL) async {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let segments = components.percentEncodedPath.split(separator: "/").map(String.init)
        guard segments.count >= 2, segments[0] == "w",
            let slug = segments[1].removingPercentEncoding, !slug.isEmpty
        else { return }

        await selectWorkspace(slug: slug)
        guard active.workspace?.slug == slug else { return }

        if segments.count >= 4, segments[2] == "c",
            let rawChannel = segments[3].removingPercentEncoding,
            let channelID = Uuid(rawChannel)
        {
            if let rawMsg = components.queryItems?.first(where: { $0.name == "message" })?.value,
                let messageID = Uuid(rawMsg)
            {
                _ = await active.revealMessage(messageID, in: channelID)
            }
            requestedChannel = channelID
        } else if segments.count >= 3, segments[2] == "projects" {
            if segments.count >= 5, segments[3] == "i",
                let rawItem = segments[4].removingPercentEncoding, !rawItem.isEmpty
            {
                requestedWorkItem = Uuid(rawItem) != nil ? .itemID(rawItem.lowercased()) : .key(rawItem.uppercased())
            } else {
                requestedProjectSection = .overview
            }
        }
    }

    private func selectWorkspace(slug: String) async {
        if active.workspace?.slug != slug,
            let workspace = choices.first(where: { $0.slug == slug })
        {
            await select(workspace.id)
        }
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
