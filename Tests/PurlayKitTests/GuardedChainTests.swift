import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

/// QA: gaps in the chain of guarded `updateWorkItem` writes (AppModel+Projects.swift:436-503).
@MainActor
@Suite("guarded write chain")
struct GuardedChainTests {
    private func item(updatedAt: String) -> WorkItem {
        FakeServer.decoded(
            WorkItem.self,
            """
            {"id":"\(idAt(42_951).value)","projectId":null,\
            "typeId":null,"statusId":null,"parentId":null,"number":1,"title":"Item","body":"",\
            "bodyFormat":"markdown","state":"open","priority":"none","assigneeId":"\(FakeServer.userID)",\
            "startsOn":null,"dueOn":"2026-12-20","estimateMinutes":null,"remainingMinutes":null,"rank":"a1","depth":0,\
            "commentCount":0,"completedAt":null,\
            "createdBy":"\(FakeServer.userID)","updatedBy":"\(FakeServer.userID)",\
            "createdAt":"2026-12-10T12:00:00.000Z","updatedAt":"\(updatedAt)"}
            """)
    }

    @Test("a refusal in the middle of the chain (not WORK_ITEM_CHANGED) does not make the next move a false conflict")
    func refusalMidChainKeepsGuard() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.010Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let read = try #require(h.model.findCachedWorkItem(id: it.id))
        // Move 1 lands; the server now holds a later instant.
        #expect(
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-21"), expectedUpdatedAt: read.updatedAt) != nil)
        // Move 2 (the caller's stale instant) is refused for another reason, e.g. a full hard column.
        let gate = Gate()
        h.server.edit {
            $0.workItemPatchHeld = (gate, 422, #"{"error":{"code":"VALIDATION_FAILED","message":"x"}}"#)
        }
        let second = Task {
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-22"), expectedUpdatedAt: read.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(30))
        // Move 3, queued behind move 2, asks for the same stale instant.
        let third = Task {
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-23"), expectedUpdatedAt: read.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(30))
        await gate.open()
        #expect(await second.value == nil)
        #expect(await third.value != nil)
        #expect(!h.model.notices.map(\.kind).contains(.workItemChangedElsewhere))
    }

    @Test("WORK_ITEM_CHANGED whose read-again fails does not leave the refused change on screen")
    func changedRefusalWithFailedReread() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.011Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let read = try #require(h.model.findCachedWorkItem(id: it.id))
        // The PATCH is refused as changed elsewhere and the GET that follows fails (offline, 404, 5xx).
        h.server.edit {
            $0.workItemRefusal = (409, #"{"error":{"code":"WORK_ITEM_CHANGED","message":"x"}}"#)
            $0.workItems = []
        }
        #expect(
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-21"), expectedUpdatedAt: read.updatedAt) == nil)
        #expect(h.model.findCachedWorkItem(id: it.id)?.dueOn != "2026-12-21")
    }

    @Test("one conflict with a queued move behind it is said once")
    func conflictWithQueuedMoveSaidOnce() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.012Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let read = try #require(h.model.findCachedWorkItem(id: it.id))
        // Somebody else changes the item first.
        h.server.edit { state in
            state.workItems[0].updatedAt = Timestamp("2026-12-18T10:00:00.007Z") ?? state.workItems[0].updatedAt
        }
        let gate = Gate()
        h.server.edit { $0.workItemPatchGate = gate }
        let first = Task {
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-21"), expectedUpdatedAt: read.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(30))
        let second = Task {
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-22"), expectedUpdatedAt: read.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(30))
        await gate.open()
        _ = await first.value
        _ = await second.value
        #expect(h.model.notices.filter { $0.kind == .workItemChangedElsewhere }.count == 1)
    }
}
