import Foundation
import PurlayContract
import Testing

@testable import FeatureProjects

@MainActor
@Suite("List sorting")
struct ListSortingTests {
    private let alice = Uuid(UUID())
    private let bob = Uuid(UUID())
    private let statusTodo = Uuid(UUID())
    private let statusDoing = Uuid(UUID())

    private func makeItem(
        _ title: String,
        dueOn: String? = nil,
        startsOn: String? = nil,
        priority: WorkItemPriority = .none,
        estimate: Int? = nil,
        assigneeID: Uuid? = nil,
        statusID: Uuid? = nil,
        created: Date = Date(timeIntervalSince1970: 1_000),
        updated: Date = Date(timeIntervalSince1970: 1_000)
    ) -> WorkItem {
        WorkItem(
            assigneeId: assigneeID,
            body: "",
            bodyFormat: .markdown,
            commentCount: 0,
            completedAt: nil,
            createdAt: Timestamp(created),
            createdBy: alice,
            depth: 0,
            dueOn: dueOn,
            estimateMinutes: estimate,
            id: Uuid(UUID()),
            number: nil,
            parentId: nil,
            priority: priority,
            projectId: nil,
            rank: nil,
            remainingMinutes: nil,
            startsOn: startsOn,
            state: .`open`,
            statusId: statusID,
            title: title,
            typeId: nil,
            updatedAt: Timestamp(updated),
            updatedBy: alice
        )
    }

    private func titles(_ items: [WorkItem]) -> [String] {
        items.map(\.title)
    }

    private func chain(_ choices: [(WorkItemSortKey, WorkItemSortDirection)]) -> WorkItemSortChain {
        WorkItemSortChain(choices.map { WorkItemSortChoice(key: $0.0, direction: $0.1) })
    }

    @Test("manual order is the order given, untouched")
    func manualOrderKeepsInput() {
        let items = [makeItem("b", dueOn: "2026-02-01"), makeItem("a", dueOn: "2026-01-01")]
        #expect(titles(WorkItemSorter.sorted(items, by: WorkItemSortChain())) == ["b", "a"])
    }

    @Test("a due date sorts ascending and descending, and a missing date is last both ways")
    func missingDatesLastInBothDirections() {
        let items = [
            makeItem("none", dueOn: nil),
            makeItem("late", dueOn: "2026-03-01"),
            makeItem("early", dueOn: "2026-01-01"),
        ]
        let ascending = WorkItemSorter.sorted(items, by: chain([(.due, .ascending)]))
        let descending = WorkItemSorter.sorted(items, by: chain([(.due, .descending)]))
        #expect(titles(ascending) == ["early", "late", "none"])
        #expect(titles(descending) == ["late", "early", "none"])
    }

    @Test("an empty date string counts as missing")
    func emptyDateIsMissing() {
        let items = [makeItem("empty", startsOn: ""), makeItem("dated", startsOn: "2026-01-05")]
        #expect(titles(WorkItemSorter.sorted(items, by: chain([(.start, .ascending)]))) == ["dated", "empty"])
    }

    @Test("items tied on every key keep their manual order")
    func tiesKeepManualOrder() {
        let items = [
            makeItem("first", dueOn: "2026-01-01"),
            makeItem("second", dueOn: "2026-01-01"),
            makeItem("third", dueOn: "2026-01-01"),
        ]
        #expect(titles(WorkItemSorter.sorted(items, by: chain([(.due, .ascending)]))) == ["first", "second", "third"])
        #expect(titles(WorkItemSorter.sorted(items, by: chain([(.due, .descending)]))) == ["first", "second", "third"])
    }

    @Test("a later key breaks the ties of the one before it")
    func multiKeyTieBreak() {
        let items = [
            makeItem("low-z", dueOn: "2026-01-01", priority: .low),
            makeItem("urgent-b", dueOn: "2026-01-01", priority: .urgent),
            makeItem("urgent-a", dueOn: "2026-01-01", priority: .urgent),
            makeItem("later", dueOn: "2026-02-01", priority: .urgent),
        ]
        let sorted = WorkItemSorter.sorted(
            items,
            by: chain([(.due, .ascending), (.priority, .descending)])
        )
        #expect(titles(sorted) == ["urgent-b", "urgent-a", "low-z", "later"])
    }

    @Test("priority descending puts urgent first and no priority last")
    func priorityOrder() {
        let items = [
            makeItem("none", priority: .none),
            makeItem("low", priority: .low),
            makeItem("urgent", priority: .urgent),
            makeItem("high", priority: .high),
        ]
        let descending = WorkItemSorter.sorted(items, by: chain([(.priority, .descending)]))
        #expect(titles(descending) == ["urgent", "high", "low", "none"])
        let ascending = WorkItemSorter.sorted(items, by: chain([(.priority, .ascending)]))
        #expect(titles(ascending) == ["low", "high", "urgent", "none"])
    }

    @Test("title compares in the locale's standard order, ignoring case")
    func titleOrder() {
        let items = [makeItem("beta"), makeItem("Alpha"), makeItem("gamma")]
        #expect(titles(WorkItemSorter.sorted(items, by: chain([(.title, .ascending)]))) == ["Alpha", "beta", "gamma"])
    }

    @Test("status follows the project's order, an unknown status is last")
    func statusOrder() {
        let context = WorkItemSortContext(statusOrder: [statusTodo: 0, statusDoing: 1])
        let items = [
            makeItem("unknown", statusID: Uuid(UUID())),
            makeItem("doing", statusID: statusDoing),
            makeItem("todo", statusID: statusTodo),
        ]
        let sorted = WorkItemSorter.sorted(items, by: chain([(.status, .ascending)]), context: context)
        #expect(titles(sorted) == ["todo", "doing", "unknown"])
    }

    @Test("assignee sorts by name, nobody is last")
    func assigneeOrder() {
        let context = WorkItemSortContext(assigneeNames: [alice: "Alice", bob: "Bob"])
        let items = [
            makeItem("nobody"),
            makeItem("bob", assigneeID: bob),
            makeItem("alice", assigneeID: alice),
        ]
        let sorted = WorkItemSorter.sorted(items, by: chain([(.assignee, .ascending)]), context: context)
        #expect(titles(sorted) == ["alice", "bob", "nobody"])
    }

    @Test("estimate sorts by minutes, no estimate is last")
    func estimateOrder() {
        let items = [makeItem("none"), makeItem("long", estimate: 300), makeItem("short", estimate: 30)]
        #expect(
            titles(WorkItemSorter.sorted(items, by: chain([(.estimate, .ascending)]))) == ["short", "long", "none"])
    }

    @Test("created and last edited sort by their instants")
    func createdAndEditedOrder() {
        let items = [
            makeItem(
                "middle", created: Date(timeIntervalSince1970: 2_000), updated: Date(timeIntervalSince1970: 9_000)),
            makeItem(
                "oldest", created: Date(timeIntervalSince1970: 1_000), updated: Date(timeIntervalSince1970: 3_000)),
            makeItem(
                "newest", created: Date(timeIntervalSince1970: 3_000), updated: Date(timeIntervalSince1970: 1_000)),
        ]
        #expect(
            titles(WorkItemSorter.sorted(items, by: chain([(.created, .ascending)]))) == ["oldest", "middle", "newest"])
        #expect(
            titles(WorkItemSorter.sorted(items, by: chain([(.edited, .descending)]))) == ["middle", "oldest", "newest"])
    }

    @Test("sorting never removes an item")
    func sortingKeepsEveryItem() {
        let items = [makeItem("a", dueOn: "2026-01-01"), makeItem("b"), makeItem("c", priority: .high)]
        let sorted = WorkItemSorter.sorted(
            items, by: chain([(.due, .ascending), (.priority, .descending), (.title, .ascending)]))
        #expect(Set(sorted.map(\.id)) == Set(items.map(\.id)))
        #expect(sorted.count == items.count)
    }
}

@MainActor
@Suite("List sort heads and the Sort menu")
struct ListSortChainTests {
    @Test("a plain click cycles ascending, descending, then Manual order")
    func clickCycles() {
        var chain = WorkItemSortChain()
        chain = chain.clicked(.due)
        #expect(chain.choices == [WorkItemSortChoice(key: .due, direction: .ascending)])
        chain = chain.clicked(.due)
        #expect(chain.choices == [WorkItemSortChoice(key: .due, direction: .descending)])
        chain = chain.clicked(.due)
        #expect(chain.isManual)
    }

    @Test("a plain click on another head replaces the sort with that key")
    func clickOnAnotherHeadReplaces() {
        let chain = WorkItemSortChain([
            WorkItemSortChoice(key: .due, direction: .ascending),
            WorkItemSortChoice(key: .priority, direction: .descending),
        ])
        #expect(chain.clicked(.title).choices == [WorkItemSortChoice(key: .title, direction: .ascending)])
    }

    @Test("Shift-click adds keys at the end and refuses a fourth")
    func shiftClickAddsUpToThree() {
        var chain = WorkItemSortChain()
        chain = chain.shiftClicked(.due)
        chain = chain.shiftClicked(.priority)
        chain = chain.shiftClicked(.title)
        #expect(chain.choices.map(\.key) == [.due, .priority, .title])
        #expect(chain.canAddKey == false)

        let refused = chain.shiftClicked(.estimate)
        #expect(refused == chain)
    }

    @Test("Shift-click on a key already in the sort turns it, then takes it out")
    func shiftClickTurnsThenRemoves() {
        let start = WorkItemSortChain([WorkItemSortChoice(key: .due, direction: .ascending)])
        let turned = start.shiftClicked(.due)
        #expect(turned.choices == [WorkItemSortChoice(key: .due, direction: .descending)])
        #expect(turned.shiftClicked(.due).isManual)
    }

    @Test("the Sort menu sets a direction, removes a key, and keeps the others in order")
    func menuSetsAndRemoves() {
        let chain = WorkItemSortChain([
            WorkItemSortChoice(key: .due, direction: .ascending),
            WorkItemSortChoice(key: .priority, direction: .descending),
        ])
        let flipped = chain.setting(.due, direction: .descending)
        #expect(flipped.choices.map(\.key) == [.due, .priority])
        #expect(flipped.choice(for: .due)?.direction == .descending)

        let removed = chain.setting(.due, direction: nil)
        #expect(removed.choices.map(\.key) == [.priority])
        #expect(removed.position(of: .priority) == 1)
    }

    @Test("the Sort menu cannot add a fourth key")
    func menuRefusesFourth() {
        let full = WorkItemSortChain([
            WorkItemSortChoice(key: .due, direction: .ascending),
            WorkItemSortChoice(key: .priority, direction: .ascending),
            WorkItemSortChoice(key: .title, direction: .ascending),
        ])
        #expect(full.setting(.estimate, direction: .ascending) == full)
    }

    @Test("a chain holds at most three keys however it is built")
    func initialiserCaps() {
        let chain = WorkItemSortChain([
            WorkItemSortChoice(key: .due, direction: .ascending),
            WorkItemSortChoice(key: .priority, direction: .ascending),
            WorkItemSortChoice(key: .title, direction: .ascending),
            WorkItemSortChoice(key: .estimate, direction: .ascending),
        ])
        #expect(chain.choices.count == WorkItemSortChain.maximumKeys)
    }
}
