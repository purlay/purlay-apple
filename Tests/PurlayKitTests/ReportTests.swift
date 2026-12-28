import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

@Suite("reporting a message or a person") @MainActor
struct ReportTests {
    private let bob = BlockingTests.bob
    private let channelID = Uuid(channel(1))!

    private func opened(supported: Bool? = true) async -> ModelHarness {
        let h = ModelHarness()
        h.server.edit {
            $0.clientInfo = FakeServer.clientInfo(personBlocking: true, contentReports: supported)
            $0.messages[channel(1)] = [BlockingTests.message(1_000, from: bob, "buy now")]
        }
        await h.signedIn()
        await h.model.open(channelID)
        return h
    }

    @Test("the reasons are the contract's in its order, and the note's length is the one the bundle gives")
    func contract() throws {
        let schemas = try #require(try Fixtures.json("../contract.json")["schemas"])
        let reasons = schemas["ReportReason"]?["anyOf"]?.array.compactMap { $0["const"]?.text }
        #expect(AppModel.reportReasons.map(\.rawValue) == reasons)
        let note = schemas["ReportRequest"]?["properties"]?["note"]?["maxLength"]?.int
        #expect(AppModel.reportNoteMax == note)
    }

    @Test("a message is reported with its reason and a note, and nothing else is said of it here")
    func message() async throws {
        let h = await opened()
        let message = try #require(h.model.window?.messages.first)
        #expect(h.model.canReport(message))
        #expect(await h.model.report(.message(message), reason: .spam, note: "  all day  ") == .sent)
        let sent = try #require(h.server.snapshot.reports.first)
        #expect(sent.path == "/api/messages/\(message.id.value)/report")
        #expect(sent.request == ReportRequest(note: "all day", reason: .spam))
        #expect(h.model.window?.messages.first == message)
        #expect(h.model.notices.isEmpty)
    }

    @Test("a person is reported in their workspace; a note with nothing in it is not sent")
    func person() async throws {
        let h = await opened()
        #expect(h.model.canReport(bob))
        #expect(await h.model.report(.person(bob), reason: .harassment, note: " \n ") == .sent)
        let sent = try #require(h.server.snapshot.reports.first)
        #expect(sent.path == "/api/workspaces/\(FakeServer.workspaceID)/members/\(bob.id.value)/report")
        #expect(sent.request == ReportRequest(note: nil, reason: .harassment))
    }

    @Test("a note is cut at the server's limit, on a whole character")
    func noteLimit() {
        #expect(AppModel.reportNote(String(repeating: "a", count: 1_200)).utf16.count == 1_000)
        let family = String(repeating: "a", count: 995) + "👨‍👩‍👧‍👦"
        #expect(AppModel.reportNote(family) == String(repeating: "a", count: 995))
        #expect(AppModel.reportNote("fine") == "fine")
    }

    @Test("not one's own, not nobody's, not an integration's, not what is gone or hidden")
    func whatCanBeReported() async throws {
        let h = await opened()
        let me = try #require(h.model.me)
        let myself = User(avatarUrl: nil, displayName: "Ada", id: me.user.id, username: "ada")
        let theirs = BlockingTests.message(1, from: bob, "x")
        #expect(h.model.canReport(theirs))
        #expect(!h.model.canReport(BlockingTests.message(1, from: myself, "x")))
        #expect(!h.model.canReport(BlockingTests.message(1, from: nil, "x")))
        #expect(!h.model.canReport(theirs.fromBlockedPerson()))
        #expect(!h.model.canReport(myself))
        var gone = theirs
        gone.deletedAt = gone.createdAt
        #expect(!h.model.canReport(gone))
        var hook = theirs
        hook.incomingWebhook = Message.IncomingWebhook(name: "Deploys")
        #expect(!h.model.canReport(hook))
    }

    @Test(
        "a refusal says which it is",
        arguments: [
            (409, "REPORTS_LIMIT", ReportSending.limit), (404, "MESSAGE_NOT_FOUND", .gone), (500, "INTERNAL", .failed),
        ])
    func refusals(status: Int, code: String, outcome: ReportSending) async throws {
        let h = await opened()
        h.server.edit { $0.reportError = (status, code) }
        let message = try #require(h.model.window?.messages.first)
        #expect(await h.model.report(.message(message), reason: .other, note: "") == outcome)
    }

    @Test("a server that takes no reports is sent none")
    func olderServer() async throws {
        let h = await opened(supported: nil)
        let message = try #require(h.model.window?.messages.first)
        #expect(!h.model.canReport(message) && !h.model.canReport(bob))
        #expect(await h.model.report(.message(message), reason: .spam, note: "") == .failed)
        #expect(h.server.snapshot.reports.isEmpty)
    }

    @Test("an owner's inbox says what was reported, and opens the reports in the browser")
    func inbox() async throws {
        let h = await opened()
        func entry(_ n: Int, about: String) -> InboxEntry {
            FakeServer.decoded(
                InboxEntry.self,
                """
                {"id":"\(idAt(20_000 + n).value)","module":"chat","kind":"content_reported","actorId":"\(bob.id.value)",\
                "subject":{"type":"report","id":"\(idAt(30_000 + n).value)"},"params":{"about":"\(about)","reason":"spam"},\
                "readAt":null,"createdAt":"2026-10-28T12:00:00.000Z"}
                """)
        }
        h.server.edit { $0.inboxEntries = [entry(1, about: "message"), entry(2, about: "person")] }
        await h.model.reloadUpdates()
        #expect(h.model.updateRows.map(\.kind) == [.contentReported(person: false), .contentReported(person: true)])
        let row = try #require(h.model.updateRows.first)
        let page = try #require(await h.model.openUpdate(row))
        #expect(page.absoluteString == "http://localhost:4390/w/acme/settings/reports")
        #expect(h.model.updateRows.first?.isUnread == false)
    }
}

@Suite("a word the workspace does not allow") @MainActor
struct ForbiddenWordTests {
    private let channelID = Uuid(channel(1))!

    @Test("the socket's refusal and HTTP's both name the word, and neither is for trying again")
    func bothDoors() async {
        let socket = SendHarness()
        let id = socket.coordinator.send(Outgoing(channelID: socket.channelID, content: "what the heck"))
        #expect(socket.coordinator.handle(socket.error("FORBIDDEN_WORD", ref: id)))
        #expect(socket.pending.first?.reason == .forbiddenWord("heck"))
        #expect(socket.pending.first?.content == "what the heck")
        #expect(socket.pending.first?.delivery == .failed)
        #expect(socket.pending.first?.reason?.canRetry == false)

        let http = SendHarness()
        http.socketOpen = false
        http.httpBehaviour = { _ in
            throw APIError(
                status: 400, code: .forbiddenWord, message: "x",
                details: .object(["field": .string("content"), "word": .string("heck")]))
        }
        http.coordinator.send(Outgoing(channelID: http.channelID, content: "what the heck"))
        #expect(await eventually { http.pending.first?.reason == .forbiddenWord("heck") })
    }

    @Test("a reconnect does not send it again; a block's refusals are not for trying again either")
    func notRetried() {
        let h = SendHarness()
        let id = h.coordinator.send(Outgoing(channelID: h.channelID, content: "what the heck"))
        h.coordinator.handle(h.error("FORBIDDEN_WORD", ref: id))
        h.coordinator.connectionOpened()
        #expect(h.sentFrames.count == 1)
        #expect(!SendFailure.code(.personBlocked).canRetry && !SendFailure.code(.conversationUnavailable).canRetry)
        #expect(SendFailure.timeout.canRetry && SendFailure.code(.rateLimited).canRetry)
    }

    private func refused(_ content: String, attachments: [PurlayContract.Attachment] = []) async throws -> (
        ModelHarness, Uuid
    ) {
        let h = ModelHarness()
        await h.signedIn()
        await h.model.open(channelID)
        let engine = try #require(h.model.engine)
        let id = engine.send(Outgoing(channelID: channelID, content: content, attachments: attachments))
        h.last.handlers.message(
            """
            {"event":"ERROR","ts":\(epochMs),"refId":"\(id.value)","data":{"code":"FORBIDDEN_WORD","message":"x",\
            "details":{"field":"content","word":"heck"}}}
            """)
        #expect(await eventually { h.model.selectedPending.first?.delivery == .failed })
        return (h, id)
    }

    @Test("the message keeps its words until it is taken back to the box, with its files, to be changed")
    func takenBack() async throws {
        let file = PurlayContract.Attachment(
            fileName: "a.png", height: nil, id: idAt(9), kind: .image, mimeType: "image/png", sizeBytes: 3, width: nil)
        let (h, id) = try await refused("what the heck", attachments: [file])
        #expect(h.model.selectedPending.first?.content == "what the heck")
        #expect(h.model.selectedPending.first?.reason == .forbiddenWord("heck"))
        let before = h.model.handedBackCount
        h.model.editUnsent(id)
        #expect(h.model.selectedPending.isEmpty)
        #expect(h.model.handedBackCount == before + 1)
        #expect(h.model.uploads(channel: channelID, parent: nil).compactMap(\.attachment) == [file])
        #expect(h.model.takeHandedBack(channel: channelID, parent: nil) == "what the heck")
        #expect(h.model.takeHandedBack(channel: channelID, parent: nil) == nil)
        h.model.editUnsent(id)
        #expect(h.model.handedBackCount == before + 1)
    }

    @Test("a change of a message and a scheduled one are refused with the word, not as a lost connection")
    func elsewhere() async throws {
        let h = ModelHarness()
        h.server.edit {
            $0.clientInfo = FakeServer.clientInfo(scheduledMessages: true)
            $0.forbiddenWord = "heck"
        }
        await h.signedIn()
        await h.model.open(channelID)
        let me = try #require(h.model.me)
        let mine = BlockingTests.message(
            1_000, from: User(avatarUrl: nil, displayName: "Ada", id: me.user.id, username: "ada"), "hello")
        #expect(await !h.model.edit(mine, to: "what the heck"))
        #expect(h.model.notices.map(\.kind) == [.forbiddenWord("heck")])
        let later = Date(timeIntervalSince1970: Double(epochMs) / 1_000 + 3_600)
        await #expect(throws: SchedulingFailure.forbiddenWord("heck")) {
            try await h.model.scheduleDraft(
                id: Uuid(UUID()), text: "what the heck", channel: channelID, parent: nil, at: later)
        }
        h.server.edit { $0.scheduledError = (403, "PERSON_BLOCKED") }
        await #expect(throws: SchedulingFailure.personBlocked) {
            try await h.model.scheduleDraft(id: Uuid(UUID()), text: "hi", channel: channelID, parent: nil, at: later)
        }
        h.server.edit { $0.scheduledError = (403, "CONVERSATION_UNAVAILABLE") }
        await #expect(throws: SchedulingFailure.conversationUnavailable) {
            try await h.model.scheduleDraft(id: Uuid(UUID()), text: "hi", channel: channelID, parent: nil, at: later)
        }
    }
}
