import Foundation
import PurlayContract
import Testing

@testable import PurlayKit

@Suite("My Work: sections and their order, as the web draws them (D-386)")
struct MyWorkGroupingTests {
    private let now = Timestamp(.now)

    private func item(_ title: String, due: String? = nil, rank: String? = "a0", id: Int) -> WorkItem {
        WorkItem(
            assigneeId: nil, body: "", bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: now,
            createdBy: nil, depth: 0, dueOn: due, estimateMinutes: nil, id: idAt(id), number: id, parentId: nil,
            priority: .none, projectId: nil, rank: rank, remainingMinutes: nil, startsOn: nil, state: .open,
            statusId: nil, title: title, typeId: nil, updatedAt: now, updatedBy: nil)
    }

    private func placed(_ section: MyWorkSectionKey, rank: String) -> MyWorkPlacement {
        MyWorkPlacement(rank: rank, section: section, updatedAt: now)
    }

    @Test("an item is in the section it is placed in, and in To plan without a placement")
    func sectionsFollowPlacements() {
        let unplaced = item("Unplaced", id: 1)
        let today = item("Today", id: 2)
        let nextWeek = item("Next week", id: 3)
        let later = item("Later", id: 4)
        let grouped = MyWorkGrouping.group(
            [unplaced, today, nextWeek, later],
            placements: [
                today.id.value: placed(.today, rank: "a0"),
                nextWeek.id.value: placed(.nextWeek, rank: "a0"),
                later.id.value: placed(.later, rank: "a0"),
            ])
        #expect(grouped[.toPlan]?.map(\.id) == [unplaced.id])
        #expect(grouped[.today]?.map(\.id) == [today.id])
        #expect(grouped[.nextWeek]?.map(\.id) == [nextWeek.id])
        #expect(grouped[.later]?.map(\.id) == [later.id])
    }

    @Test("To plan is in due order, the overdue first and the undated last, whatever the items' ranks")
    func toPlanIsInDueOrder() {
        let undated = item("Undated", rank: "a0", id: 1)
        let dueLater = item("Due Dec 28", due: "2026-12-28", rank: "a1", id: 2)
        let overdue = item("Overdue", due: "2026-12-17", rank: "a2", id: 3)
        let dueSoon = item("Due Dec 21", due: "2026-12-21", rank: "a3", id: 4)
        let grouped = MyWorkGrouping.group([undated, dueLater, overdue, dueSoon], placements: [:])
        #expect(grouped[.toPlan]?.map(\.id) == [overdue.id, dueSoon.id, dueLater.id, undated.id])
    }

    @Test("a placed overdue item stays in its section: Overdue is a mark on the due date, never a section")
    func overdueStaysPlaced() {
        let overdue = item("Overdue", due: "2026-12-01", id: 1)
        let grouped = MyWorkGrouping.group([overdue], placements: [overdue.id.value: placed(.later, rank: "a0")])
        #expect(grouped[.later]?.map(\.id) == [overdue.id])
        #expect(grouped[.toPlan]?.isEmpty == true)
    }

    @Test("a placed section is in rank order byte by byte, then by id, whatever the due dates")
    func placedSectionsAreInRankOrder() {
        let upper = item("Upper", due: "2026-12-01", id: 1)
        let lower = item("Lower", due: "2026-11-01", id: 2)
        let tieFirst = item("Tie first", id: 3)
        let tieSecond = item("Tie second", id: 4)
        let grouped = MyWorkGrouping.group(
            [tieSecond, lower, upper, tieFirst],
            placements: [
                // "Z" sorts before "a" in bytes, as the server's COLLATE "C" does.
                upper.id.value: placed(.today, rank: "Z0"),
                lower.id.value: placed(.today, rank: "a0"),
                tieFirst.id.value: placed(.today, rank: "b0"),
                tieSecond.id.value: placed(.today, rank: "b0"),
            ])
        #expect(grouped[.today]?.map(\.id) == [upper.id, lower.id, tieFirst.id, tieSecond.id])
    }
}
