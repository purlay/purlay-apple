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

    @Test("three moves made while the first is in flight (an arrow key held) are all taken, in order")
    func threeMovesInFlightTaken() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.003Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let gate = Gate()
        h.server.edit { $0.workItemPatchGate = gate }
        let read = try #require(h.model.findCachedWorkItem(id: it.id))
        var moves: [Task<WorkItem?, Never>] = []
        for (offset, day) in ["2026-12-21", "2026-12-22", "2026-12-23"].enumerated() {
            let copy = try #require(h.model.findCachedWorkItem(id: it.id))
            moves.append(
                Task { await h.model.updateWorkItem(copy, dueOn: .some(day), expectedUpdatedAt: read.updatedAt) })
            try await Task.sleep(for: .milliseconds(20 + offset))
        }
        await gate.open()
        h.server.edit { $0.workItemPatchGate = nil }
        for move in moves { #expect(await move.value != nil) }
        #expect(h.model.findCachedWorkItem(id: it.id)?.dueOn == "2026-12-23")
    }

    @Test("a move asking for what the first move left, made while a second is in flight, is taken")
    func moveAfterFirstLandedTaken() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.004Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let read = try #require(h.model.findCachedWorkItem(id: it.id))
        let first = try #require(
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-21"), expectedUpdatedAt: read.updatedAt))
        let gate = Gate()
        h.server.edit { $0.workItemPatchGate = gate }
        let second = Task {
            await h.model.updateWorkItem(first, dueOn: .some("2026-12-22"), expectedUpdatedAt: first.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(20))
        let third = Task {
            await h.model.updateWorkItem(first, dueOn: .some("2026-12-23"), expectedUpdatedAt: first.updatedAt)
        }
        try await Task.sleep(for: .milliseconds(20))
        await gate.open()
        h.server.edit { $0.workItemPatchGate = nil }
        #expect(await second.value != nil)
        #expect(await third.value != nil)
    }

    @Test(
        "a move refused because somebody else changed the item says so, reads the item again, and the next move is taken"
    )
    func somebodyElseFirst() async throws {
        let it = item(updatedAt: "2026-12-18T09:30:41.005Z")
        let h = ModelHarness()
        h.server.edit { $0.workItems = [it] }
        await h.signedIn()
        await h.model.openProjects(section: .myWork)
        let read = try #require(h.model.findCachedWorkItem(id: it.id))
        let theirs = Timestamp("2026-12-18T10:00:00.007Z")
        h.server.edit { state in
            if let at = state.workItems.firstIndex(where: { $0.id == it.id }) {
                state.workItems[at].title = "Renamed elsewhere"
                state.workItems[at].updatedAt = theirs ?? state.workItems[at].updatedAt
            }
        }
        #expect(
            await h.model.updateWorkItem(read, dueOn: .some("2026-12-21"), expectedUpdatedAt: read.updatedAt) == nil)
        #expect(h.model.notices.map(\.kind).contains(.workItemChangedElsewhere))
        let latest = try #require(h.model.findCachedWorkItem(id: it.id))
        #expect(latest.title == "Renamed elsewhere")
        #expect(latest.dueOn == "2026-12-20")
        #expect(
            await h.model.updateWorkItem(latest, dueOn: .some("2026-12-21"), expectedUpdatedAt: latest.updatedAt) != nil
        )
    }
}
