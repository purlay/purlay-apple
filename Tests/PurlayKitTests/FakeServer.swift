import Foundation
import PurlayContract
import Synchronization

@testable import PurlayKit

/// A server in a closure: answers the routes the app's model uses, with the shapes the contract gives them, and remembers what it was
/// asked. A test changes what it answers by changing a field.
final class FakeServer: HTTPTransport {
    struct State {
        var requests: [HTTPRequest] = []
        var clientInfo = FakeServer.clientInfo()
        var infoStatus = 200
        var meStatus = 200
        /// When set, `GET /api/me` answers this error body with `meStatus`, as the server's edge does (a 426 `CLIENT_TOO_OLD`).
        var meErrorBody: String?
        /// Runs while `GET /api/me` is at the server, before it answers.
        var beforeMeResponse: (@Sendable () async -> Void)?
        var profile = #"{"title":null,"timeZone":null,"status":null}"#
        var profileStatus = 200
        var tokenStatus = 204
        var token = String(repeating: "5", count: 64)
        var cookieOnToken = true
        var channelsStatus = 200
        var membersStatus = 200
        var uploaded: [(id: String, name: String, size: Int)] = []
        var discarded: [String] = []
        var uploadError: (status: Int, code: String, remaining: Int?)?
        var uploadErrors: [String: (status: Int, code: String, remaining: Int?)] = [:]
        var uploadDelays: [String: Int] = [:]
        var beforeUploadResponse: (@Sendable () async -> Void)?
        var attachmentData: [String: Data] = [:]
        var reminders: [MessageReminder] = []
        var reminderError: (status: Int, code: String)?
        var reminderDelay = 0
        var beforeReminderResponse: (@Sendable () async -> Void)?
        /// Whom the person blocks, latest first. What they wrote is blanked in a channel and in a thread, as the server does.
        var blocks: [BlockedPerson] = []
        /// When set, a change of a block, or a read of the list, is refused with this.
        var blockError: (status: Int, code: String)?
        /// Runs while `GET /api/me/blocks` is at the server, after it has read the list and before it answers.
        var beforeBlocksResponse: (@Sendable () async -> Void)?
        /// The reports that were taken: where each was sent, and what it said.
        var reports: [(path: String, request: ReportRequest)] = []
        var reportError: (status: Int, code: String)?
        var scheduled: [ScheduledMessage] = []
        var scheduledError: (status: Int, code: String)?
        var scheduledDelay = 0
        var beforeScheduledResponse: (@Sendable () async -> Void)?
        var saved: [String: String] = [:]
        var savedIdsStatus = 200
        var savedIdsErrorCode = "INTERNAL"
        var savedListStatus = 200
        var savedListErrorCode = "INTERNAL"
        var savedPageSize = 20
        var savedDelays: [String: Int] = [:]
        var saveDelay = 0
        var savedMutationDelay: Int?
        var saveError: (status: Int, code: String)?
        var pins: [String: [String]] = [:]
        var pinsReadError: (status: Int, code: String)?
        var beforePinsResponse: (@Sendable () async -> Void)?
        var pinError: (status: Int, code: String)?
        var beforePinWriteResponse: (@Sendable () async -> Void)?
        var searchStatus = 200
        var searchErrorCode = "INTERNAL"
        var unresolvedStatus = 200
        var unresolvedErrorCode = "INTERNAL"
        var unresolvedGate: Gate?
        var unresolvedPageSize = 20
        var unresolvedDelay = 0
        var knowledgeDelay = 0
        var knowledgeWrites: [SetKnowledgeRequest] = []
        var mustEnrolTwoFactor = false
        var nameFromGitHub = false
        var scheduledDeletions: [WorkspaceDeletion] = []
        /// What the person was told, newest first, as the server keeps it; reading one sets its time.
        var notifications: [PurlayContract.Notification] = []
        /// What the workspace's modules told the person (D-286), newest first.
        var inboxEntries: [InboxEntry] = []
        var inboxStatus = 200
        var awayChosen = false
        /// Who the presence snapshot says is here: each person's id, whether they are away, and the version.
        var presence: [(user: String, away: Bool, version: Int)] = []
        var presenceStatus = 200
        var projects: [Project] = []
        var projectDetails: [String: ProjectDetail] = [:]
        var workItems: [WorkItem] = []
        var myWorkPlacements: [String: MyWorkPlacement] = [:]
        var projectsStatus = 200
        /// When set, a work item's PATCH is refused with this status and error body.
        var workItemRefusal: (status: Int, body: String)?
        /// When set, a work item's POST is refused with this status and error body.
        var workItemCreateRefusal: (status: Int, body: String)?
        /// When set, the next work item PATCH waits for the gate and is then refused with this status and body (once).
        var workItemPatchHeld: (gate: Gate, status: Int, body: String)?
        /// When set, a quiet hours PUT waits for the gate before it answers.
        var quietHoursGate: Gate?
        /// When set with a page size, the work item list always answers with the same next cursor.
        var workItemsStuckCursor = false
        /// QA: when set, a successful work item PATCH waits for it first.
        var workItemPatchGate: Gate?
        /// When set, the work item list answers in pages of this many, with a cursor.
        var workItemsPageSize: Int?
        var workspaceTimeZone: String? = "UTC"
        var quietHours: QuietHours?
        var findStatus = 200
        /// A link's preview as the server answers it, by URL; a link that is not here is answered `null`.
        var linkPreviews: [String: String] = [:]
        var linkPreviewStatus = 200
        /// The modules the server runs, and the ones this workspace's grant leaves the person (`nil`: the grant says nothing).
        var modules: [String]? = ["chat", "projects"]
        var meExtraJSON = ""
        var workspaceModules: [String]?
        /// The person's own groups of channels (D-284), in the order the server lists them.
        var channelGroups: [ChannelGroup] = []
        var groupStatus = 200
        var groupErrorCode: ErrorCode = .internal
        var awayStatus = 200
        var inboxReads: [MarkInboxReadRequest] = []
        var notificationsStatus = 200
        var notificationsErrorCode = "INTERNAL"
        var notificationTypeFiltering = true
        var notificationQueryValidationField: String?
        var notificationPageSize: Int?
        /// How long the server takes over a list, by the `unreadOnly` it was asked with ("true" or "false").
        var notificationDelays: [String: Int] = [:]
        var notificationReadStatus = 204
        var notificationReadErrorCode = "INTERNAL"
        var beforeNotificationReadResponse: (@Sendable () async -> Void)?
        var notificationReads: [ReadNotificationsRequest] = []
        var searchPageSize: Int?
        var savedSearches: [SavedSearch] = []
        var savedSearchPageSize = 20
        var savedSearchError: (status: Int, code: String)?
        var savedSearchLimit = 50
        var savedSearchDelay = 0
        var searchDelays: [String: Int] = [:]
        var searchGate: Gate?
        var aroundNewer: String?
        var deepWorkUntil: String?
        var deepWorkStatus = 200
        var chans: [Chan] = [Chan(n: 1, name: "api"), Chan(n: 2, name: "design")]
        var channelWriteError: (status: Int, code: String)?
        var mutationStatus = 200
        var reactionError: (status: Int, code: String)?
        var beforeHideResponse: (@Sendable () async -> Void)?
        var threads: [String: [Message]] = [:]
        var threadPageSize: Int?
        var threadStatus = 200
        var threadErrorCode = "INTERNAL"
        var threadErrorOnCursor = false
        var beforeThreadResponse: (@Sendable () async -> Void)?
        var threadWriteError: (status: Int, code: String)?
        var beforeThreadWriteResponse: (@Sendable () async -> Void)?
        var messagesStatus = 200
        var messagesErrorCode = "INTERNAL"
        var threadDelays: [String: Int] = [:]
        var threadReads: [(root: String, read: String)] = []
        var follows: [String: Bool] = [:]
        var followStatus = 200
        var followErrorCode: ErrorCode = .internal
        var beforeFollowReadResponse: (@Sendable () async -> Void)?
        var workspaceMembers: [WorkspaceMember] = []
        var channelMembers: [String: [User]] = [:]
        var messages: [String: [Message]] = [:]
        /// Whether a channel's first page says there is more before it, and the page held before a message id.
        var hasOlder = false
        var olderPages: [String: [Message]] = [:]
        var olderDelay: Int?
        var reactionDelay: Int?
        var logoutStatus = 204
        /// What `POST /api/me/erase` answers: its status and error body; `204` ends the session as the server does.
        var eraseStatus = 204
        var eraseError: String?
        var beforeEraseResponse: (@Sendable () async -> Void)?
        /// What `POST /api/channels/{id}/messages` answers when set: a send over HTTP that is not taken.
        var sendMessageStatus: Int?
        /// A word the workspace does not allow: a send over HTTP, a change of a message and a scheduled one that say it are
        /// refused with it (D-480).
        var forbiddenWord: String?
        /// Runs while `POST /auth/logout` is at the server, before it answers: what happens during a sign-out's round trip.
        var beforeLogoutResponse: (@Sendable () async -> Void)?
        /// What the transport throws for `POST /api/me/erase` after the server received it: an answer lost on the way back.
        var eraseThrows: TransportError?
        /// When set, the server judges sign-ins as D-356 does, on the model's clock (seconds from the tests' epoch): this is when
        /// the person's browser last signed in. A page asking `prompt=login` of a browser signed in longer ago than
        /// `NATIVE_FRESH_SIGN_IN_MINUTES` has the person sign in again; a handed-over session keeps the browser's sign-in, and
        /// erasing refuses one older than `ERASURE_SIGN_IN_MINUTES`. Nil: the browser and erasure are as scripted.
        var browserSignedInAt: TimeInterval?
        /// The browser's sign-in each session was handed over with, while the server judges sign-ins.
        var sessionSignedInAt: [String: TimeInterval] = [:]
        /// The `prompt` of each sign-in page the browser opened, in order (nil: none asked).
        var prompts: [String?] = []
        /// The model's clock, in seconds from the tests' epoch.
        var now: @Sendable () -> TimeInterval = { 0 }
        /// The person `/api/me` names: their username as the server keeps it.
        var username = "ada"
        /// The session value the next sign-in hands out; the usual one when nil.
        var nextSession: String?
        /// Sessions ended one by one (`/auth/logout` with that cookie): refused as any ended session is.
        var revoked: Set<String> = []
        /// Whose each session is, when not the usual person's: a browser that signed in somebody else.
        var userIDBySession: [String: String] = [:]
        var online = true
        var sessionValid = true
        var readStatus = 200
        var reads: [(channel: String, id: String)] = []
        /// The person's role in the workspace, as `/api/me` says it.
        var role = "member"
        var bookmarks: [String: [ChannelBookmark]] = [:]
        var bookmarkReadError: (status: Int, code: String)?
        var bookmarkError: (status: Int, code: String)?
        var beforeBookmarkWriteResponse: (@Sendable () async -> Void)?
        var unreadStatus = 200
        var unreads: [(channel: String, from: String)] = []
        var readAllStatus = 200
        var readAllCount = 0
        /// People added to a channel, as channel id and person id.
        var memberAdds: [(channel: String, user: String)] = []
        /// What an edited message said before, newest first, by message id.
        var versions: [String: [MessageVersion]] = [:]
        var deviceSessions: [DeviceSession] = []
        var endedSessions: [String] = []
        /// What `GET /api/instance` answers; nil is a server that cannot say.
        var instance: InstanceInfo?
    }

    let state = Mutex(State())
    static let workspaceID = "0199155c-6200-7b7f-8c11-0000000000aa"
    static let userID = "0199155c-6200-7b7f-8c11-0000000000e1"
    static let sessionValue = "session-value"

    var requests: [HTTPRequest] { state.withLock { $0.requests } }
    var discardedIDs: [String] { state.withLock { $0.discarded } }
    var notificationReads: [ReadNotificationsRequest] { state.withLock { $0.notificationReads } }
    var threadReadsSeen: [(root: String, read: String)] { state.withLock { $0.threadReads } }
    static func encoded<T: Encodable>(_ value: T) -> String {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    static func decoded<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        // A fixture that is not valid is a mistake in the test, and says so at once.
        do { return try JSONDecoder().decode(T.self, from: Data(json.utf8)) } catch {
            preconditionFailure("fixture: \(error)")
        }
    }

    /// A member of the workspace, as the server lists them.
    static func member(_ user: User) -> WorkspaceMember {
        decoded(
            WorkspaceMember.self,
            #"{"joinedAt":"2026-10-09T12:00:00.000Z","profile":{"title":null,"timeZone":null,"status":null},"role":"member","user":"#
                + encoded(user) + "}")
    }

    /// Which of the numbered test channels an id is.
    func channelNumber(of id: String) -> Int {
        (1...20).first { channel($0) == id } ?? 1
    }

    func edit(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }

    /// The person's browser on the server's sign-in page: says yes to the application and hands back a code. A page asking
    /// `prompt=login` of a browser signed in too long ago has the person sign in again first, while the server judges
    /// sign-ins (`browserSignedInAt`).
    func browse(_ page: URL) -> URL {
        let items = URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let prompt = items.first { $0.name == "prompt" }?.value
        state.withLock {
            $0.prompts.append(prompt)
            let fresh = TimeInterval(ContractConstants.nativeFreshSignInMinutes * 60)
            if prompt == "login", let browser = $0.browserSignedInAt, $0.now() - browser > fresh {
                $0.browserSignedInAt = $0.now()
            }
        }
        let callbackState = items.first { $0.name == "state" }?.value ?? ""
        return URL(string: "purlay://auth?code=\(String(repeating: "a", count: 64))&state=\(callbackState)")!
    }
    var snapshot: State { state.withLock { $0 } }

    static func clientInfo(
        minApp: String = "0.1.0", contract: Int = 1, appUrl: String = "http://localhost:4390",
        notificationTypeFilters: Bool? = true, scheduledMessages: Bool? = nil, messageReminders: Bool? = nil,
        personalMessageDeletion: Bool? = nil, nativeFreshSignIn: Bool? = nil, ios: String? = nil,
        personBlocking: Bool? = nil, contentReports: Bool? = nil
    )
        -> String
    {
        let flags = [
            notificationTypeFilters.map { "\"notificationTypeFilters\":\($0)" },
            scheduledMessages.map { "\"scheduledMessages\":\($0)" },
            personalMessageDeletion.map { "\"personalMessageDeletion\":\($0)" },
            messageReminders.map { "\"messageReminders\":\($0)" },
            personBlocking.map { "\"personBlocking\":\($0)" },
            contentReports.map { "\"contentReports\":\($0)" },
            nativeFreshSignIn.map { "\"nativeFreshSignIn\":\($0)" },
        ].compactMap { $0 }.joined(separator: ",")
        let iosMinimum = ios.map { ",\"ios\":\($0)" } ?? ""
        let capability = flags.isEmpty ? "" : ",\"capabilities\":{\(flags)}"
        return """
            {"server":{"version":"0.6.1"},"contractVersion":\(contract),"appUrl":"\(appUrl)",\
            "minClient":{"macos":{"appVersion":"\(minApp)","contractVersion":1,"downloadUrl":null}\(iosMinimum)},\
            "auth":{"email":true,"github":true,"google":false,"oidc":null,"password":true,"signUp":"invite-only"}\(capability)}
            """
    }

    /// A channel of the fake server: what the list says of it.
    struct Chan: Sendable {
        var n: Int
        var name: String?
        var type = "public"
        var topic: String?
        var joined = true
        var starred = false
        var peerName: String?
        var mentions = 0
        var level = "mentions"
        var onlyAdminsPost = false
        var group: String?
    }

    static func json(_ chan: Chan) -> String {
        let name = chan.name.map { "\"\($0)\"" } ?? "null"
        let topic = chan.topic.map { "\"\($0)\"" } ?? "null"
        let peers =
            chan.peerName.map {
                #"[{"id":"0199155c-6200-7b7f-8c11-00000000ff01","username":"bob","displayName":"\#($0)","avatarUrl":null}]"#
            } ?? "[]"
        return """
            {"id":"\(channel(chan.n))","workspaceId":"\(workspaceID)","name":\(name),"topic":\(topic),"type":"\(chan.type)","lastMessageAt":null,\
            "state":\(chan.joined ? #"{"lastReadMessageId":null,"unreadCount":0,"unreadMentionCount":\#(chan.mentions)}"# : "null"),"notificationLevel":"\(chan.level)",\
            "starred":\(chan.starred),"sidebarGroupId":\(chan.group.map { "\"\($0)\"" } ?? "null"),"incident":null,"peer":null,"peers":\(peers),"memberCount":1,"codeRepository":null,\
            "onlyAdminsPost":\(chan.onlyAdminsPost)}
            """
    }

    static func channelJSON(_ n: Int, name: String) -> String {
        """
        {"id":"\(channel(n))","workspaceId":"\(workspaceID)","name":"\(name)","topic":null,"type":"public","lastMessageAt":null,\
        "state":{"lastReadMessageId":null,"unreadCount":0,"unreadMentionCount":0},"notificationLevel":"mentions","starred":false,"sidebarGroupId":null,\
        "incident":null,"peer":null,"peers":[],"memberCount":1,"codeRepository":null,"onlyAdminsPost":false}
        """
    }

    static func meJSON(
        deepWorkUntil: String? = nil, role: String = "member", mustEnrolTwoFactor: Bool = false,
        nameFromGitHub: Bool = false, scheduledDeletions: [WorkspaceDeletion] = [], awayChosen: Bool = false,
        modules: [String]? = ["chat", "projects"], workspaceModules: [String]? = nil, meExtraJSON: String = "",
        profile: String = #"{"title":null,"timeZone":null,"status":null}"#, username: String = "ada",
        userID: String = userID
    ) -> String {
        """
        {"user":{"id":"\(userID)","username":"\(username)","displayName":"Ada","avatarUrl":null,"email":"ada@example.test"},\
        "profile":\(profile),\
        "memberships":[{"workspace":{"id":"\(workspaceID)","name":"Acme","slug":"acme","avatarUrl":null},"role":"\(role)",\
        "joinedAt":"2026-10-09T12:00:00.000Z","deepWorkUntil":\(deepWorkUntil.map { "\"\($0)\"" } ?? "null")\(workspaceModules.map { ",\"modules\":\(encoded($0))" } ?? "")}],"mayCreateWorkspace":false,"isServerAdmin":false,\
        "nameFromGitHub":\(nameFromGitHub),"mustEnrolTwoFactor":\(mustEnrolTwoFactor),"scheduledDeletions":\(encoded(scheduledDeletions)),\
        "awayChosen":\(awayChosen)\(modules.map { ",\"modules\":\(encoded($0))" } ?? "")\(meExtraJSON)}
        """
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let snapshot = state.withLock { state -> State in
            state.requests.append(request)
            return state
        }
        guard snapshot.online else { throw TransportError.offline }
        let path = request.url.path
        let cookie = request.headers["Cookie"].flatMap { header in
            header.hasPrefix("__Host-purlay_session=") ? String(header.dropFirst("__Host-purlay_session=".count)) : nil
        }
        let hasSession = cookie.map { !snapshot.revoked.contains($0) } ?? false
        func json(_ status: Int, _ body: String) -> HTTPResponse {
            HTTPResponse(status: status, headers: ["Content-Type": "application/json"], body: Data(body.utf8))
        }
        func unauthenticated() -> HTTPResponse {
            json(401, #"{"error":{"code":"UNAUTHENTICATED","message":"x"}}"#)
        }
        if path.hasPrefix("/api/me/blocks") || path.hasSuffix("/report") {
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            return await moderation(request, snapshot)
        }
        if let word = snapshot.forbiddenWord, ["POST", "PUT", "PATCH"].contains(request.method),
            path.contains("/messages") || path.contains("/scheduled"),
            let body = request.body, String(decoding: body, as: UTF8.self).contains(word)
        {
            return json(400, Self.forbidden(word))
        }
        if path.contains("/reminder") {
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeReminderResponse?()
            if snapshot.reminderDelay > 0 { try await Task.sleep(for: .milliseconds(snapshot.reminderDelay)) }
            if let error = snapshot.reminderError {
                return json(error.status, "{\"error\":{\"code\":\"\(error.code)\",\"message\":\"x\"}}")
            }
            if request.method == "GET" { return json(200, Self.encoded(snapshot.reminders)) }
            let parts = path.split(separator: "/")
            guard parts.count == 4,
                let message = snapshot.messages.values.flatMap({ $0 }).first(where: { $0.id.value == parts[2] })
            else { return HTTPResponse(status: 404) }
            if request.method == "DELETE" {
                state.withLock { $0.reminders.removeAll { $0.message.id == message.id } }
                return HTTPResponse(status: 204)
            }
            guard let data = request.body,
                let input = try? JSONDecoder().decode(SetMessageReminderRequest.self, from: data)
            else { return HTTPResponse(status: 400) }
            let now = Timestamp(Date(timeIntervalSince1970: Double(epochMs) / 1_000))
            let item = MessageReminder(
                createdAt: now,
                id: snapshot.reminders.first(where: { $0.message.id == message.id })?.id ?? Uuid(UUID()),
                message: message, remindAt: input.remindAt)
            state.withLock {
                $0.reminders.removeAll { $0.message.id == message.id }
                $0.reminders.append(item)
            }
            return json(200, Self.encoded(item))
        }
        if path.contains("/saved-searches") {
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.savedSearchDelay > 0 { try await Task.sleep(for: .milliseconds(snapshot.savedSearchDelay)) }
            if let error = snapshot.savedSearchError {
                return json(error.status, "{\"error\":{\"code\":\"\(error.code)\",\"message\":\"x\"}}")
            }
            let all = snapshot.savedSearches.sorted { $0.id > $1.id }
            if request.method == "GET" {
                let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let before = items.first { $0.name == "before" }?.value
                let older = before.map { cursor in all.filter { $0.id.value < cursor } } ?? all
                let page = Array(older.prefix(snapshot.savedSearchPageSize))
                let next =
                    older.count > page.count ? page.last.map { "\"\($0.id.value)\"" } ?? "null" : "null"
                return json(200, "{\"data\":\(Self.encoded(page)),\"nextCursor\":\(next)}")
            }
            guard let id = path.split(separator: "/").last.flatMap({ Uuid(String($0)) }) else {
                return json(404, #"{"error":{"code":"SAVED_SEARCH_NOT_FOUND","message":"x"}}"#)
            }
            if request.method == "DELETE" {
                state.withLock { $0.savedSearches.removeAll { $0.id == id } }
                return HTTPResponse(status: 204)
            }
            guard let data = request.body, let input = try? JSONDecoder().decode(SaveSearchRequest.self, from: data),
                !input.name.trimmingCharacters(in: .whitespaces).isEmpty
            else { return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#) }
            let existing = all.first { $0.id == id }
            if existing == nil && all.count >= snapshot.savedSearchLimit {
                return json(409, #"{"error":{"code":"SAVED_SEARCH_LIMIT","message":"x"}}"#)
            }
            let now = Timestamp(Date(timeIntervalSince1970: Double(epochMs) / 1_000))
            let item = SavedSearch(
                createdAt: existing?.createdAt ?? now, id: id, name: input.name.trimmingCharacters(in: .whitespaces),
                query: input.query)
            state.withLock {
                $0.savedSearches.removeAll { $0.id == id }
                $0.savedSearches.append(item)
            }
            return json(200, Self.encoded(item))
        }
        if path.contains("/scheduled") {
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeScheduledResponse?()
            if snapshot.scheduledDelay > 0 { try await Task.sleep(for: .milliseconds(snapshot.scheduledDelay)) }
            if let error = snapshot.scheduledError {
                return json(error.status, "{\"error\":{\"code\":\"\(error.code)\",\"message\":\"x\"}}")
            }
            if request.method == "GET" { return json(200, Self.encoded(snapshot.scheduled)) }
            let parts = path.split(separator: "/")
            if request.method == "POST", parts.count == 6, parts[5] == "send", let id = Uuid(String(parts[4])) {
                guard let sent = snapshot.scheduled.first(where: { $0.id == id }) else {
                    return json(404, #"{"error":{"code":"SCHEDULED_MESSAGE_NOT_FOUND","message":"x"}}"#)
                }
                state.withLock { $0.scheduled.removeAll { $0.id == id } }
                return json(
                    200, Self.encoded(makeMessage(idAt(900), channel: parts[2].description, content: sent.content)))
            }
            guard parts.count == 5, let channel = Uuid(String(parts[2])), let id = Uuid(String(parts[4])) else {
                return HTTPResponse(status: 400)
            }
            if request.method == "DELETE" {
                state.withLock { $0.scheduled.removeAll { $0.id == id } }
                return HTTPResponse(status: 204)
            }
            guard let data = request.body,
                let input = try? JSONDecoder().decode(ScheduleMessageRequest.self, from: data)
            else { return HTTPResponse(status: 400) }
            let now = Timestamp(Date(timeIntervalSince1970: Double(epochMs) / 1_000))
            let item = ScheduledMessage(
                attachments: [], channelId: channel, content: input.content, createdAt: now, failureCode: nil, id: id,
                parentId: input.parentId, sendAt: input.sendAt, sentMessageId: nil, state: .pending, updatedAt: now)
            state.withLock {
                $0.scheduled.removeAll { $0.id == id }
                $0.scheduled.append(item)
            }
            return json(200, Self.encoded(item))
        }
        switch (request.method, path) {
        case ("GET", "/api/client"):
            return json(snapshot.infoStatus, snapshot.clientInfo)
        case ("GET", "/api/instance"):
            guard let instance = snapshot.instance else { return json(500, "{}") }
            return json(200, Self.encoded(instance))
        case ("POST", "/api/native/token"):
            if snapshot.tokenStatus != 204 {
                return json(snapshot.tokenStatus, #"{"error":{"code":"NATIVE_CODE_NOT_FOUND","message":"x"}}"#)
            }
            // A new sign-in makes a session: one that was signed out is valid again.
            let issued = snapshot.nextSession ?? Self.sessionValue
            state.withLock {
                $0.sessionValid = true
                $0.revoked.remove(issued)
                if let browser = $0.browserSignedInAt { $0.sessionSignedInAt[issued] = browser }
            }
            let headers =
                snapshot.cookieOnToken
                ? ["Set-Cookie": "__Host-purlay_session=\(issued); Path=/; Max-Age=2592000; HttpOnly"] : [:]
            return HTTPResponse(status: 204, headers: headers)
        case ("PATCH", "/api/me/profile"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.profileStatus != 200 {
                return json(snapshot.profileStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            var merged =
                (try? JSONSerialization.jsonObject(with: Data(snapshot.profile.utf8))) as? [String: Any] ?? [:]
            let sent = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            for (key, value) in sent where key != "displayName" { merged[key] = value }
            let text =
                (try? JSONSerialization.data(withJSONObject: merged, options: [.sortedKeys]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? snapshot.profile
            state.withLock { $0.profile = text }
            return json(200, text)
        case ("GET", "/api/me"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeMeResponse?()
            if let body = snapshot.meErrorBody { return json(snapshot.meStatus, body) }
            return json(
                snapshot.meStatus,
                Self.meJSON(
                    deepWorkUntil: snapshot.deepWorkUntil, role: snapshot.role,
                    mustEnrolTwoFactor: snapshot.mustEnrolTwoFactor, nameFromGitHub: snapshot.nameFromGitHub,
                    scheduledDeletions: snapshot.scheduledDeletions, awayChosen: snapshot.awayChosen,
                    modules: snapshot.modules, workspaceModules: snapshot.workspaceModules,
                    meExtraJSON: snapshot.meExtraJSON, profile: snapshot.profile,
                    username: snapshot.username, userID: cookie.flatMap { snapshot.userIDBySession[$0] } ?? Self.userID)
            )
        case ("GET", "/api/me/quiet-hours"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            return json(200, Self.encoded(QuietHoursSetting(quietHours: snapshot.quietHours, timeZone: "UTC")))
        case ("PUT", "/api/me/quiet-hours"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.quietHoursGate?.wait()
            let sent = request.body.flatMap { try? JSONDecoder().decode(SetQuietHoursRequest.self, from: $0) }
            state.withLock { $0.quietHours = sent?.quietHours }
            return json(200, Self.encoded(QuietHoursSetting(quietHours: sent?.quietHours, timeZone: "UTC")))
        case ("GET", "/api/workspaces/\(Self.workspaceID)/channels"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.channelsStatus == 404 {
                return json(404, #"{"error":{"code":"ROUTE_NOT_FOUND","message":"No such route.","details":{}}}"#)
            }
            return json(snapshot.channelsStatus, "[\(snapshot.chans.map(Self.json).joined(separator: ","))]")
        case ("GET", "/api/workspaces/\(Self.workspaceID)/members"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.membersStatus != 200 {
                return json(snapshot.membersStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            return json(200, Self.encoded(snapshot.workspaceMembers))
        case ("GET", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/members"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.membersStatus != 200 {
                return json(snapshot.membersStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/members".count))
            let joined = Self.decoded(Timestamp.self, #""2026-10-09T12:00:00.000Z""#)
            return json(
                200, Self.encoded((snapshot.channelMembers[id] ?? []).map { ChannelMember(joinedAt: joined, user: $0) })
            )
        case ("PUT", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/notification-level"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/notification-level".count))
            let body = request.body.flatMap { try? JSONDecoder().decode(SetNotificationLevelRequest.self, from: $0) }
            if let body {
                state.withLock { held in
                    if let index = held.chans.firstIndex(where: { channel($0.n) == id }) {
                        held.chans[index].level = body.level.rawValue
                    }
                }
            }
            return HTTPResponse(status: 204)
        case ("GET", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/thread"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/thread".count))
            if let wait = snapshot.threadDelays[id] { try? await Task.sleep(for: .milliseconds(wait)) }
            await snapshot.beforeThreadResponse?()
            let after = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems?.first {
                $0.name == "after"
            }?.value
            if snapshot.threadStatus != 200, !snapshot.threadErrorOnCursor || after != nil {
                return json(snapshot.threadStatus, #"{"error":{"code":"\#(snapshot.threadErrorCode)","message":"x"}}"#)
            }
            var items = Self.asRead(snapshot.threads[id] ?? [], blocks: snapshot.blocks)
            if let after { items = items.filter { $0.id.value > after } }
            let size = snapshot.threadPageSize ?? 100
            let page = Array(items.prefix(size))
            let next = items.count > size ? page.last.map { "\"\($0.id.value)\"" } ?? "null" : "null"
            return json(200, "{\"data\":\(Self.encoded(page)),\"nextCursor\":\(next)}")
        case ("PUT", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/thread/read"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/thread/read".count))
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            state.withLock { $0.threadReads.append((id, body?["lastReadMessageId"] as? String ?? "")) }
            return HTTPResponse(status: 204)
        case ("GET", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/follow"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeFollowReadResponse?()
            if snapshot.followStatus != 200 {
                return json(
                    snapshot.followStatus, #"{"error":{"code":"\#(snapshot.followErrorCode.rawValue)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/follow".count))
            return json(200, "{\"following\":\(snapshot.follows[id] ?? false)}")
        case ("PUT", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/follow"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeThreadWriteResponse?()
            if let failure = snapshot.threadWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/follow".count))
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let following = body?["following"] as? Bool ?? false
            state.withLock { $0.follows[id] = following }
            return json(200, "{\"following\":\(following)}")
        case ("POST", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/resolve"),
            ("DELETE", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/resolve"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeThreadWriteResponse?()
            if let failure = snapshot.threadWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/resolve".count))
            guard var root = snapshot.messages.values.joined().first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"NOT_FOUND","message":"x"}}"#)
            }
            let resolved = request.method == "POST"
            let who = #"{"id":"\#(Self.userID)","username":"ada","displayName":"Ada","avatarUrl":null}"#
            root.thread = Self.decoded(
                ThreadSummary.self,
                "{\"lastReplyAt\":null,\"replyCount\":\(snapshot.threads[id]?.count ?? 0),\"resolvedAt\":\(resolved ? "\"2026-10-09T14:00:00.000Z\"" : "null"),\"resolvedBy\":\(resolved ? who : "null")}"
            )
            let updatedRoot = root
            state.withLock { state in
                if let at = state.messages[root.channelId.value]?.firstIndex(where: { $0.id == root.id }) {
                    state.messages[root.channelId.value]?[at] = updatedRoot
                }
            }
            return json(200, Self.encoded(root))
        case ("PUT", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/knowledge"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.knowledgeDelay > 0 { try? await Task.sleep(for: .milliseconds(snapshot.knowledgeDelay)) }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/knowledge".count))
            guard let body = request.body.flatMap({ try? JSONDecoder().decode(SetKnowledgeRequest.self, from: $0) })
            else { return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#) }
            guard var root = snapshot.messages.values.joined().first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"MESSAGE_NOT_FOUND","message":"x"}}"#)
            }
            // Versioned as the server versions it (D-204): a write from an older read is refused.
            guard body.version == (root.thread?.knowledge?.version ?? 0) else {
                return json(409, #"{"error":{"code":"KNOWLEDGE_CONFLICT","message":"x"}}"#)
            }
            let answer = body.acceptedAnswerId.flatMap { answer in
                snapshot.threads[id]?.first { $0.id == answer }
            }.map { ThreadSummary.Knowledge.AcceptedAnswer(content: $0.content, id: $0.id) }
            var summary =
                root.thread
                ?? ThreadSummary(
                    lastReplyAt: nil, replyCount: snapshot.threads[id]?.count ?? 0, resolvedAt: nil, resolvedBy: nil)
            summary.knowledge = ThreadSummary.Knowledge(
                acceptedAnswer: answer, assigneeId: body.assigneeId, decisionNote: body.decisionNote,
                decisionUrl: body.decisionUrl, isQuestion: body.isQuestion, version: body.version + 1)
            root.thread = summary
            let updatedRoot = root
            state.withLock { state in
                state.knowledgeWrites.append(body)
                if let at = state.messages[root.channelId.value]?.firstIndex(where: { $0.id == root.id }) {
                    state.messages[root.channelId.value]?[at] = updatedRoot
                }
            }
            return json(200, Self.encoded(root))
        case ("GET", _) where path.hasPrefix("/api/messages/") && path.split(separator: "/").count == 3:
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/messages/".count))
            guard let message = snapshot.messages.values.joined().first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"MESSAGE_NOT_FOUND","message":"x"}}"#)
            }
            return json(200, Self.encoded(message))
        case ("GET", "/api/workspaces/\(Self.workspaceID)/unresolved"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.unresolvedGate?.wait()
            if snapshot.unresolvedDelay > 0 { try? await Task.sleep(for: .milliseconds(snapshot.unresolvedDelay)) }
            if snapshot.unresolvedStatus != 200 {
                return json(
                    snapshot.unresolvedStatus,
                    "{\"error\":{\"code\":\"\(snapshot.unresolvedErrorCode)\",\"message\":\"x\"}}")
            }
            let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let before = query.first { $0.name == "before" }?.value
            let inChannel = query.first { $0.name == "channelId" }?.value
            let unanswered = query.first { $0.name == "unanswered" }?.value == "yes"
            let assignee = query.first { $0.name == "assigneeId" }?.value
            let found = snapshot.messages.values.joined().filter {
                let knowledge = $0.thread?.knowledge
                return $0.parentId == nil && $0.deletedAt == nil
                    && (($0.thread?.replyCount ?? 0) > 0 || knowledge?.isQuestion == true)
                    && $0.thread?.resolvedAt == nil
                    && (!unanswered || (knowledge?.isQuestion == true && knowledge?.acceptedAnswer == nil))
                    && (assignee == nil || knowledge?.assigneeId?.value == assignee)
                    && (before == nil || $0.id.value < (before ?? ""))
                    && (inChannel == nil || $0.channelId.value == inChannel)
            }.sorted { $0.id > $1.id }
            let items = Array(found.prefix(snapshot.unresolvedPageSize))
            return json(
                200,
                Self.encoded(
                    UnresolvedPage(
                        data: items, nextCursor: found.count > items.count ? items.last?.id : nil)))
        case ("GET", _) where path.hasPrefix("/api/workspaces/") && path.hasSuffix("/inbox"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.inboxStatus != 200 {
                return json(snapshot.inboxStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            var list = snapshot.inboxEntries
            if let before = items.first(where: { $0.name == "before" })?.value,
                let at = list.firstIndex(where: { $0.id.value == before })
            {
                list = Array(list[(at + 1)...])
            }
            if items.first(where: { $0.name == "unreadOnly" })?.value == "true" {
                list = list.filter { $0.readAt == nil }
            }
            let size = items.first { $0.name == "limit" }?.value.flatMap(Int.init) ?? 50
            let page = Array(list.prefix(size))
            let next = list.count > size ? page.last.map { "\"\($0.id.value)\"" } ?? "null" : "null"
            let unread = snapshot.inboxEntries.filter { $0.readAt == nil }.count
            return json(200, "{\"data\":\(Self.encoded(page)),\"nextCursor\":\(next),\"unreadCount\":\(unread)}")
        case ("POST", _) where path.hasPrefix("/api/workspaces/") && path.hasSuffix("/inbox/read"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.inboxStatus != 200 {
                return json(snapshot.inboxStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            guard let body = request.body, let read = try? JSONDecoder().decode(MarkInboxReadRequest.self, from: body)
            else { return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#) }
            state.withLock { state in
                state.inboxReads.append(read)
                let stamp = Timestamp(Date())
                for at in state.inboxEntries.indices where state.inboxEntries[at].readAt == nil {
                    if read.all == true || read.ids?.contains(state.inboxEntries[at].id) == true {
                        state.inboxEntries[at].readAt = stamp
                    }
                }
            }
            return HTTPResponse(status: 204)
        case ("GET", "/api/notifications"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let unreadOnly = items.first { $0.name == "unreadOnly" }?.value ?? "false"
            let typeKey = "types:" + (items.first { $0.name == "types" }?.value ?? "all")
            if let wait = snapshot.notificationDelays[typeKey] ?? snapshot.notificationDelays[unreadOnly] {
                try? await Task.sleep(for: .milliseconds(wait))
            }
            if snapshot.notificationsStatus != 200 {
                return json(
                    snapshot.notificationsStatus,
                    #"{"error":{"code":"\#(snapshot.notificationsErrorCode)","message":"x"}}"#)
            }
            let types = items.first { $0.name == "types" }?.value
            if types != nil && !snapshot.notificationTypeFiltering {
                return json(
                    400,
                    #"{"error":{"code":"VALIDATION_FAILED","message":"x","details":{"fields":{"types":"unknown query field"}}}}"#
                )
            }
            if let field = snapshot.notificationQueryValidationField {
                let details = Self.encoded(["fields": [field: "invalid"]])
                return json(
                    400, "{\"error\":{\"code\":\"VALIDATION_FAILED\",\"message\":\"x\",\"details\":\(details)}}")
            }
            var list = snapshot.notifications
            if let before = items.first(where: { $0.name == "before" })?.value {
                guard let at = list.firstIndex(where: { $0.id.value == before }) else {
                    return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
                }
                list = Array(list[(at + 1)...])
            }
            if unreadOnly == "true" { list = list.filter { $0.readAt == nil } }
            if let types {
                let selected = Set(types.split(separator: ",").map(String.init))
                list = list.filter { selected.contains($0.type.rawValue) }
            }
            let size =
                snapshot.notificationPageSize ?? items.first { $0.name == "limit" }?.value.flatMap(Int.init) ?? 50
            let page = Array(list.prefix(size))
            let next = list.count > size ? page.last.map { "\"\($0.id.value)\"" } ?? "null" : "null"
            return json(200, "{\"data\":\(Self.encoded(page)),\"nextCursor\":\(next)}")
        case ("PUT", "/api/notifications/read"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeNotificationReadResponse?()
            if snapshot.notificationReadStatus != 204 {
                return json(
                    snapshot.notificationReadStatus,
                    #"{"error":{"code":"\#(snapshot.notificationReadErrorCode)","message":"x"}}"#)
            }
            guard let body = request.body,
                let read = try? JSONDecoder().decode(ReadNotificationsRequest.self, from: body)
            else { return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#) }
            state.withLock { state in
                state.notificationReads.append(read)
                let stamp = Timestamp(Date())
                for at in state.notifications.indices where state.notifications[at].readAt == nil {
                    let note = state.notifications[at]
                    let named = read.ids?.contains(note.id) == true
                    let upTo =
                        read.before.map { before in
                            guard let edge = state.notifications.firstIndex(where: { $0.id == before }) else {
                                return false
                            }
                            return at >= edge
                        } ?? false
                    if named || upTo || (read.workspaceId != nil && read.before == nil && read.ids == nil) {
                        state.notifications[at].readAt = stamp
                    }
                }
            }
            return HTTPResponse(status: 204)
        case ("GET", _) where path.hasPrefix("/api/workspaces/") && path.hasSuffix("/search"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let q = items.first { $0.name == "q" }?.value ?? ""
            if let gate = snapshot.searchGate {
                await gate.wait()
                try Task.checkCancellation()
            }
            if let wait = snapshot.searchDelays[q] { try await Task.sleep(for: .milliseconds(wait)) }
            if snapshot.searchStatus != 200 {
                return json(snapshot.searchStatus, #"{"error":{"code":"\#(snapshot.searchErrorCode)","message":"x"}}"#)
            }
            let filtered = items.contains { !["q", "before", "limit"].contains($0.name) }
            if (q.isEmpty && !filtered) || (!q.isEmpty && q.count < 3) || q.count > 200 {
                return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
            }
            let since = items.first { $0.name == "since" }?.value.flatMap(Timestamp.init)
            let until = items.first { $0.name == "until" }?.value.flatMap(Timestamp.init)
            if let since, let until, since >= until {
                return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
            }
            if let repository = items.first(where: { $0.name == "repository" })?.value,
                repository.split(separator: "/").count != 2
            {
                return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
            }
            let before = items.first { $0.name == "before" }?.value
            var found = (Array(snapshot.messages.values.joined()) + Array(snapshot.threads.values.joined()))
                .filter { $0.deletedAt == nil && (q.isEmpty || $0.content.lowercased().contains(q.lowercased())) }
                .filter { message in since.map { message.createdAt >= $0 } ?? true }
                .filter { message in until.map { message.createdAt < $0 } ?? true }
                .sorted { $0.id > $1.id }
            if items.contains(URLQueryItem(name: "kind", value: "file")) {
                found = found.filter { !$0.attachments.isEmpty }
            }
            if let before { found = found.filter { $0.id.value < before } }
            if let channel = items.first(where: { $0.name == "channelId" })?.value {
                found = found.filter { $0.channelId.value == channel }
            }
            if let sender = items.first(where: { $0.name == "senderId" })?.value {
                found = found.filter { $0.sender?.id.value == sender }
            }
            let size = snapshot.searchPageSize ?? 20
            let page = Array(found.prefix(size))
            let next = found.count > size ? page.last.map { "\"\($0.id.value)\"" } ?? "null" : "null"
            return json(200, "{\"data\":\(Self.encoded(page)),\"nextCursor\":\(next)}")
        case ("GET", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/around"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.searchStatus != 200 {
                return json(snapshot.searchStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/around".count))
            let everything = Array(snapshot.messages.values.joined()) + Array(snapshot.threads.values.joined())
            guard let target = everything.first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"MESSAGE_NOT_FOUND","message":"x"}}"#)
            }
            let roots = (snapshot.messages[channel(channelNumber(of: target.channelId.value))] ?? []).sorted {
                $0.id < $1.id
            }
            let newer = snapshot.aroundNewer.map { "\"\($0)\"" } ?? "null"
            return json(
                200,
                "{\"data\":\(Self.encoded(roots)),\"newerCursor\":\(newer),\"olderCursor\":null,\"target\":\(Self.encoded(target))}"
            )
        case _ where path.hasPrefix("/api/workspaces/\(Self.workspaceID)/channel-groups"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.groupStatus != 200 {
                return json(
                    snapshot.groupStatus, #"{"error":{"code":"\#(snapshot.groupErrorCode.rawValue)","message":"x"}}"#)
            }
            let id = path.split(separator: "/").count == 5 ? String(path.split(separator: "/")[4]) : nil
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            switch (request.method, id) {
            case ("GET", nil):
                return json(200, "{\"data\":\(Self.encoded(snapshot.channelGroups)),\"nextCursor\":null}")
            case ("PUT", let id?):
                let name = body?["name"] as? String ?? ""
                let kept = snapshot.channelGroups.first { $0.id.value == id }?.collapsed ?? false
                let group = Self.decoded(
                    ChannelGroup.self, "{\"id\":\"\(id)\",\"name\":\"\(name)\",\"collapsed\":\(kept)}")
                state.withLock { state in
                    state.channelGroups.removeAll { $0.id.value == id }
                    state.channelGroups.append(group)
                }
                return json(200, Self.encoded(group))
            case ("PATCH", let id?):
                let collapsed = body?["collapsed"] as? Bool == true
                guard var group = snapshot.channelGroups.first(where: { $0.id.value == id }) else {
                    return json(404, #"{"error":{"code":"CHANNEL_GROUP_NOT_FOUND","message":"x"}}"#)
                }
                group.collapsed = collapsed
                state.withLock { state in
                    state.channelGroups.removeAll { $0.id.value == id }
                    state.channelGroups.append(group)
                }
                return json(200, Self.encoded(group))
            case ("DELETE", let id?):
                state.withLock { state in
                    state.channelGroups.removeAll { $0.id.value == id }
                    for at in state.chans.indices where state.chans[at].group == id { state.chans[at].group = nil }
                }
                return HTTPResponse(status: 204)
            default:
                return HTTPResponse(status: 404)
            }
        case ("PUT", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/sidebar-group"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.groupStatus != 200 {
                return json(snapshot.groupStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let parts = path.split(separator: "/")
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let group = body?["groupId"] as? String
            guard let at = snapshot.chans.firstIndex(where: { channel($0.n) == String(parts[2]) }) else {
                return HTTPResponse(status: 404)
            }
            state.withLock { state in
                state.chans[at].group = group
                if group != nil { state.chans[at].starred = false }
            }
            return json(200, Self.json(state.withLock { $0.chans[at] }))
        case ("PUT", "/api/workspaces/\(Self.workspaceID)/time-zone"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let tz = body?["timeZone"] as? String
            state.withLock { $0.workspaceTimeZone = tz }
            return json(200, Self.encoded(WorkspaceTimeZoneSetting(effectiveTimeZone: tz ?? "UTC", timeZone: tz)))
        case ("GET", "/api/workspaces/\(Self.workspaceID)/project-overview"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.projectsStatus != 200 {
                return json(snapshot.projectsStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let rows = snapshot.projects.map { proj in
                let items = snapshot.workItems.filter { $0.projectId == proj.id }
                let done = items.count { $0.state == .done }
                let open = items.count { $0.state == .open }
                return OverviewRow(
                    cause: nil, containerItems: 0, date: proj.dueOn, daysOver: nil, doneItems: done,
                    dueOn: proj.dueOn, finishedAt: nil, health: .onTrack, leadId: proj.leadId, name: proj.name,
                    openItems: open, overdueItems: 0, projectId: proj.id, reason: nil, stage: nil, stageDueOn: nil,
                    totalItems: items.count)
            }
            let noProj = snapshot.workItems.count { $0.projectId == nil && $0.state == .open }
            let mine = snapshot.workItems.count { $0.assigneeId?.value == Self.userID && $0.state == .open }
            return json(200, Self.encoded(ProjectOverview(myOpenCount: mine, noProjectCount: noProj, rows: rows)))
        case ("GET", "/api/workspaces/\(Self.workspaceID)/project-dashboard"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.projectsStatus != 200 {
                return json(snapshot.projectsStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let today = ProjectDateKey.todayString(timeZoneIdentifier: snapshot.workspaceTimeZone)
            let dash = ProjectDashboard(
                people: [], projects: [], today: today,
                window: .init(dueTo: today, from: today, since: today),
                zone: snapshot.workspaceTimeZone ?? "UTC")
            return json(200, Self.encoded(dash))
        case ("GET", "/api/workspaces/\(Self.workspaceID)/my-work"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.projectsStatus != 200 {
                return json(snapshot.projectsStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let wantState =
                URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems?
                .first { $0.name == "state" }?.value ?? "open"
            let items = snapshot.workItems.filter {
                $0.assigneeId?.value == Self.userID && $0.state.rawValue == wantState
            }
            return json(
                200,
                Self.encoded(
                    MyWorkPage(data: items, nextCursor: nil, placements: snapshot.myWorkPlacements)))
        case _ where path.hasPrefix("/api/workspaces/\(Self.workspaceID)/my-work/placements"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.projectsStatus != 200 {
                return json(snapshot.projectsStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let parts = path.split(separator: "/")
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let now = Timestamp(Date())
            if parts.count == 6, request.method == "PUT" {
                let itemId = String(parts[5])
                let sec = MyWorkSectionKey(rawValue: body?["section"] as? String ?? "today")
                let placement = MyWorkPlacement(rank: "a0", section: sec, updatedAt: now)
                state.withLock { $0.myWorkPlacements[itemId] = placement }
                return json(200, Self.encoded(PlacedMyWork(itemId: Uuid(itemId) ?? idAt(1), placement: placement)))
            } else if parts.count == 6, request.method == "DELETE" {
                let itemId = String(parts[5])
                state.withLock { _ = $0.myWorkPlacements.removeValue(forKey: itemId) }
                return HTTPResponse(status: 204)
            } else if parts.count == 5, request.method == "PUT" {
                let items = body?["placements"] as? [[String: Any]] ?? []
                var out: [PlacedMyWork] = []
                for entry in items {
                    guard let itemStr = entry["itemId"] as? String, let uid = Uuid(itemStr) else { continue }
                    if let secStr = entry["section"] as? String {
                        let p = MyWorkPlacement(rank: "a0", section: MyWorkSectionKey(rawValue: secStr), updatedAt: now)
                        state.withLock { $0.myWorkPlacements[itemStr] = p }
                        out.append(PlacedMyWork(itemId: uid, placement: p))
                    } else {
                        state.withLock { _ = $0.myWorkPlacements.removeValue(forKey: itemStr) }
                        out.append(PlacedMyWork(itemId: uid, placement: nil))
                    }
                }
                return json(200, Self.encoded(PlacedMyWorkBulk(placements: out)))
            }
            return HTTPResponse(status: 404)
        case _ where path.hasPrefix("/api/workspaces/\(Self.workspaceID)/projects"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.projectsStatus != 200 {
                return json(snapshot.projectsStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let parts = path.split(separator: "/")
            let id = parts.count >= 5 ? String(parts[4]) : nil
            let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let now = Timestamp(Date())
            if request.method == "PUT", let pid = id, path.hasSuffix("/statuses") {
                guard var detail = snapshot.projectDetails[pid] else { return HTTPResponse(status: 404) }
                let sent = body?["statuses"] as? [[String: Any]] ?? []
                detail.statuses = sent.enumerated().map { index, entry in
                    let old = detail.statuses.first { $0.id.value == entry["id"] as? String }
                    return ProjectStatus(
                        category: WorkItemState(rawValue: entry["category"] as? String ?? "open"),
                        glyph: old?.glyph ?? .dashed, id: old?.id ?? idAt(43_100 + index),
                        name: entry["name"] as? String ?? "", position: index,
                        tone: StatusTone(rawValue: entry["tone"] as? String ?? "neutral"),
                        wipLimit: entry["wipLimit"] as? Int,
                        wipMode: WipMode(rawValue: entry["wipMode"] as? String ?? "soft"))
                }
                state.withLock { $0.projectDetails[pid] = detail }
                return json(200, Self.encoded(detail))
            }
            switch (request.method, id) {
            case ("GET", nil):
                let wantArchived = query.first(where: { $0.name == "archived" })?.value == "true"
                let list = snapshot.projects.filter { ($0.archivedAt != nil) == wantArchived }
                return json(200, Self.encoded(ProjectPage(data: list, nextCursor: nil)))
            case ("POST", nil):
                let pid = idAt(41_000 + snapshot.projects.count)
                let name = body?["name"] as? String ?? "Project"
                let key = body?["key"] as? String ?? "PRJ"
                let proj = Project(
                    archivedAt: nil, createdAt: now, createdBy: Uuid(Self.userID), description: "",
                    dueOn: body?["dueOn"] as? String, id: pid, key: key, leadId: Uuid(Self.userID),
                    name: name, startsOn: body?["startsOn"] as? String, templateName: nil, updatedAt: now)
                let detail = ProjectDetail(
                    archivedAt: nil, createdAt: now, createdBy: Uuid(Self.userID), description: "",
                    dueOn: proj.dueOn, id: pid, itemCounts: .init(done: 0, finishedAt: nil, open: 0, total: 0),
                    key: key, leadId: Uuid(Self.userID), name: name, people: nil, startsOn: proj.startsOn,
                    statuses: Self.defaultProjectStatuses(), templateName: nil,
                    types: Self.defaultProjectTypes(), updatedAt: now)
                state.withLock {
                    $0.projects.insert(proj, at: 0)
                    $0.projectDetails[pid.value] = detail
                }
                return json(201, Self.encoded(detail))
            case ("GET", let pid?):
                if let detail = snapshot.projectDetails[pid] { return json(200, Self.encoded(detail)) }
                guard let proj = snapshot.projects.first(where: { $0.id.value == pid }) else {
                    return HTTPResponse(status: 404)
                }
                let detail = ProjectDetail(
                    archivedAt: proj.archivedAt, createdAt: proj.createdAt, createdBy: proj.createdBy,
                    description: proj.description, dueOn: proj.dueOn, id: proj.id,
                    itemCounts: .init(done: 0, finishedAt: nil, open: 0, total: 0), key: proj.key, leadId: proj.leadId,
                    name: proj.name, people: nil, startsOn: proj.startsOn,
                    statuses: Self.defaultProjectStatuses(), templateName: proj.templateName,
                    types: Self.defaultProjectTypes(), updatedAt: proj.updatedAt)
                return json(200, Self.encoded(detail))
            case ("PATCH", let pid?):
                guard let at = snapshot.projects.firstIndex(where: { $0.id.value == pid }) else {
                    return HTTPResponse(status: 404)
                }
                var proj = snapshot.projects[at]
                if let name = body?["name"] as? String { proj.name = name }
                if let desc = body?["description"] as? String { proj.description = desc }
                if let archived = body?["archived"] as? Bool { proj.archivedAt = archived ? now : nil }
                state.withLock { $0.projects[at] = proj }
                let detail = ProjectDetail(
                    archivedAt: proj.archivedAt, createdAt: proj.createdAt, createdBy: proj.createdBy,
                    description: proj.description, dueOn: proj.dueOn, id: proj.id,
                    itemCounts: .init(done: 0, finishedAt: nil, open: 0, total: 0), key: proj.key, leadId: proj.leadId,
                    name: proj.name, people: nil, startsOn: proj.startsOn,
                    statuses: snapshot.projectDetails[pid]?.statuses ?? Self.defaultProjectStatuses(),
                    templateName: proj.templateName,
                    types: snapshot.projectDetails[pid]?.types ?? Self.defaultProjectTypes(),
                    updatedAt: now)
                state.withLock { $0.projectDetails[pid] = detail }
                return json(200, Self.encoded(detail))
            case ("DELETE", let pid?):
                state.withLock {
                    $0.projects.removeAll { $0.id.value == pid }
                    $0.projectDetails.removeValue(forKey: pid)
                }
                return HTTPResponse(status: 204)
            default:
                return HTTPResponse(status: 404)
            }
        case _ where path.hasPrefix("/api/workspaces/\(Self.workspaceID)/work-items"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.projectsStatus != 200 {
                return json(snapshot.projectsStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let parts = path.split(separator: "/")
            let id = parts.count == 5 ? String(parts[4]) : nil
            let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let now = Timestamp(Date())
            switch (request.method, id) {
            case ("GET", nil):
                var list = snapshot.workItems
                if let projectParam = query.first(where: { $0.name == "project" })?.value {
                    if projectParam == "none" {
                        list = list.filter { $0.projectId == nil }
                    } else if let uid = Uuid(projectParam) {
                        list = list.filter { $0.projectId == uid }
                    }
                }
                if let stateParam = query.first(where: { $0.name == "state" })?.value {
                    list = list.filter { $0.state.rawValue == stateParam }
                }
                if let size = snapshot.workItemsPageSize {
                    let start = Int(query.first(where: { $0.name == "after" })?.value ?? "0") ?? 0
                    let end = min(list.count, start + size)
                    return json(
                        200,
                        Self.encoded(
                            WorkItemPage(
                                data: Array(list[start..<end]),
                                nextCursor: snapshot.workItemsStuckCursor ? "0" : end < list.count ? String(end) : nil))
                    )
                }
                return json(200, Self.encoded(WorkItemPage(data: list, nextCursor: nil)))
            case ("POST", nil):
                if let refusal = snapshot.workItemCreateRefusal { return json(refusal.status, refusal.body) }
                let wid = idAt(42_000 + snapshot.workItems.count)
                let projectId = (body?["projectId"] as? String).flatMap(Uuid.init)
                let assigneeId = (body?["assigneeId"] as? String).flatMap(Uuid.init)
                let priority = WorkItemPriority(rawValue: body?["priority"] as? String ?? "none")
                let made = WorkItem(
                    assigneeId: assigneeId,
                    body: body?["body"] as? String ?? "",
                    bodyFormat: .markdown,
                    commentCount: 0,
                    completedAt: nil,
                    createdAt: now,
                    createdBy: Uuid(Self.userID),
                    depth: 0,
                    dueOn: body?["dueOn"] as? String,
                    estimateMinutes: nil,
                    id: wid,
                    number: snapshot.workItems.count + 1,
                    parentId: nil,
                    priority: priority,
                    projectId: projectId,
                    rank: "a0",
                    remainingMinutes: nil,
                    startsOn: body?["startsOn"] as? String,
                    state: .`open`,
                    statusId: (body?["statusId"] as? String).flatMap(Uuid.init),
                    title: body?["title"] as? String ?? "",
                    typeId: (body?["typeId"] as? String).flatMap(Uuid.init),
                    updatedAt: now,
                    updatedBy: Uuid(Self.userID))
                state.withLock { $0.workItems.insert(made, at: 0) }
                return json(201, Self.encoded(made))
            case ("GET", let wid?):
                guard let item = snapshot.workItems.first(where: { $0.id.value == wid }) else {
                    return HTTPResponse(status: 404)
                }
                return json(200, Self.encoded(item))
            case ("PATCH", let wid?):
                if let refusal = snapshot.workItemRefusal { return json(refusal.status, refusal.body) }
                if let held = snapshot.workItemPatchHeld {
                    state.withLock { $0.workItemPatchHeld = nil }
                    await held.gate.wait()
                    return json(held.status, held.body)
                }
                guard let at = snapshot.workItems.firstIndex(where: { $0.id.value == wid }) else {
                    return HTTPResponse(status: 404)
                }
                await snapshot.workItemPatchGate?.wait()
                var item = state.withLock { $0.workItems[at] }
                // QA: the server's check (apps/api work-items.ts:533): Date.parse(expected) !== stored ms is 409.
                if let expected = body?["expectedUpdatedAt"] as? String {
                    let sent = Timestamp(expected).map { ($0.date.timeIntervalSince1970 * 1000).rounded() }
                    let stored = (item.updatedAt.date.timeIntervalSince1970 * 1000).rounded()
                    if sent != stored {
                        return json(409, #"{"error":{"code":"WORK_ITEM_CHANGED","message":"x"}}"#)
                    }
                }
                if let title = body?["title"] as? String { item.title = title }
                if let content = body?["body"] as? String { item.body = content }
                if let st = body?["state"] as? String { item.state = WorkItemState(rawValue: st) }
                if let sid = (body?["status"] as? String).flatMap(Uuid.init) { item.statusId = sid }
                if let p = body?["priority"] as? String { item.priority = WorkItemPriority(rawValue: p) }
                if body?.keys.contains("assigneeId") == true {
                    item.assigneeId = (body?["assigneeId"] as? String).flatMap(Uuid.init)
                }
                if body?.keys.contains("dueOn") == true {
                    item.dueOn = body?["dueOn"] as? String
                }
                if body?.keys.contains("startsOn") == true {
                    item.startsOn = body?["startsOn"] as? String
                }
                if body?.keys.contains("estimateMinutes") == true {
                    item.estimateMinutes = body?["estimateMinutes"] as? Int
                }
                // To the millisecond, as the server keeps it.
                let milliseconds = (Date().timeIntervalSince1970 * 1000).rounded(.down)
                item.updatedAt = Timestamp(Date(timeIntervalSince1970: milliseconds / 1000))
                state.withLock { $0.workItems[at] = item }
                let changed = ChangedWorkItem(
                    assigneeId: item.assigneeId, body: item.body, bodyFormat: item.bodyFormat,
                    commentCount: item.commentCount, completedAt: item.completedAt, createdAt: item.createdAt,
                    createdBy: item.createdBy, depth: item.depth, dueOn: item.dueOn,
                    estimateMinutes: item.estimateMinutes, id: item.id, number: item.number,
                    parentId: item.parentId, previousUpdatedBy: nil, priority: item.priority,
                    projectId: item.projectId, rank: item.rank, remainingMinutes: item.remainingMinutes,
                    startsOn: item.startsOn, state: item.state, statusId: item.statusId,
                    title: item.title, typeId: item.typeId, updatedAt: item.updatedAt, updatedBy: item.updatedBy)
                return json(200, Self.encoded(changed))
            case ("DELETE", let wid?):
                state.withLock { $0.workItems.removeAll { $0.id.value == wid } }
                return HTTPResponse(status: 204)
            default:
                return HTTPResponse(status: 404)
            }
        case ("GET", "/api/workspaces/\(Self.workspaceID)/find"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.findStatus != 200 {
                return json(snapshot.findStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let q =
                (URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []).first {
                    $0.name == "q"
                }?.value ?? ""
            let hits = snapshot.workItems.filter { $0.title.localizedCaseInsensitiveContains(q) }.map {
                #"{"id":"\#($0.id.value)","title":"\#($0.title)","excerpt":null,"at":"2026-11-10T12:00:00.000Z","target":{"type":"work_item","itemId":"\#($0.id.value)"}}"#
            }
            // As the server answers since 0.10.0: the projects and their items are two sources.
            let projects = snapshot.projects.filter { $0.name.localizedCaseInsensitiveContains(q) }.map {
                #"{"id":"\#($0.id.value)","title":"\#($0.name)","excerpt":null,"at":"2026-11-10T12:00:00.000Z","target":{"type":"project","projectId":"\#($0.id.value)"}}"#
            }
            return json(
                200,
                "{\"groups\":[{\"source\":\"projects\",\"more\":false,\"hits\":[\(projects.joined(separator: ","))]},{\"source\":\"work_items\",\"more\":false,\"hits\":[\(hits.joined(separator: ","))]}],\"partial\":false,\"skipped\":[]}"
            )
        case ("POST", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/link-preview"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.linkPreviewStatus != 200 {
                return json(snapshot.linkPreviewStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let url = body?["url"] as? String ?? ""
            return json(200, snapshot.linkPreviews[url] ?? "null")
        case ("GET", "/api/workspaces/\(Self.workspaceID)/presence"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.presenceStatus != 200 {
                return json(snapshot.presenceStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let online = snapshot.presence.map {
                "{\"userId\":\"\($0.user)\",\"online\":true,\"away\":\($0.away),\"version\":\($0.version)}"
            }
            return json(200, "{\"online\":[\(online.joined(separator: ","))],\"version\":1}")
        case ("PUT", "/api/me/away"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.awayStatus != 200 {
                return json(snapshot.awayStatus, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
            }
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let away = body?["away"] as? Bool == true
            state.withLock { $0.awayChosen = away }
            return json(200, "{\"away\":\(away)}")
        case ("PUT", "/api/workspaces/\(Self.workspaceID)/deep-work"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.deepWorkStatus != 200 {
                return json(snapshot.deepWorkStatus, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
            }
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let until = body?["active"] as? Bool == true ? (body?["until"] as? String) : nil
            state.withLock { $0.deepWorkUntil = until }
            return json(200, "{\"until\":\(until.map { "\"\($0)\"" } ?? "null")}")
        case ("GET", "/api/workspaces/\(Self.workspaceID)/saved/ids"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.savedIdsStatus != 200 {
                return json(
                    snapshot.savedIdsStatus, #"{"error":{"code":"\#(snapshot.savedIdsErrorCode)","message":"x"}}"#)
            }
            let all = Array(snapshot.messages.values.joined()) + Array(snapshot.threads.values.joined())
            let items = snapshot.saved.compactMap { entry -> String? in
                guard let found = all.first(where: { $0.id.value == entry.key }) else { return nil }
                return
                    "{\"channelId\":\"\(found.channelId.value)\",\"messageId\":\"\(found.id.value)\",\"state\":\"\(entry.value)\"}"
            }
            return json(200, "[\(items.joined(separator: ","))]")
        case ("GET", "/api/workspaces/\(Self.workspaceID)/saved"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let wanted = query.first { $0.name == "state" }?.value ?? "in_progress"
            let before = query.first { $0.name == "before" }?.value
            if let delay = snapshot.savedDelays[wanted] { try? await Task.sleep(for: .milliseconds(delay)) }
            if snapshot.savedListStatus != 200 {
                return json(
                    snapshot.savedListStatus, #"{"error":{"code":"\#(snapshot.savedListErrorCode)","message":"x"}}"#)
            }
            let all = Array(snapshot.messages.values.joined()) + Array(snapshot.threads.values.joined())
            let found = all.filter {
                snapshot.saved[$0.id.value] == wanted && (before == nil || $0.id.value < (before ?? ""))
            }.sorted { $0.id > $1.id }
            let items = found.prefix(snapshot.savedPageSize).map {
                SavedItem(id: $0.id, message: $0, savedAt: $0.createdAt, state: SavedState(rawValue: wanted))
            }
            return json(
                200,
                Self.encoded(
                    SavedPage(
                        data: items, nextCursor: found.count > items.count ? items.last?.id : nil)))
        case ("PUT", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/saved"),
            ("DELETE", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/saved"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.saveDelay > 0 { try? await Task.sleep(for: .milliseconds(snapshot.saveDelay)) }
            if let failure = snapshot.saveError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/saved".count))
            let body = request.body.flatMap { try? JSONDecoder().decode(SaveMessageRequest.self, from: $0) }
            if let delay = snapshot.savedMutationDelay { try? await Task.sleep(for: .milliseconds(delay)) }
            state.withLock { state in
                if request.method == "PUT" {
                    if let wanted = body?.state {
                        state.saved[id] = wanted.rawValue
                    } else if state.saved[id] == nil {
                        state.saved[id] = "in_progress"
                    }
                } else {
                    state.saved[id] = nil
                }
            }
            return HTTPResponse(status: 204)
        case ("GET", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/pins"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforePinsResponse?()
            if let failure = snapshot.pinsReadError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/pins".count))
            let all = Array(snapshot.messages.values.joined())
            let pinned = (snapshot.pins[id] ?? []).compactMap { pin in all.first { $0.id.value == pin } }
            let items = pinned.map {
                "{\"message\":\(Self.encoded($0)),\"pinnedAt\":\"2026-10-09T12:00:00.000Z\",\"pinnedBy\":null}"
            }
            return json(200, "[\(items.joined(separator: ","))]")
        case ("PUT", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/pin"),
            ("DELETE", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/pin"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforePinWriteResponse?()
            if let failure = snapshot.pinError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/pin".count))
            let all = Array(snapshot.messages.values.joined())
            guard let message = all.first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"MESSAGE_NOT_FOUND","message":"x"}}"#)
            }
            state.withLock { state in
                var list = state.pins[message.channelId.value] ?? []
                if request.method == "PUT" {
                    if !list.contains(id) { list.append(id) }
                } else {
                    list.removeAll { $0 == id }
                }
                state.pins[message.channelId.value] = list
            }
            return HTTPResponse(status: 204)
        case ("POST", "/api/workspaces/\(Self.workspaceID)/uploads"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let id = items.first { $0.name == "id" }?.value ?? ""
            let name = items.first { $0.name == "name" }?.value ?? ""
            await snapshot.beforeUploadResponse?()
            if let wait = snapshot.uploadDelays[name] { try? await Task.sleep(for: .milliseconds(wait)) }
            if let failure = snapshot.uploadErrors[name] ?? snapshot.uploadError {
                let details = failure.remaining.map { #","details":{"remainingBytes":\#($0)}"# } ?? ""
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"\#(details)}}"#)
            }
            let size = request.body?.count ?? 0
            let again = snapshot.uploaded.contains { $0.id == id }
            state.withLock { if !again { $0.uploaded.append((id, name, size)) } }
            let image = ["png", "jpg", "jpeg", "gif", "webp"].contains((name as NSString).pathExtension.lowercased())
            let attachment =
                "{\"id\":\"\(id)\",\"fileName\":\"\(name)\",\"kind\":\"\(image ? "image" : "file")\",\"mimeType\":\"\(image ? "image/webp" : "application/octet-stream")\","
                + "\"sizeBytes\":\(size),\"width\":\(image ? "2" : "null"),\"height\":\(image ? "2" : "null")}"
            return json(again ? 200 : 201, attachment)
        case ("DELETE", _) where path.hasPrefix("/api/attachments/"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/attachments/".count))
            state.withLock {
                $0.discarded.append(id)
                $0.uploaded.removeAll { $0.id == id }
            }
            return HTTPResponse(status: 204)
        case ("GET", _) where path.hasPrefix("/api/attachments/"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/attachments/".count).split(separator: "/").first ?? "")
            guard let data = snapshot.attachmentData[id] else {
                return json(404, #"{"error":{"code":"ATTACHMENT_NOT_FOUND","message":"x"}}"#)
            }
            return HTTPResponse(status: 200, headers: ["Content-Type": "application/octet-stream"], body: data)
        case ("PUT", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/hidden"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeHideResponse?()
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/hidden".count))
            let all = Array(snapshot.messages.values.joined()) + Array(snapshot.threads.values.joined())
            guard let message = all.first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"MESSAGE_NOT_FOUND","message":"x"}}"#)
            }
            // Reads deliberately retain their original payload to exercise stale responses in the model.
            return json(200, Self.encoded(message.deletedForMe(at: message.createdAt)))
        case ("PATCH", _) where path.hasPrefix("/api/messages/"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/messages/".count))
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let content = body?["content"] as? String ?? ""
            guard var message = snapshot.messages.values.joined().first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"NOT_FOUND","message":"x"}}"#)
            }
            message.content = content
            message.editedAt = Self.decoded(Timestamp.self, #""2026-10-09T13:00:00.000Z""#)
            return json(200, Self.encoded(message))
        case ("DELETE", _) where path.hasPrefix("/api/messages/") && !path.contains("/reactions/"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            return HTTPResponse(status: 204)
        case ("PUT", _) where path.contains("/reactions/"), ("DELETE", _) where path.contains("/reactions/"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            if let wait = snapshot.reactionDelay { try? await Task.sleep(for: .milliseconds(wait)) }
            if let failure = snapshot.reactionError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let emoji = String(path.split(separator: "/").last ?? "")
            let adds = request.method == "PUT"
            let set =
                adds
                ? "[{\"emoji\":\"\(emoji.removingPercentEncoding ?? emoji)\",\"userIds\":[\"\(Self.userID)\"]}]" : "[]"
            return json(200, "{\"reactions\":\(set)}")
        case ("POST", "/api/workspaces/\(Self.workspaceID)/channels"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if let word = snapshot.forbiddenWord { return json(400, Self.forbidden(word)) }
            if let failure = snapshot.channelWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let made = Chan(
                n: 9, name: body?["name"] as? String ?? "", type: body?["type"] as? String ?? "public",
                topic: body?["topic"] as? String)
            state.withLock { $0.chans.append(made) }
            return json(201, Self.json(made))
        case ("POST", "/api/workspaces/\(Self.workspaceID)/dms"),
            ("POST", "/api/workspaces/\(Self.workspaceID)/conversations"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if let failure = snapshot.channelWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let made = Chan(n: 8, name: nil, type: "direct_message", peerName: "Bob")
            if !snapshot.chans.contains(where: { $0.n == 8 }) { state.withLock { $0.chans.append(made) } }
            return json(200, Self.json(made))
        case ("POST", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/join"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if let failure = snapshot.channelWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/join".count))
            guard var found = snapshot.chans.first(where: { channel($0.n) == id }) else {
                return json(404, #"{"error":{"code":"CHANNEL_NOT_FOUND","message":"x"}}"#)
            }
            found.joined = true
            state.withLock { state in
                if let at = state.chans.firstIndex(where: { $0.n == found.n }) { state.chans[at] = found }
            }
            return json(200, Self.json(found))
        case ("POST", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/leave"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if let failure = snapshot.channelWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/leave".count))
            state.withLock { state in
                if let at = state.chans.firstIndex(where: { channel($0.n) == id }) { state.chans[at].joined = false }
            }
            return HTTPResponse(status: 204)
        case ("PUT", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/star"),
            ("DELETE", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/star"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if let failure = snapshot.channelWriteError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/star".count))
            state.withLock { state in
                if let at = state.chans.firstIndex(where: { channel($0.n) == id }) {
                    state.chans[at].starred = request.method == "PUT"
                }
            }
            return HTTPResponse(status: 204)
        case (_, _) where path.hasPrefix("/api/channels/") && path.contains("/bookmarks"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if request.method != "GET" { await snapshot.beforeBookmarkWriteResponse?() }
            return bookmarks(request, snapshot)
        case ("PUT", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/unread"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let channelID = String(path.dropFirst("/api/channels/".count).dropLast("/unread".count))
            let from = request.body.flatMap { try? JSONDecoder().decode(MarkUnreadRequest.self, from: $0) }?
                .fromMessageId
            state.withLock { $0.unreads.append((channelID, from?.value ?? "")) }
            if snapshot.unreadStatus != 200 {
                return json(snapshot.unreadStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            // Back to the newest root before the message, or to none; what is from there on is unread.
            let roots = (snapshot.messages[channelID] ?? []).filter { $0.parentId == nil }.map(\.id).sorted()
            let mark = from ?? roots.first ?? idAt(0)
            let state = ChannelState(
                lastReadMessageId: roots.last { $0 < mark }, unreadCount: roots.filter { $0 >= mark }.count,
                unreadMentionCount: 0)
            return json(200, Self.encoded(state))
        case ("PUT", "/api/workspaces/\(Self.workspaceID)/read"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            state.withLock { $0.readAllCount += 1 }
            if snapshot.readAllStatus != 200 {
                return json(snapshot.readAllStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            let items = snapshot.chans.filter(\.joined).compactMap { chan -> ReadAllChannelsResponse.DataItem? in
                guard let id = Uuid(channel(chan.n)) else { return nil }
                let newest = snapshot.messages[channel(chan.n)]?.map(\.id).max()
                return ReadAllChannelsResponse.DataItem(
                    channelId: id, state: ChannelState(lastReadMessageId: newest, unreadCount: 0, unreadMentionCount: 0)
                )
            }
            return json(200, Self.encoded(ReadAllChannelsResponse(data: items)))
        case ("PUT", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/read"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let channelID = String(path.dropFirst("/api/channels/".count).dropLast("/read".count))
            let body = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let id = body?["lastReadMessageId"] as? String ?? ""
            state.withLock { $0.reads.append((channelID, id)) }
            if snapshot.readStatus != 200 {
                return json(snapshot.readStatus, #"{"error":{"code":"INTERNAL","message":"x"}}"#)
            }
            return json(200, #"{"lastReadMessageId":"\#(id)","unreadCount":0,"unreadMentionCount":0}"#)
        case ("POST", _) where path.hasPrefix("/api/channels/") && path.hasSuffix("/members"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            if snapshot.mutationStatus != 200 {
                return json(snapshot.mutationStatus, #"{"error":{"code":"FORBIDDEN","message":"x"}}"#)
            }
            let id = String(path.dropFirst("/api/channels/".count).dropLast("/members".count))
            guard let body = request.body,
                let input = try? JSONDecoder().decode(AddChannelMemberRequest.self, from: body)
            else { return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#) }
            state.withLock { $0.memberAdds.append((id, input.userId.value)) }
            return HTTPResponse(status: 204)
        case ("GET", _) where path.hasPrefix("/api/messages/") && path.hasSuffix("/versions"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/messages/".count).dropLast("/versions".count))
            let all = snapshot.versions[id] ?? []
            let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let limit = items.first { $0.name == "limit" }?.value.flatMap(Int.init) ?? 50
            let after =
                items.first { $0.name == "before" }?.value.flatMap { before in
                    all.firstIndex { $0.id.value == before }.map { $0 + 1 }
                } ?? 0
            let page = Array(all.dropFirst(after).prefix(limit))
            let next = after + page.count < all.count ? page.last?.id : nil
            return json(200, Self.encoded(MessageVersionPage(data: page, nextCursor: next)))
        case ("GET", "/api/me/sessions"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            return json(200, Self.encoded(DeviceSessionList(data: snapshot.deviceSessions)))
        case ("DELETE", _) where path.hasPrefix("/api/me/sessions/"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            let id = String(path.dropFirst("/api/me/sessions/".count))
            guard let ended = snapshot.deviceSessions.first(where: { $0.id.value == id }) else {
                return json(404, #"{"error":{"code":"SESSION_NOT_FOUND","message":"x"}}"#)
            }
            // As the contract says: ending the session the request came in on signs out of it, the cookie kept.
            state.withLock {
                $0.endedSessions.append(id)
                $0.deviceSessions.removeAll { $0.id.value == id }
                if ended.current { $0.sessionValid = false }
            }
            return HTTPResponse(status: 204)
        case ("POST", _)
        where snapshot.sendMessageStatus != nil && path.hasPrefix("/api/channels/") && path.hasSuffix("/messages"):
            return json(snapshot.sendMessageStatus ?? 503, #"{"error":{"code":"DATABASE_UNAVAILABLE","message":"x"}}"#)
        case ("POST", "/api/me/erase"):
            guard hasSession, snapshot.sessionValid else { return unauthenticated() }
            await snapshot.beforeEraseResponse?()
            if let lost = snapshot.eraseThrows { throw lost }
            if snapshot.browserSignedInAt != nil {
                let signedIn = cookie.flatMap { snapshot.sessionSignedInAt[$0] }
                let limit = TimeInterval(ContractConstants.erasureSignInMinutes * 60)
                guard let signedIn, snapshot.now() - signedIn <= limit else {
                    return json(403, #"{"error":{"code":"REAUTHENTICATION_REQUIRED","message":"x"}}"#)
                }
            }
            if snapshot.eraseStatus == 204 {
                state.withLock { $0.sessionValid = false }
                return HTTPResponse(status: 204)
            }
            return json(snapshot.eraseStatus, snapshot.eraseError ?? #"{"error":{"code":"INTERNAL","message":"x"}}"#)
        case ("POST", "/auth/logout"):
            await snapshot.beforeLogoutResponse?()
            // Ends the session it was sent with, and no other.
            if snapshot.logoutStatus == 204, let cookie { state.withLock { _ = $0.revoked.insert(cookie) } }
            return HTTPResponse(status: snapshot.logoutStatus)
        case ("POST", "/auth/logout-all"):
            await snapshot.beforeLogoutResponse?()
            if snapshot.logoutStatus == 204 { state.withLock { $0.sessionValid = false } }
            return HTTPResponse(status: snapshot.logoutStatus)
        default:
            if request.method == "GET", path.hasPrefix("/api/channels/"), path.hasSuffix("/messages") {
                guard hasSession, snapshot.sessionValid else { return unauthenticated() }
                let id = String(path.dropFirst("/api/channels/".count).dropLast("/messages".count))
                if snapshot.messagesStatus != 200 {
                    return json(
                        snapshot.messagesStatus, #"{"error":{"code":"\#(snapshot.messagesErrorCode)","message":"x"}}"#)
                }
                let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                if let before = items.first(where: { $0.name == "before" })?.value {
                    if let wait = snapshot.olderDelay { try? await Task.sleep(for: .milliseconds(wait)) }
                    let older = snapshot.olderPages[before] ?? []
                    let data = (try? JSONEncoder().encode(older)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
                    return json(200, #"{"data":\#(data),"nextCursor":null}"#)
                }
                let messages = Self.asRead(snapshot.messages[id] ?? [], blocks: snapshot.blocks)
                let data = (try? JSONEncoder().encode(messages)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
                let next = snapshot.hasOlder ? messages.first.map { "\"\($0.id.value)\"" } ?? "null" : "null"
                return json(200, #"{"data":\#(data),"nextCursor":\#(next)}"#)
            }
            return json(404, #"{"error":{"code":"ROUTE_NOT_FOUND","message":"x"}}"#)
        }
    }

    static func defaultProjectStatuses() -> [ProjectStatus] {
        [
            ProjectStatus(
                category: .`open`, glyph: .dashed, id: idAt(43_001), name: "Backlog", position: 0, tone: .neutral,
                wipLimit: nil, wipMode: .soft),
            ProjectStatus(
                category: .`open`, glyph: .half, id: idAt(43_002), name: "In Progress", position: 1, tone: .blue,
                wipLimit: nil, wipMode: .soft),
            ProjectStatus(
                category: .`open`, glyph: .threeQuarters, id: idAt(43_003), name: "Review", position: 2, tone: .violet,
                wipLimit: nil, wipMode: .soft),
            ProjectStatus(
                category: .done, glyph: .check, id: idAt(43_004), name: "Done", position: 3, tone: .green,
                wipLimit: nil, wipMode: .soft),
        ]
    }

    static func defaultProjectTypes() -> [ProjectType] {
        [
            ProjectType(contains: false, glyph: .task, id: idAt(44_001), name: "Task", position: 0),
            ProjectType(contains: false, glyph: .bug, id: idAt(44_002), name: "Bug", position: 1),
            ProjectType(contains: true, glyph: .epic, id: idAt(44_003), name: "Epic", position: 2),
        ]
    }

    /// What a person who blocks somebody is given of their messages: that there is one, and `deletedAt` for older apps.
    static func asRead(_ messages: [Message], blocks: [BlockedPerson]) -> [Message] {
        let blocked = Set(blocks.map(\.user.id))
        return messages.map { message in
            guard let sender = message.sender, blocked.contains(sender.id) else { return message }
            return message.fromBlockedPerson()
        }
    }

    static func forbidden(_ word: String) -> String {
        #"{"error":{"code":"FORBIDDEN_WORD","message":"x","details":{"field":"content","word":"\#(word)"}}}"#
    }

    /// Blocks and reports (D-478, D-479).
    private func moderation(_ request: HTTPRequest, _ snapshot: State) async -> HTTPResponse {
        func json(_ status: Int, _ body: String) -> HTTPResponse {
            HTTPResponse(status: status, headers: ["Content-Type": "application/json"], body: Data(body.utf8))
        }
        func refusal(_ status: Int, _ code: String) -> HTTPResponse {
            json(status, #"{"error":{"code":"\#(code)","message":"x"}}"#)
        }
        let path = request.url.path
        if path.hasSuffix("/report") {
            if let error = snapshot.reportError { return refusal(error.status, error.code) }
            guard let body = request.body, let input = try? JSONDecoder().decode(ReportRequest.self, from: body) else {
                return refusal(400, "VALIDATION_FAILED")
            }
            state.withLock { $0.reports.append((path, input)) }
            return json(200, #"{"id":"\#(idAt(70_001).value)","createdAt":"2026-10-28T12:00:00.000Z"}"#)
        }
        if request.method == "GET" { await snapshot.beforeBlocksResponse?() }
        if let error = snapshot.blockError { return refusal(error.status, error.code) }
        if request.method == "GET" { return json(200, Self.encoded(snapshot.blocks)) }
        guard let id = path.split(separator: "/").last.flatMap({ Uuid(String($0)) }) else {
            return refusal(404, "USER_NOT_FOUND")
        }
        if request.method == "DELETE" {
            state.withLock { $0.blocks.removeAll { $0.user.id == id } }
            return HTTPResponse(status: 204)
        }
        let sender = snapshot.messages.values.joined().compactMap(\.sender).first { $0.id == id }
        let user = sender ?? User(avatarUrl: nil, displayName: "Bob", id: id, username: "bob")
        let blocked = BlockedPerson(
            blockedAt: Timestamp(Date(timeIntervalSince1970: Double(epochMs) / 1_000)), user: user)
        state.withLock {
            $0.blocks.removeAll { $0.user.id == id }
            $0.blocks.insert(blocked, at: 0)
        }
        return json(200, Self.encoded(blocked))
    }

    /// A channel's bookmarks: listed oldest first, and the same address added again is the one already there.
    private func bookmarks(_ request: HTTPRequest, _ snapshot: State) -> HTTPResponse {
        func json(_ status: Int, _ body: String) -> HTTPResponse {
            HTTPResponse(status: status, headers: ["Content-Type": "application/json"], body: Data(body.utf8))
        }
        let parts = request.url.path.split(separator: "/").map(String.init)
        guard parts.count >= 4, let channelID = Uuid(parts[2]) else { return HTTPResponse(status: 400) }
        let id = parts[2]
        if let failure = snapshot.bookmarkError, request.method != "GET" {
            return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
        }
        let list = snapshot.bookmarks[id] ?? []
        switch request.method {
        case "GET":
            if let failure = snapshot.bookmarkReadError {
                return json(failure.status, #"{"error":{"code":"\#(failure.code)","message":"x"}}"#)
            }
            return json(200, Self.encoded(list))
        case "POST":
            guard let body = request.body, let input = try? JSONDecoder().decode(AddBookmarkRequest.self, from: body)
            else { return json(400, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#) }
            if let held = list.first(where: { $0.url == input.url }) { return json(201, Self.encoded(held)) }
            let made = ChannelBookmark(
                addedAt: Timestamp(Date(timeIntervalSince1970: Double(epochMs) / 1_000)), addedBy: nil,
                channelId: channelID, id: Uuid(UUID()), title: input.title, url: input.url)
            state.withLock { $0.bookmarks[id, default: []].append(made) }
            return json(201, Self.encoded(made))
        case "DELETE":
            guard parts.count == 5, list.contains(where: { $0.id.value == parts[4] }) else {
                return json(404, #"{"error":{"code":"BOOKMARK_NOT_FOUND","message":"x"}}"#)
            }
            state.withLock { $0.bookmarks[id]?.removeAll { $0.id.value == parts[4] } }
            return HTTPResponse(status: 204)
        default:
            return HTTPResponse(status: 405)
        }
    }
}
