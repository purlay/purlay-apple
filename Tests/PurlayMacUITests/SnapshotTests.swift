import AppKit
import PurlayContract
import PurlayKit
import PurlayTestSupport
import PurlayTokens
import SwiftUI
import Synchronization
import Testing

@testable import PurlayKit
@testable import PurlayMacUI

/// Where the pictures are written, when a folder is named: the environment says, and without it the suite does not run.
private let snapshotDirectory: URL? = ProcessInfo.processInfo.environment["PURLAY_SNAPSHOT_DIR"].map {
    URL(fileURLWithPath: $0)
}

/// The screens as a person sees them, drawn to pictures so that a change to one can be looked at without a server, a keychain or a
/// click. They need a window server, so they run only where `PURLAY_SNAPSHOT_DIR` names the folder to write the pictures to
/// (`scripts/verify` does, on a Mac); a failing draw there is a view that no longer builds or lays out with the state it is given.
@MainActor
@Suite("screens drawn from state", .enabled(if: snapshotDirectory != nil))
struct SnapshotTests {
    private func model() -> AppModel {
        let environment = AppEnvironment(
            transport: ScriptedTransport(), sessions: InMemorySessionStore(), preferences: Preferences(),
            authenticator: ScriptedAuthenticator([]), appVersion: SemanticVersion("0.2.1")!,
            identity: AppIdentity(bundleIdentifier: "dev.purlay.mac.tests", platform: .macOS), deviceName: "Test Mac",
            allowsLocalHTTP: true, dataDirectory: FileManager.default.temporaryDirectory,
            openSocket: { _, _ in preconditionFailure("a drawing opens no socket") }, schedule: { _, _ in {} },
            owner: InMemoryOwnerMemory())
        return AppModel(environment)
    }

    private func decoded<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        do { return try JSONDecoder().decode(T.self, from: Data(json.utf8)) } catch { preconditionFailure("\(error)") }
    }

    /// Draws a view in a window of the given size, in the given appearance, and returns what it looks like.
    private func draw<Content: View>(
        _ content: Content, width: Double = 900, height: Double = 560, dark: Bool = true, named name: String
    ) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: content)
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(
            contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.appearance = appearance
        // The views inside are resolved against the host's own appearance when they are drawn off screen, not the window's.
        host.appearance = appearance
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        // The first layout asks for the data the views read; one more run lets what they asked for arrive.
        // Lazy stacks fill in on the turn after the first layout, and a second turn lays out what they filled in.
        for _ in 0..<2 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
            host.layoutSubtreeIfNeeded()
        }
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        appearance?.performAsCurrentDrawingAppearance { host.cacheDisplay(in: host.bounds, to: image) }
        if let directory = snapshotDirectory, let png = image.representation(using: .png, properties: [:]) {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try png.write(to: directory.appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
        }
        return image
    }
}

extension SnapshotTests {
    @Test("timing action information uses the existing inline status treatment in both appearances")
    func timingActionFeedback() throws {
        for dark in [true, false] {
            _ = try draw(
                VStack(alignment: .leading, spacing: 16) {
                    TimingActionFeedback.schedulingUnavailable
                    TimingActionFeedback.remindersUnavailable
                    TimingActionFeedback(ReminderFailure.failed)
                }
                .padding(24)
                .frame(width: 440, height: 200, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor)),
                width: 440, height: 200, dark: dark, named: "timing-action-feedback")
        }
    }

    private func update(
        _ n: Int, kind: String = "work_item_assigned", module: String = "projects", read: Bool = false, title: String?
    )
        -> InboxUpdateRow
    {
        let params = title.map { "{\"title\":\"\($0)\"}" } ?? "{}"
        return InboxUpdates.row(
            JSONDecoder.snapshot(
                InboxEntry.self,
                """
                {"id":"00000000-0000-4000-8000-0000000020\(String(format: "%02d", n))","module":"\(module)","kind":"\(kind)",\
                "actorId":null,"subject":{"type":"work_item","id":"00000000-0000-4000-8000-0000000030\(String(format: "%02d", n))"},\
                "params":\(params),"readAt":\(read ? "\"2026-11-10T10:00:00.000Z\"" : "null"),\
                "createdAt":"2026-11-10T10:00:00.000Z"}
                """))
    }

    @Test("the inbox's Updates tab, with notices, empty and failed")
    func updates() throws {
        let m = model()
        m.inboxOpen = true
        m.inboxStatus = .loaded
        m.inboxCategory = .updates
        m.updatesStatus = .loaded
        m.updateRows = [
            update(1, title: "Giriş sayfası titriyor"),
            update(2, read: true, title: "Onboarding metnini güncelle"),
            update(3, kind: "invoice_paid", module: "billing", title: nil),
            update(4, kind: "content_reported", module: "chat", title: nil),
        ]
        m.updatesUnread = 2
        for dark in [true, false] { _ = try draw(InboxPage(model: m), dark: dark, named: "updates") }
        m.updateRows = []
        m.updatesUnread = 0
        _ = try draw(InboxPage(model: m), named: "updates-empty")
        m.updatesStatus = .failed
        _ = try draw(InboxPage(model: m), named: "updates-failed")
    }

    @Test("the sign-in page, waiting and not")
    func signIn() throws {
        for dark in [true, false] {
            _ = try draw(SignInView(model: model(), busy: false), dark: dark, named: "sign-in")
        }
        _ = try draw(SignInView(model: model(), busy: true), named: "sign-in-busy")
    }

    @Test("the profile editor")
    func profile() throws {
        let m = model()
        let me = decoded(
            MeResponse.self,
            """
            {"user":{"id":"00000000-0000-4000-8000-000000000001","username":"ada","displayName":"Ada Lovelace","avatarUrl":null,\
            "email":"ada@example.test"},"profile":{"title":"Mühendis","timeZone":"Europe/Istanbul","status":"Odaklanıyorum",\
            "statusEmoji":"🎧"},"memberships":[],"mayCreateWorkspace":false,"isServerAdmin":false,"nameFromGitHub":false,\
            "mustEnrolTwoFactor":false,"scheduledDeletions":[],"modules":["chat"],"awayChosen":false}
            """)
        m.me = me
        for dark in [true, false] {
            _ = try draw(Form { ProfileForm(model: m) }.formStyle(.grouped), height: 640, dark: dark, named: "profile")
        }
    }

    @Test("a signed-in workspace without chat offers its core pages")
    func chatOff() async throws {
        let server = try ServerAddress.parse("https://purlay.example.test", allowsLocalHTTP: false)
        let sessions = InMemorySessionStore()
        try sessions.save(StoredSession(cookie: "snapshot", expiresAt: nil, origin: server.description), for: server)
        let receipt = try JSONEncoder().encode(me(modules: [], role: "owner"))
        let transport = ScriptedTransport([
            ScriptedTransport.json(
                200,
                """
                {"server":{"version":"0.9.1"},"contractVersion":1,"appUrl":"\(server.description)",
                "minClient":{"macos":{"appVersion":"0.3.0","contractVersion":1,"downloadUrl":null}},
                "auth":{"email":true,"github":true,"google":false,"oidc":null,"password":true,"signUp":"invite-only"}}
                """
            ),
            .respond(HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: receipt)),
        ])
        let model = AppModel(
            AppEnvironment(
                transport: transport, sessions: sessions, preferences: Preferences(),
                authenticator: ScriptedAuthenticator([]), appVersion: SemanticVersion("0.3.0")!,
                identity: AppIdentity(bundleIdentifier: "dev.purlay.mac.tests", platform: .macOS),
                deviceName: "Test Mac",
                allowsLocalHTTP: false, serverAddress: server.description,
                dataDirectory: FileManager.default.temporaryDirectory,
                openSocket: { _, _ in preconditionFailure("a core-only workspace opens no socket") },
                schedule: { _, _ in {} }, owner: InMemoryOwnerMemory()))
        await model.launch()

        #expect(model.phase == .ready)
        #expect(!model.chatAvailable)
        #expect(model.notices.isEmpty)
        #expect(await transport.requests.map { $0.url.path } == ["/api/client", "/api/me"])
        #expect(
            Set(model.availableSettingsPages).isSuperset(of: [.profile, .workspace, .members, .invitations, .data]))
        #expect(!model.availableSettingsPages.contains(.notifications))
        #expect(!model.availableSettingsPages.contains(.integrations))
        #expect(model.webURL(.workspace)?.path == "/w/acme/settings/general")
        #expect(model.webURL(.members)?.path == "/w/acme/settings/members")
        #expect(model.webURL(.invitations)?.path == "/w/acme/settings/invitations")
        #expect(model.webURL(.data)?.path == "/w/acme/settings/data")
        for dark in [true, false] { _ = try draw(RootView(model: model), dark: dark, named: "chat-off") }
    }
}

extension SnapshotTests {
    private func channel(
        _ n: Int, _ name: String?, type: String = "public", unread: Int = 0, mentions: Int = 0, group: String? = nil,
        starred: Bool = false, peer: String? = nil
    ) -> PurlayContract.Channel {
        let peerJSON =
            peer.map {
                "{\"id\":\"00000000-0000-4000-8000-00000000ff0\(n)\",\"username\":\"\($0.lowercased())\",\"displayName\":\"\($0)\",\"avatarUrl\":null}"
            } ?? "null"
        return JSONDecoder.snapshot(
            PurlayContract.Channel.self,
            """
            {"id":"00000000-0000-4000-8000-0000000000c\(n)","workspaceId":"00000000-0000-4000-8000-0000000000d1",\
            "name":\(name.map { "\"\($0)\"" } ?? "null"),"topic":null,"type":"\(type)","lastMessageAt":null,\
            "state":{"lastReadMessageId":null,"unreadCount":\(unread),"unreadMentionCount":\(mentions)},\
            "notificationLevel":"all","starred":\(starred),\
            "sidebarGroupId":\(group.map { "\"\($0)\"" } ?? "null"),"peer":\(peerJSON),\
            "peers":\(peer == nil ? "[]" : "[\(peerJSON)]"),"memberCount":4,"incident":null,"codeRepository":null,\
            "onlyAdminsPost":false}
            """)
    }

    private func message(_ n: Int, _ text: String, by: String = "ada", at minute: Int) -> PurlayContract.Message {
        JSONDecoder.snapshot(
            PurlayContract.Message.self,
            """
            {"id":"01a1c5cf-f764-7293-a490-6822745a00\(String(format: "%02d", n))",\
            "channelId":"00000000-0000-4000-8000-0000000000c1",\
            "sender":{"id":"00000000-0000-4000-8000-00000000aa0\(by == "ada" ? 1 : 2)","username":"\(by)",\
            "displayName":"\(by.capitalized)","avatarUrl":null},"githubEvent":null,"content":"\(text)",\
            "editedAt":null,"deletedAt":null,"createdAt":"2026-11-10T10:\(String(format: "%02d", minute)):00.000Z",\
            "parentId":null,"thread":null,"reactions":[{"emoji":"👍","userIds":["00000000-0000-4000-8000-00000000aa01"]}],\
            "mentions":[],"attachments":[]}
            """)
    }

    private func workspaceWindow() -> AppModel {
        let m = model()
        var chat = ChatState()
        let group = "00000000-0000-4000-8000-0000000000e1"
        for c in [
            channel(1, "general", unread: 3, starred: false), channel(2, "engineering", unread: 0, group: group),
            channel(3, "design", mentions: 2, group: group), channel(4, "random"),
            channel(5, nil, type: "direct_message", unread: 1, peer: "Zeynep"),
        ] {
            chat.channels[c.id] = c
        }
        var window = ChannelWindow()
        window.load(
            latest: [
                message(1, "Yayın notlarını hazırladım, bir göz atar mısın?", at: 5),
                message(2, "Bakıyorum, **harika** görünüyor.", by: "zeynep", at: 7),
                message(3, "Teşekkürler — çarşamba çıkıyoruz.", at: 9),
            ], reachesOldest: true)
        chat.windows[Uuid("00000000-0000-4000-8000-0000000000c1")!] = window
        let workspace = JSONDecoder.snapshot(
            PurlayContract.Workspace.self,
            #"{"id":"00000000-0000-4000-8000-0000000000d1","name":"Acme","slug":"acme","avatarUrl":null}"#)
        m.adoptForDrawing(chat: chat, workspace: workspace)
        m.selectedChannel = Uuid("00000000-0000-4000-8000-0000000000c1")
        return m
    }

    private func me(modules: [String], role: String = "member") -> MeResponse {
        JSONDecoder.snapshot(
            MeResponse.self,
            """
            {"user":{"id":"00000000-0000-4000-8000-00000000aa01","username":"ada","displayName":"Ada","avatarUrl":null,\
            "email":"ada@example.test"},"profile":{"title":null,"timeZone":null,"status":null},\
            "memberships":[{"workspace":{"id":"00000000-0000-4000-8000-0000000000d1","name":"Acme","slug":"acme",\
            "avatarUrl":null},"role":"\(role)","joinedAt":"2026-10-09T12:00:00.000Z","deepWorkUntil":null}],\
            "mayCreateWorkspace":false,"isServerAdmin":false,"nameFromGitHub":false,"mustEnrolTwoFactor":false,\
            "scheduledDeletions":[],"modules":[\(modules.map { "\"\($0)\"" }.joined(separator: ","))],"awayChosen":false}
            """)
    }

    @Test("a channel that could not be loaded says so, and the sidebar offers Projects where the module runs")
    func loadFailed() throws {
        let m = workspaceWindow()
        m.me = me(modules: ["chat", "projects"])
        let general = Uuid("00000000-0000-4000-8000-0000000000c1")!
        var chat = m.chat
        chat.windows[general] = nil
        m.adoptForDrawing(chat: chat, workspace: m.workspace)
        m.channelLoadFailed = [general]
        _ = try draw(MainView(model: m), width: 1100, height: 720, named: "main-load-failed")
    }

    @Test("the signed-in window: sidebar, channel and message box")
    func mainWindow() throws {
        let m = workspaceWindow()
        for dark in [true, false] {
            _ = try draw(MainView(model: m), width: 1100, height: 720, dark: dark, named: "main")
        }
    }

    /// A sheet as the system presents it: on the window's background, which a bare hosting view does not draw.
    private func sheet(_ content: some View) -> some View {
        content.background(NativePalette.canvas.style)
    }

    @Test("scheduled messages and reminders, empty and failed with nothing to show")
    func scheduledAndReminders() throws {
        let m = model()
        _ = try draw(sheet(ScheduledSheet(model: m)), width: 600, height: 500, named: "scheduled-empty")
        _ = try draw(sheet(RemindersSheet(model: m)), width: 600, height: 500, named: "reminders-empty")
        m.scheduledFailed = true
        m.failedReminders = true
        _ = try draw(sheet(ScheduledSheet(model: m)), width: 600, height: 500, named: "scheduled-failed")
        _ = try draw(sheet(RemindersSheet(model: m)), width: 600, height: 500, named: "reminders-failed")
    }

    @Test("message search, before anything is asked, in the middle of its panel")
    func searchIdle() throws {
        let m = workspaceWindow()
        for dark in [true, false] {
            _ = try draw(sheet(SearchSheet(model: m)), width: 640, height: 440, dark: dark, named: "search-idle")
        }
    }
}

extension SnapshotTests {
    private func person(_ n: Int, _ name: String) -> User {
        JSONDecoder.snapshot(
            User.self,
            """
            {"id":"00000000-0000-4000-8000-00000000ab0\(n)","username":"\(name.lowercased())","displayName":"\(name)",\
            "avatarUrl":null}
            """)
    }

    @Test("forwarding a message: the conversations to send it to, and a note")
    func forward() throws {
        let m = workspaceWindow()
        let original = message(1, "Yayın notları", at: 5)
        _ = try draw(sheet(ForwardSheet(model: m, message: original)), width: 440, height: 520, named: "forward")
    }

    @Test("adding people to a channel: who can be added, and nobody left to add")
    func addPeople() throws {
        let m = workspaceWindow()
        let general = try #require(m.chat.channels[Uuid("00000000-0000-4000-8000-0000000000c1")!])
        m.workspacePeople = [person(1, "Ada"), person(2, "Cem"), person(3, "Zeynep")]
        _ = try draw(
            sheet(AddPeopleSheet(model: m, channel: general, members: [m.workspacePeople[0].id]) {}), width: 420,
            height: 480, named: "add-people")
        _ = try draw(
            sheet(AddPeopleSheet(model: m, channel: general, members: Set(m.workspacePeople.map(\.id))) {}),
            width: 420, height: 480, named: "add-people-everybody")
    }

    @Test("a channel opened around a found message offers the way back to the present")
    func shortOfPresent() throws {
        let m = workspaceWindow()
        let general = Uuid("00000000-0000-4000-8000-0000000000c1")!
        var chat = m.chat
        var window = ChannelWindow()
        window.load(
            around: [message(1, "Bulunan mesaj", at: 5), message(2, "Sonrası", by: "zeynep", at: 7)],
            reachesOldest: true, reachesNewest: false)
        chat.windows[general] = window
        m.adoptForDrawing(chat: chat, workspace: m.workspace)
        _ = try draw(MainView(model: m), width: 1100, height: 720, named: "main-short-of-present")
    }
}

/// The Mac's UX fixes, drawn: lists that preview Markdown as words, the pinned page, and the thread's message box at the
/// widths the inspector takes.
extension SnapshotTests {
    private var markdown: [String] {
        [
            "Try this:\\n```swift\\nlet answer = 42\\n```",
            "## Release\\n- [x] Bump the **version**\\n- [ ] Tag `v1.2`",
            "> Üretim planı hazır\\nTeşekkürler",
        ]
    }

    @Test("saved, pinned and open topics show a message's words, not its Markdown")
    func listPreviews() throws {
        let m = workspaceWindow()
        let messages = markdown.enumerated().map { message($0.offset + 1, $0.element, at: 5 + $0.offset) }
        m.savedItems = messages.enumerated().map {
            SavedItem(
                id: Uuid("00000000-0000-4000-8000-0000000050\(String(format: "%02d", $0.offset))")!,
                message: $0.element,
                savedAt: $0.element.createdAt, state: .inProgress)
        }
        m.savedStatus = .loaded
        _ = try draw(SavedSheet(model: m).environment(\.isPage, true), width: 760, height: 560, named: "saved-markdown")
        m.pins[Uuid("00000000-0000-4000-8000-0000000000c1")!] = messages.map {
            PinnedMessage(message: $0, pinnedAt: $0.createdAt, pinnedBy: $0.sender)
        }
        m.pinsOpen = true
        _ = try draw(PinsSheet(model: m).environment(\.isPage, true), width: 760, height: 560, named: "pins-page")
        m.unresolvedItems = messages
        _ = try draw(UnresolvedPageView(model: m), width: 760, height: 560, named: "open-topics-markdown")
    }

    @Test("the message the keyboard chose shows its actions, More among them, without a pointer")
    func keyboardRowActions() throws {
        let m = workspaceWindow()
        _ = try draw(
            MessageRow(message: message(1, "Klavyeyle seçilen mesaj", at: 5), model: m, keyboard: true)
                .frame(width: 640),
            width: 640, height: 120, named: "keyboard-row")
    }

    /// A window whose server takes reports and blocks, with Zeynep blocked: channel c1 has a message of hers, c5 is hers.
    private func moderatedWindow(blocking: Bool = true) -> AppModel {
        let m = workspaceWindow()
        m.me = me(modules: ["chat"])
        let zeynep = decoded(
            User.self,
            #"{"id":"00000000-0000-4000-8000-00000000aa02","username":"zeynep","displayName":"Zeynep","avatarUrl":null}"#
        )
        var chat = m.chat
        let direct = channel(5, nil, type: "direct_message", peer: "Zeynep")
        chat.channels[direct.id] = direct
        if blocking {
            var hidden = message(2, "", by: "zeynep", at: 7)
            hidden.blockedSender = true
            hidden.reactions = []
            var window = ChannelWindow()
            window.load(
                latest: [message(1, "Yayın notlarını hazırladım.", at: 5), hidden, message(3, "Teşekkürler.", at: 9)],
                reachesOldest: true)
            chat.windows[Uuid("00000000-0000-4000-8000-0000000000c1")!] = window
            let since = Timestamp(Date(timeIntervalSince1970: 1_800_000_000))
            m.storedBlocks = [
                BlockedPerson(blockedAt: since, user: zeynep),
                BlockedPerson(blockedAt: since, user: direct.peers[0]),
            ]
        }
        m.storedBlocksStatus = .loaded
        m.adoptForDrawing(
            chat: chat, workspace: m.workspace,
            serverInfo: ClientInfo(
                appUrl: ServerAddress.hosted,
                auth: AuthMethods(email: true, github: true, google: true, oidc: nil, password: true, signUp: .open),
                capabilities: ClientInfo.Capabilities(contentReports: true, forbiddenWords: true, personBlocking: true),
                contractVersion: ContractConstants.contractVersion,
                minClient: ClientInfo.MinClient(
                    ios: nil, macos: ClientMinimum(appVersion: nil, contractVersion: nil, downloadUrl: nil)),
                server: ClientInfo.Server(version: "0.19.0")))
        return m
    }

    @Test("reporting: the reasons, a note and who reads it, then that it was sent, with the block offered")
    func report() throws {
        let m = moderatedWindow(blocking: false)
        let target = ReportTarget.message(message(2, "Bakıyorum", by: "zeynep", at: 7))
        for dark in [true, false] {
            _ = try draw(
                sheet(ReportSheet(model: m, target: target)), width: 460, height: 600, dark: dark, named: "report")
        }
        _ = try draw(
            sheet(ReportSheet(model: m, target: target)).environment(\.locale, Locale(identifier: "tr")), width: 460,
            height: 600, named: "report-tr")
        _ = try draw(
            sheet(ReportSheet(model: m, target: target, outcome: .sent)), width: 460, height: 300, named: "report-sent")
    }

    @Test("a blocked person: their message folded in the channel, and the direct message closed where the box would be")
    func blockedPerson() throws {
        let m = moderatedWindow()
        var hidden = message(2, "", by: "zeynep", at: 7)
        hidden.blockedSender = true
        hidden.reactions = []
        for language in ["en", "tr"] {
            _ = try draw(
                sheet(
                    VStack(alignment: .leading) {
                        MessageRow(message: message(1, "Yayın notları hazır.", at: 5), model: m)
                        MessageRow(message: hidden, model: m)
                    }
                    .frame(width: 640)
                ).environment(\.locale, Locale(identifier: language)),
                width: 640, height: 180, named: "blocked-message-\(language)")
        }
        m.selectedChannel = Uuid("00000000-0000-4000-8000-0000000000c5")
        _ = try draw(MainView(model: m), width: 1100, height: 720, named: "blocked-direct-message")
        _ = try draw(
            MainView(model: m).environment(\.locale, Locale(identifier: "tr")), width: 1100, height: 720,
            named: "blocked-direct-message-tr")
    }

    @Test("the person's card offers Report and Block, and says so of somebody blocked")
    func personCardModeration() throws {
        for blocking in [false, true] {
            let m = moderatedWindow(blocking: blocking)
            let zeynep = try #require(message(2, "", by: "zeynep", at: 7).sender)
            _ = try draw(
                sheet(PersonCard(model: m, user: zeynep) {}), width: 320, height: 420,
                named: blocking ? "person-card-blocked" : "person-card")
        }
    }

    @Test("the Blocked People list, with people and with nobody")
    func blockedPeople() throws {
        for blocking in [true, false] {
            let m = moderatedWindow(blocking: blocking)
            _ = try draw(
                sheet(Form { BlockedPeopleSection(model: m) }.formStyle(.grouped)), width: 560, height: 280,
                named: blocking ? "blocked-people" : "blocked-people-empty")
        }
    }

    @Test("a message refused for a forbidden word says which word, and offers its text back")
    func forbiddenWord() throws {
        let pending = PendingMessage(
            id: Uuid("00000000-0000-4000-8000-0000000000f1")!, channelID: Uuid("00000000-0000-4000-8000-0000000000c1")!,
            parentID: nil, content: "Where is the darn report?", createdAt: Timestamp(Date()), delivery: .failed,
            reason: .forbiddenWord("darn"))
        _ = try draw(
            sheet(PendingRow(pending: pending, failure: pending.reason, retry: {}, discard: {}, edit: {}).padding(16)),
            width: 640, height: 120,
            named: "forbidden-word")
    }

    @Test("a message refused for a block says so without a Retry, and offers one again once the block is lifted")
    func blockLifted() throws {
        let general = Uuid("00000000-0000-4000-8000-0000000000c1")!
        let pending = PendingMessage(
            id: Uuid("00000000-0000-4000-8000-0000000000f2")!, channelID: general, parentID: nil,
            content: "Can we talk about the release?", createdAt: Timestamp(Date()), delivery: .failed,
            reason: .code(.personBlocked))
        for dark in [true, false] {
            for lifted in [false, true] {
                _ = try draw(
                    sheet(
                        PendingRow(
                            pending: pending, failure: lifted ? nil : pending.reason, retry: lifted ? {} : nil,
                            discard: {}, edit: {}
                        ).padding(16)
                    ),
                    width: 640, height: 120, dark: dark, named: lifted ? "block-lifted" : "block-stands")
            }
        }
    }

    @Test("a scheduled message refused for a forbidden word says so")
    func scheduledForbiddenWord() throws {
        let m = workspaceWindow()
        let now = Timestamp(Date())
        m.scheduledItems = [
            ScheduledMessage(
                attachments: [], channelId: Uuid("00000000-0000-4000-8000-0000000000c1")!,
                content: "Where is the darn report?", createdAt: now, failureCode: "FORBIDDEN_WORD",
                id: Uuid("00000000-0000-4000-8000-0000000000f3")!, parentId: nil, sendAt: now, sentMessageId: nil,
                state: .failed, updatedAt: now)
        ]
        for dark in [true, false] {
            _ = try draw(
                sheet(ScheduledSheet(model: m)).environment(\.locale, Locale(identifier: "tr")), width: 600,
                height: 300, dark: dark, named: "scheduled-forbidden-word-tr")
        }
    }

    @Test("the thread's message box keeps every control whole at the inspector's widths")
    func threadComposerWidths() throws {
        let m = workspaceWindow()
        let general = Uuid("00000000-0000-4000-8000-0000000000c1")!
        let root = Uuid("01a1c5cf-f764-7293-a490-6822745a0001")!
        for width in [WindowLayout.inspectorIdeal, WindowLayout.inspectorMinimum, 270, 220] {
            _ = try draw(
                ComposerView(model: m, channel: general, parent: root, placeholder: "Reply…", compact: true)
                    .frame(width: width),
                width: width, height: 160, named: "thread-composer-\(Int(width))")
        }
    }
}

extension JSONDecoder {
    static func snapshot<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        do { return try JSONDecoder().decode(T.self, from: Data(json.utf8)) } catch { preconditionFailure("\(error)") }
    }
}

/// Preferences that live as long as the test.
private final class Preferences: PreferenceStore {
    private let values = Mutex<[String: String]>([:])
    func string(for key: String) -> String? { values.withLock { $0[key] } }
    func set(_ value: String?, for key: String) { values.withLock { $0[key] = value } }
    func removeValues(withPrefix prefix: String) { values.withLock { $0 = $0.filter { !$0.key.hasPrefix(prefix) } } }
}
