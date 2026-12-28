import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

@Suite("blocking a person") @MainActor
struct BlockingTests {
    static let bob = User(
        avatarUrl: nil, displayName: "Bob", id: Uuid("0199155c-6200-7b7f-8c11-00000000ff01")!, username: "bob")
    static let carol = User(
        avatarUrl: nil, displayName: "Carol", id: Uuid("0199155c-6200-7b7f-8c11-00000000ff02")!, username: "carol")
    private let channelID = Uuid(channel(1))!

    static func message(
        _ n: Int, from sender: User?, _ content: String, in channelID: String = channel(1), parent: Uuid? = nil
    ) -> Message {
        var message = makeMessage(idAt(n), channel: channelID, content: content, parent: parent)
        message.sender = sender
        return message
    }

    static func updated(_ user: User, blocked: Bool) -> String {
        #"{"event":"BLOCKS_UPDATED","ts":\#(epochMs),"data":{"userId":"\#(user.id.value)","blocked":\#(blocked)}}"#
    }

    private func opened(supported: Bool? = true, blocked: [User] = []) async -> ModelHarness {
        let h = ModelHarness()
        h.server.edit {
            $0.clientInfo = FakeServer.clientInfo(messageReminders: true, personBlocking: supported)
            $0.blocks = blocked.map {
                BlockedPerson(blockedAt: Timestamp(Date(timeIntervalSince1970: Double(epochMs) / 1_000)), user: $0)
            }
            $0.messages[channel(1)] = [
                Self.message(1_000, from: Self.bob, "from bob"), Self.message(2_000, from: Self.carol, "from carol"),
                Self.message(3_000, from: Self.bob, "bob again"),
            ]
        }
        await h.signedIn()
        await h.model.open(channelID)
        return h
    }

    private func words(_ h: ModelHarness) -> [String] { h.model.window?.messages.map(\.content) ?? [] }

    @Test("a server that cannot block is asked nothing, and nothing is offered")
    func olderServer() async {
        let h = await opened(supported: nil)
        #expect(!h.model.supportsBlocking)
        #expect(!h.model.canBlock(Self.bob))
        #expect(await !h.model.block(Self.bob))
        #expect(await !h.model.unblock(Self.bob))
        #expect(!h.server.requests.contains { $0.url.path.hasPrefix("/api/me/blocks") })
    }

    @Test("only another person can be blocked for a message: not oneself, not an integration, not nobody")
    func whom() async throws {
        let h = await opened()
        let me = try #require(h.model.me)
        let myself = User(avatarUrl: nil, displayName: "Ada", id: me.user.id, username: "ada")
        #expect(h.model.blockable(Self.message(1, from: Self.bob, "x")) == Self.bob)
        #expect(h.model.blockable(Self.message(1, from: myself, "x")) == nil)
        #expect(h.model.blockable(Self.message(1, from: nil, "x")) == nil)
        var hook = Self.message(1, from: Self.bob, "x")
        hook.incomingWebhook = Message.IncomingWebhook(name: "Deploys")
        #expect(h.model.blockable(hook) == nil)
        #expect(await !h.model.block(myself))
    }

    @Test(
        "a block hides what they wrote at once and everywhere, in every window, and unblocking brings it back in place")
    func lifecycle() async throws {
        let h = await opened()
        let theirs = try #require(h.model.window?.messages.first)
        let request = try #require(h.model.conversationWindowRequest(for: channelID))
        let companion = try #require(await h.model.makeConversationWindow(request))
        await h.model.search("bob")
        await h.model.setSaved(true, theirs)
        await h.model.loadSaved(.inProgress)
        try await h.model.setReminder(for: theirs, at: Date(timeIntervalSince1970: Double(epochMs) / 1_000 + 3_600))
        #expect(!h.model.searchResults.isEmpty && !h.model.savedItems.isEmpty && !h.model.reminderItems.isEmpty)

        // Asked in one window, it holds in all of them.
        #expect(await companion.block(Self.bob))
        #expect(words(h) == ["", "from carol", ""])
        let held = try #require(h.model.window?.message(theirs.id))
        #expect(held.isFromBlockedPerson && held.sender == Self.bob && held.hiddenForMe != true)
        #expect(companion.window?.message(theirs.id)?.content == "")
        #expect(h.model.isBlocked(Self.bob.id) && companion.isBlocked(Self.bob.id))
        #expect(h.model.blockedPeople.map(\.user) == [Self.bob])
        #expect(!h.model.searchResults.contains { $0.sender == Self.bob })
        #expect(!h.model.savedItems.contains { $0.message.sender == Self.bob })
        #expect(!h.model.reminderItems.contains { $0.message.sender == Self.bob })
        #expect(!h.model.isBlocked(Self.carol.id))
        // It is still a row of the channel, unlike one the person deleted for themselves.
        let rows = FeedLayout.items(h.model.window?.messages ?? [], newAfter: nil, me: nil)
        #expect(rows.count { if case .message = $0 { true } else { false } } == 3)
        #expect(!h.model.canDeleteForMe(held) && !h.model.canDeleteForEveryone(held))

        #expect(await h.model.unblock(Self.bob))
        #expect(h.model.blockedPeople.isEmpty)
        #expect(await eventually { words(h) == ["from bob", "from carol", "bob again"] })
        #expect(await eventually { companion.window?.message(theirs.id)?.content == "from bob" })
        #expect(h.model.window?.message(theirs.id)?.isFromBlockedPerson == false)
        #expect(h.model.notices.isEmpty)
    }

    @Test("an answer that was on its way when somebody was blocked does not bring their words back")
    func lateAnswer() async {
        let h = await opened()
        #expect(await h.model.block(Self.bob))
        // What the server would have said before the block.
        h.server.edit { $0.blocks = [] }
        await h.model.open(channelID)
        #expect(words(h) == ["", "from carol", ""])
        h.last.handlers.message(
            """
            {"event":"MESSAGE_CREATED","ts":\(epochMs),"data":\(FakeServer.encoded(Self.message(4_000, from: Self.bob, "late")))}
            """)
        #expect(await eventually { h.model.window?.messages.count == 4 })
        #expect(h.model.window?.messages.last?.content == "")
        h.last.handlers.message(
            """
            {"event":"MESSAGE_REVISED","ts":\(epochMs),"version":9,"data":{"messageId":"\(idAt(1_000).value)",\
            "channelId":"\(channel(1))","parentId":null,"content":"edited","editedAt":"2026-10-28T12:00:00.000Z",\
            "deletedAt":null,"mentions":[]}}
            """)
        await h.settle()
        #expect(h.model.window?.message(idAt(1_000))?.content == "")
    }

    @Test("a thread's root and replies follow the block, and come back with it lifted")
    func thread() async throws {
        let h = await opened()
        let root = try #require(h.model.window?.messages.first)
        h.server.edit {
            $0.threads[root.id.value] = [
                Self.message(5_000, from: Self.bob, "reply", parent: root.id),
                Self.message(6_000, from: Self.carol, "answer", parent: root.id),
            ]
        }
        await h.model.openThread(root)
        #expect(await h.model.block(Self.bob))
        #expect(h.model.thread?.replies.map(\.content) == ["", "answer"])
        #expect(h.model.threadRoot?.isFromBlockedPerson == true)
        #expect(await h.model.unblock(Self.bob))
        #expect(await eventually { h.model.thread?.replies.map(\.content) == ["reply", "answer"] })
        #expect(await eventually { h.model.threadRoot?.content == "from bob" })
    }

    @Test("a refusal is said, and changes nothing")
    func refusal() async {
        let h = await opened()
        h.server.edit { $0.blockError = (500, "INTERNAL") }
        #expect(await !h.model.block(Self.bob))
        #expect(words(h) == ["from bob", "from carol", "bob again"])
        #expect(h.model.notices.map(\.kind) == [.blockFailed])
        #expect(!h.model.isChangingBlock(Self.bob.id))
        h.server.edit { $0.blockError = nil }
        #expect(await h.model.block(Self.bob))
        h.server.edit { $0.blockError = (500, "INTERNAL") }
        #expect(await !h.model.unblock(Self.bob))
        #expect(h.model.isBlocked(Self.bob.id))
        #expect(h.model.notices.last?.kind == .unblockFailed)
    }

    @Test("another device's block and unblock are followed")
    func otherDevice() async {
        let h = await opened()
        h.server.edit {
            $0.blocks = [BlockedPerson(blockedAt: Self.message(1, from: nil, "").createdAt, user: Self.bob)]
        }
        h.last.handlers.message(Self.updated(Self.bob, blocked: true))
        #expect(await eventually { words(h) == ["", "from carol", ""] })
        #expect(await eventually { h.model.isBlocked(Self.bob.id) })
        h.server.edit { $0.blocks = [] }
        h.last.handlers.message(Self.updated(Self.bob, blocked: false))
        #expect(await eventually { words(h) == ["from bob", "from carol", "bob again"] })
        #expect(await eventually { !h.model.isBlocked(Self.bob.id) })
    }

    @Test("the list is read at the start and after the socket was away, and what changed meanwhile is followed")
    func reconnect() async {
        let h = await opened(blocked: [Self.carol])
        #expect(await eventually { h.model.blockedPeopleStatus == .loaded })
        #expect(h.model.blockedPeople.map(\.user) == [Self.carol])
        #expect(words(h) == ["from bob", "", "bob again"])
        h.server.edit {
            $0.blocks = [BlockedPerson(blockedAt: Self.message(1, from: nil, "").createdAt, user: Self.bob)]
        }
        h.last.handlers.closed(1006)
        await h.advance(milliseconds: 60_000)
        h.last.handlers.opened()
        #expect(await eventually { h.model.blockedPeople.map(\.user) == [Self.bob] })
        #expect(await eventually { words(h) == ["", "from carol", ""] })
    }

    @Test("a list read before a block does not undo it")
    func staleList() async {
        let h = await opened()
        #expect(await eventually { h.model.blockedPeopleStatus == .loaded })
        let gate = Gate()
        // The list as it was is on its way while the person blocks somebody.
        h.server.edit { $0.beforeBlocksResponse = { await gate.wait() } }
        let reading = Task { await h.model.loadBlockedPeople() }
        #expect(await eventually { h.server.requests.filter { $0.url.path == "/api/me/blocks" }.count == 2 })
        #expect(await h.model.block(Self.bob))
        await gate.open()
        _ = await reading.value
        #expect(h.model.isBlocked(Self.bob.id))
        #expect(words(h) == ["", "from carol", ""])
    }

    @Test("in a conversation of two with somebody blocked nothing can be written; in a larger one it can")
    func conversation() async throws {
        let h = await opened()
        #expect(await h.model.openConversation(with: [Self.bob]))
        let conversation = try #require(h.model.selectedChannel)
        #expect(h.model.blockedPeer(in: conversation) == nil)
        #expect(h.model.canSend(text: "hi", channel: conversation, parent: nil))
        #expect(await h.model.block(Self.bob))
        #expect(h.model.blockedPeer(in: conversation)?.id == Self.bob.id)
        #expect(!h.model.canSend(text: "hi", channel: conversation, parent: nil))
        #expect(!h.model.canPost(to: conversation, parent: nil))
        #expect(h.model.blockedPeer(in: channelID) == nil)
        #expect(h.model.canSend(text: "hi", channel: channelID, parent: nil))
        h.model.engine?.updateChannel(conversation) { $0.peers.append(Self.carol) }
        h.model.sync()
        #expect(h.model.blockedPeer(in: conversation) == nil)
        #expect(await h.model.unblock(Self.bob))
        #expect(h.model.canSend(text: "hi", channel: conversation, parent: nil))
    }

    /// Sends to the conversation of two that is open, and has the server refuse it.
    private func refused(_ h: ModelHarness, _ code: String) async throws -> PendingMessage {
        let conversation = try #require(h.model.selectedChannel)
        let id = try #require(h.model.engine).send(Outgoing(channelID: conversation, content: "hi bob"))
        h.last.handlers.message(
            """
            {"event":"ERROR","ts":\(epochMs),"refId":"\(id.value)","data":{"code":"\(code)","message":"x"}}
            """)
        #expect(await eventually { h.model.selectedPending.first?.delivery == .failed })
        return try #require(h.model.selectedPending.first)
    }

    @Test(
        "a message refused for the person's own block can be sent again once the block is lifted, here or elsewhere",
        arguments: [true, false])
    func retryAfterTheBlock(here: Bool) async throws {
        let h = await opened()
        #expect(await h.model.openConversation(with: [Self.bob]))
        #expect(await h.model.block(Self.bob))
        let message = try await refused(h, "PERSON_BLOCKED")
        #expect(h.model.failure(of: message) == .code(.personBlocked))
        #expect(!h.model.canRetry(message))
        // One a relaunch brought back has no reason, and the conversation is closed to it all the same.
        var restored = message
        restored.reason = nil
        #expect(!h.model.canRetry(restored))

        if here {
            #expect(await h.model.unblock(Self.bob))
        } else {
            h.server.edit { $0.blocks = [] }
            h.last.handlers.message(Self.updated(Self.bob, blocked: false))
        }
        #expect(await eventually { h.model.canRetry(message) })
        // The block is no longer why it waits.
        #expect(h.model.failure(of: message) == nil)
        h.model.retry(message.id)
        #expect(h.model.selectedPending.first?.delivery == .sending)
    }

    @Test("the app is not told when the other person can be written to again, so trying again stays offered")
    func retryWhenUnavailable() async throws {
        let h = await opened()
        #expect(await h.model.openConversation(with: [Self.bob]))
        let message = try await refused(h, "CONVERSATION_UNAVAILABLE")
        #expect(h.model.failure(of: message) == .code(.conversationUnavailable))
        #expect(h.model.canRetry(message))
    }

    @Test(
        "starting a conversation that is closed says why, in the server's terms",
        arguments: [
            ("PERSON_BLOCKED", Notice.Kind.personBlocked), ("CONVERSATION_UNAVAILABLE", .conversationUnavailable),
            ("INTERNAL", .joinFailed),
        ])
    func closedConversation(code: String, notice: Notice.Kind) async {
        let h = await opened()
        h.server.edit { $0.channelWriteError = (403, code) }
        #expect(await !h.model.openConversation(with: [Self.bob]))
        #expect(h.model.notices.map(\.kind) == [notice])
    }

    @Test("signing out forgets whom the person blocks")
    func signOut() async {
        let h = await opened(blocked: [Self.carol])
        #expect(await eventually { !h.model.blockedPeople.isEmpty })
        h.model.blockTarget = Self.bob
        await h.model.signOut(.thisDevice)
        #expect(h.model.blockedPeople.isEmpty && h.model.blockTarget == nil)
        #expect(h.model.blockedPeopleStatus == .idle)
        #expect(h.model.chat.blocked.isEmpty)
    }
}
