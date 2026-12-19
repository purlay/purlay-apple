import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

/// What `WorkItemDayMover.send` does (FeatureProjects/Shared/WorkItemDayMover.swift:89-93), against the server's rule.
@MainActor
@Suite("guarded day moves on the wire")
struct DayMoveWireTests {
    private func item(updatedAt: String) -> WorkItem {
        FakeServer.decoded(
            WorkItem.self,
            """
            {"id":"\(idAt(42_950).value)","projectId":null,\
            "typeId":null,"statusId":null,"parentId":null,"number":1,"title":"Item","body":"",\
            "bodyFormat":"markdown","state":"open","priority":"none","assigneeId":"\(FakeServer.userID)",\
            "startsOn":null,"dueOn":"2026-12-20","estimateMinutes":null,"remainingMinutes":null,"rank":"a1","depth":0,\
            "commentCount":0,"completedAt":null,\
            "createdBy":"\(FakeServer.userID)","updatedBy":"\(FakeServer.userID)",\
            "createdAt":"2026-12-10T12:00:00.000Z","updatedAt":"\(updatedAt)"}
            """)
    }

    @Test("one move of an item nobody else touched is taken, whatever millisecond it was last saved at")
    func singleMoveTaken() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.002Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let current = try #require(h.model.findCachedWorkItem(id: it.id))
        #expect(
            await h.model.updateWorkItem(current, dueOn: .some("2026-12-21"), expectedUpdatedAt: current.updatedAt)
                != nil)
        #expect(!h.model.notices.map(\.kind).contains(.projectFailed))
    }

    @Test("a second move made while the first is in flight (key repeat, Move a day later twice) is taken too")
    func overlappingMovesTaken() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.000Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let gate = Gate()
        h.server.edit { $0.workItemPatchGate = gate }
        let first = try #require(h.model.findCachedWorkItem(id: it.id))
        let firstMove = Task {
            await h.model.updateWorkItem(first, dueOn: .some("2026-12-21"), expectedUpdatedAt: first.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(50))
        // The mover reads the optimistic copy: the new day, the old updatedAt.
        let second = try #require(h.model.findCachedWorkItem(id: it.id))
        #expect(second.dueOn == "2026-12-21")
        try await Task.sleep(for: .milliseconds(5))
        await gate.open()
        #expect(await firstMove.value != nil)
        h.server.edit { $0.workItemPatchGate = nil }
        #expect(
            await h.model.updateWorkItem(second, dueOn: .some("2026-12-22"), expectedUpdatedAt: second.updatedAt)
                != nil)
    }
}
