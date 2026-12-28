#if DEBUG
import AppKit
import Foundation
import PurlayContract
import PurlayDesign
import PurlayKit
import Synchronization

/// Self-contained macOS preview backend enabled via `PURLAY_DEMO_PREVIEW=1` or `dev.purlay.demoPreview`.
@MainActor
enum MacDemoEnvironment {
    static var isEnabled: Bool {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return false
        }
        return UserDefaults.standard.bool(forKey: "dev.purlay.demoPreview")
            || ProcessInfo.processInfo.environment["PURLAY_DEMO_PREVIEW"] == "1"
    }

    static func make(attention: any AttentionPresenter = SilentAttention()) -> AppEnvironment {
        let identity = RealEnvironment.identity
        let info = Bundle.main.infoDictionary
        let version =
            SemanticVersion(info?["CFBundleShortVersionString"] as? String ?? "") ?? SemanticVersion(1, 0, 0)
        let baseTemp = FileManager.default.temporaryDirectory.appendingPathComponent(
            "purlay-mac-demo-preview", isDirectory: true)
        let deviceName = Host.current().localizedName ?? DeviceName.fallback
        let backend = MacDemoBackend(appVersion: version, deviceName: deviceName)
        let sessions = InMemoryMacDemoSessionStore()
        if let server = try? ServerAddress.parse(ServerAddress.hosted, allowsLocalHTTP: false) {
            try? sessions.save(
                StoredSession(cookie: "demo-session-mac", expiresAt: nil, origin: server.description),
                for: server)
        }
        return AppEnvironment(
            transport: MacDemoTransport(backend: backend),
            sessions: sessions,
            preferences: InMemoryMacDemoPreferences(),
            authenticator: MacDemoAuthenticator(),
            appVersion: version,
            identity: identity,
            deviceName: deviceName,
            allowsLocalHTTP: false,
            serverAddress: ServerAddress.hosted,
            dataDirectory: baseTemp.appendingPathComponent("Data", isDirectory: true),
            cacheDirectory: baseTemp.appendingPathComponent("Caches", isDirectory: true),
            openSocket: { _, _ in
                { _, handlers in
                    MacDemoSocketHandle(handlers: handlers, backend: backend)
                }
            },
            schedule: { milliseconds, work in
                let task = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(milliseconds))
                    if !Task.isCancelled { work() }
                }
                return { task.cancel() }
            },
            owner: InMemoryMacDemoOwner(),
            attention: attention,
            loginItem: SystemLoginItem(),
            wipers: [],
            pendingSessions: PendingSessionStores { _ in InMemoryMacDemoSessionStore() }
        )
    }
}

private struct MacDemoAuthenticator: WebAuthenticator {
    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        let state =
            URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "state" }?.value
            ?? "demo-state"
        let code = String(repeating: "d", count: 64)
        let target = "\(ContractConstants.nativeRedirect)?code=\(code)&state=\(state)"
        guard let callback = URL(string: target) else {
            throw WebAuthenticatorError.failed("Invalid demo callback URL")
        }
        return callback
    }
}

private final class InMemoryMacDemoSessionStore: SessionStore {
    private let stored = Mutex<[String: StoredSession]>([:])

    func load(for server: ServerAddress) throws -> StoredSession? {
        stored.withLock { $0[server.description] }
    }

    func save(_ session: StoredSession, for server: ServerAddress) throws {
        stored.withLock { $0[server.description] = session }
    }

    func delete(for server: ServerAddress) throws {
        stored.withLock { _ = $0.removeValue(forKey: server.description) }
    }

    func delete(ifMatching session: StoredSession, for server: ServerAddress) throws -> Bool {
        stored.withLock {
            guard $0[server.description] == session else { return false }
            $0.removeValue(forKey: server.description)
            return true
        }
    }
}

private final class InMemoryMacDemoPreferences: PreferenceStore {
    private let values = Mutex<[String: String]>([:])

    func string(for key: String) -> String? {
        values.withLock { $0[key] }
    }

    func set(_ value: String?, for key: String) {
        values.withLock { $0[key] = value }
    }

    func removeValues(withPrefix prefix: String) {
        values.withLock { dict in
            for key in dict.keys where key.hasPrefix(prefix) {
                dict.removeValue(forKey: key)
            }
        }
    }
}

private final class InMemoryMacDemoOwner: OwnerMemory {
    private let owner = Mutex<String?>(nil)

    func load() -> String? { owner.withLock { $0 } }
    func save(_ value: String?) { owner.withLock { $0 = value } }
}

@MainActor
private final class MacDemoSocketHandle: SocketHandle {
    private let handlers: SocketHandlers
    private let backend: MacDemoBackend
    private var closed = false

    init(handlers: SocketHandlers, backend: MacDemoBackend) {
        self.handlers = handlers
        self.backend = backend
        Task { @MainActor in
            await backend.registerSocket(self)
            guard !self.closed else { return }
            handlers.opened()
        }
    }

    func send(_ text: String) {
        guard !closed, let data = text.data(using: .utf8),
            let frame = try? JSONDecoder().decode(ClientFrame.self, from: data)
        else { return }
        let nowMs = Date().timeIntervalSince1970 * 1000
        Task { @MainActor in
            guard !self.closed else { return }
            switch frame {
            case .ping(let ping):
                self.emit(ServerFrame.pong(PongFrame(data: .init(), refId: ping.id, ts: nowMs)))
            case .subscribe(let sub):
                let states = sub.payload.channels.map { ReplayState(channelId: $0.channelId, nextCursor: nil) }
                let ack = ServerFrame.ack(
                    .subscribed(SubscribedFrame(data: .init(channels: states), refId: sub.id, ts: nowMs)))
                self.emit(ack)
            case .unsubscribe(let unsub):
                self.emit(ServerFrame.ack(.ack(AckFrame(data: .init(id: unsub.id), refId: unsub.id, ts: nowMs))))
            case .messageSend(let outgoing):
                if let refusal = await self.backend.refusal(of: outgoing) {
                    self.emit(ServerFrame.error(ErrorFrame(data: refusal, refId: outgoing.id, ts: nowMs)))
                    return
                }
                let created = await self.backend.sendSocketMessage(outgoing)
                self.emit(ServerFrame.ack(.ack(AckFrame(data: .init(id: created.id), refId: outgoing.id, ts: nowMs))))
                self.emit(ServerFrame.messageCreated(MessageCreatedFrame(data: created, ts: nowMs)))
                if let root = created.parentId, let summary = await self.backend.threadSummary(of: root) {
                    self.emit(
                        ServerFrame.threadUpdated(
                            ThreadUpdatedFrame(
                                data: .init(channelId: created.channelId, messageId: root, thread: summary),
                                ts: nowMs, version: Int(nowMs))))
                }
            case .typing, .active, .unknown:
                break
            }
        }
    }

    func push(_ frame: ServerFrame) {
        emit(frame)
    }

    func close() {
        closed = true
    }

    private func emit(_ frame: ServerFrame) {
        guard !closed, let encoded = try? JSONEncoder().encode(frame),
            let text = String(data: encoded, encoding: .utf8)
        else { return }
        handlers.message(text)
    }
}

private struct MacDemoTransport: HTTPTransport {
    let backend: MacDemoBackend

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        await backend.handle(request)
    }
}

private actor MacDemoBackend {
    private let appVersion: SemanticVersion
    private let deviceName: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var quietHours: QuietHours?

    private let coreWorkspaceID = MacDemoBackend.uuid(1)
    private let studioWorkspaceID = MacDemoBackend.uuid(2)

    private var workspaces: [(workspace: Workspace, role: UserRole)]
    private var meUser: CurrentUser
    private let adaUser: User
    private let denizUser: User
    private let mertUser: User

    private var profile: Profile
    private var workspaceTimeZones: [Uuid: String] = [:]
    private var deepWorkByWorkspace: [Uuid: Timestamp] = [:]
    private var channels: [Channel]
    private var messagesByChannel: [Uuid: [Message]]
    private var threadReplies: [Uuid: [Message]]
    private var followedThreads: Set<Uuid> = []
    private var notifications: [PurlayContract.Notification]
    private var inboxUpdates: [Uuid: [InboxEntry]]
    private var savedItems: [SavedItem]
    private var pinsByChannel: [Uuid: [PinnedMessage]]
    private var bookmarksByChannel: [Uuid: [ChannelBookmark]]
    private var remindersByWorkspace: [Uuid: [MessageReminder]]
    private var scheduledByWorkspace: [Uuid: [ScheduledMessage]]
    private var deviceSessions: [DeviceSession]
    private var uploadedBlobs: [Uuid: Data] = [:]

    // Projects state
    private var projectsByWorkspace: [Uuid: [ProjectDetail]]
    private var workItemsByWorkspace: [Uuid: [WorkItem]]
    private var myWorkPlacements: [Uuid: [String: MyWorkPlacement]]
    /// What waits on open work, by the waiting item's id: the pages' `blocked` map.
    private var blockedByItem: [String: BlockedBy]
    private var nextWorkItemNumber = 120

    /// Whom the person blocks from the start: their messages are in #random and in a direct message.
    private let keremUser: User
    private var moderation: MacDemoModeration

    private var nextSeq = 1200
    private var activeSocket: MacDemoSocketHandle?

    private let heroAttachmentID = MacDemoBackend.uuid(501)
    private let demoImagePNG: Data

    init(appVersion: SemanticVersion, deviceName: String) {
        self.appVersion = appVersion
        self.deviceName = deviceName

        let meID = MacDemoBackend.uuid(10)
        let adaID = MacDemoBackend.uuid(11)
        let denizID = MacDemoBackend.uuid(12)
        let mertID = MacDemoBackend.uuid(13)

        let me = CurrentUser(
            avatarUrl: nil, displayName: "Doğancan Yılmaz", email: "dogancan@purlay.dev", id: meID,
            username: "dogancan")
        self.meUser = me
        self.adaUser = User(avatarUrl: nil, displayName: "Ada Lovelace", id: adaID, username: "ada")
        self.denizUser = User(avatarUrl: nil, displayName: "Deniz Kaya", id: denizID, username: "deniz")
        self.mertUser = User(avatarUrl: nil, displayName: "Mert Demir", id: mertID, username: "mert")
        self.keremUser = User(
            avatarUrl: nil, displayName: "Kerem Aydın", id: MacDemoBackend.uuid(14), username: "kerem")
        self.moderation = MacDemoModeration(blocks: [
            BlockedPerson(blockedAt: Timestamp(Date().addingTimeInterval(-86400 * 3)), user: keremUser)
        ])
        self.profile = Profile(
            status: "Designing macOS 26 Liquid Glass", statusEmoji: "✨", statusUntil: nil,
            timeZone: "Europe/Istanbul", title: "Principal Architect")
        self.demoImagePNG = MacDemoBackend.renderDemoHeroPNG()

        let now = Date()
        self.deviceSessions = [
            DeviceSession(
                createdAt: Timestamp(now.addingTimeInterval(-3600)), current: true,
                expiresAt: Timestamp(now.addingTimeInterval(86400 * 30)), id: MacDemoBackend.uuid(801),
                kind: .native, lastUsedAt: Timestamp(now), name: deviceName),
            DeviceSession(
                createdAt: Timestamp(now.addingTimeInterval(-86400 * 4)), current: false,
                expiresAt: Timestamp(now.addingTimeInterval(86400 * 26)), id: MacDemoBackend.uuid(802),
                kind: .browser, lastUsedAt: Timestamp(now.addingTimeInterval(-5400)), name: "Safari on macOS"),
        ]

        let coreWS = Workspace(avatarUrl: nil, id: coreWorkspaceID, name: "Purlay Core", slug: "purlay-core")
        let studioWS = Workspace(avatarUrl: nil, id: studioWorkspaceID, name: "Design Studio", slug: "design-studio")
        self.workspaces = [(coreWS, .owner), (studioWS, .admin)]
        self.workspaceTimeZones = [
            coreWorkspaceID: "Europe/Istanbul",
            studioWorkspaceID: "Europe/London",
        ]

        let mePublic = User(avatarUrl: nil, displayName: me.displayName, id: me.id, username: me.username)
        let seed = MacDemoBackend.makeSeed(
            coreID: coreWorkspaceID,
            studioID: studioWorkspaceID,
            me: mePublic,
            ada: adaUser,
            deniz: denizUser,
            mert: mertUser,
            heroAttachmentID: heroAttachmentID,
            heroByteCount: demoImagePNG.count
        )
        self.channels = seed.channels
        self.messagesByChannel = seed.messagesByChannel
        self.threadReplies = seed.threadReplies
        self.notifications = seed.notifications
        self.inboxUpdates = seed.inboxUpdates
        self.savedItems = seed.savedItems
        self.pinsByChannel = seed.pinsByChannel
        self.bookmarksByChannel = seed.bookmarksByChannel
        self.remindersByWorkspace = seed.remindersByWorkspace
        self.scheduledByWorkspace = seed.scheduledByWorkspace
        self.projectsByWorkspace = seed.projectsByWorkspace
        self.workItemsByWorkspace = seed.workItemsByWorkspace
        self.myWorkPlacements = seed.myWorkPlacements
        self.blockedByItem = seed.blocked

        self.inboxUpdates[coreWorkspaceID]?.insert(
            contentsOf: MacDemoModeration.reportEntries(by: adaUser, now: now), at: 0)
        let randomID = MacDemoBackend.uuid(104)
        let dmID = MacDemoBackend.uuid(109)
        func message(_ number: Int, _ channel: Uuid, _ sender: User, _ content: String, _ minutesAgo: Double) -> Message
        {
            Message(
                attachments: [], channelId: channel, content: content,
                createdAt: Timestamp(now.addingTimeInterval(-minutesAgo * 60)), deletedAt: nil, editedAt: nil,
                githubEvent: nil, id: MacDemoBackend.uuid(number), mentions: [], parentId: nil, reactions: [],
                sender: sender, thread: nil)
        }
        self.messagesByChannel[randomID, default: []].append(
            message(360, randomID, keremUser, "Who still uses light mode? Seriously.", 2))
        self.messagesByChannel[dmID] = [
            message(361, dmID, mePublic, "Can we keep this to work, please?", 4_409),
            message(362, dmID, keremUser, "You never take a joke.", 4_400),
        ]
        self.channels.append(
            Channel(
                codeRepository: nil, id: dmID, incident: nil,
                lastMessageAt: Timestamp(now.addingTimeInterval(-4_400 * 60)), memberCount: 2, name: nil,
                notificationLevel: .all, onlyAdminsPost: false, peer: keremUser, peers: [keremUser],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(
                    lastReadMessageId: MacDemoBackend.uuid(362), unreadCount: 0, unreadMentionCount: 0),
                topic: nil, type: .directMessage, workspaceId: coreWorkspaceID))
    }

    func registerSocket(_ socket: MacDemoSocketHandle) {
        activeSocket = socket
    }

    func threadSummary(of root: Uuid) -> ThreadSummary? {
        findMessage(id: root)?.thread
    }

    func refusal(of outgoing: MessageSendFrame) -> AppErrorBody? {
        refusal(of: outgoing.payload.content, channelID: outgoing.payload.channelId)
    }

    private func refusal(of content: String, channelID: Uuid) -> AppErrorBody? {
        moderation.refusal(of: content, in: channels.first { $0.id == channelID })
    }

    func sendSocketMessage(_ outgoing: MessageSendFrame) -> Message {
        store(
            id: outgoing.id, channelID: outgoing.payload.channelId, content: outgoing.payload.content,
            parentID: outgoing.payload.parentId, attachmentIDs: outgoing.payload.attachmentIds ?? []
        )
    }

    func handle(_ request: HTTPRequest) -> HTTPResponse {
        let method = request.method.uppercased()
        let path = request.url.path
        let components = URLComponents(url: request.url, resolvingAgainstBaseURL: false)
        let query = Dictionary(
            (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { _, latest in latest })

        if method == "GET" && path == "/api/client" {
            let clientInfo = ClientInfo(
                appUrl: ServerAddress.hosted,
                auth: AuthMethods(
                    email: true, github: true, google: true, oidc: nil, password: true, signUp: .open),
                capabilities: ClientInfo.Capabilities(
                    apnsNotifications: false, contentReports: true, forbiddenWords: true, messageReminders: true,
                    nativeFreshSignIn: true, notificationTypeFilters: true, personBlocking: true,
                    personalExportDownload: false, personalMessageDeletion: true, scheduledMessages: true),
                contractVersion: ContractConstants.contractVersion,
                minClient: ClientInfo.MinClient(
                    ios: .init(appVersion: nil, contractVersion: nil, downloadUrl: nil),
                    macos: ClientMinimum(appVersion: nil, contractVersion: nil, downloadUrl: nil)),
                server: ClientInfo.Server(version: "0.10.2-demo"))
            return jsonResponse(200, clientInfo)
        }

        if method == "GET" && path == "/api/instance" {
            let instance = InstanceInfo(
                allowedEmailDomains: [], displayName: "Purlay Desktop Preview",
                privacyUrl: "https://purlay.app/privacy", requireAccountApproval: false,
                supportUrl: "https://purlay.app/support", termsUrl: "https://purlay.app/terms")
            return jsonResponse(200, instance)
        }

        if method == "POST" && path == "/api/native/token" {
            let cookie =
                "__Host-purlay_session=demo-session-mac; Path=/; Max-Age=2592000; HttpOnly; Secure; SameSite=Lax"
            return HTTPResponse(status: 204, headers: ["set-cookie": cookie])
        }

        if method == "POST" && (path == "/auth/logout" || path == "/auth/logout-all") {
            return HTTPResponse(status: 204)
        }

        if method == "GET" && path == "/api/me" {
            return jsonResponse(200, currentMeResponse())
        }

        if method == "PATCH" && path == "/api/me/profile" {
            if let body = request.body, let req = try? decoder.decode(UpdateProfileRequest.self, from: body) {
                if let displayName = req.displayName, !displayName.isEmpty {
                    meUser.displayName = displayName
                }
                if let title = req.title { profile.title = title }
                if let status = req.status { profile.status = status }
                if let emoji = req.statusEmoji { profile.statusEmoji = emoji }
                if let zone = req.timeZone { profile.timeZone = zone }
            }
            return jsonResponse(200, profile)
        }

        if method == "GET" && path == "/api/me/sessions" {
            return jsonResponse(200, DeviceSessionList(data: deviceSessions))
        }

        if method == "DELETE" && path.hasPrefix("/api/me/sessions/") {
            if let raw = path.split(separator: "/").last.map(String.init), let sid = Uuid(raw) {
                deviceSessions.removeAll { $0.id == sid && !$0.current }
            }
            return HTTPResponse(status: 204)
        }

        if method == "GET" && path == "/api/me/sign-in" {
            return jsonResponse(
                200,
                MySignIn(
                    email: meUser.email, emailLinks: true, github: nil, google: true, hasPassword: true,
                    oidc: false, twoFactor: true, twoFactorRequired: false))
        }

        if method == "GET" && path == "/api/me/quiet-hours" {
            return jsonResponse(200, QuietHoursSetting(quietHours: quietHours, timeZone: profile.timeZone))
        }

        if method == "PUT" && path == "/api/me/quiet-hours" {
            if let body = request.body, let req = try? decoder.decode(SetQuietHoursRequest.self, from: body) {
                quietHours = req.quietHours
            }
            return jsonResponse(200, QuietHoursSetting(quietHours: quietHours, timeZone: profile.timeZone))
        }

        if method == "GET" && path == "/api/me/missed-mail" {
            return jsonResponse(200, MissedMailSetting(available: false, on: false))
        }

        if let answer = moderation.answer(method, path, people: workspaceUsers()) { return answer }

        if path.hasPrefix("/api/workspaces/") {
            return handleWorkspaceRoute(method: method, path: path, query: query, body: request.body)
        }

        if path.hasPrefix("/api/channels/") {
            return handleChannelRoute(method: method, path: path, query: query, body: request.body)
        }

        if path.hasPrefix("/api/messages/") {
            return handleMessageRoute(method: method, path: path, query: query, body: request.body)
        }

        if path.hasPrefix("/api/attachments/") {
            let parts = path.split(separator: "/").map(String.init)
            if parts.count >= 3, let attachmentID = Uuid(parts[2]), let blob = uploadedBlobs[attachmentID] {
                return HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: blob)
            }
            return HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: demoImagePNG)
        }

        if method == "GET" && path == "/api/notifications" {
            let unreadOnly = query["unreadOnly"] == "true"
            let wsFilter = query["workspaceId"].flatMap { Uuid($0) }
            let wsChannels = Set(channels.filter { wsFilter == nil || $0.workspaceId == wsFilter }.map(\.id))
            let rows = notifications.filter { note in
                guard wsChannels.contains(note.channelId), !moderation.isBlocked(note.message.sender) else {
                    return false
                }
                if unreadOnly && note.readAt != nil { return false }
                return true
            }.sorted { $0.createdAt.date > $1.createdAt.date }
            return jsonResponse(200, NotificationPage(data: rows, nextCursor: nil))
        }

        if method == "PUT" && path == "/api/notifications/read" {
            let stamp = Timestamp(Date())
            for idx in notifications.indices where notifications[idx].readAt == nil {
                notifications[idx].readAt = stamp
            }
            for idx in channels.indices where channels[idx].state != nil {
                channels[idx].state?.unreadCount = 0
                channels[idx].state?.unreadMentionCount = 0
            }
            return HTTPResponse(status: 204)
        }

        return HTTPResponse(status: 204)
    }

    // MARK: - Workspace & Projects Routes

    private func handleWorkspaceRoute(method: String, path: String, query: [String: String], body: Data?)
        -> HTTPResponse
    {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 4, let workspaceID = Uuid(parts[2]) else {
            return HTTPResponse(status: 404)
        }
        let suffix = parts.dropFirst(3).joined(separator: "/")

        // Projects nested routes
        if suffix == "projects" {
            if method == "GET" {
                let wantArchived = query["archived"] == "true"
                let list = (projectsByWorkspace[workspaceID] ?? []).filter {
                    wantArchived ? $0.archivedAt != nil : $0.archivedAt == nil
                }.map(Self.projectSummary)
                return jsonResponse(200, ProjectPage(data: list, nextCursor: nil))
            }
            if method == "POST", let body, let req = try? decoder.decode(CreateProjectRequest.self, from: body) {
                let created = createProject(workspaceID: workspaceID, req: req)
                return jsonResponse(201, created)
            }
        }

        if parts.count == 5 && parts[3] == "projects", let projectID = Uuid(parts[4]) {
            if method == "GET" {
                if let detail = projectsByWorkspace[workspaceID]?.first(where: { $0.id == projectID }) {
                    return jsonResponse(200, detail)
                }
                return HTTPResponse(status: 404)
            }
            if method == "PATCH", let body, let req = try? decoder.decode(UpdateProjectRequest.self, from: body) {
                if let updated = updateProject(workspaceID: workspaceID, projectID: projectID, req: req) {
                    return jsonResponse(200, updated)
                }
                return HTTPResponse(status: 404)
            }
            if method == "DELETE" {
                projectsByWorkspace[workspaceID]?.removeAll { $0.id == projectID }
                workItemsByWorkspace[workspaceID]?.removeAll { $0.projectId == projectID }
                return HTTPResponse(status: 204)
            }
        }

        if parts.count == 6 && parts[3] == "projects" && parts[5] == "statuses", let projectID = Uuid(parts[4]) {
            guard method == "PUT" else { return HTTPResponse(status: 405) }
            return putStatuses(workspaceID: workspaceID, projectID: projectID, body: body)
        }

        if suffix == "project-overview" && method == "GET" {
            return jsonResponse(200, buildOverview(workspaceID: workspaceID))
        }

        if suffix == "project-dashboard" && method == "GET" {
            return jsonResponse(200, buildDashboard(workspaceID: workspaceID, query: query))
        }

        if suffix == "project-dashboard/items" && method == "GET" {
            let sourceItems = Array((workItemsByWorkspace[workspaceID] ?? []).prefix(20))
            let items: [DashboardItem] = sourceItems.compactMap { item in
                guard let pid = item.projectId,
                    let proj = projectsByWorkspace[workspaceID]?.first(where: { $0.id == pid })
                else { return nil }
                let status = proj.statuses.first { $0.id == item.statusId }
                let kind: DashboardStatusKind =
                    switch status?.glyph {
                    case .half: .doing
                    case .threeQuarters: .review
                    default: .todo
                    }
                return DashboardItem(
                    assigneeId: item.assigneeId,
                    completedOn: nil,
                    dueOn: item.dueOn,
                    id: item.id,
                    key: item.number.map { "\(proj.key)-\($0)" } ?? proj.key,
                    kind: kind,
                    projectId: pid,
                    status: status?.name ?? "Open",
                    title: item.title)
            }
            return jsonResponse(200, DashboardItemPage(data: items, nextCursor: nil, people: workspaceUsers()))
        }

        if suffix == "work-items" {
            if method == "GET" {
                return jsonResponse(200, filterWorkItems(workspaceID: workspaceID, query: query))
            }
            if method == "POST", let body, let req = try? decoder.decode(CreateWorkItemRequest.self, from: body) {
                if let pid = req.projectId, let statusID = req.statusId,
                    let refusal = wipRefusal(workspaceID: workspaceID, projectID: pid, into: statusID)
                {
                    return refusal
                }
                let item = createWorkItem(workspaceID: workspaceID, req: req)
                return jsonResponse(201, item)
            }
        }

        if parts.count == 5 && parts[3] == "work-items", let itemID = Uuid(parts[4]) {
            if method == "GET" {
                if let item = workItemsByWorkspace[workspaceID]?.first(where: { $0.id == itemID }) {
                    return jsonResponse(200, item)
                }
                return HTTPResponse(status: 404)
            }
            if method == "PATCH", let body, let req = try? decoder.decode(UpdateWorkItemRequest.self, from: body) {
                if let statusID = req.status,
                    let refusal = wipRefusal(workspaceID: workspaceID, moving: itemID, into: statusID)
                {
                    return refusal
                }
                if let changed = updateWorkItem(workspaceID: workspaceID, itemID: itemID, req: req) {
                    return jsonResponse(200, changed)
                }
                return HTTPResponse(status: 404)
            }
            if method == "DELETE" {
                workItemsByWorkspace[workspaceID]?.removeAll { $0.id == itemID }
                myWorkPlacements[workspaceID]?.removeValue(forKey: itemID.value)
                return HTTPResponse(status: 204)
            }
        }

        if suffix == "my-work" && method == "GET" {
            // `state=done` with `completedFrom` is the Done Lately section (D-413): what I finished since then, newest first.
            let state = WorkItemState(rawValue: query["state"] ?? "open")
            let since = query["completedFrom"].flatMap(Self.instant)
            let items = (workItemsByWorkspace[workspaceID] ?? []).filter { item in
                guard item.assigneeId == meUser.id, item.state == state else { return false }
                guard let since else { return true }
                return item.completedAt.map { $0.date >= since } ?? false
            }.sorted { ($0.completedAt?.date ?? .distantPast) > ($1.completedAt?.date ?? .distantPast) }
            return jsonResponse(
                200,
                MyWorkPage(
                    blocked: blockedMap(workspaceID: workspaceID, for: items),
                    data: items,
                    nextCursor: nil,
                    placements: myWorkPlacements[workspaceID] ?? [:]))
        }

        if suffix == "my-work/placements" && method == "PUT",
            let body, let req = try? decoder.decode(PlaceMyWorkBulkRequest.self, from: body)
        {
            var results: [PlacedMyWork] = []
            for entry in req.placements {
                if let section = entry.section {
                    let placement = MyWorkPlacement(rank: "a0", section: section, updatedAt: Timestamp(Date()))
                    myWorkPlacements[workspaceID, default: [:]][entry.itemId.value] = placement
                    results.append(PlacedMyWork(itemId: entry.itemId, placement: placement))
                } else {
                    myWorkPlacements[workspaceID]?.removeValue(forKey: entry.itemId.value)
                    results.append(PlacedMyWork(itemId: entry.itemId, placement: nil))
                }
            }
            return jsonResponse(200, PlacedMyWorkBulk(placements: results))
        }

        if parts.count == 6 && parts[3] == "my-work" && parts[4] == "placements", let itemID = Uuid(parts[5]) {
            if method == "PUT", let body, let req = try? decoder.decode(PlaceMyWorkRequest.self, from: body) {
                let placement = MyWorkPlacement(rank: "a0", section: req.section, updatedAt: Timestamp(Date()))
                myWorkPlacements[workspaceID, default: [:]][itemID.value] = placement
                return jsonResponse(200, PlacedMyWork(itemId: itemID, placement: placement))
            }
            if method == "DELETE" {
                myWorkPlacements[workspaceID]?.removeValue(forKey: itemID.value)
                return HTTPResponse(status: 204)
            }
        }

        if suffix == "time-zone" && method == "PUT",
            let body, let req = try? decoder.decode(SetWorkspaceTimeZoneRequest.self, from: body)
        {
            let zone = req.timeZone ?? TimeZone.current.identifier
            workspaceTimeZones[workspaceID] = zone
            return jsonResponse(200, WorkspaceTimeZoneSetting(effectiveTimeZone: zone, timeZone: req.timeZone))
        }

        if suffix == "find" && method == "GET" {
            let needle = (query["q"] ?? "").lowercased()
            let matching = (workItemsByWorkspace[workspaceID] ?? []).filter { item in
                needle.isEmpty || item.title.lowercased().contains(needle) || item.body.lowercased().contains(needle)
            }
            let hits: [FindHit] = matching.prefix(8).map { item in
                let proj = item.projectId.flatMap { pid in
                    projectsByWorkspace[workspaceID]?.first(where: { $0.id == pid })
                }
                let key = proj.flatMap { p in item.number.map { "\(p.key)-\($0)" } }
                return FindHit(
                    at: item.updatedAt, excerpt: item.body.isEmpty ? nil : String(item.body.prefix(80)),
                    id: item.id, key: key, target: .workItem(FindTarget.WorkItem(itemId: item.id)), title: item.title,
                    within: proj?.name)
            }
            let group = FindGroup(hits: hits, more: false, source: "work_items")
            return jsonResponse(200, FindResponse(groups: [group], partial: false, skipped: []))
        }

        switch (method, suffix) {
        case ("GET", "channels"):
            return jsonResponse(200, channels.filter { $0.workspaceId == workspaceID })
        case ("POST", "channels"):
            guard let body, let req = try? decoder.decode(CreateChannelRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            nextSeq += 1
            let newID = MacDemoBackend.uuid(nextSeq)
            let created = Channel(
                codeRepository: nil, id: newID, incident: nil, lastMessageAt: Timestamp(Date()), memberCount: 1,
                name: req.name, notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: nil, unreadCount: 0, unreadMentionCount: 0),
                topic: req.topic, type: req.type == .private ? .`private` : .`public`, workspaceId: workspaceID)
            channels.append(created)
            messagesByChannel[newID] = []
            return jsonResponse(201, created)
        case ("GET", "members"):
            let joined = Timestamp(Date().addingTimeInterval(-86400 * 30))
            let list = [
                WorkspaceMember(joinedAt: joined, profile: profile, role: .owner, user: currentMePublicUser()),
                WorkspaceMember(
                    joinedAt: joined,
                    profile: Profile(
                        status: "Shipping Swift 6.2", statusEmoji: "⚡", statusUntil: nil,
                        timeZone: "Europe/London", title: "Principal Engineer"),
                    role: .admin, user: adaUser),
                WorkspaceMember(
                    joinedAt: joined,
                    profile: Profile(
                        status: "Liquid Glass review", statusEmoji: "🎨", statusUntil: nil,
                        timeZone: "Europe/Istanbul", title: "Staff Product Designer"),
                    role: .member, user: denizUser),
                WorkspaceMember(
                    joinedAt: joined,
                    profile: Profile(
                        status: "QA automation", statusEmoji: nil, statusUntil: nil,
                        timeZone: "Europe/Istanbul", title: "Release Engineer"),
                    role: .member, user: mertUser),
                WorkspaceMember(
                    joinedAt: joined,
                    profile: Profile(
                        status: nil, statusEmoji: nil, statusUntil: nil, timeZone: "Europe/Istanbul", title: nil),
                    role: .member, user: keremUser),
            ]
            return jsonResponse(200, list)
        case ("GET", "channel-groups"):
            return jsonResponse(200, ChannelGroupPage(data: [], nextCursor: nil))
        case ("GET", "presence"):
            let changes = [meUser.id, adaUser.id, denizUser.id, mertUser.id].map { id in
                PresenceChange(away: id == mertUser.id, online: true, userId: id, version: 1)
            }
            return jsonResponse(200, PresenceSnapshot(online: changes, version: 1))
        case ("PUT", "deep-work"):
            if let body, let req = try? decoder.decode(SetDeepWorkRequest.self, from: body) {
                deepWorkByWorkspace[workspaceID] =
                    req.active ? (req.until ?? Timestamp(Date().addingTimeInterval(3600))) : nil
            } else {
                deepWorkByWorkspace[workspaceID] = nil
            }
            return jsonResponse(200, DeepWorkResponse(until: deepWorkByWorkspace[workspaceID]))
        case ("GET", "inbox"):
            let entries = inboxUpdates[workspaceID] ?? []
            let unread = entries.filter { $0.readAt == nil }.count
            return jsonResponse(200, InboxPage(data: entries, nextCursor: nil, unreadCount: unread))
        case ("POST", "inbox/read"):
            let stamp = Timestamp(Date())
            if var entries = inboxUpdates[workspaceID] {
                let ids = body.flatMap { try? decoder.decode(MarkInboxReadRequest.self, from: $0) }?.ids
                for idx in entries.indices where ids?.contains(entries[idx].id) ?? true { entries[idx].readAt = stamp }
                inboxUpdates[workspaceID] = entries
            }
            return HTTPResponse(status: 204)
        case ("GET", "saved"):
            let rawState = query["state"] ?? "in_progress"
            let wanted = SavedState(rawValue: rawState)
            let wsChannels = Set(channels.filter { $0.workspaceId == workspaceID }.map(\.id))
            let items = savedItems.filter { $0.state == wanted && wsChannels.contains($0.message.channelId) }
            return jsonResponse(200, SavedPage(data: items, nextCursor: nil))
        case ("GET", "saved/ids"):
            let wsChannels = Set(channels.filter { $0.workspaceId == workspaceID }.map(\.id))
            let ids = savedItems.filter { wsChannels.contains($0.message.channelId) }.map {
                SavedIdsItem(channelId: $0.message.channelId, messageId: $0.message.id, state: $0.state)
            }
            return jsonResponse(200, ids)
        case ("GET", "unresolved"):
            let allRoots = channels.filter { $0.workspaceId == workspaceID }.flatMap { messagesByChannel[$0.id] ?? [] }
            let unresolved = allRoots.filter {
                $0.thread != nil && $0.thread?.resolvedAt == nil && !moderation.isBlocked($0.sender)
            }
            .sorted { $0.id > $1.id }
            return jsonResponse(200, UnresolvedPage(data: unresolved, nextCursor: nil))
        case ("GET", "search"):
            return jsonResponse(200, searchPage(workspaceID: workspaceID, query: query))
        case ("GET", "saved-searches"):
            return jsonResponse(200, SavedSearchPage(data: [], nextCursor: nil))
        case ("GET", "reminders"):
            return jsonResponse(200, remindersByWorkspace[workspaceID] ?? [])
        case ("GET", "scheduled"):
            return jsonResponse(200, scheduledByWorkspace[workspaceID] ?? [])
        case ("POST", "uploads"):
            guard let idText = query["id"], let uploadID = Uuid(idText) else { return HTTPResponse(status: 400) }
            let raw = body ?? Data()
            uploadedBlobs[uploadID] = raw
            let name = query["name"] ?? "upload.png"
            let (kind, mimeType) = Self.attachmentMetadata(for: name)
            return jsonResponse(
                201,
                Attachment(
                    fileName: name, height: nil, id: uploadID, kind: kind, mimeType: mimeType,
                    sizeBytes: raw.count, width: nil))
        default:
            return HTTPResponse(status: 204)
        }
    }

    private func handleChannelRoute(method: String, path: String, query: [String: String], body: Data?) -> HTTPResponse
    {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 4, let channelID = Uuid(parts[2]) else { return HTTPResponse(status: 404) }
        let suffix = parts.dropFirst(3).joined(separator: "/")

        switch (method, suffix) {
        case ("GET", "messages"):
            return jsonResponse(200, rootPage(channelID: channelID, query: query))
        case ("POST", "messages"):
            guard let body, let req = try? decoder.decode(SendMessageRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            if let refusal = refusal(of: req.content, channelID: channelID) {
                return MacDemoModeration.response(refusal)
            }
            let created = store(
                id: req.id, channelID: channelID, content: req.content, parentID: req.parentId,
                attachmentIDs: req.attachmentIds ?? [])
            return jsonResponse(201, created)
        case ("GET", "changes"):
            return jsonResponse(
                200,
                ChangePage(
                    asOf: Timestamp(Date()), data: (messagesByChannel[channelID] ?? []).map(moderation.asRead),
                    nextCursor: nil))
        case ("GET", "pins"):
            return jsonResponse(200, pinsByChannel[channelID] ?? [])
        case ("GET", "bookmarks"):
            return jsonResponse(200, bookmarksByChannel[channelID] ?? [])
        case ("POST", "bookmarks"):
            guard let body, let req = try? decoder.decode(AddBookmarkRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            nextSeq += 1
            let bm = ChannelBookmark(
                addedAt: Timestamp(Date()), addedBy: currentMePublicUser(), channelId: channelID,
                id: MacDemoBackend.uuid(nextSeq), title: req.title, url: req.url)
            bookmarksByChannel[channelID, default: []].append(bm)
            return jsonResponse(201, bm)
        case ("GET", "members"):
            let members = workspaceUsers().map {
                ChannelMember(joinedAt: Timestamp(Date().addingTimeInterval(-86400 * 14)), user: $0)
            }
            return jsonResponse(200, members)
        case ("GET", "files"):
            let files: [ChannelFile] = (messagesByChannel[channelID] ?? []).flatMap { msg in
                let sender = msg.sender ?? adaUser
                return msg.attachments.map {
                    ChannelFile(
                        attachment: $0, messageId: msg.id, parentId: msg.parentId, sender: sender,
                        sentAt: msg.createdAt)
                }
            }
            return jsonResponse(200, FilePage(data: files, nextCursor: nil))
        case ("PUT", "star"), ("DELETE", "star"):
            if let idx = channels.firstIndex(where: { $0.id == channelID }) {
                channels[idx].starred = (method == "PUT")
            }
            return HTTPResponse(status: 204)
        case ("PUT", "read"):
            if let idx = channels.firstIndex(where: { $0.id == channelID }) {
                let lastID = messagesByChannel[channelID]?.last?.id
                channels[idx].state = ChannelState(lastReadMessageId: lastID, unreadCount: 0, unreadMentionCount: 0)
                if let state = channels[idx].state { return jsonResponse(200, state) }
            }
            return jsonResponse(200, ChannelState(lastReadMessageId: nil, unreadCount: 0, unreadMentionCount: 0))
        default:
            if suffix.hasPrefix("bookmarks/") && method == "DELETE",
                let bmID = parts.last.flatMap(Uuid.init)
            {
                bookmarksByChannel[channelID]?.removeAll { $0.id == bmID }
                return HTTPResponse(status: 204)
            }
            if suffix.hasPrefix("scheduled/") && method == "PUT",
                let schedID = parts.last.flatMap(Uuid.init),
                let body, let req = try? decoder.decode(ScheduleMessageRequest.self, from: body),
                let wsID = channels.first(where: { $0.id == channelID })?.workspaceId
            {
                let item = ScheduledMessage(
                    attachments: [], channelId: channelID, content: req.content, createdAt: Timestamp(Date()),
                    failureCode: nil, id: schedID, parentId: req.parentId, sendAt: req.sendAt,
                    sentMessageId: nil, state: .pending, updatedAt: Timestamp(Date()))
                scheduledByWorkspace[wsID, default: []].append(item)
                return jsonResponse(200, item)
            }
            if suffix.hasPrefix("scheduled/") && method == "DELETE",
                let schedID = parts.last.flatMap(Uuid.init),
                let wsID = channels.first(where: { $0.id == channelID })?.workspaceId
            {
                scheduledByWorkspace[wsID]?.removeAll { $0.id == schedID }
                return HTTPResponse(status: 204)
            }
            return HTTPResponse(status: 204)
        }
    }

    private func handleMessageRoute(method: String, path: String, query: [String: String], body: Data?)
        -> HTTPResponse
    {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 3, let messageID = Uuid(parts[2]) else { return HTTPResponse(status: 404) }
        let suffix = parts.dropFirst(3).joined(separator: "/")

        if method == "PATCH" && suffix.isEmpty, let target = findMessage(id: messageID),
            let body, let req = try? decoder.decode(EditMessageRequest.self, from: body),
            let refusal = refusal(of: req.content, channelID: target.channelId)
        {
            return MacDemoModeration.response(refusal)
        }

        if method == "PATCH" && suffix.isEmpty,
            let body, let req = try? decoder.decode(EditMessageRequest.self, from: body),
            let updated = updateMessage(
                id: messageID,
                {
                    $0.content = req.content
                    $0.editedAt = Timestamp(Date())
                })
        {
            return jsonResponse(200, updated)
        }

        if method == "DELETE" && suffix.isEmpty {
            _ = updateMessage(
                id: messageID,
                {
                    $0.deletedAt = Timestamp(Date())
                    $0.content = ""
                })
            return HTTPResponse(status: 204)
        }

        if method == "GET" && suffix == "thread" {
            return jsonResponse(200, replyPage(rootID: messageID, query: query))
        }

        if method == "GET" && suffix == "follow" {
            return jsonResponse(200, ThreadFollow(following: followedThreads.contains(messageID)))
        }

        if method == "PUT" && suffix == "follow" {
            if let body, let req = try? decoder.decode(SetThreadFollowRequest.self, from: body) {
                if req.following { followedThreads.insert(messageID) } else { followedThreads.remove(messageID) }
                return jsonResponse(200, ThreadFollow(following: req.following))
            }
            return jsonResponse(200, ThreadFollow(following: true))
        }

        if (method == "POST" || method == "DELETE") && suffix == "resolve" {
            let resolvedAt: Timestamp? = method == "POST" ? Timestamp(Date()) : nil
            let resolver: User? = method == "POST" ? currentMePublicUser() : nil
            if let updated = updateMessage(
                id: messageID,
                { msg in
                    if let current = msg.thread {
                        msg.thread = ThreadSummary(
                            githubWork: current.githubWork, knowledge: current.knowledge,
                            lastReplyAt: current.lastReplyAt, replyCount: current.replyCount,
                            resolvedAt: resolvedAt, resolvedBy: resolver)
                    }
                })
            {
                return jsonResponse(200, updated)
            }
        }

        if suffix.hasPrefix("reactions/"), let emoji = suffix.split(separator: "/").last?.removingPercentEncoding {
            let updated = updateMessage(id: messageID) { msg in
                if let idx = msg.reactions.firstIndex(where: { $0.emoji == emoji }) {
                    if method == "PUT" {
                        if !msg.reactions[idx].userIds.contains(meUser.id) {
                            msg.reactions[idx].userIds.append(meUser.id)
                        }
                    } else {
                        msg.reactions[idx].userIds.removeAll { $0 == meUser.id }
                        if msg.reactions[idx].userIds.isEmpty { msg.reactions.remove(at: idx) }
                    }
                } else if method == "PUT" {
                    msg.reactions.append(Reaction(emoji: emoji, userIds: [meUser.id]))
                }
            }
            return jsonResponse(200, ReactionsResponse(reactions: updated?.reactions ?? []))
        }

        if suffix == "saved" {
            if method == "PUT", let msg = findMessage(id: messageID) {
                nextSeq += 1
                savedItems.insert(
                    SavedItem(
                        id: MacDemoBackend.uuid(nextSeq), message: msg, savedAt: Timestamp(Date()),
                        state: .inProgress),
                    at: 0)
            } else if method == "DELETE" {
                savedItems.removeAll { $0.message.id == messageID }
            }
            return HTTPResponse(status: 204)
        }

        if suffix == "pin", let msg = findMessage(id: messageID) {
            if method == "PUT" {
                pinsByChannel[msg.channelId, default: []].insert(
                    PinnedMessage(message: msg, pinnedAt: Timestamp(Date()), pinnedBy: currentMePublicUser()), at: 0)
            } else if method == "DELETE" {
                pinsByChannel[msg.channelId]?.removeAll { $0.message.id == messageID }
            }
            return HTTPResponse(status: 204)
        }

        if suffix == "reminder", let msg = findMessage(id: messageID),
            let wsID = channels.first(where: { $0.id == msg.channelId })?.workspaceId
        {
            if method == "PUT", let body, let req = try? decoder.decode(SetMessageReminderRequest.self, from: body) {
                nextSeq += 1
                let reminder = MessageReminder(
                    createdAt: Timestamp(Date()), id: MacDemoBackend.uuid(nextSeq), message: msg,
                    remindAt: req.remindAt)
                remindersByWorkspace[wsID, default: []].removeAll { $0.message.id == messageID }
                remindersByWorkspace[wsID, default: []].append(reminder)
                return jsonResponse(200, reminder)
            }
            if method == "DELETE" {
                remindersByWorkspace[wsID]?.removeAll { $0.message.id == messageID }
                return HTTPResponse(status: 204)
            }
        }

        if method == "POST" && suffix == "link-preview",
            let body, let req = try? decoder.decode(WebLinkPreviewRequest.self, from: body),
            let url = URL(string: req.url)
        {
            let host = url.host(percentEncoded: false) ?? req.url
            let pathTitle = url.lastPathComponent
            let title =
                (pathTitle.isEmpty || pathTitle == "/")
                ? host
                : "\(host) — \(pathTitle.replacing("-", with: " ").capitalized)"
            let preview = WebLinkPreview(
                description: "Interactive link preview for \(req.url)",
                imageUrl: nil,
                title: title
            )
            return jsonResponse(200, preview)
        }

        return HTTPResponse(status: 204)
    }

    private static func attachmentMetadata(for fileName: String) -> (AttachmentKind, String) {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "png": return (.image, "image/png")
        case "jpg", "jpeg": return (.image, "image/jpeg")
        case "gif": return (.image, "image/gif")
        case "webp": return (.image, "image/webp")
        case "heic": return (.image, "image/heic")
        case "json": return (.file, "application/json")
        case "csv": return (.file, "text/csv")
        case "pdf": return (.file, "application/pdf")
        default: return (.file, "application/octet-stream")
        }
    }

    // MARK: - Projects Helpers

    private static func projectSummary(_ detail: ProjectDetail) -> Project {
        Project(
            archivedAt: detail.archivedAt, createdAt: detail.createdAt, createdBy: detail.createdBy,
            description: detail.description, dueOn: detail.dueOn, id: detail.id, key: detail.key,
            leadId: detail.leadId, name: detail.name, startsOn: detail.startsOn,
            templateName: detail.templateName, updatedAt: detail.updatedAt)
    }

    private func createProject(workspaceID: Uuid, req: CreateProjectRequest) -> ProjectDetail {
        nextSeq += 1
        let projectID = MacDemoBackend.uuid(nextSeq)
        let now = Timestamp(Date())
        let key = req.key ?? String(req.name.uppercased().prefix(3))
        let statuses = Self.defaultStatuses(seed: nextSeq * 10)
        let types = Self.defaultTypes(seed: nextSeq * 10 + 5)
        let detail = ProjectDetail(
            archivedAt: nil, createdAt: now, createdBy: meUser.id, description: "",
            dueOn: req.dueOn ?? nil, id: projectID,
            itemCounts: ProjectItemCounts(done: 0, finishedAt: nil, open: 0, total: 0),
            key: key, leadId: req.leadId ?? meUser.id, name: req.name, people: workspaceUsers(),
            startsOn: req.startsOn ?? nil, statuses: statuses, templateName: req.templateId.capitalized,
            types: types, updatedAt: now)
        projectsByWorkspace[workspaceID, default: []].insert(detail, at: 0)
        return detail
    }

    private func updateProject(workspaceID: Uuid, projectID: Uuid, req: UpdateProjectRequest) -> ProjectDetail? {
        guard var list = projectsByWorkspace[workspaceID],
            let idx = list.firstIndex(where: { $0.id == projectID })
        else { return nil }
        if let name = req.name { list[idx].name = name }
        if let description = req.description { list[idx].description = description }
        if let archived = req.archived { list[idx].archivedAt = archived ? Timestamp(Date()) : nil }
        if let startsOn = req.startsOn { list[idx].startsOn = startsOn }
        if let dueOn = req.dueOn { list[idx].dueOn = dueOn }
        list[idx].updatedAt = Timestamp(Date())
        projectsByWorkspace[workspaceID] = list
        return list[idx]
    }

    /// `PUT …/projects/:id/statuses`: the list sent is the project's statuses, in order; a status sent without an id is new.
    private func putStatuses(workspaceID: Uuid, projectID: Uuid, body: Data?) -> HTTPResponse {
        guard var list = projectsByWorkspace[workspaceID], let idx = list.firstIndex(where: { $0.id == projectID })
        else { return HTTPResponse(status: 404) }
        guard let body, let request = try? decoder.decode(PutProjectStatusesRequest.self, from: body) else {
            return HTTPResponse(status: 400)
        }
        let old = list[idx].statuses
        list[idx].statuses = request.statuses.enumerated().map { index, sent in
            let kept = sent.id.flatMap { id in old.first { $0.id == id } }
            if kept == nil { nextSeq += 1 }
            return ProjectStatus(
                category: sent.category,
                glyph: sent.glyph.map { StatusGlyph(rawValue: $0.rawValue) } ?? kept?.glyph ?? .dashed,
                id: kept?.id ?? MacDemoBackend.uuid(nextSeq), name: sent.name, position: index,
                tone: sent.tone.map { StatusTone(rawValue: $0.rawValue) } ?? kept?.tone ?? .neutral,
                wipLimit: sent.wipLimit,
                wipMode: sent.wipMode.map { WipMode(rawValue: $0.rawValue) } ?? .soft)
        }
        list[idx].updatedAt = Timestamp(Date())
        projectsByWorkspace[workspaceID] = list
        return jsonResponse(200, list[idx])
    }

    /// A move into a column held at a refusing limit is refused, as the server does (`WIP_LIMIT_REACHED`, D-396). Its cards
    /// are the status's items whose type holds no others.
    private func wipRefusal(workspaceID: Uuid, moving itemID: Uuid, into statusID: Uuid) -> HTTPResponse? {
        let items = workItemsByWorkspace[workspaceID] ?? []
        guard let item = items.first(where: { $0.id == itemID }), item.statusId != statusID, let pid = item.projectId
        else { return nil }
        return wipRefusal(workspaceID: workspaceID, projectID: pid, into: statusID)
    }

    /// A hard limit's refusal of one more card in `statusID`, moved there or made there, as the server gives it.
    private func wipRefusal(workspaceID: Uuid, projectID pid: Uuid, into statusID: Uuid) -> HTTPResponse? {
        let items = workItemsByWorkspace[workspaceID] ?? []
        guard let project = projectsByWorkspace[workspaceID]?.first(where: { $0.id == pid }),
            let status = project.statuses.first(where: { $0.id == statusID }),
            let limit = status.wipLimit, status.wipMode == .hard
        else { return nil }
        let containers = Set(project.types.filter(\.contains).map(\.id))
        let count = items.count { other in
            other.projectId == pid && other.statusId == statusID && !(other.typeId.map(containers.contains) ?? false)
        }
        guard count >= limit else { return nil }
        let body = Data(
            #"{"error":{"code":"WIP_LIMIT_REACHED","message":"This column is at its limit.","details":{"statusId":"\#(statusID.value)","limit":\#(limit),"count":\#(count)}}}"#
                .utf8)
        return HTTPResponse(status: 409, headers: ["content-type": "application/json"], body: body)
    }

    /// The `blocked` map of a page: the items in it that wait on work still open.
    private func blockedMap(workspaceID: Uuid, for items: [WorkItem]) -> [String: BlockedBy] {
        let open = Set((workItemsByWorkspace[workspaceID] ?? []).filter { $0.state == .`open` }.map(\.id))
        var map: [String: BlockedBy] = [:]
        for item in items {
            if let blocked = blockedByItem[item.id.value], open.contains(blocked.first.id) {
                map[item.id.value] = blocked
            }
        }
        return map
    }

    /// An instant the API sends in a query (`2026-12-19T09:00:00.000Z`), with or without its fraction of a second.
    private static func instant(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    private func filterWorkItems(workspaceID: Uuid, query: [String: String]) -> WorkItemPage {
        let all = workItemsByWorkspace[workspaceID] ?? []
        let filtered = all.filter { item in
            if let keyFilter = query["key"]?.uppercased(), !keyFilter.isEmpty {
                guard let number = item.number, let pid = item.projectId,
                    let pKey = projectsByWorkspace[workspaceID]?.first(where: { $0.id == pid })?.key
                else { return false }
                return "\(pKey.uppercased())-\(number)" == keyFilter
            }
            if let projectFilter = query["project"] {
                if projectFilter == "none" { return item.projectId == nil }
                return item.projectId?.value == projectFilter
            }
            return true
        }
        return WorkItemPage(
            blocked: blockedMap(workspaceID: workspaceID, for: filtered), data: filtered, nextCursor: nil)
    }

    private func createWorkItem(workspaceID: Uuid, req: CreateWorkItemRequest) -> WorkItem {
        nextSeq += 1
        nextWorkItemNumber += 1
        let now = Timestamp(Date())
        let project = req.projectId.flatMap { pid in projectsByWorkspace[workspaceID]?.first(where: { $0.id == pid }) }
        let defaultStatus = project?.statuses.first?.id
        let defaultType = project?.types.first?.id
        let item = WorkItem(
            assigneeId: req.assigneeId ?? nil,
            body: req.body ?? "",
            bodyFormat: .markdown,
            commentCount: 0,
            completedAt: nil,
            createdAt: now,
            createdBy: meUser.id,
            depth: 0,
            dueOn: req.dueOn ?? nil,
            estimateMinutes: nil,
            id: MacDemoBackend.uuid(nextSeq),
            number: req.projectId == nil ? nil : nextWorkItemNumber,
            parentId: req.parentId,
            priority: req.priority.map { WorkItemPriority(rawValue: $0.rawValue) } ?? .none,
            projectId: req.projectId,
            rank: "a0",
            remainingMinutes: nil,
            startsOn: nil,
            state: .`open`,
            statusId: req.statusId ?? defaultStatus,
            title: req.title,
            typeId: req.typeId ?? defaultType,
            updatedAt: now,
            updatedBy: meUser.id)
        workItemsByWorkspace[workspaceID, default: []].insert(item, at: 0)
        return item
    }

    private func updateWorkItem(workspaceID: Uuid, itemID: Uuid, req: UpdateWorkItemRequest) -> ChangedWorkItem? {
        guard var list = workItemsByWorkspace[workspaceID],
            let idx = list.firstIndex(where: { $0.id == itemID })
        else { return nil }
        let wasDone = list[idx].state == .done
        if let title = req.title { list[idx].title = title }
        if let body = req.body { list[idx].body = body }
        if let state = req.state { list[idx].state = WorkItemState(rawValue: state.rawValue) }
        if let status = req.status {
            list[idx].statusId = status
            let project = list[idx].projectId.flatMap { pid in
                projectsByWorkspace[workspaceID]?.first { $0.id == pid }
            }
            if let category = project?.statuses.first(where: { $0.id == status })?.category {
                list[idx].state = category
            }
        }
        if list[idx].state == .done && !wasDone { list[idx].completedAt = Timestamp(Date()) }
        if list[idx].state != .done { list[idx].completedAt = nil }
        if let priority = req.priority { list[idx].priority = WorkItemPriority(rawValue: priority.rawValue) }
        if let assignee = req.assigneeId { list[idx].assigneeId = assignee }
        if let startsOn = req.startsOn { list[idx].startsOn = startsOn }
        if let dueOn = req.dueOn { list[idx].dueOn = dueOn }
        if let estimate = req.estimateMinutes { list[idx].estimateMinutes = estimate }
        if let projectID = req.projectId { list[idx].projectId = projectID }
        list[idx].updatedAt = Timestamp(Date())
        workItemsByWorkspace[workspaceID] = list
        let item = list[idx]
        return ChangedWorkItem(
            assigneeId: item.assigneeId, body: item.body, bodyFormat: item.bodyFormat,
            commentCount: item.commentCount, completedAt: item.completedAt, createdAt: item.createdAt,
            createdBy: item.createdBy, depth: item.depth, dueOn: item.dueOn,
            estimateMinutes: item.estimateMinutes, id: item.id, number: item.number, parentId: item.parentId,
            previousUpdatedBy: meUser.id, priority: item.priority, projectId: item.projectId, rank: item.rank,
            remainingMinutes: item.remainingMinutes, startsOn: item.startsOn, state: item.state,
            statusId: item.statusId, title: item.title, typeId: item.typeId, updatedAt: item.updatedAt,
            updatedBy: item.updatedBy)
    }

    private func buildOverview(workspaceID: Uuid) -> ProjectOverview {
        let projects = (projectsByWorkspace[workspaceID] ?? []).filter { $0.archivedAt == nil }
        let items = workItemsByWorkspace[workspaceID] ?? []
        let zone = workspaceTimeZones[workspaceID] ?? profile.timeZone ?? TimeZone.current.identifier
        let today = ProjectDateKey.todayString(timeZoneIdentifier: zone)
        let rows: [OverviewRow] = projects.enumerated().map { idx, project in
            let pItems = items.filter { $0.projectId == project.id }
            let overdue = pItems.count { $0.state == .`open` && ($0.dueOn.map { $0 < today } ?? false) }
            let openCount = pItems.filter { $0.state == .`open` }.count
            let doneCount = pItems.filter { $0.state == .done }.count
            let health: OverviewHealth =
                switch idx % 3 {
                case 0: .onTrack
                case 1: .atRisk
                default: .late
                }
            return OverviewRow(
                cause: nil, containerItems: 0, date: project.dueOn, daysOver: health == .late ? 2 : nil,
                doneItems: doneCount, dueOn: project.dueOn, finishedAt: nil, health: health,
                leadId: project.leadId, name: project.name, openItems: openCount,
                overdueItems: overdue, projectId: project.id, reason: nil,
                stage: "Milestone 1", stageDueOn: project.dueOn, totalItems: pItems.count)
        }
        let myOpen = items.filter { $0.assigneeId == meUser.id && $0.state == .`open` }.count
        let noProject = items.filter { $0.projectId == nil && $0.state == .`open` }.count
        return ProjectOverview(
            myOpenCount: myOpen, noProjectCount: noProject, people: workspaceUsers(), rows: rows,
            takenKeys: projects.map(\.key))
    }

    private func buildDashboard(workspaceID: Uuid, query: [String: String]) -> ProjectDashboard {
        let zone = workspaceTimeZones[workspaceID] ?? profile.timeZone ?? TimeZone.current.identifier
        let today = query["today"] ?? ProjectDateKey.todayString(timeZoneIdentifier: zone)
        let projects = (projectsByWorkspace[workspaceID] ?? []).filter { $0.archivedAt == nil }
        let items = workItemsByWorkspace[workspaceID] ?? []
        let dashProjects = projects.map { proj -> DashboardProject in
            let pItems = items.filter { $0.projectId == proj.id }
            let openItems = pItems.filter { $0.state == .`open` }
            let todoCount = openItems.filter { $0.statusId == proj.statuses.first?.id }.count
            let reviewCount = openItems.filter { $0.statusId == proj.statuses.dropFirst(2).first?.id }.count
            let doingCount = max(0, openItems.count - todoCount - reviewCount)
            return DashboardProject(
                blocked: DashboardProject.Blocked(count: 0, first: nil),
                created: [DayCount(count: pItems.count, day: today)],
                due: [DayCount(count: openItems.filter { $0.dueOn == today }.count, day: today)],
                finished: [DayCount(count: pItems.filter { $0.state == .done }.count, day: today)],
                lateForStage: DashboardProject.LateForStage(count: 0, first: nil),
                next: openItems.first.map {
                    DashboardNextTask(
                        assigneeId: $0.assigneeId,
                        dueOn: $0.dueOn,
                        id: $0.id,
                        key: $0.number.map { "\(proj.key)-\($0)" } ?? proj.key,
                        title: $0.title)
                },
                noDue: openItems.filter { $0.dueOn == nil }.count,
                overdue: [],
                projectId: proj.id,
                stages: [],
                status: DashboardProject.Status(doing: doingCount, review: reviewCount, todo: todoCount),
                templateId: "software",
                templateName: proj.templateName)
        }
        return ProjectDashboard(
            people: workspaceUsers(),
            projects: dashProjects,
            today: today,
            window: ProjectDashboard.Window(dueTo: today, from: today, since: today),
            zone: zone)
    }

    // MARK: - Chat Helpers

    private func store(
        id: Uuid, channelID: Uuid, content: String, parentID: Uuid?, attachmentIDs: [Uuid]
    ) -> Message {
        let now = Timestamp(Date())
        let attachments = attachmentIDs.compactMap { aid -> Attachment? in
            guard let data = uploadedBlobs[aid] else { return nil }
            return Attachment(
                fileName: "image-\(aid.value.prefix(4)).png", height: nil, id: aid, kind: .image,
                mimeType: "image/png", sizeBytes: data.count, width: nil)
        }
        let created = Message(
            attachments: attachments, channelId: channelID, content: content, createdAt: now, deletedAt: nil,
            editedAt: nil, githubEvent: nil, id: id, mentions: [], parentId: parentID, reactions: [],
            sender: currentMePublicUser(), thread: nil)
        if let parentID {
            threadReplies[parentID, default: []].append(created)
            _ = updateMessage(id: parentID) { root in
                let prev = root.thread
                root.thread = ThreadSummary(
                    githubWork: prev?.githubWork, knowledge: prev?.knowledge, lastReplyAt: now,
                    replyCount: (prev?.replyCount ?? 0) + 1, resolvedAt: prev?.resolvedAt,
                    resolvedBy: prev?.resolvedBy)
            }
        } else {
            messagesByChannel[channelID, default: []].append(created)
        }
        return created
    }

    private func rootPage(channelID: Uuid, query: [String: String]) -> MessagePage {
        let roots = (messagesByChannel[channelID] ?? []).map(moderation.asRead).sorted { $0.createdAt < $1.createdAt }
        let limit = ContractConstants.pageLimit.default
        let page = Array(roots.suffix(limit))
        return MessagePage(data: page.reversed(), nextCursor: nil)
    }

    private func replyPage(rootID: Uuid, query: [String: String]) -> MessagePage {
        let replies = (threadReplies[rootID] ?? []).map(moderation.asRead).sorted { $0.createdAt < $1.createdAt }
        return MessagePage(data: replies, nextCursor: nil)
    }

    private func searchPage(workspaceID: Uuid, query: [String: String]) -> SearchPage {
        let needle = (query["q"] ?? "").lowercased()
        let wsIDs = Set(channels.filter { $0.workspaceId == workspaceID }.map(\.id))
        let pool = wsIDs.flatMap { messagesByChannel[$0] ?? [] }
        let hits = pool.filter { msg in
            msg.deletedAt == nil && !moderation.isBlocked(msg.sender)
                && (needle.isEmpty || msg.content.lowercased().contains(needle))
        }.sorted { $0.createdAt > $1.createdAt }
        return SearchPage(data: hits, nextCursor: nil)
    }

    private func currentMePublicUser() -> User {
        User(avatarUrl: nil, displayName: meUser.displayName, id: meUser.id, username: meUser.username)
    }

    private func workspaceUsers() -> [User] {
        [currentMePublicUser(), adaUser, denizUser, mertUser, keremUser]
    }

    private func currentMeResponse() -> MeResponse {
        let joined = Timestamp(Date().addingTimeInterval(-86400 * 90))
        let memberships = workspaces.map { pair in
            Membership(
                deepWorkUntil: deepWorkByWorkspace[pair.workspace.id], joinedAt: joined,
                modules: [.chat, .projects], role: pair.role, workspace: pair.workspace)
        }
        return MeResponse(
            awayChosen: false, isServerAdmin: true, mayCreateWorkspace: true,
            memberships: memberships, modules: [.chat, .projects], mustEnrolTwoFactor: false,
            nameFromGitHub: false, profile: profile, scheduledDeletions: [], user: meUser)
    }

    private func findMessage(id: Uuid) -> Message? {
        for list in messagesByChannel.values {
            if let found = list.first(where: { $0.id == id }) { return found }
        }
        for list in threadReplies.values {
            if let found = list.first(where: { $0.id == id }) { return found }
        }
        return nil
    }

    @discardableResult
    private func updateMessage(id: Uuid, _ mutate: (inout Message) -> Void) -> Message? {
        for (channelID, list) in messagesByChannel {
            if let idx = list.firstIndex(where: { $0.id == id }) {
                var copy = list[idx]
                mutate(&copy)
                messagesByChannel[channelID]?[idx] = copy
                return copy
            }
        }
        for (parentID, replies) in threadReplies {
            if let idx = replies.firstIndex(where: { $0.id == id }) {
                var copy = replies[idx]
                mutate(&copy)
                threadReplies[parentID]?[idx] = copy
                return copy
            }
        }
        return nil
    }

    private func jsonResponse<T: Encodable>(_ status: Int, _ value: T) -> HTTPResponse {
        guard let data = try? encoder.encode(value) else { return HTTPResponse(status: 500) }
        return HTTPResponse(status: status, headers: ["content-type": "application/json"], body: data)
    }

    private static func uuid(_ number: Int) -> Uuid {
        let suffix = String(format: "%012d", max(0, number))
        return Uuid("019b0000-0000-7000-8000-\(suffix)") ?? Uuid(UUID())
    }

    private static func defaultStatuses(seed: Int) -> [ProjectStatus] {
        [
            ProjectStatus(
                category: .`open`, glyph: .dashed, id: uuid(seed + 1), name: "Backlog", position: 0, tone: .neutral,
                wipLimit: nil, wipMode: .soft),
            ProjectStatus(
                category: .`open`, glyph: .half, id: uuid(seed + 2), name: "In Progress", position: 1, tone: .blue,
                wipLimit: 3, wipMode: .soft),
            ProjectStatus(
                category: .`open`, glyph: .threeQuarters, id: uuid(seed + 3), name: "Review", position: 2, tone: .teal,
                wipLimit: 2, wipMode: .hard),
            ProjectStatus(
                category: .done, glyph: .check, id: uuid(seed + 4), name: "Done", position: 3, tone: .green,
                wipLimit: nil, wipMode: .soft),
        ]
    }

    private static func defaultTypes(seed: Int) -> [ProjectType] {
        [
            ProjectType(contains: false, glyph: .task, id: uuid(seed + 1), name: "Task", position: 0),
            ProjectType(contains: false, glyph: .bug, id: uuid(seed + 2), name: "Bug", position: 1),
            ProjectType(contains: true, glyph: .epic, id: uuid(seed + 3), name: "Milestone", position: 2),
        ]
    }

    private static func renderDemoHeroPNG() -> Data {
        let size = NSSize(width: 720, height: 380)
        let image = NSImage(size: size)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        let startColor = NSColor(Brand.navSelected)
        let midColor = NSColor(Brand.accent)
        let endColor = NSColor(Logo.tipEnd)
        if let gradient = NSGradient(colors: [startColor, midColor, endColor]) {
            gradient.draw(in: rect, angle: 35)
        }
        NSColor.white.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: rect.insetBy(dx: 28, dy: 28), xRadius: 24, yRadius: 24).fill()
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 34, weight: .bold),
            .foregroundColor: NSColor.white,
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 18, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.85),
        ]
        NSString(string: "Purlay for macOS").draw(at: NSPoint(x: 56, y: 190), withAttributes: titleAttrs)
        NSString(string: "Liquid Glass · Chat & Projects").draw(at: NSPoint(x: 56, y: 148), withAttributes: subAttrs)
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
            let png = rep.representation(using: .png, properties: [:])
        else { return Data() }
        return png
    }

    // MARK: - Seed Data

    private struct Seed {
        let channels: [Channel]
        let messagesByChannel: [Uuid: [Message]]
        let threadReplies: [Uuid: [Message]]
        let notifications: [PurlayContract.Notification]
        let inboxUpdates: [Uuid: [InboxEntry]]
        let savedItems: [SavedItem]
        let pinsByChannel: [Uuid: [PinnedMessage]]
        let bookmarksByChannel: [Uuid: [ChannelBookmark]]
        let remindersByWorkspace: [Uuid: [MessageReminder]]
        let scheduledByWorkspace: [Uuid: [ScheduledMessage]]
        let projectsByWorkspace: [Uuid: [ProjectDetail]]
        let workItemsByWorkspace: [Uuid: [WorkItem]]
        let myWorkPlacements: [Uuid: [String: MyWorkPlacement]]
        let blocked: [String: BlockedBy]
    }

    private static func makeSeed(
        coreID: Uuid, studioID: Uuid,
        me: User, ada: User, deniz: User, mert: User,
        heroAttachmentID: Uuid, heroByteCount: Int
    ) -> Seed {
        let now = Date()
        func t(_ minutesAgo: Double) -> Timestamp { Timestamp(now.addingTimeInterval(-minutesAgo * 60)) }
        let todayKey = ProjectDateKey.todayString(timeZoneIdentifier: "Europe/Istanbul")
        let nextWeekKey = ProjectDateKey.todayString(
            timeZoneIdentifier: "Europe/Istanbul",
            now: now.addingTimeInterval(86400 * 5))
        let overdueKey = ProjectDateKey.todayString(
            timeZoneIdentifier: "Europe/Istanbul",
            now: now.addingTimeInterval(-86400 * 2))

        // Channels
        let engID = uuid(101)
        let designSysID = uuid(102)
        let launchesID = uuid(103)
        let randomID = uuid(104)
        let dmAdaID = uuid(105)
        let dmDenizID = uuid(106)
        let studioCritiqueID = uuid(107)
        let studioDmID = uuid(108)

        let engMsg1 = uuid(301)
        let engMsg2 = uuid(302)
        let engMsg3 = uuid(303)
        let dsMsg1 = uuid(310)
        let dsMsg2 = uuid(311)
        let launchMsg1 = uuid(320)
        let randMsg1 = uuid(330)
        let dmAdaMsg1 = uuid(340)
        let dmDenizMsg1 = uuid(341)
        let studioMsg1 = uuid(350)
        let studioDmMsg1 = uuid(351)

        let channels = [
            Channel(
                codeRepository: "purlay/purlay-apple", id: engID, incident: nil, lastMessageAt: t(4),
                memberCount: 4, name: "engineering", notificationLevel: .all, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: engMsg1, unreadCount: 2, unreadMentionCount: 1),
                topic: "macOS 26 redesign, Swift 6 concurrency & sync engine", type: .`public`,
                workspaceId: coreID),
            Channel(
                codeRepository: "purlay/purlay-design", id: designSysID, incident: nil, lastMessageAt: t(14),
                memberCount: 4, name: "design-system", notificationLevel: .all, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: dsMsg2, unreadCount: 0, unreadMentionCount: 0),
                topic: "Tokens v6, Liquid Glass surfaces & typography", type: .`public`, workspaceId: coreID),
            Channel(
                codeRepository: nil, id: launchesID, incident: nil, lastMessageAt: t(32),
                memberCount: 4, name: "launches", notificationLevel: .all, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: launchMsg1, unreadCount: 0, unreadMentionCount: 0),
                topic: "Release readiness & milestone sign-offs", type: .`public`, workspaceId: coreID),
            Channel(
                codeRepository: nil, id: randomID, incident: nil, lastMessageAt: t(95),
                memberCount: 4, name: "random", notificationLevel: .mentions, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: randMsg1, unreadCount: 0, unreadMentionCount: 0),
                topic: "Coffee, desk setups & Friday demos", type: .`public`, workspaceId: coreID),
            Channel(
                codeRepository: nil, id: dmAdaID, incident: nil, lastMessageAt: t(8),
                memberCount: 2, name: nil, notificationLevel: .all, onlyAdminsPost: false, peer: ada,
                peers: [ada], sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: nil, unreadCount: 1, unreadMentionCount: 1),
                topic: nil, type: .directMessage, workspaceId: coreID),
            Channel(
                codeRepository: nil, id: dmDenizID, incident: nil, lastMessageAt: t(44),
                memberCount: 2, name: nil, notificationLevel: .all, onlyAdminsPost: false, peer: deniz,
                peers: [deniz], sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: dmDenizMsg1, unreadCount: 0, unreadMentionCount: 0),
                topic: nil, type: .directMessage, workspaceId: coreID),
            Channel(
                codeRepository: nil, id: studioCritiqueID, incident: nil, lastMessageAt: t(20),
                memberCount: 3, name: "design-critique", notificationLevel: .all, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: studioMsg1, unreadCount: 0, unreadMentionCount: 0),
                topic: "Weekly typography & motion critiques", type: .`public`, workspaceId: studioID),
            Channel(
                codeRepository: nil, id: studioDmID, incident: nil, lastMessageAt: t(50),
                memberCount: 2, name: nil, notificationLevel: .all, onlyAdminsPost: false, peer: deniz,
                peers: [deniz], sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: studioDmMsg1, unreadCount: 0, unreadMentionCount: 0),
                topic: nil, type: .directMessage, workspaceId: studioID),
        ]

        let codeSnippet = """
            ```swift
            struct WorkItemInspectorContainer<Content: View>: View {
                let model: AppModel
                let item: WorkItem
                let onClose: () -> Void
                @ViewBuilder let content: () -> Content
            }
            ```
            """

        let mEng1 = Message(
            attachments: [], channelId: engID,
            content:
                "Started wiring `FeatureProjects` into `RootView` and `MainView` — see PRJ-101 for the inspector container spec.\n\n\(codeSnippet)",
            createdAt: t(22), deletedAt: nil, editedAt: nil, githubEvent: nil, id: engMsg1, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "🚀", userIds: [ada.id, me.id])], sender: ada,
            thread: ThreadSummary(
                githubWork: nil, knowledge: nil, lastReplyAt: t(12), replyCount: 2, resolvedAt: nil,
                resolvedBy: nil))

        let mEng2 = Message(
            attachments: [
                Attachment(
                    fileName: "purlay-macos-hero.png", height: 380, id: heroAttachmentID, kind: .image,
                    mimeType: "image/png", sizeBytes: heroByteCount, width: 720)
            ],
            channelId: engID,
            content:
                "Updated the composer dock and floating action bar with `Shadows.shadowRaised` — tracks cleanly against DES-12.",
            createdAt: t(10), deletedAt: nil, editedAt: nil, githubEvent: nil, id: engMsg2, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "✨", userIds: [deniz.id, me.id])], sender: deniz,
            thread: nil)

        let mEng3 = Message(
            attachments: [], channelId: engID,
            content: "@dogancan could you verify PRJ-104 before we tag the nightly Mac build?",
            createdAt: t(4), deletedAt: nil, editedAt: nil, githubEvent: nil, id: engMsg3, mentions: [me.id],
            parentId: nil, reactions: [Reaction(emoji: "👀", userIds: [ada.id])], sender: mert, thread: nil)

        let mEngReply1 = Message(
            attachments: [], channelId: engID,
            content: "Verified Escape handling and inspector width (340–420pt) — feels snappy!",
            createdAt: t(16), deletedAt: nil, editedAt: nil, githubEvent: nil, id: uuid(401), mentions: [],
            parentId: engMsg1, reactions: [], sender: me, thread: nil)

        let mEngReply2 = Message(
            attachments: [], channelId: engID,
            content: "Confirmed PRJ-101 also opens directly from clickable reference chips in chat.",
            createdAt: t(12), deletedAt: nil, editedAt: nil, githubEvent: nil, id: uuid(402), mentions: [],
            parentId: engMsg1, reactions: [Reaction(emoji: "✅", userIds: [me.id])], sender: ada, thread: nil)

        let mDs1 = Message(
            attachments: [], channelId: designSysID,
            content: "Published DES-12 with the new `Brand.workPage`, `PurlaySegmentedPill`, and multi-layer shadows.",
            createdAt: t(40), deletedAt: nil, editedAt: nil, githubEvent: nil, id: dsMsg1, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "🎨", userIds: [me.id, ada.id])], sender: deniz,
            thread: nil)

        let mDs2 = Message(
            attachments: [], channelId: designSysID,
            content:
                "All contrast ratios in `NativePalette` and `Brand.navRail` are verified >= 4.5:1 across light and dark.",
            createdAt: t(14), deletedAt: nil, editedAt: nil, githubEvent: nil, id: dsMsg2, mentions: [],
            parentId: nil, reactions: [], sender: me, thread: nil)

        let mLaunch1 = Message(
            attachments: [], channelId: launchesID,
            content: "Milestone IOS-105 and PRJ-101 are both on track for Friday's internal Dogfooding release.",
            createdAt: t(32), deletedAt: nil, editedAt: nil, githubEvent: nil, id: launchMsg1, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "🎉", userIds: [ada.id, deniz.id, mert.id])], sender: ada,
            thread: nil)

        let mRand1 = Message(
            attachments: [], channelId: randomID,
            content: "Studio Display + dark mode Purlay looks crisp today.",
            createdAt: t(95), deletedAt: nil, editedAt: nil, githubEvent: nil, id: randMsg1, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "☕", userIds: [deniz.id])], sender: mert, thread: nil)

        let mDmAda = Message(
            attachments: [], channelId: dmAdaID,
            content: "Hey! Left a review note on PRJ-104 regarding timezone sync in Settings.",
            createdAt: t(8), deletedAt: nil, editedAt: nil, githubEvent: nil, id: dmAdaMsg1, mentions: [],
            parentId: nil, reactions: [], sender: ada, thread: nil)

        let mDmDeniz = Message(
            attachments: [], channelId: dmDenizID,
            content: "Can you check the sidebar segmented mode switcher when you have a minute?",
            createdAt: t(44), deletedAt: nil, editedAt: nil, githubEvent: nil, id: dmDenizMsg1, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "👍", userIds: [me.id])], sender: deniz, thread: nil)

        let mStudio1 = Message(
            attachments: [], channelId: studioCritiqueID,
            content: "Reviewed DES-12 and DES-14 — the pill switcher and floating composer shadow feel balanced.",
            createdAt: t(20), deletedAt: nil, editedAt: nil, githubEvent: nil, id: studioMsg1, mentions: [],
            parentId: nil, reactions: [Reaction(emoji: "❤️", userIds: [me.id])], sender: deniz, thread: nil)

        let mStudioDm = Message(
            attachments: [], channelId: studioDmID,
            content: "Uploading the updated macOS icon grid shortly.",
            createdAt: t(50), deletedAt: nil, editedAt: nil, githubEvent: nil, id: studioDmMsg1, mentions: [],
            parentId: nil, reactions: [], sender: deniz, thread: nil)

        let messagesByChannel: [Uuid: [Message]] = [
            engID: [mEng1, mEng2, mEng3],
            designSysID: [mDs1, mDs2],
            launchesID: [mLaunch1],
            randomID: [mRand1],
            dmAdaID: [mDmAda],
            dmDenizID: [mDmDeniz],
            studioCritiqueID: [mStudio1],
            studioDmID: [mStudioDm],
        ]
        let threadReplies: [Uuid: [Message]] = [engMsg1: [mEngReply1, mEngReply2]]

        // Projects (3 active + 1 archived in Core; 1 active in Studio)
        let prjID = uuid(601)
        let iosID = uuid(602)
        let desID = uuid(603)
        let legID = uuid(604)
        let studioProjID = uuid(605)

        let prjStatuses = defaultStatuses(seed: 6100)
        let iosStatuses = defaultStatuses(seed: 6200)
        let desStatuses = defaultStatuses(seed: 6300)
        let legStatuses = defaultStatuses(seed: 6400)
        let studioStatuses = defaultStatuses(seed: 6500)

        let prjTypes = defaultTypes(seed: 6150)
        let iosTypes = defaultTypes(seed: 6250)
        let desTypes = defaultTypes(seed: 6350)
        let legTypes = defaultTypes(seed: 6450)
        let studioTypes = defaultTypes(seed: 6550)

        let people = [me, ada, deniz, mert]
        let projectsCore: [ProjectDetail] = [
            ProjectDetail(
                archivedAt: nil, createdAt: t(20_000), createdBy: me.id,
                description: "Core macOS & engine architecture, sync reliability, and workspace timezone support.",
                dueOn: nextWeekKey, id: prjID,
                itemCounts: ProjectItemCounts(done: 1, finishedAt: nil, open: 8, total: 9),
                key: "PRJ", leadId: me.id, name: "Core Platform", people: people, startsOn: overdueKey,
                statuses: prjStatuses, templateName: "Software Delivery", types: prjTypes, updatedAt: t(5)),
            ProjectDetail(
                archivedAt: nil, createdAt: t(18_000), createdBy: ada.id,
                description: "Shared FeatureProjects & FeatureChat experience across iOS, iPadOS, and macOS.",
                dueOn: nextWeekKey, id: iosID,
                itemCounts: ProjectItemCounts(done: 1, finishedAt: nil, open: 3, total: 4),
                key: "IOS", leadId: ada.id, name: "Apple Apps 2.0", people: people, startsOn: overdueKey,
                statuses: iosStatuses, templateName: "Product Launch", types: iosTypes, updatedAt: t(15)),
            ProjectDetail(
                archivedAt: nil, createdAt: t(15_000), createdBy: deniz.id,
                description: "Liquid Glass surfaces, multi-layer token shadows, and typography scale.",
                dueOn: todayKey, id: desID,
                itemCounts: ProjectItemCounts(done: 1, finishedAt: nil, open: 2, total: 3),
                key: "DES", leadId: deniz.id, name: "Liquid Glass Design", people: people, startsOn: overdueKey,
                statuses: desStatuses, templateName: "Product Launch", types: desTypes, updatedAt: t(25)),
            ProjectDetail(
                archivedAt: t(1000), createdAt: t(60_000), createdBy: mert.id,
                description: "Completed migration from legacy Issues module to Projects.",
                dueOn: overdueKey, id: legID,
                itemCounts: ProjectItemCounts(done: 2, finishedAt: t(1000), open: 0, total: 2),
                key: "LEG", leadId: mert.id, name: "Legacy Migration", people: people, startsOn: nil,
                statuses: legStatuses, templateName: "Operations", types: legTypes, updatedAt: t(1000)),
        ]

        let projectsStudio: [ProjectDetail] = [
            ProjectDetail(
                archivedAt: nil, createdAt: t(12_000), createdBy: deniz.id,
                description: "Brand identity, motion curves, and desktop visual polish.",
                dueOn: nextWeekKey, id: studioProjID,
                itemCounts: ProjectItemCounts(done: 0, finishedAt: nil, open: 2, total: 2),
                key: "DES", leadId: deniz.id, name: "Design Language v6", people: [me, deniz],
                startsOn: overdueKey, statuses: studioStatuses, templateName: "Product Launch",
                types: studioTypes, updatedAt: t(20))
        ]

        // Days over this week and the next, so the Timeline has bars, a milestone and an assumed start to show.
        func dayKey(_ days: Double) -> String {
            ProjectDateKey.todayString(timeZoneIdentifier: "Europe/Istanbul", now: now.addingTimeInterval(86400 * days))
        }
        func makeItem(
            _ seq: Int, number: Int?, projectID: Uuid?, statuses: [ProjectStatus], statusIndex: Int,
            types: [ProjectType], typeIndex: Int, title: String, body: String, assignee: Uuid?,
            priority: WorkItemPriority, dueOn: String?, state: WorkItemState = .`open`,
            startsOn: String? = nil, estimateMinutes: Int? = 90, finishedDaysAgo: Double = 0
        ) -> WorkItem {
            WorkItem(
                assigneeId: assignee, body: body, bodyFormat: .markdown, commentCount: 0,
                completedAt: state == .done ? t(60 * 24 * finishedDaysAgo + 60) : nil, createdAt: t(Double(seq)),
                createdBy: me.id,
                depth: 0, dueOn: dueOn, estimateMinutes: estimateMinutes, id: uuid(seq), number: number,
                parentId: nil,
                priority: priority, projectId: projectID, rank: "a\(seq)", remainingMinutes: nil,
                startsOn: startsOn, state: state,
                statusId: statuses.indices.contains(statusIndex) ? statuses[statusIndex].id : nil,
                title: title, typeId: types.indices.contains(typeIndex) ? types[typeIndex].id : nil,
                updatedAt: t(Double(seq) / 2), updatedBy: me.id)
        }

        let prj101 = makeItem(
            701, number: 101, projectID: prjID, statuses: prjStatuses, statusIndex: 1, types: prjTypes, typeIndex: 0,
            title: "Wire FeatureProjects inspector drawer in MainView",
            body: "Inject `WorkItemDetailView` via `@ViewBuilder` slot and open on `PRJ-101` chip click.",
            assignee: me.id, priority: .urgent, dueOn: todayKey, startsOn: overdueKey)
        let prj102 = makeItem(
            702, number: 102, projectID: prjID, statuses: prjStatuses, statusIndex: 2, types: prjTypes, typeIndex: 0,
            title: "Verify WebSocket replay cursor recovery after sleep",
            body: "Ensure macOS wake events re-subscribe without duplicate frames.",
            assignee: ada.id, priority: .high, dueOn: todayKey)
        let prj103 = makeItem(
            703, number: 103, projectID: prjID, statuses: prjStatuses, statusIndex: 2, types: prjTypes, typeIndex: 1,
            title: "Fix sidebar badge alignment at compact scale",
            body: "Use `PurlayBadge` with tabular digits across Chat & Projects rows.",
            assignee: me.id, priority: .medium, dueOn: nextWeekKey, estimateMinutes: 960)
        let prj104 = makeItem(
            704, number: 104, projectID: prjID, statuses: prjStatuses, statusIndex: 1, types: prjTypes, typeIndex: 0,
            title: "Add Workspace Time Zone picker in Settings",
            body: "Call `model.setWorkspaceTimeZone(...)` and reload ProjectDashboard immediately.",
            assignee: me.id, priority: .high, dueOn: overdueKey, estimateMinutes: nil)
        let prj105 = makeItem(
            705, number: 105, projectID: prjID, statuses: prjStatuses, statusIndex: 3, types: prjTypes, typeIndex: 2,
            title: "Replace legacy IssuesViews with FeatureProjects",
            body: "Completed full removal of `IssuesViews.swift`.",
            assignee: mert.id, priority: .medium, dueOn: overdueKey, state: .done, startsOn: dayKey(-6))
        let prj106 = makeItem(
            717, number: 106, projectID: prjID, statuses: prjStatuses, statusIndex: 1, types: prjTypes, typeIndex: 0,
            title: "Profile realtime replay on a cold start",
            body: "Measure the first frame after a long sleep.",
            assignee: ada.id, priority: .medium, dueOn: dayKey(11), startsOn: dayKey(4), estimateMinutes: 1200)
        let prj107 = makeItem(
            718, number: 107, projectID: prjID, statuses: prjStatuses, statusIndex: 0, types: prjTypes, typeIndex: 0,
            title: "Draft the 2.1 release checklist",
            body: "Start once the beta is out; the end is not set yet.",
            assignee: me.id, priority: .low, dueOn: nil, startsOn: dayKey(2))
        let prj108 = makeItem(
            719, number: 108, projectID: prjID, statuses: prjStatuses, statusIndex: 0, types: prjTypes, typeIndex: 1,
            title: "Decide on crash reporter retention",
            body: "No dates yet: waiting on the privacy review.",
            assignee: nil, priority: .low, dueOn: nil, estimateMinutes: nil)
        let prj109 = makeItem(
            720, number: 109, projectID: prjID, statuses: prjStatuses, statusIndex: 0, types: prjTypes, typeIndex: 0,
            title: "Collect icon variants for the dock menu",
            body: "No dates yet.",
            assignee: deniz.id, priority: .none, dueOn: nil)

        // Two finished this week, so Done Lately has a list.
        let prj110 = makeItem(
            721, number: 110, projectID: prjID, statuses: prjStatuses, statusIndex: 3, types: prjTypes, typeIndex: 0,
            title: "Sign the notarization profile", body: "Renewed for the next year.",
            assignee: me.id, priority: .medium, dueOn: dayKey(-1), state: .done, finishedDaysAgo: 1)
        let prj111 = makeItem(
            722, number: 111, projectID: prjID, statuses: prjStatuses, statusIndex: 3, types: prjTypes, typeIndex: 1,
            title: "Fix the menu bar icon in Dark Mode", body: "The template image was not marked as one.",
            assignee: me.id, priority: .high, dueOn: dayKey(-4), state: .done, finishedDaysAgo: 4)
        // Eight on one day, more than a month's cell shows, so the Calendar says "+n more".
        let busyDay: [(String, Uuid?)] = [
            ("Localize the onboarding screens", me.id), ("Review the widget gallery copy", ada.id),
            ("Check VoiceOver order in the inspector", me.id), ("Trim the dock icon asset", mert.id),
            ("Test the share extension", deniz.id), ("Record the release demo video", me.id),
            ("Proofread the Turkish App Store text", ada.id), ("Confirm the phased release plan", nil),
        ]
        let busyItems = busyDay.enumerated().map { index, entry in
            makeItem(
                730 + index, number: 112 + index, projectID: prjID, statuses: prjStatuses, statusIndex: 0,
                types: prjTypes, typeIndex: 0, title: entry.0, body: "", assignee: entry.1, priority: .medium,
                dueOn: dayKey(2), estimateMinutes: 60)
        }

        let ios105 = makeItem(
            706, number: 105, projectID: iosID, statuses: iosStatuses, statusIndex: 1, types: iosTypes, typeIndex: 2,
            title: "Ship unified PurlaySegmentedPill mode switcher",
            body: "Allows switching between Chat and Projects smoothly in the left rail.",
            assignee: me.id, priority: .high, dueOn: todayKey)
        let ios106 = makeItem(
            707, number: 106, projectID: iosID, statuses: iosStatuses, statusIndex: 2, types: iosTypes, typeIndex: 0,
            title: "Audit strict Swift 6 concurrency across Mac UI",
            body: "Zero warnings with `-warnings-as-errors`.",
            assignee: ada.id, priority: .medium, dueOn: nextWeekKey)
        let ios107 = makeItem(
            708, number: 107, projectID: iosID, statuses: iosStatuses, statusIndex: 0, types: iosTypes, typeIndex: 0,
            title: "Support keyboard shortcut ⌥⌘P to jump to Projects",
            body: "Added to Go menu and Shortcuts sheet.",
            assignee: mert.id, priority: .low, dueOn: nil)
        let ios108 = makeItem(
            709, number: 108, projectID: iosID, statuses: iosStatuses, statusIndex: 3, types: iosTypes, typeIndex: 0,
            title: "Unify PurlayWords localization across Apple targets",
            body: "Zero duplicate keys between PurlayWords and macOS catalogue.",
            assignee: ada.id, priority: .medium, dueOn: overdueKey, state: .done)

        let des12 = makeItem(
            710, number: 12, projectID: desID, statuses: desStatuses, statusIndex: 1, types: desTypes, typeIndex: 0,
            title: "Apply multi-layer TokenShadow & Brand tokens on macOS",
            body: "Update `TokenBinding` and `Appearance` for v6 card and raised shadows.",
            assignee: deniz.id, priority: .urgent, dueOn: todayKey)
        let des13 = makeItem(
            711, number: 13, projectID: desID, statuses: desStatuses, statusIndex: 2, types: desTypes, typeIndex: 0,
            title: "Refine floating ChannelHeaderBanner glass treatment",
            body: "Include topic subtitle, member pill, and quick search/pins/details actions.",
            assignee: me.id, priority: .high, dueOn: nextWeekKey)
        let des14 = makeItem(
            712, number: 14, projectID: desID, statuses: desStatuses, statusIndex: 3, types: desTypes, typeIndex: 1,
            title: "Fix light-mode hover contrast on conversation rows",
            body: "Verify >= 1.02 contrast on white canvas.",
            assignee: deniz.id, priority: .low, dueOn: overdueKey, state: .done)

        let triage1 = makeItem(
            713, number: nil, projectID: nil, statuses: [], statusIndex: 0, types: [], typeIndex: 0,
            title: "Review customer feedback on Focus Mode shortcut",
            body: "Decide whether to keep `⇧⌘D` or expose custom binding.",
            assignee: me.id, priority: .medium, dueOn: nextWeekKey)
        let triage2 = makeItem(
            714, number: nil, projectID: nil, statuses: [], statusIndex: 0, types: [], typeIndex: 0,
            title: "Check notarization ticket timing in CI",
            body: "Unassigned triage task without a project.",
            assignee: nil, priority: .low, dueOn: nil)

        let studioItem1 = makeItem(
            715, number: 12, projectID: studioProjID, statuses: studioStatuses, statusIndex: 1,
            types: studioTypes, typeIndex: 0,
            title: "Polish macOS sidebar rail contrast tokens",
            body: "Ensure navHover and navSelected read clearly over translucent glass.",
            assignee: me.id, priority: .high, dueOn: todayKey)
        let studioItem2 = makeItem(
            716, number: 14, projectID: studioProjID, statuses: studioStatuses, statusIndex: 0,
            types: studioTypes, typeIndex: 0,
            title: "Prepare App Store macOS screenshots",
            body: "Capture both Chat and Projects split views.",
            assignee: deniz.id, priority: .medium, dueOn: nextWeekKey)

        let coreItems =
            [
                prj101, prj102, prj103, prj104, prj105, prj106, prj107, prj108, prj109, prj110, prj111,
                ios105, ios106, ios107, ios108,
                des12, des13, des14,
                triage1, triage2,
            ] + busyItems
        let prjItems = coreItems.filter { $0.projectId == prjID }
        let countedCore = projectsCore.map { detail -> ProjectDetail in
            guard detail.id == prjID else { return detail }
            var counted = detail
            counted.itemCounts = ProjectItemCounts(
                done: prjItems.count { $0.state == .done }, finishedAt: nil,
                open: prjItems.count { $0.state == .`open` }, total: prjItems.count)
            return counted
        }

        let corePlacements: [String: MyWorkPlacement] = [
            prj101.id.value: MyWorkPlacement(rank: "a0", section: .today, updatedAt: t(10)),
            prj104.id.value: MyWorkPlacement(rank: "a1", section: .today, updatedAt: t(9)),
            ios105.id.value: MyWorkPlacement(rank: "a0", section: .nextWeek, updatedAt: t(8)),
            des13.id.value: MyWorkPlacement(rank: "a1", section: .nextWeek, updatedAt: t(7)),
            prj103.id.value: MyWorkPlacement(rank: "a0", section: .later, updatedAt: t(6)),
        ]

        let studioPlacements: [String: MyWorkPlacement] = [
            studioItem1.id.value: MyWorkPlacement(rank: "a0", section: .today, updatedAt: t(5))
        ]

        let notifications = [
            PurlayContract.Notification(
                channelId: engID, createdAt: t(4), id: uuid(901), message: mEng3,
                readAt: nil, thread: nil, type: .mention),
            PurlayContract.Notification(
                channelId: dmAdaID, createdAt: t(8), id: uuid(902), message: mDmAda,
                readAt: nil, thread: nil, type: .directMessage),
        ]

        let coreUpdates = [
            InboxEntry(
                actorId: ada.id, createdAt: t(6), id: uuid(951), kind: "work_item_assigned", module: "projects",
                params: ["title": .string(prj104.title)], readAt: nil,
                subject: InboxEntry.Subject(id: prj104.id, type: "work_item")),
            InboxEntry(
                actorId: deniz.id, createdAt: t(35), id: uuid(952), kind: "work_item_commented", module: "projects",
                params: ["title": .string(des12.title)], readAt: t(10),
                subject: InboxEntry.Subject(id: des12.id, type: "work_item")),
        ]

        let bookmarks: [Uuid: [ChannelBookmark]] = [
            engID: [
                ChannelBookmark(
                    addedAt: t(500), addedBy: ada, channelId: engID, id: uuid(961),
                    title: "Architecture ADR", url: "https://purlay.app/docs/adr"),
                ChannelBookmark(
                    addedAt: t(400), addedBy: me, channelId: engID, id: uuid(962),
                    title: "Swift 6 Migration", url: "https://purlay.app/docs/swift6"),
            ]
        ]

        let pins: [Uuid: [PinnedMessage]] = [
            engID: [PinnedMessage(message: mEng1, pinnedAt: t(18), pinnedBy: ada)]
        ]

        let saved = [
            SavedItem(id: uuid(971), message: mEng1, savedAt: t(15), state: .inProgress)
        ]

        let reminders: [Uuid: [MessageReminder]] = [
            coreID: [
                MessageReminder(
                    createdAt: t(20), id: uuid(981), message: mEng3,
                    remindAt: Timestamp(now.addingTimeInterval(3600 * 2)))
            ]
        ]

        let scheduled: [Uuid: [ScheduledMessage]] = [
            coreID: [
                ScheduledMessage(
                    attachments: [], channelId: launchesID,
                    content: "Nightly macOS build is ready for internal testing.",
                    createdAt: t(30), failureCode: nil, id: uuid(991), parentId: nil,
                    sendAt: Timestamp(now.addingTimeInterval(3600 * 4)),
                    sentMessageId: nil, state: .pending, updatedAt: t(30))
            ]
        ]

        return Seed(
            channels: channels,
            messagesByChannel: messagesByChannel,
            threadReplies: threadReplies,
            notifications: notifications,
            inboxUpdates: [coreID: coreUpdates, studioID: []],
            savedItems: saved,
            pinsByChannel: pins,
            bookmarksByChannel: bookmarks,
            remindersByWorkspace: reminders,
            scheduledByWorkspace: scheduled,
            projectsByWorkspace: [coreID: countedCore, studioID: projectsStudio],
            workItemsByWorkspace: [coreID: coreItems, studioID: [studioItem1, studioItem2]],
            myWorkPlacements: [coreID: corePlacements, studioID: studioPlacements],
            // Today's inspector work waits on the replay check still in Review.
            blocked: [
                prj101.id.value: BlockedBy(
                    count: 1, first: NamedItem(id: prj102.id, key: "PRJ-102", title: prj102.title))
            ]
        )
    }
}
#endif
