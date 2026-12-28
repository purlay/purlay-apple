#if DEBUG && targetEnvironment(simulator)
import Foundation
import PurlayContract
import PurlayDesign
import PurlayKit
import SwiftUI
import Synchronization
import UIKit

/// Self-contained simulator preview backend enabled via `dev.purlay.demoPreview` so signing in opens a full
/// interactive workspace (Developer, Business, and Marketing scenarios) without requiring an external account.
@MainActor
enum DemoEnvironment {
    private static var activeBackend: DemoBackend?

    static var isEnabled: Bool {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return false
        }
        return UserDefaults.standard.bool(forKey: "dev.purlay.demoPreview")
            || ProcessInfo.processInfo.environment["PURLAY_DEMO_PREVIEW"] == "1"
    }

    static func createWorkspace(name: String, slug: String) async -> Workspace? {
        await activeBackend?.createWorkspace(name: name, slug: slug)
    }

    static func make() -> AppEnvironment {
        let identity = RealEnvironment.identity
        let info = Bundle.main.infoDictionary
        let version =
            SemanticVersion(info?["CFBundleShortVersionString"] as? String ?? "") ?? SemanticVersion(1, 0, 0)
        let baseTemp = FileManager.default.temporaryDirectory.appendingPathComponent(
            "purlay-demo-preview", isDirectory: true)
        let backend = DemoBackend(appVersion: version)
        activeBackend = backend
        let sessions = InMemoryDemoSessionStore()
        if ProcessInfo.processInfo.environment["PURLAY_DEMO_SIGNED_IN"] == "1",
            let server = try? ServerAddress.parse(ServerAddress.hosted, allowsLocalHTTP: false)
        {
            try? sessions.save(
                StoredSession(cookie: "demo-session-ios", expiresAt: nil, origin: server.description),
                for: server)
        }
        return AppEnvironment(
            transport: DemoTransport(backend: backend),
            sessions: sessions,
            preferences: InMemoryDemoPreferences(),
            authenticator: DemoAuthenticator(),
            appVersion: version,
            identity: identity,
            deviceName: UIDevice.current.name,
            allowsLocalHTTP: false,
            serverAddress: ServerAddress.hosted,
            dataDirectory: baseTemp.appendingPathComponent("Data", isDirectory: true),
            cacheDirectory: baseTemp.appendingPathComponent("Caches", isDirectory: true),
            openSocket: { _, _ in
                { _, handlers in
                    DemoSocketHandle(handlers: handlers, backend: backend)
                }
            },
            schedule: { milliseconds, work in
                let task = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(milliseconds))
                    if !Task.isCancelled { work() }
                }
                return { task.cancel() }
            },
            owner: InMemoryDemoOwner(),
            wipers: []
        )
    }
}

private struct DemoAuthenticator: WebAuthenticator {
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

private final class InMemoryDemoSessionStore: SessionStore {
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

private final class InMemoryDemoPreferences: PreferenceStore {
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

private final class InMemoryDemoOwner: OwnerMemory {
    private let owner = Mutex<String?>(nil)

    func load() -> String? { owner.withLock { $0 } }
    func save(_ value: String?) { owner.withLock { $0 = value } }
}

@MainActor
private final class DemoSocketHandle: SocketHandle {
    private let handlers: SocketHandlers
    private let backend: DemoBackend
    private var closed = false

    init(handlers: SocketHandlers, backend: DemoBackend) {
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
                // A reply changes its root's count, as the server says with the summary that follows it.
                if let root = created.parentId, let summary = await self.backend.threadSummary(of: root) {
                    self.emit(
                        ServerFrame.threadUpdated(
                            ThreadUpdatedFrame(
                                data: .init(channelId: created.channelId, messageId: root, thread: summary), ts: nowMs,
                                version: Int(nowMs))))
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

private struct DemoTransport: HTTPTransport {
    let backend: DemoBackend

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        await backend.handle(request)
    }
}

private actor DemoBackend {
    private let appVersion: SemanticVersion
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private let acmeLabsID = DemoBackend.uuid(1)
    private let acmeGrowthID = DemoBackend.uuid(2)

    private var workspaces: [(workspace: Workspace, role: UserRole)]
    private var meUser: CurrentUser
    private let selinUser: User
    private let mertUser: User
    private let elifUser: User

    private var profile: Profile
    private var quietHours: QuietHours?
    private var workspaceTimeZones: [Uuid: String] = [:]
    private var deepWorkByWorkspace: [Uuid: Timestamp] = [:]
    private var channels: [Channel]
    private var messagesByChannel: [Uuid: [Message]]
    private var threadReplies: [Uuid: [Message]]
    private var followedThreads: Set<Uuid> = []
    private var notifications: [PurlayContract.Notification]
    private var savedItems: [SavedItem]
    private var pinsByChannel: [Uuid: [PinnedMessage]]
    private var bookmarksByChannel: [Uuid: [ChannelBookmark]]
    private var messageVersionsByID: [Uuid: [MessageVersion]]
    private var reminders: [MessageReminder]
    private var scheduledMessages: [ScheduledMessage]
    private var projectsByWorkspace: [Uuid: [Project]]
    private var projectDetails: [Uuid: ProjectDetail]
    private var workItems: [WorkItem]
    private var myWorkPlacements: [String: MyWorkPlacement]
    /// What waits on open work, by the waiting item's id: the pages' `blocked` map.
    private var blockedByItem: [String: BlockedBy]
    private var deviceSessions: [DeviceSession]
    private var uploadedBlobs: [Uuid: Data] = [:]
    private var nextSeq = 1100
    /// Where the ids of the seeded messages start once they are put in the order of their time; above every other seeded id.
    private static let firstChronologicalMessageNumber = 100_000
    private var activeSocket: DemoSocketHandle?
    private let peers = DemoPeers()
    /// `PURLAY_DEMO_NOTICE=1`: the first star change and the first "mark read" in the inbox are refused once each, which
    /// the app says with a notice banner.
    private let refusesOnce = ProcessInfo.processInfo.environment["PURLAY_DEMO_NOTICE"] == "1"
    private var refusedRoutes: Set<String> = []
    private var moderation: DemoModeration
    private var reportEntries: [InboxEntry]

    private let heroAttachmentID = DemoBackend.uuid(501)
    private let specAttachmentID = DemoBackend.uuid(502)
    private let linkPreviewMessageID = DemoBackend.uuid(331)
    private let demoImagePNG: Data
    private let demoPDF: Data

    init(appVersion: SemanticVersion) {
        self.appVersion = appVersion
        let dogancanID = DemoBackend.uuid(10)
        let selinID = DemoBackend.uuid(11)
        let mertID = DemoBackend.uuid(12)
        let elifID = DemoBackend.uuid(13)

        let me = CurrentUser(
            avatarUrl: nil, displayName: "Dogancan Yilmaz", email: "dogancan@acme.dev", id: dogancanID,
            username: "dogancan")
        self.meUser = me
        self.selinUser = User(avatarUrl: nil, displayName: "Selin Kaya", id: selinID, username: "selin")
        self.mertUser = User(avatarUrl: nil, displayName: "Mert Demir", id: mertID, username: "mert")
        self.elifUser = User(avatarUrl: nil, displayName: "Elif Arslan", id: elifID, username: "elif")
        self.profile = Profile(
            status: "Designing Purlay iOS 27", statusEmoji: "✨", statusUntil: nil, timeZone: "Europe/Istanbul",
            title: "Principal Architect")
        self.demoImagePNG = DemoBackend.renderDemoHeroPNG()
        self.demoPDF = Data("%PDF-1.4\n% Purlay Launch Brief\n".utf8) + Data(repeating: 0x20, count: 248_289)

        let now = Date()
        self.moderation = DemoModeration(blocks: [
            BlockedPerson(blockedAt: Timestamp(now.addingTimeInterval(-86400 * 3)), user: peers.kerem)
        ])
        self.reportEntries = DemoModeration.reportEntries(by: selinUser, now: now)
        self.deviceSessions = [
            DeviceSession(
                createdAt: Timestamp(now.addingTimeInterval(-3600)), current: true,
                expiresAt: Timestamp(now.addingTimeInterval(86400 * 30)), id: DemoBackend.uuid(801),
                kind: .native, lastUsedAt: Timestamp(now), name: UIDevice.current.name),
            DeviceSession(
                createdAt: Timestamp(now.addingTimeInterval(-86400 * 3)), current: false,
                expiresAt: Timestamp(now.addingTimeInterval(86400 * 27)), id: DemoBackend.uuid(802),
                kind: .browser, lastUsedAt: Timestamp(now.addingTimeInterval(-7200)), name: "Safari on macOS"),
        ]

        let labs = Workspace(avatarUrl: nil, id: acmeLabsID, name: "Acme Labs", slug: "acme-labs")
        let growth = Workspace(avatarUrl: nil, id: acmeGrowthID, name: "Acme Growth", slug: "acme-growth")
        self.workspaces = [(labs, .owner), (growth, .admin)]

        let mePublic = User(avatarUrl: nil, displayName: me.displayName, id: me.id, username: me.username)
        let seed = DemoBackend.countingUnreadNotifications(
            DemoBackend.inTimeOrder(
                DemoBackend.makeSeed(
                    acmeLabsID: acmeLabsID, acmeGrowthID: acmeGrowthID, mePublicUser: mePublic,
                    selinUser: selinUser, mertUser: mertUser, elifUser: elifUser,
                    heroAttachmentID: heroAttachmentID, specAttachmentID: specAttachmentID,
                    linkPreviewMessageID: linkPreviewMessageID,
                    heroByteCount: demoImagePNG.count, pdfByteCount: demoPDF.count)))
        self.channels = seed.channels
        self.messagesByChannel = seed.messagesByChannel
        self.threadReplies = seed.threadReplies
        self.notifications = seed.notifications
        self.savedItems = seed.savedItems
        self.pinsByChannel = seed.pinsByChannel
        self.bookmarksByChannel = seed.bookmarksByChannel
        self.messageVersionsByID = seed.messageVersionsByID
        self.reminders = seed.reminders
        self.scheduledMessages = seed.scheduledMessages

        let projectSeed = DemoBackend.makeProjectSeed(
            acmeLabsID: acmeLabsID, acmeGrowthID: acmeGrowthID,
            mePublic: mePublic, selin: selinUser, mert: mertUser, elif: elifUser)
        self.projectsByWorkspace = projectSeed.projectsByWorkspace
        self.projectDetails = projectSeed.projectDetails
        self.workItems = projectSeed.workItems
        self.myWorkPlacements = projectSeed.myWorkPlacements
        self.blockedByItem = projectSeed.blocked
        self.workspaceTimeZones = [acmeLabsID: "Europe/Istanbul", acmeGrowthID: "Europe/Istanbul"]
    }

    func registerSocket(_ socket: DemoSocketHandle) {
        activeSocket = socket
    }

    func createWorkspace(name: String, slug: String) -> Workspace {
        nextSeq += 1
        let wsID = DemoBackend.uuid(nextSeq)
        let workspace = Workspace(avatarUrl: nil, id: wsID, name: name, slug: slug)
        workspaces.append((workspace, .owner))

        nextSeq += 1
        let generalID = DemoBackend.uuid(nextSeq)
        nextSeq += 1
        let welcomeID = DemoBackend.uuid(nextSeq)
        let now = Timestamp(Date())
        let mePublic = currentMePublicUser()

        let general = Channel(
            codeRepository: nil, id: generalID, incident: nil, lastMessageAt: now, memberCount: 1,
            name: "general", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
            sidebarGroupId: nil, starred: true,
            state: ChannelState(lastReadMessageId: welcomeID, unreadCount: 0, unreadMentionCount: 0),
            topic: "Welcome to \(name)", type: .`public`, workspaceId: wsID)
        let welcomeMsg = Message(
            attachments: [], channelId: generalID,
            content: "Welcome to **\(name)**! Start conversations, create channels, or invite your team.",
            createdAt: now, deletedAt: nil, editedAt: nil, githubEvent: nil, id: welcomeID,
            mentions: [], parentId: nil, reactions: [Reaction(emoji: "🎉", userIds: [mePublic.id])],
            sender: mePublic, thread: nil)
        channels.append(general)
        messagesByChannel[generalID] = [welcomeMsg]
        return workspace
    }

    private struct Seed {
        let channels: [Channel]
        let messagesByChannel: [Uuid: [Message]]
        let threadReplies: [Uuid: [Message]]
        let notifications: [PurlayContract.Notification]
        let savedItems: [SavedItem]
        let pinsByChannel: [Uuid: [PinnedMessage]]
        var bookmarksByChannel: [Uuid: [ChannelBookmark]] = [:]
        var messageVersionsByID: [Uuid: [MessageVersion]] = [:]
        var reminders: [MessageReminder] = []
        var scheduledMessages: [ScheduledMessage] = []
    }

    private static func makeSeed(
        acmeLabsID: Uuid, acmeGrowthID: Uuid, mePublicUser: User,
        selinUser: User, mertUser: User, elifUser: User,
        heroAttachmentID: Uuid, specAttachmentID: Uuid,
        linkPreviewMessageID: Uuid, heroByteCount: Int, pdfByteCount: Int
    ) -> Seed {
        var channels: [Channel] = []
        var messagesByChannel: [Uuid: [Message]] = [:]
        var threadReplies: [Uuid: [Message]] = [:]
        var notifications: [PurlayContract.Notification] = []
        var savedItems: [SavedItem] = []
        var pinsByChannel: [Uuid: [PinnedMessage]] = [:]

        let now = Date()
        func t(_ minutesAgo: Double) -> Timestamp { Timestamp(now.addingTimeInterval(-minutesAgo * 60)) }

        let engID = DemoBackend.uuid(101)
        let incID = DemoBackend.uuid(102)
        let relID = DemoBackend.uuid(103)
        let mktID = DemoBackend.uuid(104)
        let execID = DemoBackend.uuid(105)
        let dmID = DemoBackend.uuid(106)
        let designSysID = DemoBackend.uuid(108)
        let feedbackID = DemoBackend.uuid(109)

        let growthID = DemoBackend.uuid(107)
        let salesID = DemoBackend.uuid(110)
        let mktOpsID = DemoBackend.uuid(111)
        let growthDmID = DemoBackend.uuid(112)

        let engLast = DemoBackend.uuid(303)
        let incLast = DemoBackend.uuid(311)
        let relLast = DemoBackend.uuid(321)
        let mktLast = DemoBackend.uuid(332)
        let execLast = DemoBackend.uuid(340)
        let dmLast = DemoBackend.uuid(350)
        let growthLast = DemoBackend.uuid(360)
        let salesLast = DemoBackend.uuid(370)
        let mktOpsLast = DemoBackend.uuid(380)
        let growthDmLast = DemoBackend.uuid(390)

        channels = [
            // Acme Labs
            Channel(
                codeRepository: "acme/purlay-ios", id: engID, incident: nil, lastMessageAt: t(3), memberCount: 4,
                name: "engineering", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: DemoBackend.uuid(301), unreadCount: 2, unreadMentionCount: 1),
                topic: "iOS 27 Liquid Glass, Swift 6.2 & 120Hz ProMotion architecture", type: .`public`,
                workspaceId: acmeLabsID),
            Channel(
                codeRepository: "acme/purlay-api", id: incID,
                incident: ChannelIncident(severity: .v2, status: .investigating), lastMessageAt: t(11),
                memberCount: 4, name: "incidents", notificationLevel: .all, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: DemoBackend.uuid(310), unreadCount: 1, unreadMentionCount: 0),
                topic: "Live production incident response & SLO monitoring", type: .`public`,
                workspaceId: acmeLabsID),
            Channel(
                codeRepository: "acme/purlay-ios", id: relID, incident: nil, lastMessageAt: t(28), memberCount: 4,
                name: "releases", notificationLevel: .mentions, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: relLast, unreadCount: 0, unreadMentionCount: 0),
                topic: "App Store & TestFlight release trains", type: .`public`, workspaceId: acmeLabsID),
            Channel(
                codeRepository: nil, id: mktID, incident: nil, lastMessageAt: t(15), memberCount: 4,
                name: "launch-campaign", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: linkPreviewMessageID, unreadCount: 1, unreadMentionCount: 0),
                topic: "Q4 enterprise product launch visuals, press kit & funnel metrics", type: .`public`,
                workspaceId: acmeLabsID),
            Channel(
                codeRepository: nil, id: execID, incident: nil, lastMessageAt: t(55), memberCount: 3,
                name: "leadership", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: execLast, unreadCount: 0, unreadMentionCount: 0),
                topic: "Executive OKRs, ARR targets & enterprise pipeline", type: .`private`,
                workspaceId: acmeLabsID),
            Channel(
                codeRepository: nil, id: dmID, incident: nil, lastMessageAt: t(6), memberCount: 2, name: nil,
                notificationLevel: .all, onlyAdminsPost: false, peer: selinUser, peers: [selinUser],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: nil, unreadCount: 1, unreadMentionCount: 1), topic: nil,
                type: .directMessage, workspaceId: acmeLabsID),
            // Joinable public channels (state == nil)
            Channel(
                codeRepository: "acme/purlay-design", id: designSysID, incident: nil, lastMessageAt: t(120),
                memberCount: 3, name: "design-system", notificationLevel: .all, onlyAdminsPost: false, peer: nil,
                peers: [], sidebarGroupId: nil, starred: false, state: nil,
                topic: "Liquid Glass design tokens, WCAG AA/AAA audits & SF Symbols", type: .`public`,
                workspaceId: acmeLabsID),
            Channel(
                codeRepository: nil, id: feedbackID, incident: nil, lastMessageAt: t(90), memberCount: 4,
                name: "customer-feedback", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false, state: nil,
                topic: "Enterprise pilot feedback & NPS verbatims", type: .`public`, workspaceId: acmeLabsID),

            // Acme Growth
            Channel(
                codeRepository: nil, id: growthID, incident: nil, lastMessageAt: t(12), memberCount: 3,
                name: "enterprise-gtm", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: true,
                state: ChannelState(lastReadMessageId: growthLast, unreadCount: 0, unreadMentionCount: 0),
                topic: "Enterprise onboarding conversion & expansion playbook", type: .`public`,
                workspaceId: acmeGrowthID),
            Channel(
                codeRepository: nil, id: salesID, incident: nil, lastMessageAt: t(19), memberCount: 3,
                name: "sales-pipeline", notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: nil, unreadCount: 1, unreadMentionCount: 1),
                topic: "Active enterprise evaluations & Q4 closes", type: .`public`, workspaceId: acmeGrowthID),
            Channel(
                codeRepository: nil, id: mktOpsID, incident: nil, lastMessageAt: t(44), memberCount: 2,
                name: "marketing-ops", notificationLevel: .mentions, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: mktOpsLast, unreadCount: 0, unreadMentionCount: 0),
                topic: "Attribution events, campaigns & SEO growth", type: .`public`, workspaceId: acmeGrowthID),
            Channel(
                codeRepository: nil, id: growthDmID, incident: nil, lastMessageAt: t(9), memberCount: 2, name: nil,
                notificationLevel: .all, onlyAdminsPost: false, peer: elifUser, peers: [elifUser],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: growthDmLast, unreadCount: 0, unreadMentionCount: 0), topic: nil,
                type: .directMessage, workspaceId: acmeGrowthID),
        ]

        let engCodeMsg = Message(
            attachments: [], channelId: engID,
            content: """
                Moved the floating composer and Jump-to-Latest pill onto `PurlayGlassGroup` with deterministic 120Hz image downsampling:

                ```swift
                enum ImageDownsampler {
                    static func downsample(data: Data, maxPixelSize: CGFloat) async -> CGImage? {
                        await Task.detached(priority: .userInitiated) {
                            let options = [kCGImageSourceShouldCache: false] as CFDictionary
                            guard let src = CGImageSourceCreateWithData(data as CFData, options) else {
                                return nil
                            }
                            let thumb: [CFString: Any] = [
                                kCGImageSourceCreateThumbnailFromImageAlways: true,
                                kCGImageSourceThumbnailMaxPixelSize: Int(maxPixelSize),
                                kCGImageSourceCreateThumbnailWithTransform: true
                            ]
                            return CGImageSourceCreateThumbnailAtIndex(src, 0, thumb as CFDictionary)
                        }.value
                    }
                }
                ```
                """,
            createdAt: t(34), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(301),
            mentions: [], parentId: nil,
            reactions: [
                Reaction(emoji: "🚀", userIds: [selinUser.id, mePublicUser.id]),
                Reaction(emoji: "👍", userIds: [elifUser.id]),
            ],
            sender: mertUser, thread: nil)

        let engPRMsg = Message(
            attachments: [], channelId: engID,
            content:
                "PR #418 is green on iOS 27.2 Simulator (tracks PRJ-101 and DES-12) and `scripts/enforcement` passed every rule.",
            createdAt: t(18), deletedAt: nil, editedAt: t(16),
            githubEvent: .pullRequest(
                .init(
                    action: .opened, actor: "mert", number: 418, repository: "acme/purlay-ios",
                    title: "Adopt interactive Liquid Glass bottom bar")),
            id: DemoBackend.uuid(302), mentions: [], parentId: nil,
            reactions: [Reaction(emoji: "🎉", userIds: [mePublicUser.id])],
            sender: mertUser, thread: nil)

        let engQuestionID = engLast
        let engQuestionMsg = Message(
            attachments: [], channelId: engID,
            content:
                "@dogancan Should we gate offline attachment pre-fetching behind Low Power Mode and constrained network paths before the TestFlight cut?",
            createdAt: t(3), deletedAt: nil, editedAt: nil, githubEvent: nil, id: engQuestionID,
            mentions: [mePublicUser.id], parentId: nil,
            reactions: [Reaction(emoji: "👀", userIds: [selinUser.id])],
            sender: mertUser,
            thread: ThreadSummary(lastReplyAt: t(1), replyCount: 2, resolvedAt: nil, resolvedBy: nil))

        let reply1 = Message(
            attachments: [], channelId: engID,
            content:
                "Yes — respect `ProcessInfo.processInfo.isLowPowerModeEnabled` and avoid full-res pre-downloads on cellular constrained paths.",
            createdAt: t(2), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(401),
            mentions: [], parentId: engQuestionID, reactions: [Reaction(emoji: "👍", userIds: [mertUser.id])],
            sender: mePublicUser, thread: nil)
        let reply2 = Message(
            attachments: [], channelId: engID,
            content: "Wired into `AttachmentCardView` and ready for review.",
            createdAt: t(1), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(402),
            mentions: [], parentId: engQuestionID, reactions: [],
            sender: mertUser, thread: nil)
        threadReplies[engQuestionID] = [reply1, reply2]

        let incMsg1 = Message(
            attachments: [], channelId: incID,
            content:
                "**SEV2 Active**: Elevated WebSocket reconnect latency observed in `eu-central-1` edge POPs. Failover draining in progress.",
            createdAt: t(22), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(310),
            mentions: [], parentId: nil, reactions: [Reaction(emoji: "👀", userIds: [mePublicUser.id, mertUser.id])],
            sender: selinUser, thread: nil)
        let incMsg2 = Message(
            attachments: [], channelId: incID,
            content: "Tracking edge pool saturation and backpressure thresholds:",
            createdAt: t(11), deletedAt: nil, editedAt: nil,
            githubEvent: .issues(
                .init(
                    action: .opened, actor: "mert", number: 912, repository: "acme/purlay-api",
                    title: "Edge WebSocket p99 spike above 450ms in eu-central-1")),
            id: incLast, mentions: [], parentId: nil, reactions: [], sender: mertUser, thread: nil)

        let relMsg1 = Message(
            attachments: [], channelId: relID,
            content: "Tagged iOS & macOS release candidate after zero-warning Swift 6.2 verification:",
            createdAt: t(45), deletedAt: nil, editedAt: nil,
            githubEvent: .release(
                .init(
                    actor: "dogancan", name: "Liquid Glass Enterprise RC1", prerelease: true,
                    repository: "acme/purlay-ios", tag: "v2.4.0-rc1")),
            id: DemoBackend.uuid(320), mentions: [], parentId: nil,
            reactions: [Reaction(emoji: "🚀", userIds: [selinUser.id, mertUser.id, elifUser.id])],
            sender: mePublicUser, thread: nil)
        let relMsg2 = Message(
            attachments: [], channelId: relID,
            content: "Localization parity and contrast tests passed in English and Turkish.",
            createdAt: t(28), deletedAt: nil, editedAt: nil,
            githubEvent: .push(
                .init(
                    actor: "mert", after: "8f3a1c2", before: "3c1b09e", change: .pushed, commitCount: 4, commits: [],
                    ref: .init(name: "design/ios-visual-direction", type: .branch), repository: "acme/purlay-ios")),
            id: relLast, mentions: [], parentId: nil, reactions: [], sender: mertUser, thread: nil)

        let heroAttachment = Attachment(
            fileName: "purlay-ios27-launch-hero.png", height: 420, id: heroAttachmentID, kind: .image,
            mimeType: "image/png", sizeBytes: heroByteCount, width: 720)
        let specAttachment = Attachment(
            fileName: "Q4-Enterprise-Launch-Brief.pdf", height: nil, id: specAttachmentID, kind: .file,
            mimeType: "application/pdf", sizeBytes: pdfByteCount, width: nil)

        let mktMsg1 = Message(
            attachments: [heroAttachment, specAttachment], channelId: mktID,
            content:
                "Updated enterprise launch hero card and press kit brief — tap the preview to inspect full-resolution artwork:",
            createdAt: t(25), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(330),
            mentions: [], parentId: nil,
            reactions: [
                Reaction(emoji: "❤️", userIds: [selinUser.id, mePublicUser.id]),
                Reaction(emoji: "🎉", userIds: [mertUser.id]),
            ],
            sender: elifUser, thread: nil)
        let mktMsg2 = Message(
            attachments: [], channelId: mktID,
            content:
                "Landing page and App Store preview link is staged for QA: https://blog.acme.dev/ios-27-liquid-glass",
            createdAt: t(15), deletedAt: nil, editedAt: nil, githubEvent: nil, id: linkPreviewMessageID,
            mentions: [], parentId: nil, reactions: [Reaction(emoji: "🚀", userIds: [elifUser.id])],
            sender: elifUser, thread: nil)
        let mktMsg3 = Message(
            attachments: [], channelId: mktID,
            content:
                "Day-1 activation funnel target for DES-12: **+18% trial-to-workspace conversion** on mobile deep links.",
            createdAt: t(14), deletedAt: nil, editedAt: nil, githubEvent: nil, id: mktLast,
            mentions: [], parentId: nil, reactions: [], sender: elifUser, thread: nil)

        let execMsg = Message(
            attachments: [], channelId: execID,
            content:
                "**Weekly Executive Pulse**: Net dollar retention at **124%**, 14 enterprise pilots upgrading to SSO + Audit Export tier this week.",
            createdAt: t(55), deletedAt: nil, editedAt: nil, githubEvent: nil, id: execLast,
            mentions: [], parentId: nil, reactions: [Reaction(emoji: "👍", userIds: [mePublicUser.id, elifUser.id])],
            sender: selinUser, thread: nil)

        let dmMsg = Message(
            attachments: [], channelId: dmID,
            content: "@dogancan Love the iOS 27 glass hierarchy — ready whenever you want to cut the enterprise beta!",
            createdAt: t(6), deletedAt: nil, editedAt: nil, githubEvent: nil, id: dmLast,
            mentions: [mePublicUser.id], parentId: nil, reactions: [Reaction(emoji: "❤️", userIds: [mePublicUser.id])],
            sender: selinUser, thread: nil)

        let designMsg = Message(
            attachments: [], channelId: designSysID,
            content: "Audited navigation contrast stops: every blue bar token clears **WCAG AA >= 5.13:1**.",
            createdAt: t(120), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(355),
            mentions: [], parentId: nil, reactions: [], sender: selinUser, thread: nil)
        let feedbackMsg = Message(
            attachments: [], channelId: feedbackID,
            content: "Enterprise pilots rated the Liquid Glass composer and thread pill ergonomics **4.9 / 5**.",
            createdAt: t(90), deletedAt: nil, editedAt: nil, githubEvent: nil, id: DemoBackend.uuid(356),
            mentions: [], parentId: nil, reactions: [], sender: elifUser, thread: nil)

        let growthMsg = Message(
            attachments: [], channelId: growthID,
            content: "Enterprise GTM workspace is live — self-serve seat expansion playbook kicks off Monday.",
            createdAt: t(12), deletedAt: nil, editedAt: nil, githubEvent: nil, id: growthLast,
            mentions: [], parentId: nil, reactions: [Reaction(emoji: "🚀", userIds: [elifUser.id])],
            sender: elifUser, thread: nil)
        let salesMsg = Message(
            attachments: [], channelId: salesID,
            content: "@dogancan Three Fortune 500 security reviews completed — legal sign-off targeted for Thursday.",
            createdAt: t(19), deletedAt: nil, editedAt: nil, githubEvent: nil, id: salesLast,
            mentions: [mePublicUser.id], parentId: nil, reactions: [Reaction(emoji: "🎉", userIds: [selinUser.id])],
            sender: selinUser,
            thread: ThreadSummary(lastReplyAt: nil, replyCount: 0, resolvedAt: nil, resolvedBy: nil))
        let mktOpsMsg = Message(
            attachments: [], channelId: mktOpsID,
            content: "Attribution cohort dashboard synced with trial conversion events.",
            createdAt: t(44), deletedAt: nil, editedAt: nil, githubEvent: nil, id: mktOpsLast,
            mentions: [], parentId: nil, reactions: [], sender: elifUser, thread: nil)
        let growthDmMsg = Message(
            attachments: [], channelId: growthDmID,
            content: "Sharing the Q4 launch deck before our afternoon sync.",
            createdAt: t(9), deletedAt: nil, editedAt: nil, githubEvent: nil, id: growthDmLast,
            mentions: [], parentId: nil, reactions: [], sender: elifUser, thread: nil)

        messagesByChannel[engID] = [engCodeMsg, engPRMsg, engQuestionMsg]
        messagesByChannel[incID] = [incMsg1, incMsg2]
        messagesByChannel[relID] = [relMsg1, relMsg2]
        messagesByChannel[mktID] = [mktMsg1, mktMsg2, mktMsg3]
        messagesByChannel[execID] = [execMsg]
        messagesByChannel[dmID] = [dmMsg]
        messagesByChannel[designSysID] = [designMsg]
        messagesByChannel[feedbackID] = [feedbackMsg]
        messagesByChannel[growthID] = [growthMsg]
        messagesByChannel[salesID] = [salesMsg]
        messagesByChannel[mktOpsID] = [mktOpsMsg]
        messagesByChannel[growthDmID] = [growthDmMsg]

        pinsByChannel[engID] = [PinnedMessage(message: engCodeMsg, pinnedAt: t(30), pinnedBy: selinUser)]
        pinsByChannel[mktID] = [PinnedMessage(message: mktMsg1, pinnedAt: t(20), pinnedBy: elifUser)]
        pinsByChannel[execID] = [PinnedMessage(message: execMsg, pinnedAt: t(50), pinnedBy: selinUser)]
        pinsByChannel[growthID] = [PinnedMessage(message: growthMsg, pinnedAt: t(10), pinnedBy: elifUser)]

        savedItems = [
            SavedItem(id: DemoBackend.uuid(601), message: execMsg, savedAt: t(48), state: .inProgress),
            SavedItem(id: DemoBackend.uuid(602), message: engPRMsg, savedAt: t(16), state: .completed),
            SavedItem(id: DemoBackend.uuid(603), message: salesMsg, savedAt: t(15), state: .inProgress),
        ]

        notifications = [
            PurlayContract.Notification(
                channelId: engID, createdAt: t(3), id: DemoBackend.uuid(701), message: engQuestionMsg,
                readAt: nil,
                thread: NotificationThread(
                    authorId: mertUser.id, excerpt: engQuestionMsg.content, rootId: engQuestionID),
                type: .mention),
            PurlayContract.Notification(
                channelId: dmID, createdAt: t(6), id: DemoBackend.uuid(702), message: dmMsg,
                readAt: nil, thread: nil, type: .directMessage),
            PurlayContract.Notification(
                channelId: engID, createdAt: t(1), id: DemoBackend.uuid(703), message: reply2,
                readAt: t(1),
                thread: NotificationThread(authorId: mertUser.id, excerpt: reply2.content, rootId: engQuestionID),
                type: .threadReply),
            PurlayContract.Notification(
                channelId: salesID, createdAt: t(19), id: DemoBackend.uuid(704), message: salesMsg,
                readAt: nil, thread: nil, type: .mention),
        ]

        let extras = makeExtraSeed(
            labsID: acmeLabsID, growthID: acmeGrowthID, now: now,
            cast: DemoCast(me: mePublicUser, selin: selinUser, mert: mertUser, elif: elifUser, peers: DemoPeers()))
        channels += extras.channels
        for (channelID, added) in extras.messagesByChannel {
            messagesByChannel[channelID] = (added + (messagesByChannel[channelID] ?? [])).sorted {
                $0.createdAt < $1.createdAt
            }
        }
        threadReplies.merge(extras.threadReplies) { current, _ in current }
        pinsByChannel.merge(extras.pinsByChannel) { current, _ in current }
        notifications += extras.notifications
        savedItems += extras.savedItems

        let bookmarksByChannel: [Uuid: [ChannelBookmark]] = [
            engID: [
                ChannelBookmark(
                    addedAt: t(60), addedBy: selinUser, channelId: engID, id: DemoBackend.uuid(901),
                    title: "iOS Architecture Spec", url: "https://purlay.app/docs/ios-architecture"),
                ChannelBookmark(
                    addedAt: t(40), addedBy: mertUser, channelId: engID, id: DemoBackend.uuid(902),
                    title: "TestFlight Dashboard", url: "https://appstoreconnect.apple.com"),
            ],
            mktID: [
                ChannelBookmark(
                    addedAt: t(50), addedBy: elifUser, channelId: mktID, id: DemoBackend.uuid(903),
                    title: "Launch Press Kit", url: "https://purlay.app/press")
            ],
        ]

        let messageVersionsByID: [Uuid: [MessageVersion]] = [
            engPRMsg.id: [
                MessageVersion(
                    content: "PR #418 is green on iOS 27.2 Simulator and `scripts/enforcement` passed every rule.",
                    id: DemoBackend.uuid(911), replacedAt: t(16)),
                MessageVersion(
                    content: "PR #418 is queued for iOS 27.2 Simulator verification.",
                    id: DemoBackend.uuid(912), replacedAt: t(17)),
            ]
        ]

        let future1h = Timestamp(now.addingTimeInterval(3_600))
        let futureTomorrow = Timestamp(now.addingTimeInterval(86_400))
        let reminders: [MessageReminder] = [
            MessageReminder(
                createdAt: t(10), id: DemoBackend.uuid(921), message: engQuestionMsg, remindAt: future1h),
            MessageReminder(
                createdAt: t(5), id: DemoBackend.uuid(922), message: mktMsg1, remindAt: futureTomorrow),
        ]

        let scheduledMessages: [ScheduledMessage] = [
            ScheduledMessage(
                attachments: [], channelId: engID,
                content: "Weekly iOS 27 performance triage starts in 15 minutes — please add PRJ-101 updates.",
                createdAt: t(12), failureCode: nil, id: DemoBackend.uuid(931), parentId: nil,
                sendAt: future1h, sentMessageId: nil, state: .pending, updatedAt: t(12)),
            ScheduledMessage(
                attachments: [], channelId: relID,
                content: "Cutting TestFlight build 2.4.0-rc2 for QA sign-off.",
                createdAt: t(8), failureCode: nil, id: DemoBackend.uuid(932), parentId: nil,
                sendAt: futureTomorrow, sentMessageId: nil, state: .pending, updatedAt: t(8)),
        ]

        return Seed(
            channels: channels, messagesByChannel: messagesByChannel, threadReplies: threadReplies,
            notifications: notifications, savedItems: savedItems, pinsByChannel: pinsByChannel,
            bookmarksByChannel: bookmarksByChannel, messageVersionsByID: messageVersionsByID,
            reminders: reminders, scheduledMessages: scheduledMessages)
    }

    /// Message ids sort as text in the order of their time, and the app places a message by its id alone. The seed was written
    /// channel by channel, so its ids do not follow its times: every message gets a new id in the order of its `createdAt`, and
    /// everything that points at a message follows.
    private static func inTimeOrder(_ seed: Seed) -> Seed {
        let everyMessage = Array(seed.messagesByChannel.values.joined()) + Array(seed.threadReplies.values.joined())
        let oldestFirst = everyMessage.sorted {
            $0.createdAt == $1.createdAt ? $0.id < $1.id : $0.createdAt < $1.createdAt
        }
        var renumbered: [Uuid: Uuid] = [:]
        for message in oldestFirst where renumbered[message.id] == nil {
            renumbered[message.id] = uuid(firstChronologicalMessageNumber + renumbered.count)
        }
        func new(_ id: Uuid) -> Uuid { renumbered[id] ?? id }
        func moved(_ message: Message) -> Message {
            var copy = message
            copy.id = new(message.id)
            copy.parentId = message.parentId.map(new)
            return copy
        }

        var channels = seed.channels
        for index in channels.indices {
            guard var state = channels[index].state else { continue }
            state.lastReadMessageId = state.lastReadMessageId.map(new)
            channels[index].state = state
        }
        let notifications = seed.notifications.map { note -> PurlayContract.Notification in
            var copy = note
            copy.message = moved(note.message)
            copy.thread?.rootId = new(note.thread?.rootId ?? note.message.id)
            return copy
        }
        let savedItems = seed.savedItems.map { item -> SavedItem in
            var copy = item
            copy.message = moved(item.message)
            return copy
        }
        let pins = seed.pinsByChannel.mapValues { pins in
            pins.map { pin -> PinnedMessage in
                var copy = pin
                copy.message = moved(pin.message)
                return copy
            }
        }
        let messageVersions = Dictionary(
            uniqueKeysWithValues: seed.messageVersionsByID.map { id, versions in
                (new(id), versions)
            })
        let reminders = seed.reminders.map { reminder -> MessageReminder in
            var copy = reminder
            copy.message = moved(reminder.message)
            return copy
        }
        return Seed(
            channels: channels,
            messagesByChannel: seed.messagesByChannel.mapValues { $0.map(moved).sorted { $0.id < $1.id } },
            threadReplies: Dictionary(
                uniqueKeysWithValues: seed.threadReplies.map { root, replies in
                    (new(root), replies.map(moved).sorted { $0.id < $1.id })
                }),
            notifications: notifications, savedItems: savedItems, pinsByChannel: pins,
            bookmarksByChannel: seed.bookmarksByChannel, messageVersionsByID: messageVersions,
            reminders: reminders, scheduledMessages: seed.scheduledMessages)
    }

    /// The mention badge of a channel is what is still unread among its notifications, as on the server; the seed wrote both by hand.
    private static func countingUnreadNotifications(_ seed: Seed) -> Seed {
        var channels = seed.channels
        for index in channels.indices {
            guard var state = channels[index].state else { continue }
            let channelID = channels[index].id
            state.unreadMentionCount =
                seed.notifications.filter { $0.channelId == channelID && $0.readAt == nil }
                .count
            state.unreadCount = max(state.unreadCount, state.unreadMentionCount)
            channels[index].state = state
        }
        return Seed(
            channels: channels, messagesByChannel: seed.messagesByChannel, threadReplies: seed.threadReplies,
            notifications: seed.notifications, savedItems: seed.savedItems, pinsByChannel: seed.pinsByChannel,
            bookmarksByChannel: seed.bookmarksByChannel, messageVersionsByID: seed.messageVersionsByID,
            reminders: seed.reminders, scheduledMessages: seed.scheduledMessages)
    }

    /// Takes in a message the person sent, under the id the app made for it, which the acknowledgement and the echo carry back. A
    /// message sent again after a lost answer is the same message and is not stored twice.
    @discardableResult
    private func store(
        id: Uuid, channelID: Uuid, content: String, parentID: Uuid?, attachmentIDs: [Uuid]
    ) -> (message: Message, isNew: Bool) {
        if let existing = findMessage(id: id) { return (existing, false) }
        let now = Timestamp(Date())
        let attachments = attachmentIDs.compactMap { id -> Attachment? in
            guard let data = uploadedBlobs[id] else { return nil }
            return Attachment(
                fileName: "attachment-\(id.value.prefix(6)).jpg", height: nil, id: id, kind: .image,
                mimeType: "image/jpeg", sizeBytes: data.count, width: nil)
        }
        let created = Message(
            attachments: attachments, channelId: channelID, content: content, createdAt: now, deletedAt: nil,
            editedAt: nil, githubEvent: nil, id: id, mentions: [], parentId: parentID, reactions: [],
            sender: currentMePublicUser(), thread: nil)
        if let parentID {
            threadReplies[parentID, default: []].append(created)
            threadReplies[parentID]?.sort { $0.id < $1.id }
            updateMessage(id: parentID) { root in
                let previous = root.thread
                root.thread = ThreadSummary(
                    githubWork: previous?.githubWork, knowledge: previous?.knowledge,
                    lastReplyAt: now, replyCount: (previous?.replyCount ?? 0) + 1,
                    resolvedAt: previous?.resolvedAt, resolvedBy: previous?.resolvedBy)
            }
        } else {
            messagesByChannel[channelID, default: []].append(created)
            messagesByChannel[channelID]?.sort { $0.id < $1.id }
        }
        if let index = channels.firstIndex(where: { $0.id == channelID }) {
            channels[index].lastMessageAt = now
        }
        return (created, true)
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
        ).message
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
                    apnsNotifications: true, contentReports: true, forbiddenWords: true, messageReminders: true,
                    nativeFreshSignIn: true, notificationTypeFilters: true, personBlocking: true,
                    personalExportDownload: false, personalMessageDeletion: true, scheduledMessages: true),
                contractVersion: ContractConstants.contractVersion,
                minClient: ClientInfo.MinClient(
                    ios: .init(appVersion: nil, contractVersion: nil, downloadUrl: nil),
                    macos: ClientMinimum(appVersion: nil, contractVersion: nil, downloadUrl: nil)),
                server: ClientInfo.Server(version: "0.9.1-demo"))
            return jsonResponse(200, clientInfo)
        }

        if method == "GET" && path == "/api/instance" {
            let instance = InstanceInfo(
                allowedEmailDomains: [], displayName: "Purlay Enterprise Preview",
                privacyUrl: "https://purlay.app/privacy", requireAccountApproval: false,
                supportUrl: "https://purlay.app/support", termsUrl: "https://purlay.app/terms")
            return jsonResponse(200, instance)
        }

        // This device's push registration: taken and forgotten, as the server's does (nothing is sent from the demo).
        if method == "POST" && (path == "/api/push/apns/subscriptions" || path == "/api/push/apns/subscriptions/remove")
        {
            return HTTPResponse(status: 204)
        }
        if method == "POST" && path == "/api/native/token" {
            let cookie =
                "__Host-purlay_session=demo-session-0001; Path=/; Max-Age=2592000; HttpOnly; Secure; SameSite=Lax"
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
                if let wrapped = req.title { profile.title = wrapped }
                if let wrapped = req.status { profile.status = wrapped }
                if let wrapped = req.statusEmoji { profile.statusEmoji = wrapped }
                if let wrapped = req.timeZone { profile.timeZone = wrapped }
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
            let signIn = MySignIn(
                email: meUser.email, emailLinks: true, github: nil, google: true, hasPassword: true,
                oidc: false, twoFactor: true, twoFactorRequired: false)
            return jsonResponse(200, signIn)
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

        if method == "PUT" && path == "/api/me/locale" {
            return HTTPResponse(status: 204)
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
            return handleAttachmentRoute(method: method, path: path)
        }

        if method == "GET" && path == "/api/notifications" {
            let unreadOnly = query["unreadOnly"] == "true"
            let wsFilter = query["workspaceId"].flatMap { Uuid($0) }
            let typesFilter: Set<String>? = query["types"].map { Set($0.split(separator: ",").map(String.init)) }
            let wsChannels = Set(channels.filter { wsFilter == nil || $0.workspaceId == wsFilter }.map(\.id))
            let rows = notifications.filter { note in
                guard wsChannels.contains(note.channelId), !moderation.isBlocked(note.message.sender) else {
                    return false
                }
                if unreadOnly && note.readAt != nil { return false }
                if let typesFilter, !typesFilter.contains(note.type.rawValue) { return false }
                return true
            }
            .sorted { $0.createdAt.date > $1.createdAt.date }
            return jsonResponse(200, NotificationPage(data: rows, nextCursor: nil))
        }

        if method == "PUT" && path == "/api/notifications/read" {
            if refuseOnce("notifications-read") { return refusal() }
            let readStamp = Timestamp(Date())
            let req = request.body.flatMap { try? decoder.decode(ReadNotificationsRequest.self, from: $0) }
            let wantedIDs = req?.ids.map(Set.init)
            let wantedWS = req?.workspaceId
            let boundary = req?.before.flatMap { before in notifications.first { $0.id == before }?.createdAt }
            var affectedChannels = Set<Uuid>()
            for index in notifications.indices where notifications[index].readAt == nil {
                let note = notifications[index]
                let wanted: Bool
                if let wantedIDs {
                    wanted = wantedIDs.contains(note.id)
                } else if let wantedWS {
                    let inWorkspace = channels.first { $0.id == note.channelId }?.workspaceId == wantedWS
                    wanted = inWorkspace && (boundary.map { note.createdAt <= $0 } ?? true)
                } else {
                    wanted = true
                }
                guard wanted else { continue }
                notifications[index].readAt = readStamp
                affectedChannels.insert(note.channelId)
            }
            for idx in channels.indices where affectedChannels.contains(channels[idx].id) {
                guard var state = channels[idx].state else { continue }
                let channelID = channels[idx].id
                state.unreadMentionCount = notifications.filter { $0.channelId == channelID && $0.readAt == nil }.count
                if state.unreadMentionCount == 0 { state.unreadCount = 0 }
                channels[idx].state = state
            }
            return HTTPResponse(status: 204)
        }

        return HTTPResponse(status: 204)
    }

    private func handleWorkspaceRoute(method: String, path: String, query: [String: String], body: Data?)
        -> HTTPResponse
    {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 4, let workspaceID = Uuid(parts[2]) else {
            return HTTPResponse(status: 404)
        }
        let suffix = parts.dropFirst(3).joined(separator: "/")

        switch (method, suffix) {
        case ("GET", "channels"):
            let list = channels.filter { $0.workspaceId == workspaceID }
            return jsonResponse(200, list)
        case ("POST", "channels"):
            guard let body, let req = try? decoder.decode(CreateChannelRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            let normalized = req.name.lowercased()
            if channels.contains(where: { $0.workspaceId == workspaceID && ($0.name ?? "").lowercased() == normalized })
            {
                return jsonResponse(
                    409,
                    [
                        "error": [
                            "code": ErrorCode.channelNameTaken.rawValue, "message": "Channel name is already taken.",
                        ]
                    ])
            }
            nextSeq += 1
            let newID = DemoBackend.uuid(nextSeq)
            let channelType: ChannelType = (req.type == .private) ? .`private` : .`public`
            let created = Channel(
                codeRepository: nil, id: newID, incident: nil, lastMessageAt: Timestamp(Date()), memberCount: 1,
                name: req.name, notificationLevel: .all, onlyAdminsPost: false, peer: nil, peers: [],
                sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: nil, unreadCount: 0, unreadMentionCount: 0),
                topic: req.topic, type: channelType, workspaceId: workspaceID)
            channels.append(created)
            messagesByChannel[newID] = []
            return jsonResponse(201, created)
        case ("POST", "conversations"), ("POST", "dms"):
            guard let body, let req = try? decoder.decode(OpenConversationRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            let people = workspaceUsers().filter { req.userIds.contains($0.id) }
            if people.count == 1, let peer = people.first,
                let existing = channels.first(where: {
                    $0.workspaceId == workspaceID && $0.type == .directMessage && $0.peer?.id == peer.id
                })
            {
                return jsonResponse(200, existing)
            }
            nextSeq += 1
            let dmID = DemoBackend.uuid(nextSeq)
            let dm = Channel(
                codeRepository: nil, id: dmID, incident: nil, lastMessageAt: Timestamp(Date()),
                memberCount: max(1, people.count + 1), name: nil, notificationLevel: .all, onlyAdminsPost: false,
                peer: people.count == 1 ? people.first : nil, peers: people, sidebarGroupId: nil, starred: false,
                state: ChannelState(lastReadMessageId: nil, unreadCount: 0, unreadMentionCount: 0),
                topic: nil, type: .directMessage, workspaceId: workspaceID)
            channels.append(dm)
            messagesByChannel[dmID] = []
            return jsonResponse(201, dm)
        case ("GET", "members"):
            let joined = Timestamp(Date().addingTimeInterval(-86400 * 30))
            let list =
                [
                    WorkspaceMember(joinedAt: joined, profile: profile, role: .owner, user: currentMePublicUser()),
                    WorkspaceMember(
                        joinedAt: joined,
                        profile: Profile(
                            status: "In design review", statusEmoji: nil, statusUntil: nil, timeZone: "Europe/Istanbul",
                            title: "VP Product"),
                        role: .admin, user: selinUser),
                    WorkspaceMember(
                        joinedAt: joined,
                        profile: Profile(
                            status: "Shipping Liquid Glass", statusEmoji: nil, statusUntil: nil,
                            timeZone: "Europe/Istanbul", title: "Staff iOS"),
                        role: .member, user: mertUser),
                    WorkspaceMember(
                        joinedAt: joined,
                        profile: Profile(
                            status: "Q4 Launch", statusEmoji: nil, statusUntil: nil, timeZone: "Europe/Istanbul",
                            title: "Growth Lead"),
                        role: .member, user: elifUser),
                ]
                + peers.all.map {
                    WorkspaceMember(
                        joinedAt: joined,
                        profile: Profile(
                            status: nil, statusEmoji: nil, statusUntil: nil, timeZone: "Europe/Istanbul", title: nil),
                        role: .member, user: $0)
                }
            return jsonResponse(200, list)
        case ("GET", "channel-groups"):
            return jsonResponse(200, ChannelGroupPage(data: [], nextCursor: nil))
        case ("GET", "presence"):
            let reachable = [selinUser, mertUser, elifUser] + peers.online + peers.away
            let changes = ([meUser.id] + reachable.map(\.id)).map { id in
                PresenceChange(
                    away: id == elifUser.id || peers.away.contains { $0.id == id }, online: true, userId: id,
                    version: 1)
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
            let unread = reportEntries.count { $0.readAt == nil }
            let entries = reportEntries.filter { query["unreadOnly"] != "true" || $0.readAt == nil }
            guard workspaceID == acmeLabsID else {
                return jsonResponse(200, InboxPage(data: [], nextCursor: nil, unreadCount: 0))
            }
            return jsonResponse(200, InboxPage(data: entries, nextCursor: nil, unreadCount: unread))
        case ("POST", "inbox/read"):
            let req = body.flatMap { try? decoder.decode(MarkInboxReadRequest.self, from: $0) }
            for index in reportEntries.indices where req?.ids?.contains(reportEntries[index].id) ?? true {
                reportEntries[index].readAt = Timestamp(Date())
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
            let channelFilter = query["channelId"].flatMap { Uuid($0) }
            // Newest root first, as the server orders them (`unresolvedIn`, by the root's id, descending).
            let unresolved = allRoots.filter {
                $0.thread != nil && $0.thread?.resolvedAt == nil && !moderation.isBlocked($0.sender)
                    && (channelFilter == nil || $0.channelId == channelFilter)
            }
            .sorted { $0.id > $1.id }
            return jsonResponse(200, UnresolvedPage(data: unresolved, nextCursor: nil))
        case ("GET", "search"):
            return jsonResponse(200, searchPage(workspaceID: workspaceID, query: query))
        case ("GET", "saved-searches"):
            return jsonResponse(200, SavedSearchPage(data: [], nextCursor: nil))
        case ("GET", "reminders"):
            return jsonResponse(200, reminders)
        case ("GET", "scheduled"):
            return jsonResponse(200, scheduledMessages)
        case ("PUT", "time-zone"):
            let req = body.flatMap { try? decoder.decode(SetWorkspaceTimeZoneRequest.self, from: $0) }
            let tz = req?.timeZone
            workspaceTimeZones[workspaceID] = tz
            profile.timeZone = tz
            return jsonResponse(200, WorkspaceTimeZoneSetting(effectiveTimeZone: tz ?? "UTC", timeZone: tz))
        case ("GET", "find"):
            return jsonResponse(200, findAcrossSources(workspaceID: workspaceID, query: query))
        case ("POST", "uploads"):
            guard let idText = query["id"], let uploadID = Uuid(idText) else {
                return HTTPResponse(status: 400)
            }
            let raw = body ?? Data()
            uploadedBlobs[uploadID] = raw
            let name = query["name"] ?? "upload.jpg"
            let kind: AttachmentKind =
                name.lowercased().hasSuffix(".pdf") || name.lowercased().hasSuffix(".txt") ? .file : .image
            let mime = kind == .file ? "application/pdf" : "image/jpeg"
            let attachment = Attachment(
                fileName: name, height: nil, id: uploadID, kind: kind, mimeType: mime,
                sizeBytes: raw.count, width: nil)
            return jsonResponse(201, attachment)
        default:
            if let projectResponse = handleWorkspaceProjectRoute(
                method: method, workspaceID: workspaceID, rest: suffix, query: query, body: body)
            {
                return projectResponse
            }
            return HTTPResponse(status: 204)
        }
    }

    private func handleChannelRoute(method: String, path: String, query: [String: String], body: Data?) -> HTTPResponse
    {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 4, let channelID = Uuid(parts[2]) else {
            return HTTPResponse(status: 404)
        }
        let suffix = parts.dropFirst(3).joined(separator: "/")

        switch (method, suffix) {
        case ("GET", "messages"):
            return jsonResponse(200, rootPage(channelID: channelID, query: query))
        case ("POST", "messages"):
            guard let body, let req = try? decoder.decode(SendMessageRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            if let refusal = refusal(of: req.content, channelID: channelID) {
                return DemoModeration.response(refusal)
            }
            let stored = store(
                id: req.id, channelID: channelID, content: req.content, parentID: req.parentId,
                attachmentIDs: req.attachmentIds ?? [])
            return jsonResponse(201, stored.message)
        case ("GET", "changes"):
            let list = (messagesByChannel[channelID] ?? []).map(moderation.asRead)
            return jsonResponse(200, ChangePage(asOf: Timestamp(Date()), data: list, nextCursor: nil))
        case ("GET", "pins"):
            return jsonResponse(200, pinsByChannel[channelID] ?? [])
        case ("GET", "bookmarks"):
            return jsonResponse(200, bookmarksByChannel[channelID] ?? [])
        case ("POST", "bookmarks"):
            guard let body, let req = try? decoder.decode(AddBookmarkRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            nextSeq += 1
            let bookmark = ChannelBookmark(
                addedAt: Timestamp(Date()), addedBy: currentMePublicUser(), channelId: channelID,
                id: DemoBackend.uuid(nextSeq), title: req.title, url: req.url)
            bookmarksByChannel[channelID, default: []].append(bookmark)
            return jsonResponse(201, bookmark)
        case ("GET", "members"):
            let members = ([currentMePublicUser(), selinUser, mertUser, elifUser] + peers.all).map {
                ChannelMember(joinedAt: Timestamp(Date().addingTimeInterval(-86400 * 14)), user: $0)
            }
            return jsonResponse(200, members)
        case ("POST", "members"):
            if let index = channels.firstIndex(where: { $0.id == channelID }) {
                channels[index].memberCount += 1
            }
            return HTTPResponse(status: 204)
        case ("GET", "files"):
            let msgs = messagesByChannel[channelID] ?? []
            let files: [ChannelFile] = msgs.flatMap { message in
                let sender = message.sender ?? selinUser
                return message.attachments.map {
                    ChannelFile(
                        attachment: $0, messageId: message.id, parentId: message.parentId, sender: sender,
                        sentAt: message.createdAt)
                }
            }
            return jsonResponse(200, FilePage(data: files, nextCursor: nil))
        case ("POST", "join"):
            if let index = channels.firstIndex(where: { $0.id == channelID }) {
                let lastID = messagesByChannel[channelID]?.last?.id
                channels[index].state = ChannelState(lastReadMessageId: lastID, unreadCount: 0, unreadMentionCount: 0)
                return jsonResponse(200, channels[index])
            }
            return HTTPResponse(status: 404)
        case ("POST", "leave"):
            if let index = channels.firstIndex(where: { $0.id == channelID }) {
                channels[index].state = nil
            }
            return HTTPResponse(status: 204)
        case ("PUT", "read"):
            let readStamp = Timestamp(Date())
            for idx in notifications.indices
            where notifications[idx].channelId == channelID && notifications[idx].readAt == nil {
                notifications[idx].readAt = readStamp
            }
            if let index = channels.firstIndex(where: { $0.id == channelID }) {
                let lastID = messagesByChannel[channelID]?.last?.id
                channels[index].state = ChannelState(lastReadMessageId: lastID, unreadCount: 0, unreadMentionCount: 0)
                if let updated = channels[index].state {
                    return jsonResponse(200, updated)
                }
            }
            return jsonResponse(200, ChannelState(lastReadMessageId: nil, unreadCount: 0, unreadMentionCount: 0))
        case ("PUT", "star"), ("DELETE", "star"):
            if refuseOnce("star") { return refusal() }
            if let index = channels.firstIndex(where: { $0.id == channelID }) {
                channels[index].starred = (method == "PUT")
            }
            return HTTPResponse(status: 204)
        case ("PUT", "notification-level"):
            if let index = channels.firstIndex(where: { $0.id == channelID }),
                let body,
                let req = try? decoder.decode(SetNotificationLevelRequest.self, from: body)
            {
                channels[index].notificationLevel = req.level
            }
            return HTTPResponse(status: 204)
        default:
            let parts = suffix.split(separator: "/").map(String.init)
            if method == "DELETE", parts.count == 2, parts[0] == "bookmarks", let bookmarkID = Uuid(parts[1]) {
                bookmarksByChannel[channelID]?.removeAll { $0.id == bookmarkID }
                return HTTPResponse(status: 204)
            }
            if parts.first == "scheduled", parts.count >= 2, let scheduledID = Uuid(parts[1]) {
                if method == "PUT", parts.count == 2,
                    let body, let req = try? decoder.decode(ScheduleMessageRequest.self, from: body)
                {
                    let now = Timestamp(Date())
                    if let idx = scheduledMessages.firstIndex(where: { $0.id == scheduledID }) {
                        scheduledMessages[idx].content = req.content
                        scheduledMessages[idx].sendAt = req.sendAt
                        scheduledMessages[idx].updatedAt = now
                        return jsonResponse(200, scheduledMessages[idx])
                    }
                    let created = ScheduledMessage(
                        attachments: [], channelId: channelID, content: req.content, createdAt: now,
                        failureCode: nil, id: scheduledID, parentId: req.parentId, sendAt: req.sendAt,
                        sentMessageId: nil, state: .pending, updatedAt: now)
                    scheduledMessages.insert(created, at: 0)
                    return jsonResponse(200, created)
                }
                if method == "POST", parts.count == 3, parts[2] == "send" {
                    if let idx = scheduledMessages.firstIndex(where: { $0.id == scheduledID }) {
                        let item = scheduledMessages.remove(at: idx)
                        let (sent, _) = store(
                            id: DemoBackend.uuid(nextSeq + 1), channelID: item.channelId, content: item.content,
                            parentID: item.parentId, attachmentIDs: item.attachments.map(\.id))
                        nextSeq += 1
                        return jsonResponse(200, sent)
                    }
                    return HTTPResponse(status: 404)
                }
                if method == "DELETE", parts.count == 2 {
                    scheduledMessages.removeAll { $0.id == scheduledID }
                    return HTTPResponse(status: 204)
                }
            }
            return HTTPResponse(status: 204)
        }
    }

    private func handleMessageRoute(method: String, path: String, query: [String: String], body: Data?)
        -> HTTPResponse
    {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count >= 3, let messageID = Uuid(parts[2]) else {
            return HTTPResponse(status: 404)
        }
        let suffix = parts.dropFirst(3).joined(separator: "/")

        if method == "PATCH" && suffix.isEmpty {
            guard let body, let req = try? decoder.decode(EditMessageRequest.self, from: body) else {
                return HTTPResponse(status: 400)
            }
            if let target = findMessage(id: messageID),
                let refusal = refusal(of: req.content, channelID: target.channelId)
            {
                return DemoModeration.response(refusal)
            }
            let editedStamp = Timestamp(Date())
            let priorContent = findMessage(id: messageID)?.content
            if let updated = updateMessage(
                id: messageID,
                { msg in
                    msg.content = req.content
                    msg.editedAt = editedStamp
                })
            {
                if let priorContent, priorContent != req.content {
                    nextSeq += 1
                    messageVersionsByID[messageID, default: []].insert(
                        MessageVersion(content: priorContent, id: DemoBackend.uuid(nextSeq), replacedAt: editedStamp),
                        at: 0)
                }
                let socket = activeSocket
                let payload = MessageRevisedFrame.Payload(
                    channelId: updated.channelId, content: updated.content, deletedAt: updated.deletedAt,
                    editedAt: editedStamp, mentions: updated.mentions, messageId: updated.id,
                    parentId: updated.parentId)
                let frame = ServerFrame.messageRevised(
                    MessageRevisedFrame(data: payload, ts: Date().timeIntervalSince1970 * 1000, version: 2))
                Task { @MainActor in socket?.push(frame) }
                return jsonResponse(200, updated)
            }
            return HTTPResponse(status: 404)
        }

        if method == "GET" && suffix == "versions" {
            return jsonResponse(200, MessageVersionPage(data: messageVersionsByID[messageID] ?? [], nextCursor: nil))
        }

        if suffix == "reminder" {
            if method == "PUT", let msg = findMessage(id: messageID),
                let body, let req = try? decoder.decode(SetMessageReminderRequest.self, from: body)
            {
                reminders.removeAll { $0.message.id == messageID }
                nextSeq += 1
                let created = MessageReminder(
                    createdAt: Timestamp(Date()), id: DemoBackend.uuid(nextSeq), message: msg, remindAt: req.remindAt)
                reminders.insert(created, at: 0)
                return jsonResponse(200, created)
            }
            if method == "DELETE" {
                reminders.removeAll { $0.message.id == messageID }
                return HTTPResponse(status: 204)
            }
        }

        if method == "DELETE" && suffix.isEmpty {
            let deletedStamp = Timestamp(Date())
            if let updated = updateMessage(
                id: messageID,
                { msg in
                    msg.deletedAt = deletedStamp
                    msg.content = ""
                })
            {
                let socket = activeSocket
                let payload = MessageRevisedFrame.Payload(
                    channelId: updated.channelId, content: "", deletedAt: deletedStamp,
                    editedAt: updated.editedAt, mentions: [], messageId: updated.id, parentId: updated.parentId)
                let frame = ServerFrame.messageRevised(
                    MessageRevisedFrame(data: payload, ts: Date().timeIntervalSince1970 * 1000, version: 2))
                Task { @MainActor in socket?.push(frame) }
            }
            return HTTPResponse(status: 204)
        }

        if method == "PUT" && suffix == "hidden" {
            if let updated = updateMessage(id: messageID, { $0.hiddenForMe = true }) {
                return jsonResponse(200, updated)
            }
            return HTTPResponse(status: 404)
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

        if method == "GET" && suffix == "around" {
            guard let target = findMessage(id: messageID) else { return HTTPResponse(status: 404) }
            return jsonResponse(200, window(around: target))
        }

        if method == "POST" && suffix == "link-preview" {
            let preview = WebLinkPreview(
                description:
                    "Interactive Glass surfaces, 120Hz media decoding, and unified Enterprise UX across iPhone and iPad.",
                imageUrl: nil, title: "Introducing Purlay for iOS 27 & Liquid Glass")
            return jsonResponse(200, Optional(preview))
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
            return HTTPResponse(status: 404)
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
                let requested = body.flatMap { try? decoder.decode(SaveMessageRequest.self, from: $0).state }
                let desiredState = requested.map { SavedState(rawValue: $0.rawValue) } ?? .inProgress
                if let idx = savedItems.firstIndex(where: { $0.message.id == messageID }) {
                    savedItems[idx].state = desiredState
                } else {
                    nextSeq += 1
                    savedItems.insert(
                        SavedItem(
                            id: DemoBackend.uuid(nextSeq), message: msg, savedAt: Timestamp(Date()),
                            state: desiredState),
                        at: 0)
                }
            } else if method == "DELETE" {
                savedItems.removeAll { $0.message.id == messageID }
            }
            return HTTPResponse(status: 204)
        }

        if suffix == "pin", let msg = findMessage(id: messageID) {
            if method == "PUT" {
                let mePublic = currentMePublicUser()
                if !(pinsByChannel[msg.channelId] ?? []).contains(where: { $0.message.id == messageID }) {
                    pinsByChannel[msg.channelId, default: []].insert(
                        PinnedMessage(message: msg, pinnedAt: Timestamp(Date()), pinnedBy: mePublic), at: 0)
                }
            } else if method == "DELETE" {
                pinsByChannel[msg.channelId]?.removeAll { $0.message.id == messageID }
            }
            return HTTPResponse(status: 204)
        }

        return HTTPResponse(status: 204)
    }

    private func pageSize(_ query: [String: String]) -> Int {
        let limits = ContractConstants.pageLimit
        return min(max(query["limit"].flatMap(Int.init) ?? limits.default, 1), limits.max)
    }

    /// A channel's root messages as the server pages them: newest first, `before` reading older ones, and `after` (a replay)
    /// reading newer ones oldest first. `nextCursor` is set while more lie beyond the page, and is the page's last id.
    private func rootPage(channelID: Uuid, query: [String: String]) -> MessagePage {
        let roots = (messagesByChannel[channelID] ?? []).map(moderation.asRead).sorted { $0.id < $1.id }
        let size = pageSize(query)
        if let after = query["after"].flatMap({ Uuid($0) }) {
            let newer = roots.filter { $0.id > after }
            let page = Array(newer.prefix(size))
            return MessagePage(data: page, nextCursor: newer.count > size ? page.last?.id : nil)
        }
        let older = query["before"].flatMap { Uuid($0) }.map { before in roots.filter { $0.id < before } } ?? roots
        let page = Array(older.suffix(size))
        return MessagePage(data: page.reversed(), nextCursor: older.count > size ? page.first?.id : nil)
    }

    /// The replies of a root: oldest first, or newest first when read `before` a reply.
    private func replyPage(rootID: Uuid, query: [String: String]) -> MessagePage {
        let replies = (threadReplies[rootID] ?? []).map(moderation.asRead).sorted { $0.id < $1.id }
        let size = pageSize(query)
        if let before = query["before"].flatMap({ Uuid($0) }) {
            let older = replies.filter { $0.id < before }
            let page = Array(older.suffix(size))
            return MessagePage(data: page.reversed(), nextCursor: older.count > size ? page.first?.id : nil)
        }
        let newer = query["after"].flatMap { Uuid($0) }.map { after in replies.filter { $0.id > after } } ?? replies
        let page = Array(newer.prefix(size))
        return MessagePage(data: page, nextCursor: newer.count > size ? page.last?.id : nil)
    }

    /// The feed around a message: the root it lives under with `messageWindowSide` roots either side, newest first. A cursor is
    /// set only while that end is not in the window.
    private func window(around target: Message) -> MessageWindow {
        let roots = (messagesByChannel[target.channelId] ?? []).map(moderation.asRead).sorted { $0.id < $1.id }
        let rootID = target.parentId ?? target.id
        guard let position = roots.firstIndex(where: { $0.id == rootID }) else {
            return MessageWindow(data: [target], newerCursor: nil, olderCursor: nil, target: target)
        }
        let side = ContractConstants.messageWindowSide
        let first = max(0, position - side)
        let last = min(roots.count - 1, position + side)
        let shown = Array(roots[first...last])
        return MessageWindow(
            data: shown.reversed(),
            newerCursor: last < roots.count - 1 ? shown.last?.id : nil,
            olderCursor: first > 0 ? shown.first?.id : nil,
            target: target)
    }

    private func handleAttachmentRoute(method: String, path: String) -> HTTPResponse {
        let parts = path.split(separator: "/").map(String.init)
        guard method == "GET", parts.count >= 3, let attachmentID = Uuid(parts[2]) else {
            return HTTPResponse(status: 204)
        }
        if let uploaded = uploadedBlobs[attachmentID] {
            return HTTPResponse(status: 200, headers: ["content-type": "image/jpeg"], body: uploaded)
        }
        if attachmentID == specAttachmentID {
            return HTTPResponse(status: 200, headers: ["content-type": "application/pdf"], body: demoPDF)
        }
        return HTTPResponse(status: 200, headers: ["content-type": "image/png"], body: demoImagePNG)
    }

    /// Newest first, `before` is the id of the last hit of the page before. Honours every filter the app sends.
    private func searchPage(workspaceID: Uuid, query: [String: String]) -> SearchPage {
        let needle = (query["q"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let channelFilter = query["channelId"].flatMap { Uuid($0) }
        let senderFilter = query["senderId"].flatMap { Uuid($0) }
        let since = query["since"].flatMap { Timestamp($0) }
        let until = query["until"].flatMap { Timestamp($0) }
        let repository = query["repository"]?.lowercased()
        let requested = query["limit"].flatMap { Int($0) } ?? ContractConstants.pageLimit.default
        let limit = min(max(requested, 1), ContractConstants.pageLimit.max)

        let wsChannelIDs = channels.filter {
            $0.workspaceId == workspaceID && (channelFilter == nil || $0.id == channelFilter)
        }.map(\.id)
        let wsSet = Set(wsChannelIDs)
        var pool: [Message] = wsChannelIDs.flatMap { messagesByChannel[$0] ?? [] }
        for (parentID, replies) in threadReplies
        where findMessage(id: parentID).map({ wsSet.contains($0.channelId) }) == true {
            pool.append(contentsOf: replies)
        }

        let hits = pool.filter { message in
            guard message.deletedAt == nil, !moderation.isBlocked(message.sender) else { return false }
            if let senderFilter, message.sender?.id != senderFilter { return false }
            if let since, message.createdAt < since { return false }
            if let until, message.createdAt >= until { return false }
            switch query["kind"] {
            case "code": if !message.content.contains("```") { return false }
            case "file": if message.attachments.isEmpty { return false }
            default: break
            }
            if query["question"] == "yes", !message.content.contains("?") { return false }
            switch query["status"] {
            case "resolved": if message.thread?.resolvedAt == nil { return false }
            case "open": if message.thread == nil || message.thread?.resolvedAt != nil { return false }
            default: break
            }
            if let repository, !repository.isEmpty, repositoryName(of: message)?.lowercased() != repository {
                return false
            }
            return needle.isEmpty || Self.matches(message.content, needle)
        }
        .sorted { ($0.createdAt, $0.id) > ($1.createdAt, $1.id) }

        let start = query["before"].flatMap { Uuid($0) }.flatMap { cursor in
            hits.firstIndex { $0.id == cursor }.map { $0 + 1 }
        }
        let page = Array(hits.dropFirst(start ?? 0).prefix(limit))
        let hasMore = (start ?? 0) + page.count < hits.count
        return SearchPage(data: page, nextCursor: hasMore ? page.last?.id : nil)
    }

    /// Blind to case and to accents, the dotless "ı" and the dotted "İ" included, so "toplanti" finds "toplantı".
    private static func matches(_ content: String, _ needle: String) -> Bool {
        folded(content).contains(folded(needle))
    }

    private static func folded(_ text: String) -> String {
        text.replacingOccurrences(of: "İ", with: "i").replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    private func repositoryName(of message: Message) -> String? {
        switch message.githubEvent {
        case .push(let event): return event.repository
        case .pullRequest(let event): return event.repository
        case .issues(let event): return event.repository
        case .release(let event): return event.repository
        case .unknown, nil: return channels.first { $0.id == message.channelId }?.codeRepository
        }
    }

    private func currentMePublicUser() -> User {
        User(avatarUrl: nil, displayName: meUser.displayName, id: meUser.id, username: meUser.username)
    }

    private func workspaceUsers() -> [User] {
        [currentMePublicUser(), selinUser, mertUser, elifUser] + peers.all
    }

    /// True the first time a route asks while the opt-in is on, so one action fails and the retry works.
    private func refuseOnce(_ route: String) -> Bool {
        guard refusesOnce, !refusedRoutes.contains(route) else { return false }
        refusedRoutes.insert(route)
        return true
    }

    private func refusal() -> HTTPResponse {
        jsonResponse(500, ["error": ["code": ErrorCode.`internal`.rawValue, "message": "Demo refusal."]])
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
            memberships: memberships,
            modules: [.chat, .projects], mustEnrolTwoFactor: false, nameFromGitHub: false, profile: profile,
            scheduledDeletions: [], user: meUser)
    }

    /// A root's thread as it stands now, for the summary sent after a reply.
    func threadSummary(of root: Uuid) -> ThreadSummary? {
        findMessage(id: root)?.thread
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

    private func handleWorkspaceProjectRoute(
        method: String, workspaceID: Uuid, rest: String, query: [String: String], body: Data?
    ) -> HTTPResponse? {
        let parts = rest.split(separator: "/").map(String.init)
        guard let head = parts.first else { return nil }
        let now = Timestamp(Date())
        let wsProjects = projectsByWorkspace[workspaceID] ?? []
        let wsProjectIDs = Set(wsProjects.map(\.id))

        switch head {
        case "project-overview":
            let zone = workspaceTimeZones[workspaceID] ?? profile.timeZone ?? "UTC"
            let today = ProjectDateKey.todayString(timeZoneIdentifier: zone)
            let rows = wsProjects.filter { $0.archivedAt == nil }.map { project in
                let items = workItems.filter { $0.projectId == project.id }
                let done = items.count { $0.state == .done }
                let open = items.count { $0.state == .open }
                let overdue = items.count { $0.state == .open && ($0.dueOn.map { $0 < today } ?? false) }
                return OverviewRow(
                    cause: nil, containerItems: 0, date: project.dueOn, daysOver: nil, doneItems: done,
                    dueOn: project.dueOn, finishedAt: nil, health: overdue > 0 ? .atRisk : .onTrack,
                    leadId: project.leadId,
                    name: project.name, openItems: open, overdueItems: overdue, projectId: project.id,
                    reason: nil, stage: "Milestone 1", stageDueOn: project.dueOn, totalItems: items.count)
            }
            let mine = workItems.count {
                $0.assigneeId == meUser.id && $0.state == .open
                    && ($0.projectId == nil || wsProjectIDs.contains($0.projectId ?? workspaceID))
            }
            let noProject = workItems.count { $0.projectId == nil && $0.state == .open }
            let people = [currentMePublicUser(), selinUser, mertUser, elifUser]
            let overview = ProjectOverview(
                myOpenCount: mine, noProjectCount: noProject, people: people, rows: rows,
                takenKeys: wsProjects.map(\.key))
            return jsonResponse(200, overview)

        case "project-dashboard":
            let zone = workspaceTimeZones[workspaceID] ?? profile.timeZone ?? "UTC"
            let today = ProjectDateKey.todayString(timeZoneIdentifier: zone)
            if parts.count == 2 && parts[1] == "items" {
                let items = workItems.filter { $0.state == .open && $0.projectId != nil }
                    .compactMap { item -> DashboardItem? in
                        guard let pid = item.projectId,
                            let proj = wsProjects.first(where: { $0.id == pid })
                        else { return nil }
                        let key = item.number.map { "\(proj.key)-\($0)" } ?? proj.key
                        return DashboardItem(
                            assigneeId: item.assigneeId, completedOn: nil, dueOn: item.dueOn, id: item.id,
                            key: key, kind: .doing, projectId: pid, status: "In Progress", title: item.title)
                    }
                return jsonResponse(
                    200,
                    DashboardItemPage(
                        data: items, nextCursor: nil,
                        people: [currentMePublicUser(), selinUser, mertUser, elifUser]))
            }
            let dashboardProjects = wsProjects.filter { $0.archivedAt == nil }.map { proj in
                let items = workItems.filter { $0.projectId == proj.id && $0.state == .open }
                let detail = projectDetails[proj.id]
                let doingID = detail?.statuses.first { $0.name == "In Progress" }?.id
                let reviewID = detail?.statuses.first { $0.name == "Review" }?.id
                let doing = items.count { $0.statusId == doingID }
                let review = items.count { $0.statusId == reviewID }
                let todo = max(0, items.count - doing - review)
                return DashboardProject(
                    blocked: nil, created: [], due: [], finished: [],
                    lateForStage: .init(count: 0, first: nil), next: nil,
                    noDue: items.count { $0.dueOn == nil }, overdue: [], projectId: proj.id,
                    stages: [], status: .init(doing: doing, review: review, todo: todo),
                    templateId: nil, templateName: proj.templateName)
            }
            return jsonResponse(
                200,
                ProjectDashboard(
                    people: [currentMePublicUser(), selinUser, mertUser, elifUser],
                    projects: dashboardProjects, today: today,
                    window: .init(dueTo: today, from: today, since: today), zone: zone))

        case "my-work":
            if parts.count >= 2 && parts[1] == "placements" {
                let jsonObj = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                if parts.count == 3, let itemID = Uuid(parts[2]) {
                    if method == "PUT" {
                        let sec = MyWorkSectionKey(rawValue: jsonObj?["section"] as? String ?? "today")
                        let placement = MyWorkPlacement(rank: "a0", section: sec, updatedAt: now)
                        myWorkPlacements[itemID.value] = placement
                        return jsonResponse(200, PlacedMyWork(itemId: itemID, placement: placement))
                    }
                    if method == "DELETE" {
                        myWorkPlacements.removeValue(forKey: itemID.value)
                        return HTTPResponse(status: 204)
                    }
                }
                if method == "PUT", parts.count == 2 {
                    let entries = jsonObj?["placements"] as? [[String: Any]] ?? []
                    var out: [PlacedMyWork] = []
                    for entry in entries {
                        guard let idStr = entry["itemId"] as? String, let uid = Uuid(idStr) else { continue }
                        if let secStr = entry["section"] as? String {
                            let placement = MyWorkPlacement(
                                rank: "a0", section: MyWorkSectionKey(rawValue: secStr), updatedAt: now)
                            myWorkPlacements[idStr] = placement
                            out.append(PlacedMyWork(itemId: uid, placement: placement))
                        } else {
                            myWorkPlacements.removeValue(forKey: idStr)
                            out.append(PlacedMyWork(itemId: uid, placement: nil))
                        }
                    }
                    return jsonResponse(200, PlacedMyWorkBulk(placements: out))
                }
                return HTTPResponse(status: 404)
            }
            // `state=done` with `completedFrom` is the Done Lately section (D-413): what I finished since then, newest first.
            let state = WorkItemState(rawValue: query["state"] ?? "open")
            let since = query["completedFrom"].flatMap(DemoBackend.instant)
            let mine = workItems.filter { item in
                guard item.assigneeId == meUser.id, item.state == state,
                    item.projectId.map(wsProjectIDs.contains) ?? true
                else { return false }
                guard let since else { return true }
                return item.completedAt.map { $0.date >= since } ?? false
            }.sorted { ($0.completedAt?.date ?? .distantPast) > ($1.completedAt?.date ?? .distantPast) }
            return jsonResponse(
                200,
                MyWorkPage(
                    blocked: blockedMap(for: mine), data: mine, nextCursor: nil, placements: myWorkPlacements))

        case "projects":
            let projectID = parts.count >= 2 ? Uuid(parts[1]) : nil
            if parts.count == 3, parts[2] == "statuses", let pid = projectID {
                guard method == "PUT" else { return HTTPResponse(status: 405) }
                return putStatuses(projectID: pid, body: body)
            }
            switch (method, projectID) {
            case ("GET", nil):
                let wantArchived = query["archived"] == "true"
                let filtered = wsProjects.filter { ($0.archivedAt != nil) == wantArchived }
                return jsonResponse(200, ProjectPage(data: filtered, nextCursor: nil))
            case ("POST", nil):
                guard let body, let req = try? decoder.decode(CreateProjectRequest.self, from: body) else {
                    return HTTPResponse(status: 400)
                }
                nextSeq += 1
                let pid = DemoBackend.uuid(nextSeq)
                let key = (req.key?.isEmpty == false ? req.key : nil) ?? String(req.name.prefix(3)).uppercased()
                let proj = Project(
                    archivedAt: nil, createdAt: now, createdBy: meUser.id, description: "",
                    dueOn: req.dueOn ?? nil, id: pid, key: key, leadId: (req.leadId ?? nil) ?? meUser.id,
                    name: req.name, startsOn: req.startsOn ?? nil, templateName: nil, updatedAt: now)
                let detail = ProjectDetail(
                    archivedAt: nil, createdAt: now, createdBy: meUser.id, description: "",
                    dueOn: proj.dueOn, id: pid, itemCounts: .init(done: 0, finishedAt: nil, open: 0, total: 0),
                    key: key, leadId: proj.leadId, name: proj.name,
                    people: [currentMePublicUser(), selinUser, mertUser, elifUser],
                    startsOn: proj.startsOn, statuses: DemoBackend.defaultStatuses(seedBase: nextSeq * 10),
                    templateName: nil, types: DemoBackend.defaultTypes(seedBase: nextSeq * 10 + 5), updatedAt: now)
                projectsByWorkspace[workspaceID, default: []].insert(proj, at: 0)
                projectDetails[pid] = detail
                return jsonResponse(201, detail)
            case ("GET", let pid?):
                if let detail = projectDetails[pid] { return jsonResponse(200, detail) }
                guard let proj = wsProjects.first(where: { $0.id == pid }) else { return HTTPResponse(status: 404) }
                let detail = ProjectDetail(
                    archivedAt: proj.archivedAt, createdAt: proj.createdAt, createdBy: proj.createdBy,
                    description: proj.description, dueOn: proj.dueOn, id: proj.id,
                    itemCounts: .init(done: 0, finishedAt: nil, open: 0, total: 0), key: proj.key,
                    leadId: proj.leadId, name: proj.name, people: [currentMePublicUser(), selinUser, mertUser],
                    startsOn: proj.startsOn, statuses: DemoBackend.defaultStatuses(seedBase: 43_000),
                    templateName: proj.templateName, types: DemoBackend.defaultTypes(seedBase: 44_000),
                    updatedAt: proj.updatedAt)
                projectDetails[pid] = detail
                return jsonResponse(200, detail)
            case ("PATCH", let pid?):
                guard var list = projectsByWorkspace[workspaceID],
                    let idx = list.firstIndex(where: { $0.id == pid })
                else { return HTTPResponse(status: 404) }
                var proj = list[idx]
                if let body, let req = try? decoder.decode(UpdateProjectRequest.self, from: body) {
                    if let name = req.name { proj.name = name }
                    if let desc = req.description { proj.description = desc }
                    if let archived = req.archived { proj.archivedAt = archived ? now : nil }
                    proj.updatedAt = now
                }
                list[idx] = proj
                projectsByWorkspace[workspaceID] = list
                let existing = projectDetails[pid]
                let items = workItems.filter { $0.projectId == pid }
                let detail = ProjectDetail(
                    archivedAt: proj.archivedAt, createdAt: proj.createdAt, createdBy: proj.createdBy,
                    description: proj.description, dueOn: proj.dueOn, id: proj.id,
                    itemCounts: .init(
                        done: items.count { $0.state == .done }, finishedAt: nil,
                        open: items.count { $0.state == .open }, total: items.count),
                    key: proj.key, leadId: proj.leadId, name: proj.name, people: existing?.people,
                    startsOn: proj.startsOn,
                    statuses: existing?.statuses ?? DemoBackend.defaultStatuses(seedBase: 43_000),
                    templateName: proj.templateName,
                    types: existing?.types ?? DemoBackend.defaultTypes(seedBase: 44_000),
                    updatedAt: now)
                projectDetails[pid] = detail
                return jsonResponse(200, detail)
            case ("DELETE", let pid?):
                projectsByWorkspace[workspaceID]?.removeAll { $0.id == pid }
                projectDetails.removeValue(forKey: pid)
                workItems.removeAll { $0.projectId == pid }
                return HTTPResponse(status: 204)
            default:
                return HTTPResponse(status: 404)
            }

        case "work-items":
            let itemID = parts.count == 2 ? Uuid(parts[1]) : nil
            switch (method, itemID) {
            case ("GET", nil):
                var list = workItems.filter {
                    $0.projectId == nil || wsProjectIDs.contains($0.projectId ?? workspaceID)
                }
                if let projectParam = query["project"] {
                    if projectParam == "none" {
                        list = list.filter { $0.projectId == nil }
                    } else if let pid = Uuid(projectParam) {
                        list = list.filter { $0.projectId == pid }
                    }
                }
                if let stateParam = query["state"], !stateParam.isEmpty {
                    list = list.filter { $0.state.rawValue == stateParam }
                }
                return jsonResponse(200, WorkItemPage(blocked: blockedMap(for: list), data: list, nextCursor: nil))
            case ("POST", nil):
                let jsonObj = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                nextSeq += 1
                let wid = DemoBackend.uuid(nextSeq)
                let pid = (jsonObj?["projectId"] as? String).flatMap(Uuid.init)
                let assignee = (jsonObj?["assigneeId"] as? String).flatMap(Uuid.init)
                let statusID =
                    (jsonObj?["statusId"] as? String).flatMap(Uuid.init)
                    ?? pid.flatMap { projectDetails[$0]?.statuses.first?.id }
                if let pid, let statusID, let refusal = wipRefusal(projectID: pid, into: statusID) { return refusal }
                let typeID =
                    (jsonObj?["typeId"] as? String).flatMap(Uuid.init)
                    ?? pid.flatMap { projectDetails[$0]?.types.first?.id }
                let priority = WorkItemPriority(rawValue: jsonObj?["priority"] as? String ?? "none")
                let made = WorkItem(
                    assigneeId: assignee, body: jsonObj?["body"] as? String ?? "", bodyFormat: .markdown,
                    commentCount: 0, completedAt: nil, createdAt: now, createdBy: meUser.id, depth: 0,
                    dueOn: jsonObj?["dueOn"] as? String, estimateMinutes: nil, id: wid,
                    number: (workItems.compactMap(\.number).max() ?? 100) + 1,
                    parentId: (jsonObj?["parentId"] as? String).flatMap(Uuid.init), priority: priority,
                    projectId: pid, rank: "a0", remainingMinutes: nil, startsOn: nil, state: .`open`,
                    statusId: statusID, title: jsonObj?["title"] as? String ?? "Untitled item",
                    typeId: typeID, updatedAt: now, updatedBy: meUser.id)
                workItems.insert(made, at: 0)
                return jsonResponse(201, made)
            case ("GET", let wid?):
                guard let item = workItems.first(where: { $0.id == wid }) else { return HTTPResponse(status: 404) }
                return jsonResponse(200, item)
            case ("PATCH", let wid?):
                guard let idx = workItems.firstIndex(where: { $0.id == wid }) else { return HTTPResponse(status: 404) }
                var item = workItems[idx]
                let jsonObj = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                if let title = jsonObj?["title"] as? String { item.title = title }
                if let content = jsonObj?["body"] as? String { item.body = content }
                let wasDone = item.state == .done
                if let st = jsonObj?["state"] as? String { item.state = WorkItemState(rawValue: st) }
                if let sid = (jsonObj?["status"] as? String).flatMap(Uuid.init) {
                    if let refusal = wipRefusal(moving: item, into: sid) { return refusal }
                    item.statusId = sid
                    if let pid = item.projectId,
                        let status = projectDetails[pid]?.statuses.first(where: { $0.id == sid })
                    {
                        item.state = status.category
                    }
                }
                if let p = jsonObj?["priority"] as? String { item.priority = WorkItemPriority(rawValue: p) }
                if jsonObj?.keys.contains("assigneeId") == true {
                    item.assigneeId = (jsonObj?["assigneeId"] as? String).flatMap(Uuid.init)
                }
                if jsonObj?.keys.contains("startsOn") == true {
                    item.startsOn = jsonObj?["startsOn"] as? String
                }
                if jsonObj?.keys.contains("dueOn") == true {
                    item.dueOn = jsonObj?["dueOn"] as? String
                }
                if item.state == .done && !wasDone { item.completedAt = now }
                if item.state != .done { item.completedAt = nil }
                item.updatedAt = now
                workItems[idx] = item
                let changed = ChangedWorkItem(
                    assigneeId: item.assigneeId, body: item.body, bodyFormat: item.bodyFormat,
                    commentCount: item.commentCount, completedAt: item.completedAt, createdAt: item.createdAt,
                    createdBy: item.createdBy, depth: item.depth, dueOn: item.dueOn,
                    estimateMinutes: item.estimateMinutes, id: item.id, number: item.number,
                    parentId: item.parentId, previousUpdatedBy: item.updatedBy, priority: item.priority,
                    projectId: item.projectId, rank: item.rank, remainingMinutes: item.remainingMinutes,
                    startsOn: item.startsOn, state: item.state, statusId: item.statusId,
                    title: item.title, typeId: item.typeId, updatedAt: item.updatedAt, updatedBy: meUser.id)
                return jsonResponse(200, changed)
            case ("DELETE", let wid?):
                workItems.removeAll { $0.id == wid }
                return HTTPResponse(status: 204)
            default:
                return HTTPResponse(status: 404)
            }

        default:
            return nil
        }
    }

    /// `PUT …/projects/:id/statuses`: the list sent is the project's statuses, in order; a status sent without an id is new.
    private func putStatuses(projectID: Uuid, body: Data?) -> HTTPResponse {
        guard var detail = projectDetails[projectID] else { return HTTPResponse(status: 404) }
        guard let body, let request = try? decoder.decode(PutProjectStatusesRequest.self, from: body) else {
            return HTTPResponse(status: 400)
        }
        detail.statuses = request.statuses.enumerated().map { index, sent in
            let old = sent.id.flatMap { id in detail.statuses.first { $0.id == id } }
            if old == nil { nextSeq += 1 }
            return ProjectStatus(
                category: sent.category,
                glyph: sent.glyph.map { StatusGlyph(rawValue: $0.rawValue) } ?? old?.glyph ?? .dashed,
                id: old?.id ?? DemoBackend.uuid(nextSeq), name: sent.name, position: index,
                tone: sent.tone.map { StatusTone(rawValue: $0.rawValue) } ?? old?.tone ?? .neutral,
                wipLimit: sent.wipLimit,
                wipMode: sent.wipMode.map { WipMode(rawValue: $0.rawValue) } ?? .soft)
        }
        detail.updatedAt = Timestamp(Date())
        projectDetails[projectID] = detail
        return jsonResponse(200, detail)
    }

    /// A move into a column held at a refusing limit is refused, as the server does (`WIP_LIMIT_REACHED`, D-396). Its cards
    /// are the status's items whose type holds no others.
    private func wipRefusal(moving item: WorkItem, into statusID: Uuid) -> HTTPResponse? {
        guard item.statusId != statusID, let pid = item.projectId else { return nil }
        return wipRefusal(projectID: pid, into: statusID)
    }

    /// A hard limit's refusal of one more card in `statusID`, moved there or made there, as the server gives it.
    private func wipRefusal(projectID pid: Uuid, into statusID: Uuid) -> HTTPResponse? {
        guard let detail = projectDetails[pid],
            let status = detail.statuses.first(where: { $0.id == statusID }),
            let limit = status.wipLimit, status.wipMode == .hard
        else { return nil }
        let containers = Set(detail.types.filter(\.contains).map(\.id))
        let count = workItems.count { other in
            other.projectId == pid && other.statusId == statusID && !(other.typeId.map(containers.contains) ?? false)
        }
        guard count >= limit else { return nil }
        let body = Data(
            #"{"error":{"code":"WIP_LIMIT_REACHED","message":"This column is at its limit.","details":{"statusId":"\#(statusID.value)","limit":\#(limit),"count":\#(count)}}}"#
                .utf8)
        return HTTPResponse(status: 409, headers: ["content-type": "application/json"], body: body)
    }

    /// The `blocked` map of a page: the items in it that wait on work still open.
    private func blockedMap(for items: [WorkItem]) -> [String: BlockedBy] {
        let open = Set(workItems.filter { $0.state == .open }.map(\.id))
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

    private func findAcrossSources(workspaceID: Uuid, query: [String: String]) -> FindResponse {
        let needle = (query["q"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return FindResponse(groups: [], partial: false, skipped: []) }
        let wsProjects = projectsByWorkspace[workspaceID] ?? []
        let wsProjectIDs = Set(wsProjects.map(\.id))
        let itemHits = workItems.filter {
            ($0.projectId == nil || wsProjectIDs.contains($0.projectId ?? workspaceID))
                && $0.title.localizedCaseInsensitiveContains(needle)
        }.prefix(10).map { item in
            let projKey = item.projectId.flatMap { pid in wsProjects.first { $0.id == pid }?.key }
            let code = projKey.flatMap { k in item.number.map { "\(k)-\($0)" } }
            return FindHit(
                at: item.updatedAt, excerpt: item.body.isEmpty ? nil : String(item.body.prefix(120)),
                id: item.id, key: code, target: .workItem(.init(itemId: item.id)),
                title: item.title, within: projKey)
        }
        var groups: [FindGroup] = []
        if !itemHits.isEmpty {
            groups.append(FindGroup(hits: Array(itemHits), more: false, source: "work_items"))
        }
        return FindResponse(groups: groups, partial: false, skipped: [])
    }

    private struct ProjectSeed {
        let projectsByWorkspace: [Uuid: [Project]]
        let projectDetails: [Uuid: ProjectDetail]
        let workItems: [WorkItem]
        let myWorkPlacements: [String: MyWorkPlacement]
        let blocked: [String: BlockedBy]
    }

    private static func defaultStatuses(seedBase: Int) -> [ProjectStatus] {
        [
            ProjectStatus(
                category: .`open`, glyph: .dashed, id: uuid(seedBase + 1), name: "Backlog", position: 0, tone: .neutral,
                wipLimit: nil, wipMode: .soft),
            ProjectStatus(
                category: .`open`, glyph: .half, id: uuid(seedBase + 2), name: "In Progress", position: 1, tone: .blue,
                wipLimit: 3, wipMode: .soft),
            ProjectStatus(
                category: .`open`, glyph: .threeQuarters, id: uuid(seedBase + 3), name: "Review", position: 2,
                tone: .teal, wipLimit: 2, wipMode: .hard),
            ProjectStatus(
                category: .done, glyph: .check, id: uuid(seedBase + 4), name: "Done", position: 3, tone: .green,
                wipLimit: nil, wipMode: .soft),
        ]
    }

    private static func defaultTypes(seedBase: Int) -> [ProjectType] {
        [
            ProjectType(contains: false, glyph: .task, id: uuid(seedBase + 1), name: "Task", position: 0),
            ProjectType(contains: false, glyph: .bug, id: uuid(seedBase + 2), name: "Bug", position: 1),
            ProjectType(contains: true, glyph: .epic, id: uuid(seedBase + 3), name: "Epic", position: 2),
        ]
    }

    private static func makeProjectSeed(
        acmeLabsID: Uuid, acmeGrowthID: Uuid, mePublic: User, selin: User, mert: User, elif: User
    ) -> ProjectSeed {
        let now = Date()
        let created = Timestamp(now.addingTimeInterval(-86400 * 14))
        let updated = Timestamp(now.addingTimeInterval(-1800))
        // Days by the workspace's calendar, so "today" and "late" agree with the app's own today.
        func dayKey(_ days: Double) -> String {
            ProjectDateKey.todayString(timeZoneIdentifier: "Europe/Istanbul", now: now.addingTimeInterval(86400 * days))
        }
        let todayStr = dayKey(0)
        let dueNextWeek = dayKey(6)
        let dueMonth = dayKey(21)

        let prjID = uuid(6001)
        let desID = uuid(6002)
        let gtmID = uuid(6003)

        let prjStatuses = defaultStatuses(seedBase: 43_000)
        let prjTypes = defaultTypes(seedBase: 44_000)
        let desStatuses = defaultStatuses(seedBase: 43_100)
        let desTypes = defaultTypes(seedBase: 44_100)
        let gtmStatuses = defaultStatuses(seedBase: 43_200)
        let gtmTypes = defaultTypes(seedBase: 44_200)

        let prj = Project(
            archivedAt: nil, createdAt: created, createdBy: mePublic.id,
            description: "iOS 27 & iPadOS 27 adaptive architecture, Liquid Glass UI, and Projects integration.",
            dueOn: dueMonth, id: prjID, key: "PRJ", leadId: mePublic.id, name: "Purlay Mobile 2.4",
            startsOn: todayStr, templateName: "Software Release", updatedAt: updated)
        let des = Project(
            archivedAt: nil, createdAt: created, createdBy: selin.id,
            description: "Unified HIG surfaces, typography tokens, and adaptive inspector specifications.",
            dueOn: dueNextWeek, id: desID, key: "DES", leadId: selin.id, name: "Design System",
            startsOn: todayStr, templateName: "Design Sprint", updatedAt: updated)
        let gtm = Project(
            archivedAt: nil, createdAt: created, createdBy: elif.id,
            description: "Enterprise Q4 launch readiness, webinar pipeline, and App Store assets.",
            dueOn: dueMonth, id: gtmID, key: "GTM", leadId: elif.id, name: "Q4 Launch",
            startsOn: todayStr, templateName: "Campaign", updatedAt: updated)

        let item101 = WorkItem(
            assigneeId: mePublic.id,
            body: "Ship adaptive iPad `.sidebarAdaptable` shell, `.inspector` detail drawer, and keyboard shortcuts.",
            bodyFormat: .markdown, commentCount: 2, completedAt: nil, createdAt: created, createdBy: mePublic.id,
            depth: 0, dueOn: dueNextWeek, estimateMinutes: 180, id: uuid(7101), number: 101, parentId: nil,
            priority: .urgent, projectId: prjID, rank: "a0", remainingMinutes: 60, startsOn: dayKey(-2),
            state: .`open`, statusId: prjStatuses[1].id, title: "iPadOS adaptive workspace & inspector panel",
            typeId: prjTypes[0].id, updatedAt: updated, updatedBy: mePublic.id)
        let item102 = WorkItem(
            assigneeId: mert.id,
            body: "Ensure all chat message actions support edit history, forward, reminders, and full emoji search.",
            bodyFormat: .markdown, commentCount: 1, completedAt: nil, createdAt: created, createdBy: mert.id,
            depth: 0, dueOn: dayKey(10), estimateMinutes: 120, id: uuid(7102), number: 102, parentId: nil,
            priority: .high, projectId: prjID, rank: "a1", remainingMinutes: nil, startsOn: dayKey(3),
            state: .`open`, statusId: prjStatuses[2].id, title: "Message edit history, forwarding & reminder triggers",
            typeId: prjTypes[0].id, updatedAt: updated, updatedBy: mert.id)
        let item103 = WorkItem(
            assigneeId: mePublic.id,
            body: "Add offline-safe WebSocket reconnect status pill with smooth Motion animations.",
            bodyFormat: .markdown, commentCount: 0, completedAt: updated, createdAt: created, createdBy: mePublic.id,
            depth: 0, dueOn: todayStr, estimateMinutes: 90, id: uuid(7103), number: 103, parentId: nil,
            priority: .medium, projectId: prjID, rank: "a2", remainingMinutes: 0, startsOn: todayStr,
            state: .done, statusId: prjStatuses[3].id, title: "Connection status bar & degraded backoff pill",
            typeId: prjTypes[0].id, updatedAt: updated, updatedBy: mePublic.id)
        let item12 = WorkItem(
            assigneeId: selin.id,
            body: "Audit 44pt tap targets, AX5 Dynamic Type wrapping, and VoiceOver traits across sheets.",
            bodyFormat: .markdown, commentCount: 3, completedAt: nil, createdAt: created, createdBy: selin.id,
            depth: 0, dueOn: dueNextWeek, estimateMinutes: 150, id: uuid(7012), number: 12, parentId: nil,
            priority: .high, projectId: desID, rank: "a0", remainingMinutes: 90, startsOn: todayStr,
            state: .`open`, statusId: desStatuses[1].id, title: "Accessibility & AX5 Dynamic Type audit",
            typeId: desTypes[0].id, updatedAt: updated, updatedBy: selin.id)
        let item13 = WorkItem(
            assigneeId: mePublic.id,
            body: "Validate brand contrast tokens in both light and dark appearances.",
            bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: created, createdBy: mePublic.id,
            depth: 0, dueOn: dueMonth, estimateMinutes: 60, id: uuid(7013), number: 13, parentId: nil,
            priority: .low, projectId: desID, rank: "a1", remainingMinutes: nil, startsOn: nil,
            state: .`open`, statusId: desStatuses[0].id, title: "High-contrast token calibration",
            typeId: desTypes[1].id, updatedAt: updated, updatedBy: selin.id)
        let itemNoProj = WorkItem(
            assigneeId: mePublic.id,
            body: "Unassigned triage task living outside any project.",
            bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: created, createdBy: mePublic.id,
            depth: 0, dueOn: nil, estimateMinutes: 30, id: uuid(7901), number: 901, parentId: nil,
            priority: .none, projectId: nil, rank: "a0", remainingMinutes: nil, startsOn: nil,
            state: .`open`, statusId: nil, title: "Review TestFlight crash telemetry before Friday cut",
            typeId: nil, updatedAt: updated, updatedBy: mePublic.id)
        let itemGtm = WorkItem(
            assigneeId: elif.id,
            body: "Coordinate App Store screenshots and Turkish localization sign-off.",
            bodyFormat: .markdown, commentCount: 1, completedAt: nil, createdAt: created, createdBy: elif.id,
            depth: 0, dueOn: dueNextWeek, estimateMinutes: 120, id: uuid(7201), number: 1, parentId: nil,
            priority: .high, projectId: gtmID, rank: "a0", remainingMinutes: nil, startsOn: todayStr,
            state: .`open`, statusId: gtmStatuses[1].id, title: "Finalize launch hero & Turkish localization",
            typeId: gtmTypes[0].id, updatedAt: updated, updatedBy: elif.id)

        /// An item of Purlay Mobile; `finishedDaysAgo` makes it done that many days ago, in the Done column.
        func prjItem(
            _ seq: Int, rank: String, title: String, startsOn: String?, dueOn: String?, estimate: Int?,
            statusIndex: Int = 0, assignee: Uuid? = nil, finishedDaysAgo: Double? = nil
        ) -> WorkItem {
            let finished = finishedDaysAgo.map { Timestamp(now.addingTimeInterval(-86400 * $0)) }
            return WorkItem(
                assigneeId: assignee ?? mePublic.id, body: "", bodyFormat: .markdown, commentCount: 0,
                completedAt: finished, createdAt: created, createdBy: mePublic.id, depth: 0, dueOn: dueOn,
                estimateMinutes: estimate, id: uuid(7100 + seq), number: 100 + seq, parentId: nil, priority: .medium,
                projectId: prjID, rank: rank, remainingMinutes: nil, startsOn: startsOn,
                state: finished == nil ? .`open` : .done, statusId: prjStatuses[finished == nil ? statusIndex : 3].id,
                title: title, typeId: prjTypes[0].id, updatedAt: finished ?? updated, updatedBy: mePublic.id)
        }
        // In Review with PRJ-102, so the column is full under its refusing limit of two.
        let item104 = prjItem(
            4, rank: "a3", title: "Release notes & What’s New copy", startsOn: nil, dueOn: dayKey(4), estimate: 960,
            statusIndex: 2)
        let item105 = prjItem(
            5, rank: "a4", title: "App Store submission", startsOn: nil, dueOn: dayKey(9), estimate: nil)
        let item106 = prjItem(
            6, rank: "a5", title: "QA regression pass on iPad", startsOn: dayKey(1), dueOn: dayKey(5), estimate: 600,
            statusIndex: 1)
        let item107 = prjItem(
            7, rank: "a6", title: "Beta feedback triage", startsOn: dayKey(6), dueOn: nil, estimate: nil)
        let item108 = prjItem(
            8, rank: "a7", title: "Investigate widget refresh budget", startsOn: nil, dueOn: nil, estimate: nil)
        let item109 = prjItem(
            9, rank: "a8", title: "Accessibility labels for charts", startsOn: nil, dueOn: nil, estimate: 120)
        // Late and due today, so the badges show; two finished this week, so Done Lately has a list.
        let item110 = prjItem(
            10, rank: "a9", title: "Fix the crash on split-view resize", startsOn: dayKey(-5), dueOn: dayKey(-2),
            estimate: 240, statusIndex: 1)
        let item111 = prjItem(
            11, rank: "b0", title: "Update the TestFlight build notes", startsOn: nil, dueOn: todayStr, estimate: 30)
        let item112 = prjItem(
            12, rank: "b1", title: "Sign the privacy manifest", startsOn: nil, dueOn: dayKey(-2), estimate: 60,
            finishedDaysAgo: 2)
        let item113 = prjItem(
            13, rank: "b2", title: "Rotate the push certificate", startsOn: nil, dueOn: dayKey(-4), estimate: 45,
            finishedDaysAgo: 5)
        // Eight on one day, more than a month's cell shows, so the Calendar says "+n more".
        let busyDay: [(String, Uuid)] = [
            ("Localize the onboarding screens", mePublic.id), ("Review the widget gallery copy", selin.id),
            ("Check VoiceOver order on the inspector", mePublic.id), ("Trim the launch screen asset", mert.id),
            ("Test the share extension on iPad", elif.id), ("Record the release demo video", mePublic.id),
            ("Proofread the Turkish App Store text", selin.id), ("Confirm the phased release plan", mert.id),
        ]
        let busyItems = busyDay.enumerated().map { index, entry in
            prjItem(
                20 + index, rank: "c\(index)", title: entry.0, startsOn: nil, dueOn: dayKey(2), estimate: 60,
                assignee: entry.1)
        }
        let prjItems =
            [item101, item102, item103, item104, item105, item106, item107, item108, item109, item110, item111]
            + [item112, item113] + busyItems

        let people = [mePublic, selin, mert, elif]
        let details: [Uuid: ProjectDetail] = [
            prjID: ProjectDetail(
                archivedAt: nil, createdAt: created, createdBy: mePublic.id, description: prj.description,
                dueOn: prj.dueOn, id: prjID,
                itemCounts: .init(
                    done: prjItems.count { $0.state == .done }, finishedAt: nil,
                    open: prjItems.count { $0.state == .`open` }, total: prjItems.count),
                key: "PRJ", leadId: mePublic.id,
                name: prj.name, people: people, startsOn: prj.startsOn, statuses: prjStatuses,
                templateName: prj.templateName, types: prjTypes, updatedAt: updated),
            desID: ProjectDetail(
                archivedAt: nil, createdAt: created, createdBy: selin.id, description: des.description,
                dueOn: des.dueOn, id: desID,
                itemCounts: .init(done: 0, finishedAt: nil, open: 2, total: 2), key: "DES", leadId: selin.id,
                name: des.name, people: people, startsOn: des.startsOn, statuses: desStatuses,
                templateName: des.templateName, types: desTypes, updatedAt: updated),
            gtmID: ProjectDetail(
                archivedAt: nil, createdAt: created, createdBy: elif.id, description: gtm.description,
                dueOn: gtm.dueOn, id: gtmID,
                itemCounts: .init(done: 0, finishedAt: nil, open: 1, total: 1), key: "GTM", leadId: elif.id,
                name: gtm.name, people: people, startsOn: gtm.startsOn, statuses: gtmStatuses,
                templateName: gtm.templateName, types: gtmTypes, updatedAt: updated),
        ]

        let placements: [String: MyWorkPlacement] = [
            item101.id.value: MyWorkPlacement(rank: "a0", section: .today, updatedAt: updated),
            itemNoProj.id.value: MyWorkPlacement(rank: "a1", section: .today, updatedAt: updated),
            item13.id.value: MyWorkPlacement(rank: "a0", section: .nextWeek, updatedAt: updated),
        ]

        return ProjectSeed(
            projectsByWorkspace: [acmeLabsID: [prj, des], acmeGrowthID: [gtm]],
            projectDetails: details,
            workItems: prjItems + [item12, item13, itemNoProj, itemGtm],
            myWorkPlacements: placements,
            // The iPad regression pass waits on the message history work still in Review.
            blocked: [
                item106.id.value: BlockedBy(
                    count: 1, first: NamedItem(id: item102.id, key: "PRJ-102", title: item102.title))
            ])
    }

    private func jsonResponse<T: Encodable>(_ status: Int, _ value: T) -> HTTPResponse {
        guard let data = try? encoder.encode(value) else {
            return HTTPResponse(status: 500)
        }
        return HTTPResponse(status: status, headers: ["content-type": "application/json"], body: data)
    }

    fileprivate static func uuid(_ number: Int) -> Uuid {
        let suffix = String(format: "%012d", max(0, number))
        return Uuid("019a0000-0000-7000-8000-\(suffix)") ?? Uuid(UUID())
    }

    private static func renderDemoHeroPNG() -> Data {
        let size = CGSize(width: 720, height: 420)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.pngData { context in
            let rect = CGRect(origin: .zero, size: size)
            let colors = [
                UIColor(Brand.navSelected).cgColor,
                UIColor(Brand.accent).cgColor,
                UIColor(Logo.tipEnd).cgColor,
            ]
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.55, 1])
            {
                context.cgContext.drawLinearGradient(
                    gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            UIColor.white.withAlphaComponent(0.14).setFill()
            UIBezierPath(roundedRect: rect.insetBy(dx: 32, dy: 32), cornerRadius: 28).fill()
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 38, weight: .bold),
                .foregroundColor: UIColor.white,
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 20, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.85),
            ]
            NSString(string: "Purlay for iOS 27").draw(at: CGPoint(x: 64, y: 150), withAttributes: titleAttrs)
            NSString(string: "Enterprise Launch · Liquid Glass Edition").draw(
                at: CGPoint(x: 64, y: 206), withAttributes: subAttrs)
        }
    }
}

// MARK: - Extra seed for visual stress tests

/// The people of the demo who are not part of the original three: Turkish names and a very long one, each with a presence.
private struct DemoPeers {
    let cagri = DemoPeers.make(14, "Çağrı Öztürk", "cagri")
    let ipek = DemoPeers.make(15, "İpek Şahin", "ipek")
    let ayse = DemoPeers.make(16, "Ayşe Yıldız", "ayse")
    let burak = DemoPeers.make(17, "Burak Çelik", "burak")
    let zeynep = DemoPeers.make(18, "Zeynep Ünal", "zeynep")
    let omer = DemoPeers.make(19, "Ömer Güneş", "omer")
    let sebnem = DemoPeers.make(20, "Şebnem Doğan", "sebnem")
    /// Whom the person blocks from the start: their messages are in #random and in a direct message.
    let kerem = DemoPeers.make(22, "Kerem Aydın", "kerem")
    let longName = DemoPeers.make(21, "Bartholomew Alexander Fitzgerald-Montgomery", "bartholomew")

    var all: [User] { [cagri, ipek, ayse, burak, zeynep, omer, sebnem, longName, kerem] }
    var online: [User] { [cagri, ayse, omer] }
    var away: [User] { [ipek, zeynep] }

    private static func make(_ number: Int, _ name: String, _ username: String) -> User {
        User(avatarUrl: nil, displayName: name, id: DemoBackend.uuid(number), username: username)
    }
}

private struct DemoCast {
    let me: User
    let selin: User
    let mert: User
    let elif: User
    let peers: DemoPeers

    /// Who talks in the busy channels, in turn.
    var talkers: [User] { [selin, mert, elif, me, peers.cagri, peers.ipek] }
}

/// Builds channels, messages and threads in the order the seed describes them; ids count up so each channel reads in order.
private struct DemoSeedBuilder {
    let now: Date
    let cast: DemoCast
    var channels: [Channel] = []
    var messagesByChannel: [Uuid: [Message]] = [:]
    var threadReplies: [Uuid: [Message]] = [:]
    var nextMessageID = 20_000
    private var nextReplyID = 30_000

    init(now: Date, cast: DemoCast) {
        self.now = now
        self.cast = cast
    }

    func t(_ minutesAgo: Double) -> Timestamp { Timestamp(now.addingTimeInterval(-minutesAgo * 60)) }

    func minutesAgo(_ stamp: Timestamp) -> Double { now.timeIntervalSince(stamp.date) / 60 }

    @discardableResult
    mutating func addChannel(
        _ number: Int, name: String?, topic: String? = nil, workspace: Uuid, type: ChannelType = .`public`,
        starred: Bool = false, level: NotificationLevel = .all, unread: Int = 0, mentions: Int = 0, members: Int = 6,
        lastAgo: Double, joined: Bool = true, incident: ChannelIncident? = nil, people: [User] = []
    ) -> Uuid {
        let id = DemoBackend.uuid(number)
        let state =
            joined ? ChannelState(lastReadMessageId: nil, unreadCount: unread, unreadMentionCount: mentions) : nil
        channels.append(
            Channel(
                codeRepository: nil, id: id, incident: incident, lastMessageAt: t(lastAgo), memberCount: members,
                name: name, notificationLevel: level, onlyAdminsPost: false,
                peer: people.count == 1 ? people.first : nil, peers: people, sidebarGroupId: nil, starred: starred,
                state: state, topic: topic, type: type, workspaceId: workspace))
        return id
    }

    @discardableResult
    mutating func post(
        _ channel: Uuid, by sender: User, _ content: String, ago: Double, reactions: [Reaction] = []
    ) -> Message {
        let message = Message(
            attachments: [], channelId: channel, content: content, createdAt: t(ago), deletedAt: nil, editedAt: nil,
            githubEvent: nil, id: DemoBackend.uuid(nextMessageID),
            mentions: content.contains("@dogancan") ? [cast.me.id] : [], parentId: nil, reactions: reactions,
            sender: sender, thread: nil)
        nextMessageID += 1
        messagesByChannel[channel, default: []].append(message)
        return message
    }

    /// Spreads `texts` evenly from `oldestAgo` to `newestAgo`, the speakers taking turns. Every fifth gets a reaction.
    mutating func addHistory(
        _ channel: Uuid, _ texts: [String], from oldestAgo: Double, to newestAgo: Double, authors: [User]
    ) {
        guard !authors.isEmpty else { return }
        let step = texts.count > 1 ? (oldestAgo - newestAgo) / Double(texts.count - 1) : 0
        for (index, text) in texts.enumerated() {
            let reactions =
                index % 5 == 4
                ? [
                    Reaction(emoji: "👍", userIds: [cast.selin.id, cast.mert.id]),
                    Reaction(emoji: "😄", userIds: [cast.me.id]),
                ]
                : []
            post(
                channel, by: authors[index % authors.count], text, ago: oldestAgo - step * Double(index),
                reactions: reactions)
        }
    }

    /// A direct message: `lines` oldest first, the last one from the peer, spoken in turn.
    mutating func addDirectMessage(
        _ number: Int, with people: [User], workspace: Uuid, lastAgo: Double, unread: Int, mentions: Int = 0,
        level: NotificationLevel = .all, lines: [String]
    ) {
        let id = addChannel(
            number, name: nil, workspace: workspace, type: .directMessage, level: level, unread: unread,
            mentions: mentions, members: people.count + 1, lastAgo: lastAgo, people: people)
        guard !people.isEmpty else { return }
        for (offset, line) in lines.reversed().enumerated() {
            let sender = offset % 2 == 0 ? people[(offset / 2) % people.count] : cast.me
            post(id, by: sender, line, ago: lastAgo + Double(offset) * 9)
        }
        messagesByChannel[id]?.sort { $0.createdAt < $1.createdAt }
    }

    func message(_ channel: Uuid, at index: Int) -> Message? {
        guard let list = messagesByChannel[channel], list.indices.contains(index) else { return nil }
        return list[index]
    }

    func lastMessage(_ channel: Uuid) -> Message? {
        messagesByChannel[channel]?.max { $0.createdAt < $1.createdAt }
    }

    mutating func changeMessage(_ channel: Uuid, at index: Int, _ change: (inout Message) -> Void) {
        guard var list = messagesByChannel[channel], list.indices.contains(index) else { return }
        change(&list[index])
        messagesByChannel[channel] = list
    }

    /// Gives the message at `index` replies, resolved by `resolvedBy` when set. A thread without one is unresolved.
    @discardableResult
    mutating func addThread(
        _ channel: Uuid, at index: Int, replies: [(User, String)], resolvedBy: User? = nil
    ) -> Message? {
        guard let root = message(channel, at: index) else { return nil }
        let rootAge = minutesAgo(root.createdAt)
        var made: [Message] = []
        for (offset, entry) in replies.enumerated() {
            made.append(
                Message(
                    attachments: [], channelId: channel, content: entry.1,
                    createdAt: t(max(1, rootAge - Double(offset + 1) * 6)), deletedAt: nil, editedAt: nil,
                    githubEvent: nil, id: DemoBackend.uuid(nextReplyID), mentions: [], parentId: root.id,
                    reactions: [], sender: entry.0, thread: nil))
            nextReplyID += 1
        }
        threadReplies[root.id] = made
        let lastReply = made.last?.createdAt
        let resolvedAt = resolvedBy.map { _ in t(max(1, (lastReply.map { minutesAgo($0) } ?? rootAge) - 3)) }
        let summary = ThreadSummary(
            lastReplyAt: lastReply, replyCount: made.count, resolvedAt: resolvedAt, resolvedBy: resolvedBy)
        changeMessage(channel, at: index) { $0.thread = summary }
        return message(channel, at: index)
    }
}

extension DemoBackend {
    /// Channels, history, threads, inbox rows and saved items on top of the original seed, to fill every list past a screen.
    private static func makeExtraSeed(labsID: Uuid, growthID: Uuid, now: Date, cast: DemoCast) -> Seed {
        var seed = DemoSeedBuilder(now: now, cast: cast)
        let me = cast.me
        let peers = cast.peers
        let engID = uuid(101)
        let releasesID = uuid(103)

        // Engineering: older history that comes before the three seeded messages, ids below 301 so they sort first.
        seed.nextMessageID = 220
        seed.addHistory(engID, DemoContent.engineering, from: 4_300, to: 40, authors: cast.talkers)
        seed.nextMessageID = 20_000
        seed.changeMessage(engID, at: 20) {
            $0.reactions = ["👍", "❤️", "🎉"].map { Reaction(emoji: $0, userIds: [me.id]) }
        }
        seed.addThread(
            engID, at: 3,
            replies: [
                (
                    cast.mert,
                    "Reproduced on an iPhone 17 Pro with iOS 27.2, it only happens when the sheet is interactive."
                ),
                (cast.selin, "Is it the keyboard layout guide? We had the same hang last release."),
                (me, "Trying `UIKeyboardLayoutGuide` with a lower priority now. I will report back."),
            ])
        seed.addThread(
            engID, at: 10,
            replies: [
                (cast.mert, "It is the thread pill, the blur radius animates every frame."), (me, "Fixed in #431."),
            ],
            resolvedBy: me)
        seed.addThread(
            engID, at: 16, replies: [(cast.elif, "Same cause as the ForEach identity bug from last week.")],
            resolvedBy: cast.mert)
        seed.addThread(
            engID, at: 21,
            replies: [
                (cast.selin, "iOS 18, I would say. The analytics show under 3% below that."),
                (cast.mert, "Let's confirm with Elif."),
            ])

        // The long product and customer channels.
        let productID = seed.addChannel(
            113, name: "ürün-geliştirme", topic: "Ürün gereksinimleri, kullanıcı araştırması ve haftalık metrikler",
            workspace: labsID, starred: true, unread: 12, lastAgo: 14)
        seed.addHistory(productID, DemoContent.product, from: 3_000, to: 30, authors: cast.talkers)
        seed.addThread(
            productID, at: 2,
            replies: [
                (cast.elif, "Üçüncü madde için bir tasarım önerim var, ekran görüntüsünü ekledim."),
                (cast.selin, "Geri açma akışında onay istemeyelim, sadece geri al bildirimi yeterli."),
                (me, "Katılıyorum, taslağı buna göre güncelliyorum."),
            ])
        seed.addThread(
            productID, at: 8,
            replies: [
                (cast.mert, "Veriye göre ikinci güne taşımak %3 düşürüyor."), (cast.elif, "O zaman ilk gün kalsın."),
            ])
        seed.addThread(
            productID, at: 16,
            replies: [(cast.selin, "Zeynep ve Ömer'i çağıralım."), (cast.elif, "Davet gönderildi.")],
            resolvedBy: cast.selin)

        let successID = seed.addChannel(
            114, name: "müşteri-başarısı",
            topic: "Destek talepleri, memnuniyet anketleri ve kurumsal pilot geri bildirimleri", workspace: labsID,
            unread: 134, mentions: 3, lastAgo: 5)
        seed.addHistory(successID, DemoContent.customerSuccess, from: 2_600, to: 20, authors: cast.talkers)
        seed.addThread(
            successID, at: 2,
            replies: [
                (cast.selin, "Hesap yöneticisiyle konuştum, yarın dönüş yapacak."),
                (me, "Teşekkürler, takip ediyorum."),
            ])
        seed.addThread(
            successID, at: 5,
            replies: [
                (cast.elif, "Bu müşteri için SSO yapılandırması gerekiyor."),
                (cast.mert, "Anahtarları ben paylaşırım."),
            ])
        seed.addThread(
            successID, at: 9, replies: [(cast.mert, "Düzeltme yayında."), (cast.selin, "Müşteriye haber verildi.")],
            resolvedBy: me)

        let betaID = seed.addChannel(
            124, name: "ios-beta-testers", topic: "TestFlight builds, crash reports and tester feedback",
            workspace: labsID, level: .mentions, unread: 24, lastAgo: 4)
        seed.addHistory(betaID, DemoContent.betaBuilds(count: 48), from: 5_600, to: 25, authors: cast.talkers)
        seed.addThread(
            betaID, at: 10,
            replies: [
                (cast.mert, "Looks like a memory warning on older devices."),
                (cast.selin, "Can we get an Instruments trace?"),
            ])
        seed.addThread(
            betaID, at: 20, replies: [(cast.elif, "Confirmed fixed on build 2421.")], resolvedBy: cast.elif)

        // Channels with their own character: names, topics, privacy, muting, badges, incidents.
        let onCallID = seed.addChannel(
            123, name: "on-call", topic: "Pager rotation, escalations and live incident coordination",
            workspace: labsID,
            starred: true, unread: 5, mentions: 2, lastAgo: 9,
            incident: ChannelIncident(severity: .v1, status: .mitigating))
        seed.addHistory(onCallID, DemoContent.onCall, from: 180, to: 9, authors: cast.talkers)
        let generalID = seed.addChannel(
            115, name: "general", topic: "Company-wide announcements and good news", workspace: labsID, members: 12,
            lastAgo: 200)
        seed.addHistory(generalID, DemoContent.general, from: 5_000, to: 200, authors: cast.talkers)
        let randomID = seed.addChannel(
            116, name: "random", topic: "Memes, music and everything else", workspace: labsID,
            level: NotificationLevel.none,
            unread: 7, members: 11, lastAgo: 75)
        seed.addHistory(randomID, DemoContent.random, from: 400, to: 75, authors: cast.talkers)
        seed.post(randomID, by: peers.kerem, "Who still uses light mode? Seriously.", ago: 104)
        seed.post(randomID, by: peers.kerem, "Told you so.", ago: 77)
        let longID = seed.addChannel(
            117, name: "cross-functional-platform-reliability-and-observability-working-group-weekly-sync",
            topic:
                "Weekly sync for platform reliability, observability, on-call ergonomics, SLO burn-rate alerting, error budgets, capacity planning, and every other topic that does not fit on a single line of a phone screen",
            workspace: labsID, unread: 1, lastAgo: 300)
        seed.addHistory(longID, DemoContent.platform, from: 1_900, to: 300, authors: cast.talkers)
        let lightID = seed.addChannel(
            118, name: "ışık-hızında-yayın-planı", topic: "Sürüm takvimi, kesme tarihleri ve yayın sorumluları",
            workspace: labsID, unread: 1, lastAgo: 130)
        seed.addHistory(lightID, DemoContent.releasePlan, from: 900, to: 130, authors: cast.talkers)
        let securityID = seed.addChannel(
            119, name: "security-reviews", topic: "Threat models, pen-test findings and dependency audits",
            workspace: labsID, type: .`private`, unread: 2, mentions: 1, members: 4, lastAgo: 18)
        seed.addHistory(securityID, DemoContent.security, from: 700, to: 18, authors: cast.talkers)
        let financeID = seed.addChannel(
            120, name: "finance-q4", topic: "Budget, forecasts and vendor invoices", workspace: labsID,
            type: .`private`, level: NotificationLevel.none, members: 3, lastAgo: 1_500)
        seed.addHistory(financeID, DemoContent.finance, from: 3_000, to: 1_500, authors: cast.talkers)
        let officeID = seed.addChannel(
            121, name: "İstanbul-ofisi", topic: "Ofis düzeni, yemek listesi ve etkinlikler", workspace: labsID,
            unread: 3, lastAgo: 400)
        seed.addHistory(officeID, DemoContent.office, from: 2_000, to: 400, authors: cast.talkers)
        let partnersID = seed.addChannel(
            122, name: "çözüm-ortakları", topic: "Ortaklık görüşmeleri ve entegrasyon durumu", workspace: labsID,
            starred: true, lastAgo: 2_100)
        seed.addHistory(partnersID, DemoContent.partners, from: 6_000, to: 2_100, authors: cast.talkers)
        let hiringID = seed.addChannel(
            125, name: "hiring", topic: "Open roles, interview loops and offers", workspace: labsID,
            type: .`private`, level: NotificationLevel.none, unread: 4, members: 5, lastAgo: 600)
        seed.addHistory(hiringID, DemoContent.hiring, from: 2_400, to: 600, authors: cast.talkers)
        let socialID = seed.addChannel(
            126, name: "social-events", topic: "Team lunches, offsites and game nights", workspace: labsID,
            members: 14, lastAgo: 4_000)
        seed.addHistory(socialID, DemoContent.social, from: 9_000, to: 4_000, authors: cast.talkers)
        let dataID = seed.addChannel(
            127, name: "data-platform", topic: "Pipelines, warehouse costs and dashboards", workspace: labsID,
            starred: true, unread: 1, mentions: 1, lastAgo: 50)
        seed.addHistory(dataID, DemoContent.dataPlatform, from: 1_600, to: 50, authors: cast.talkers)
        let changelogID = seed.addChannel(
            128, name: "api-changelog", topic: "Breaking changes and deprecations", workspace: labsID,
            lastAgo: 8_000)
        seed.addHistory(changelogID, DemoContent.changelog, from: 12_000, to: 8_000, authors: cast.talkers)
        let paymentsID = seed.addChannel(
            129, name: "payments-latency", topic: "Checkout and billing latency investigation", workspace: labsID,
            lastAgo: 33, incident: ChannelIncident(severity: .v3, status: .investigating))
        seed.addHistory(paymentsID, DemoContent.payments, from: 240, to: 33, authors: cast.talkers)
        let lunchID = seed.addChannel(
            130, name: "öğle-yemeği-önerileri", topic: "Bugün nerede yiyoruz?", workspace: labsID, unread: 2,
            lastAgo: 160)
        seed.addHistory(lunchID, DemoContent.lunch, from: 800, to: 160, authors: cast.talkers)
        // Public channels the person has not joined.
        for (number, name, topic) in [
            (131, "open-source", "Upstream contributions and licensing"),
            (132, "book-club", "One book a month, no spoilers"),
        ] {
            let id = seed.addChannel(
                number, name: name, topic: topic, workspace: labsID, members: 8, lastAgo: 3_000, joined: false)
            seed.post(
                id, by: cast.elif, "Welcome to #\(name)! Say hi and tell us what you are reading or building.",
                ago: 3_000)
        }

        // Direct messages: presence differs, one name is very long, one is a group.
        seed.addDirectMessage(
            140, with: [peers.cagri], workspace: labsID, lastAgo: 8, unread: 3,
            lines: [
                "Günaydın! Dünkü ölçümleri paylaşıyorum.", "Teşekkürler, bakıyorum.",
                "Bildirim izni ekranında düşüş var gibi.",
                "Haklısın, grafiği ekliyorum.", "Ekran görüntüsü eklendi.",
            ])
        seed.addDirectMessage(
            141, with: [peers.ipek], workspace: labsID, lastAgo: 1_560, unread: 1, mentions: 1,
            lines: [
                "Merhaba! Yarınki sunum için slaytlara bakabilir misin?", "@dogancan sunumun son halini gönderdim.",
            ])
        seed.addDirectMessage(
            142, with: [peers.ayse], workspace: labsID, lastAgo: 180, unread: 0,
            lines: ["Toplantı notlarını paylaştım.", "Süper, teşekkürler!"])
        seed.addDirectMessage(
            143, with: [peers.burak], workspace: labsID, lastAgo: 300, unread: 12,
            lines: [
                "Hey, do you have a minute to review my PR?", "Sure, send it over.",
                "https://github.com/acme/purlay-ios/pull/437",
            ])
        seed.addDirectMessage(
            144, with: [peers.zeynep], workspace: labsID, lastAgo: 2_900, unread: 0,
            lines: ["Kurumsal pilot için sözleşme taslağı hazır.", "Harika, hukuka iletiyorum."])
        seed.addDirectMessage(
            145, with: [peers.omer], workspace: labsID, lastAgo: 45, unread: 104,
            lines: ["Arama filtrelerinin tarih seçici hatasını gördün mü?", "Evet, düzeltiyorum.", "Teşekkürler! 🙏"])
        seed.addDirectMessage(
            146, with: [peers.sebnem], workspace: labsID, lastAgo: 720, unread: 2, level: NotificationLevel.none,
            lines: ["Bu hafta sonu etkinlik için kayıt açıldı.", "Katılıyorum!"])
        seed.addDirectMessage(
            147, with: [peers.longName], workspace: labsID, lastAgo: 13_000, unread: 0,
            lines: ["Thanks for the introduction to the platform team last week.", "Anytime."])
        seed.addDirectMessage(
            154, with: [peers.kerem], workspace: labsID, lastAgo: 4_400, unread: 0,
            lines: ["Can we keep this to work, please?", "You never take a joke."])
        seed.addDirectMessage(
            148, with: [cast.mert], workspace: labsID, lastAgo: 40, unread: 0,
            lines: ["Did you see the crash on the beta?", "Yes, it is the socket reconnect. Fixing now."])
        seed.addDirectMessage(
            149, with: [cast.mert, cast.elif, peers.ipek], workspace: labsID, lastAgo: 22, unread: 5,
            lines: [
                "Lansman öncesi son kontrol listesi hazır mı?", "Neredeyse, iki madde kaldı.",
                "Basın bülteni de onay bekliyor.",
            ])

        // Acme Growth: a little more to browse.
        let partnershipsID = seed.addChannel(
            150, name: "partnerships", topic: "Reseller and integration partners", workspace: growthID,
            type: .`private`, unread: 2, members: 3, lastAgo: 35)
        seed.addHistory(partnershipsID, DemoContent.partnerships, from: 600, to: 35, authors: cast.talkers)
        let campaignID = seed.addChannel(
            151, name: "ürün-lansmanı-kampanya-takvimi", topic: "Lansman haftası için kampanya ve içerik takvimi",
            workspace: growthID, starred: true, unread: 6, mentions: 1, lastAgo: 11)
        seed.addHistory(campaignID, DemoContent.campaign, from: 1_000, to: 11, authors: cast.talkers)
        let webinarsID = seed.addChannel(
            152, name: "webinars", topic: "Monthly customer webinars", workspace: growthID, lastAgo: 2_800)
        seed.addHistory(webinarsID, DemoContent.webinars, from: 5_000, to: 2_800, authors: cast.talkers)
        seed.addDirectMessage(
            153, with: [peers.ayse], workspace: growthID, lastAgo: 27, unread: 1,
            lines: ["Kampanya bütçesini onayladılar.", "İlk raporu yarın gönderiyorum."])

        // Pins, inbox rows and saved items refer to messages made above.
        var pins: [Uuid: [PinnedMessage]] = [:]
        if let pinned = seed.message(productID, at: 2) {
            pins[productID] = [PinnedMessage(message: pinned, pinnedAt: seed.t(2_000), pinnedBy: cast.elif)]
        }
        let notifications = makeExtraNotifications(
            seed: &seed, ids: (engID, productID, successID, onCallID, releasesID, betaID))
        let saved = makeExtraSaved(seed: seed, ids: (engID, productID, successID, onCallID, betaID))

        return Seed(
            channels: seed.channels, messagesByChannel: seed.messagesByChannel, threadReplies: seed.threadReplies,
            notifications: notifications, savedItems: saved, pinsByChannel: pins)
    }

    /// Eleven inbox rows: today, yesterday and last week, read and unread, of every kind.
    private static func makeExtraNotifications(
        seed: inout DemoSeedBuilder,
        ids: (eng: Uuid, product: Uuid, success: Uuid, onCall: Uuid, releases: Uuid, beta: Uuid)
    ) -> [PurlayContract.Notification] {
        let cast = seed.cast
        func row(
            _ number: Int, _ type: NotificationType, _ message: Message?, ago: Double, read: Bool,
            root: Message? = nil
        ) -> PurlayContract.Notification? {
            guard let message else { return nil }
            let thread = root.map {
                NotificationThread(authorId: $0.sender?.id, excerpt: String($0.content.prefix(120)), rootId: $0.id)
            }
            return PurlayContract.Notification(
                channelId: message.channelId, createdAt: seed.t(ago), id: uuid(number), message: message,
                readAt: read ? seed.t(max(0, ago - 5)) : nil, thread: thread, type: type)
        }
        let productMention = seed.post(
            ids.product, by: cast.peers.cagri, "@dogancan ürün gereksinimlerinin son halini onaylar mısın?", ago: 22)
        let successMention = seed.post(
            ids.success, by: cast.peers.ipek, "@dogancan pilot müşterisi toplantı talep etti, yarın uygun musun?",
            ago: 95)
        let engMention = seed.post(
            ids.eng, by: cast.selin, "@dogancan the release notes are ready for your review.", ago: 1_620)
        let betaMention = seed.post(
            ids.beta, by: cast.mert, "@dogancan can you triage the crash reports from the last release candidate?",
            ago: 9_400)
        let productRoot = seed.message(ids.product, at: 2)
        let productResolved = seed.message(ids.product, at: 16)
        let successRoot = seed.message(ids.success, at: 5)
        let engRoot = seed.message(ids.eng, at: 3)
        func reply(to root: Message?) -> Message? { root.flatMap { seed.threadReplies[$0.id]?.last } }
        return [
            row(710, .mention, productMention, ago: 22, read: false),
            row(711, .mention, successMention, ago: 95, read: false),
            row(712, .threadReply, reply(to: productRoot), ago: 140, read: false, root: productRoot),
            row(713, .directMessage, seed.lastMessage(uuid(140)), ago: 8, read: false),
            row(714, .channelMessage, seed.lastMessage(ids.onCall), ago: 9, read: false),
            row(715, .reminder, seed.message(ids.eng, at: 21), ago: 240, read: true),
            row(716, .threadResolved, productResolved, ago: 1_450, read: true, root: productResolved),
            row(717, .mention, engMention, ago: 1_620, read: true),
            row(718, .directMessage, seed.lastMessage(uuid(141)), ago: 1_560, read: false),
            row(719, .mention, betaMention, ago: 9_400, read: true),
            row(720, .threadReply, reply(to: successRoot), ago: 10_100, read: true, root: successRoot),
            row(721, .threadReply, reply(to: engRoot), ago: 11_000, read: true, root: engRoot),
        ].compactMap { $0 }
    }

    /// Six more saved messages: in progress, completed and archived.
    private static func makeExtraSaved(
        seed: DemoSeedBuilder, ids: (eng: Uuid, product: Uuid, success: Uuid, onCall: Uuid, beta: Uuid)
    ) -> [SavedItem] {
        let plan: [(Int, Message?, Double, SavedState)] = [
            (604, seed.message(ids.eng, at: 2), 130, .inProgress),
            (605, seed.message(ids.product, at: 18), 400, .inProgress),
            (606, seed.message(ids.product, at: 24), 1_500, .completed),
            (607, seed.message(ids.success, at: 5), 2_800, .completed),
            (608, seed.message(ids.onCall, at: 1), 9_000, .archived),
            (609, seed.message(ids.beta, at: 7), 12_000, .inProgress),
        ]
        return plan.compactMap { number, message, ago, state in
            message.map { SavedItem(id: uuid(number), message: $0, savedAt: seed.t(ago), state: state) }
        }
    }
}

private enum DemoContent {
    static let engineering: [String] = [
        "Kicking off the sprint: the release train for 2.4 closes on Friday, so anything risky has to land before Wednesday.",
        "Reminder: the staging build is signed with the enterprise profile, not the App Store one. Do not be surprised by the icon badge.",
        "**Release checklist**\n\n- [x] Bump the version in `Config/Version.xcconfig`\n- [x] Regenerate the contract models\n- [ ] Update the changelog\n- [ ] Tag the release candidate\n\n> Nothing ships until every box is ticked.",
        "Has anyone else seen the simulator hang when the keyboard toggles during a sheet dismissal? Happens on iPhone 17 Pro only.",
        "Here is the downsampler change:\n\n```swift\nlet options = [kCGImageSourceShouldCache: false] as CFDictionary\nguard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }\nlet thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)\n```\n\nIt keeps the feed at 120Hz.",
        "🎉🎉🎉",
        "https://github.com/acme/purlay-ios/pull/418/files?diff=split&w=1#diff-8f3a1c2e4d5b6a7f8091a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f7",
        "Supercalifragilisticexpialidocious_and_also_this_identifier_is_intentionally_unbroken_to_test_how_the_message_row_wraps_a_single_very_long_word_0123456789",
        "Sabah toplantısında konuştuğumuz gibi, yayın öncesi son kontrolleri bugün tamamlıyoruz. En büyük risk şu an bildirim izinleri akışı.",
        "Design spec for the glass tab bar: https://purlay.app/design/liquid-glass-spec — please read the section on the minimize behaviour.",
        "Profiling the feed on an iPhone 12: scrolling holds 120Hz until the thread pill animates, then it drops to 80 for a few frames.",
        "👍",
        "I will take the ProMotion regression. Can someone review the release notes draft in the meantime?",
        "Çağrı, ürün-geliştirme kanalındaki ölçümleri de buraya taşıyabilir misin? Aynı rakamlara bakmak istiyoruz.",
        "Things I verified on the release candidate:\n1. Cold start under 400ms\n2. Offline outbox survives a force quit\n3. Dynamic Type at AX5 does not clip the composer\n4. VoiceOver reads the thread count\n\nStill open: Reduce Motion on the jump pill.",
        "Crash-free sessions are at 99.82% for the beta cohort. That is the best number we have had since the release of 2.2.",
        "Why is `AttachmentCardView` re-rendering on every scroll tick? Might be the identity of the `ForEach` ids.",
        "Found it: the ids were regenerated in the view body. The fix is in the PR.",
        "Please do not merge anything to main after 18:00, the release branch cut is automated.",
        "İyi akşamlar! Yarın sabah erken yayın var, herkes bildirimlerini açık tutsun. 🙏",
        "A tiny one: 'Resolve Thread' now matches the macOS wording. Screenshots are attached to the ticket.",
        "Do we have a decision on the minimum deployment target for the next release?",
        "```\nxcodebuild -scheme Purlay-iOS -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test\n```\nThat is the command CI runs, if you want to reproduce it locally.",
        "Great catch on the retain cycle in the socket handler. 🔥",
        "Does the release notes tool handle Turkish characters like ğ, ş, İ, ı, ö, ü, ç correctly? Last time the İ turned into a question mark.",
        "Verified: ÇÖĞÜŞİ ığüşöç all render in the release notes preview.",
        "I am going offline for a few hours, the thread above has everything you need for the handoff.",
        "Reminder that the design review moved to 15:30 today.",
        "The perf budget for the first paint is 250ms on an iPhone 12. Anything above that blocks the release.",
        "Merged. The release candidate is rebuilding now.",
    ]

    static let product: [String] = [
        "Günaydın ekip! Bu haftaki önceliklerimiz: bildirim tercihleri, arama filtreleri ve çalışma alanı geçişi.",
        "Müşteri görüşmelerinden çıkan en çok istenen özellik: iş parçacığı çözüldüğünde ilgili kişilere haber verilmesi.",
        "**Ürün gereksinimleri (taslak)**\n\n1. Kullanıcı bir iş parçacığını çözüldü olarak işaretleyebilmeli\n2. Çözülen iş parçacıkları \"Açık Konular\" listesinden kalkmalı\n3. Yanlışlıkla çözülenler geri açılabilmeli\n\n_Not: Erişilebilirlik gereksinimleri ayrı bir belgede._",
        "Rakiplerin hiçbirinde bu kadar net bir çözülmemiş konular ekranı yok, bunu öne çıkarmalıyız.",
        "🚀",
        "Şu bağlantıdaki anket sonuçlarına bakın: https://forms.acme.dev/r/ürün-araştırması-2026/sonuçlar?segment=kurumsal&dönem=q4&format=ayrıntılı&sıralama=tarih_azalan",
        "ÇOKUZUNBİRKELİMEÇÜNKÜTAŞMATESTİYAPIYORUZVEBUKELİMEHİÇBİRYERDEBÖLÜNMÜYORŞİMDİDEBÖLÜNMESİGEREKİYORAMAHENÜZBÖLÜNMÜYOR",
        "Yeni onboarding akışında kullanıcıların %62'si ilk gün bir kanal oluşturuyor. Hedefimiz %70.",
        "Bildirim izni ekranını ikinci güne taşırsak dönüşüm düşer mi? @dogancan",
        "Teknik not: `PurlayGlassGroup` içindeki ögeler artık kendi şekillerini bildiriyor.",
        "Kullanıcı araştırması: 12 katılımcının 9'u 'Kaydedilenler' ekranını gelen kutusuyla karıştırıyor.",
        "👏👏",
        "Bence 'Kaydedilenler' ismini değiştirmek yerine ikon ve boş durum metnini netleştirelim.",
        "Haftalık metrikler: DAU +4,2%, mesaj başına tepki oranı 0,31, iş parçacığı çözme süresi medyanı 3 saat 40 dakika.",
        "```swift\nstruct ThreadState {\n    var resolvedAt: Date?\n    var isOpen: Bool { resolvedAt == nil }\n}\n```\nBu kadar basit olmalı, ekstra durum eklemeyelim.",
        "Ğ, Ş, İ, ı, Ö, Ü, Ç karakterleriyle arama yapılabildiğini doğruladım: 'çözüm', 'ışık', 'İstanbul' hepsi sonuç dönüyor.",
        "Pazartesi demosu için hangi müşteriyi çağıralım? Kurumsal pilotlardan ikisi ilgilendi.",
        "Fiyatlandırma sayfası taslağı hazır, yorumlarınızı bekliyorum.",
        "Bu çok uzun bir mesaj: yeni çalışma alanı oluşturma akışında kullanıcıdan önce ad, ardından adres, ardından davet edilecek kişiler istenecek; her adımda geri dönülebilecek ve yarım kalan akış kaydedilecek. Ayrıca adres çakışması durumunda sistem alternatifler önerecek, öneriler Türkçe karakterleri ASCII'ye çevirerek üretilecek (ör. 'şirket' için 'sirket'). Son adımda kullanıcıya özet gösterilecek ve tek dokunuşla oluşturma yapılacak.",
        "Süper, bunu sprint planına ekliyorum.",
        "Rakip analizi dosyası güncellendi. Dikkat: 3. sayfadaki fiyatlar eski.",
        "Hangi cihazlarda test yapıyoruz? iPhone SE ve iPad mini de listede olsun lütfen.",
        "✅",
        "Yarınki ürün keşfi oturumu için soruları şu belgeye ekleyin: https://purlay.app/docs/keşif-oturumu",
        "Kullanıcı yorumu: \"Artık hangi konunun açık olduğunu tek bakışta görüyorum, harika!\" Zeynep, kurumsal pilot",
        "Bir sonraki sürümde sessiz saatler özelliği de gelsin mi, yoksa sonraki sürüme mi bırakalım?",
        "Bence bırakalım; önce arama ve filtreleri tamamlayalım.",
        "Katılıyorum.",
        "Sprint retrosu: iyi giden hızlı geri bildirim; kötü giden belirsiz kapsam; denenecek her hafta 15 dakikalık kapsam gözden geçirme.",
        "Quick question: does anyone know the release date for the Android parity work?",
        "It depends on the legal review, but the plan is the release after next.",
        "Haftalık özet gönderildi. Güzel bir hafta sonu dileriz! 🌿",
    ]

    static let customerSuccess: [String] = {
        let openers = [
            "Günaydın! Bugünkü destek kuyruğunda öne çıkanlar aşağıda.",
            "Kurumsal pilot müşterisi, çözülmemiş konular ekranını çok beğendiğini söyledi.",
            "**Haftalık memnuniyet özeti**\n\n- NPS: 58 (+4)\n- İlk yanıt süresi: 11 dk\n- Çözüm süresi: 3,2 saat\n\nEn çok şikayet: bildirim gecikmeleri.",
            "😍",
            "Müşteri ekran görüntüsü gönderdi: https://destek.acme.dev/ekler/2026/11/ekran-görüntüsü-müşteri-4821-uzun-dosya-adı-denemesi.png",
        ]
        let customers = [
            "Anadolu Lojistik", "Güneş Enerji", "Çınar Gıda", "Ödeme Sistemleri A.Ş.", "Şişli Klinik",
            "Ümraniye Yazılım",
        ]
        let issues = [
            "bildirimler geç geliyor", "SSO girişinde hata alınıyor", "dosya yükleme yarıda kalıyor",
            "çalışma alanı daveti ulaşmıyor", "arama sonuçları eksik görünüyor", "iş parçacığı çözülemiyor",
        ]
        let priorities = ["Yüksek", "Normal", "Düşük"]
        let tickets = (0..<24).map { index in
            "Destek talebi #\(4_100 + index): \(customers[index % customers.count]) hesabında \(issues[(index * 5) % issues.count]). Öncelik: \(priorities[index % priorities.count])."
        }
        return openers + tickets + [
            "Teşekkürler ekip, bugün kuyruğu sıfırladık! 🎉",
            "Yarınki müşteri çağrısı için gündem maddelerini ekledim: @dogancan",
            "Thanks everyone, the customer confirmed the fix on their side.",
        ]
    }()

    static func betaBuilds(count: Int) -> [String] {
        let notes = [
            "Build %ld of the release candidate is on TestFlight: the crash-free rate is 99.%ld%% in the last cohort.",
            "Tester feedback for build %ld: the release feels faster, but the composer jumps once on the first launch (%ld reports).",
            "Release notes for build %ld are ready, please read the section about notifications before you test (%ld items).",
            "Build %ld fixes the thread pill flicker that testers reported in the previous release, %ld crashes remain open.",
        ]
        return (0..<count).map { index in
            String(format: notes[index % notes.count], 2_400 + index, 40 + (index * 7) % 59)
        }
    }

    static let onCall = [
        "**SEV1** Elevated error rate on message delivery, paging the on-call engineer.",
        "Mitigation: shifting traffic to the secondary region while the primary drains.",
        "Error rate is down from 12% to 3% since the failover.",
        "Waiting for the database replica to catch up before we fail back.",
        "Customer status page updated. Next update in 30 minutes.",
        "```\nSELECT count(*) FROM outbox WHERE delivered_at IS NULL;\n```\nBacklog is at 4,812 and shrinking.",
    ]

    static let general = [
        "Welcome to the new hires this week! Please say hello. 👋",
        "The office is closed on Friday for the national holiday.",
        "Cumhuriyet Bayramımız kutlu olsun! 🇹🇷",
        "Reminder: quarterly all-hands is tomorrow at 14:00.",
        "Congratulations to the team on shipping 2.3, the best release of the year!",
        "Yeni kahve makinesi geldi, kullanma kılavuzu mutfakta.",
    ]

    static let random = [
        "Anyone watching the match tonight? ⚽", "Bu hafta sonu hava çok güzel olacakmış ☀️",
        "https://example.com/very/long/path/to/an/article/about/keyboards/and/the/people/who/love/them?utm_source=chat",
        "😂😂😂", "Best coffee in Kadıköy? Asking for a friend.",
    ]

    static let platform = [
        "Burn-rate alert for the delivery SLO fired twice last night, both were false positives.",
        "Proposal: move the alert thresholds to a multi-window burn rate.",
        "Kapasite planlaması için sonraki çeyrek tahminlerini paylaştım.", "Approved. Let's try it in staging first.",
    ]

    static let releasePlan = [
        "2.4 için kesme tarihi Cuma, yayın sorumlusu Mert.", "Yayın notları Çarşamba gününe kadar hazır olacak.",
        "App Store incelemesi için ekran görüntüleri güncellendi.", "Işık hızında ilerliyoruz! ⚡",
    ]

    static let security = [
        "The dependency audit found two moderate advisories, both in build tooling only.",
        "Pen-test report arrived: no critical findings, three low ones.",
        "@dogancan please approve the token rotation plan.",
        "Rotation is scheduled for Thursday night.",
    ]

    static let finance = [
        "Q4 budget is locked.", "Vendor invoices for November are in the shared folder.",
        "Forecast updated, see the sheet.",
    ]

    static let office = [
        "Ofiste bu hafta cuma günü pizza var! 🍕", "Toplantı odası rezervasyonları artık takvimden yapılıyor.",
        "Yeni masaların montajı Salı günü.", "Çay ocağını temiz bırakalım lütfen :)",
    ]

    static let partners = [
        "Entegrasyon ortağı için API anahtarları hazırlandı.", "Çözüm ortakları toplantısı Perşembe 11:00'e alındı.",
        "Sertifikasyon sürecinde son adım kaldı.",
    ]

    static let hiring = [
        "Two new candidates for the iOS role, interviews are scheduled for next week.",
        "Offer for the designer role has been accepted! 🎉", "Please submit your interview feedback by Friday.",
    ]

    static let social = [
        "Team lunch on Thursday, vote for the place in the thread.", "Game night photos are in the shared album.",
        "Offsite dates are confirmed: first week of December.",
    ]

    static let dataPlatform = [
        "The nightly pipeline finished 40 minutes faster after the partitioning change.",
        "Warehouse costs are down 12% month over month.", "@dogancan the retention dashboard needs your review.",
    ]

    static let changelog = [
        "Deprecation: `GET /api/inbox` is replaced by `/api/notifications` in the next release.",
        "The `search` endpoint now takes `before` as a cursor.", "No breaking changes this month.",
    ]

    static let payments = [
        "p95 checkout latency rose from 380ms to 900ms after the 14:10 deploy.",
        "Rolled back the deploy, latency is recovering.", "Investigating a slow query in the invoices table.",
    ]

    static let lunch = [
        "Bugün balıkçıya gidelim mi? 🐟", "Ben vejetaryen bir yer önerebilirim.", "Saat 12:30'da lobide buluşalım.",
    ]

    static let partnerships = [
        "Reseller agreement is with legal, expecting it back on Monday.",
        "Yeni ortak için demo ortamı hazırlandı.", "The partner portal goes live next week.",
    ]

    static let campaign = [
        "Lansman haftası içerik takvimi güncellendi, lütfen kontrol edin. @dogancan",
        "Pazartesi: blog yazısı. Salı: e-posta. Çarşamba: sosyal medya. Perşembe: webinar.",
        "E-posta konu satırı için iki alternatif var, A/B testi yapalım mı?", "Görseller hazır, onay bekliyor. 🎨",
    ]

    static let webinars = [
        "November webinar had 312 registrations and 140 live attendees.", "Recording is available in the shared drive.",
        "Aralık webinar konusu: iş parçacıklarıyla ekip iletişimi.",
    ]
}
#endif
