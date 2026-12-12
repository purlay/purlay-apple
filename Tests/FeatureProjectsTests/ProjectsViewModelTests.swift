import Foundation
import PurlayContract
import PurlayKit
import PurlayWords
import Testing

@testable import FeatureProjects

@MainActor
@Suite("FeatureProjects")
struct ProjectsViewModelTests {
    private let userAlice = Uuid(UUID())
    private let userBob = Uuid(UUID())
    private let projectAlphaID = Uuid(UUID())
    private let todayKey = "2026-12-12"

    private func makeProject(id: Uuid, key: String, name: String) -> Project {
        let now = Timestamp(.now)
        return Project(
            archivedAt: nil,
            createdAt: now,
            createdBy: userAlice,
            description: "",
            dueOn: nil,
            id: id,
            key: key,
            leadId: userAlice,
            name: name,
            startsOn: nil,
            templateName: nil,
            updatedAt: now
        )
    }

    private func makeWorkItem(
        number: Int? = 1,
        title: String,
        body: String = "",
        projectID: Uuid? = nil,
        state: WorkItemState = .`open`,
        priority: WorkItemPriority = .none,
        assigneeID: Uuid? = nil,
        dueOn: String? = nil,
        rank: String? = "a0"
    ) -> WorkItem {
        let now = Timestamp(.now)
        return WorkItem(
            assigneeId: assigneeID,
            body: body,
            bodyFormat: .markdown,
            commentCount: 0,
            completedAt: state == .done ? now : nil,
            createdAt: now,
            createdBy: userAlice,
            depth: 0,
            dueOn: dueOn,
            estimateMinutes: nil,
            id: Uuid(UUID()),
            number: number,
            parentId: nil,
            priority: priority,
            projectId: projectID,
            rank: rank,
            remainingMinutes: nil,
            startsOn: nil,
            state: state,
            statusId: nil,
            title: title,
            typeId: nil,
            updatedAt: now,
            updatedBy: userAlice
        )
    }

    @Test("module descriptor identifies projects module and produces fallback root")
    func descriptor() {
        let feature = ProjectsFeature()
        #expect(feature.id == .projects)
        #expect(feature.systemImage == "folder.badge.gearshape")
        #expect(feature.title == ProjectsWords.projects)
        _ = feature.makeRoot()
    }

    @Test("formattedKey builds uppercase KEY-number and returns nil when missing fields")
    func keyFormatting() {
        let vm = ProjectsViewModel()
        let project = makeProject(id: projectAlphaID, key: "prj", name: "Alpha")
        let withKey = makeWorkItem(number: 12, title: "Ship feature", projectID: projectAlphaID)
        let noProject = makeWorkItem(number: 5, title: "Triage", projectID: nil)
        let noNumber = makeWorkItem(number: nil, title: "Draft", projectID: projectAlphaID)

        #expect(vm.formattedKey(for: withKey, projects: [project]) == "PRJ-12")
        #expect(vm.formattedKey(for: noProject, projects: [project]) == nil)
        #expect(vm.formattedKey(for: noNumber, projects: [project]) == nil)
    }

    @Test("overdue detection ignores completed items and respects today key")
    func overdueDetection() {
        let vm = ProjectsViewModel()
        let overdueOpen = makeWorkItem(title: "Late open", state: .`open`, dueOn: "2026-12-10")
        let overdueDone = makeWorkItem(title: "Late done", state: .done, dueOn: "2026-12-10")
        let dueToday = makeWorkItem(title: "Today", state: .`open`, dueOn: todayKey)
        let upcoming = makeWorkItem(title: "Future", state: .`open`, dueOn: "2026-12-20")
        let noDue = makeWorkItem(title: "No due", state: .`open`, dueOn: nil)

        #expect(vm.isOverdue(overdueOpen, todayKey: todayKey))
        #expect(!vm.isOverdue(overdueDone, todayKey: todayKey))
        #expect(!vm.isOverdue(dueToday, todayKey: todayKey))
        #expect(!vm.isOverdue(upcoming, todayKey: todayKey))
        #expect(!vm.isOverdue(noDue, todayKey: todayKey))

        #expect(vm.dueUrgency(for: overdueOpen, todayKey: todayKey) == .overdue)
        #expect(vm.dueUrgency(for: overdueDone, todayKey: todayKey) == .none)
        #expect(vm.dueUrgency(for: dueToday, todayKey: todayKey) == .today)
        #expect(vm.dueUrgency(for: upcoming, todayKey: todayKey) == .upcoming)
        #expect(vm.dueUrgency(for: noDue, todayKey: todayKey) == .none)
    }

    @Test("filtering supports mineOnly, overdueOnly, hideCompleted, priority, and localizedStandardContains search")
    func filtering() {
        let vm = ProjectsViewModel()
        let project = makeProject(id: projectAlphaID, key: "PRJ", name: "Alpha")

        let aliceOverdueUrgent = makeWorkItem(
            number: 1,
            title: "Fix Istanbul café sync",
            body: "Regression in cache",
            projectID: projectAlphaID,
            state: .`open`,
            priority: .urgent,
            assigneeID: userAlice,
            dueOn: "2026-12-01"
        )
        let bobOpenHigh = makeWorkItem(
            number: 2,
            title: "Design onboarding",
            body: "Review spacing tokens",
            projectID: projectAlphaID,
            state: .`open`,
            priority: .high,
            assigneeID: userBob,
            dueOn: "2026-12-25"
        )
        let aliceDoneLow = makeWorkItem(
            number: 3,
            title: "Archive old logs",
            projectID: projectAlphaID,
            state: .done,
            priority: .low,
            assigneeID: userAlice,
            dueOn: "2026-12-02"
        )

        let items = [aliceOverdueUrgent, bobOpenHigh, aliceDoneLow]

        vm.mineOnly = true
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                aliceOverdueUrgent.id,
                aliceDoneLow.id,
            ])
        #expect(vm.filteredItems(items, projects: [project], currentUserID: nil, todayKey: todayKey).isEmpty)

        vm.hideCompleted = true
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                aliceOverdueUrgent.id
            ])

        vm.resetFilters()
        vm.overdueOnly = true
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                aliceOverdueUrgent.id
            ])

        vm.resetFilters()
        vm.selectedPriority = .high
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                bobOpenHigh.id
            ])

        vm.resetFilters()
        vm.searchText = "CAFE"
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                aliceOverdueUrgent.id
            ])

        vm.searchText = "prj-2"
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                bobOpenHigh.id
            ])

        vm.searchText = "spacing"
        #expect(
            vm.filteredItems(items, projects: [project], currentUserID: userAlice, todayKey: todayKey).map(\.id) == [
                bobOpenHigh.id
            ])
        #expect(vm.hasActiveFilters)

        vm.resetFilters()
        #expect(!vm.hasActiveFilters)
    }

    @Test("MyWorkBucket grouping places items into their buckets and sorts by rank")
    func myWorkBucketGrouping() {
        let vm = ProjectsViewModel()
        let toPlanItem = makeWorkItem(title: "Unplaced", rank: "a1")
        let todayLaterRank = makeWorkItem(title: "Today B", rank: "a0")
        let todayEarlierRank = makeWorkItem(title: "Today A", rank: "a0")
        let nextWeekItem = makeWorkItem(title: "Next week")
        let laterItem = makeWorkItem(title: "Later")

        let now = Timestamp(.now)
        let placements: [String: MyWorkPlacement] = [
            todayLaterRank.id.value: MyWorkPlacement(rank: "b0", section: .today, updatedAt: now),
            todayEarlierRank.id.value: MyWorkPlacement(rank: "a0", section: .today, updatedAt: now),
            nextWeekItem.id.value: MyWorkPlacement(rank: "a0", section: .nextWeek, updatedAt: now),
            laterItem.id.value: MyWorkPlacement(rank: "a0", section: .later, updatedAt: now),
        ]

        let grouped = vm.groupMyWorkItems(
            [toPlanItem, todayLaterRank, todayEarlierRank, nextWeekItem, laterItem],
            placements: placements
        )

        #expect(grouped[.toPlan]?.map(\.id) == [toPlanItem.id])
        #expect(grouped[.today]?.map(\.id) == [todayEarlierRank.id, todayLaterRank.id])
        #expect(grouped[.nextWeek]?.map(\.id) == [nextWeekItem.id])
        #expect(grouped[.later]?.map(\.id) == [laterItem.id])
    }

    @Test("multi-select helpers toggle, bulk select, extract, and clear")
    func multiSelect() {
        let vm = ProjectsViewModel()
        let first = makeWorkItem(title: "First")
        let second = makeWorkItem(title: "Second")
        let third = makeWorkItem(title: "Third")

        vm.selectItems([first.id, second.id])
        #expect(vm.isSelecting)
        #expect(vm.selectedItemIDs == Set([first.id, second.id]))

        vm.toggleSelection(for: second.id)
        vm.toggleSelection(for: third.id)
        #expect(vm.selectedItems(from: [first, second, third]).map(\.id) == [first.id, third.id])

        vm.clearSelection()
        #expect(!vm.isSelecting)
        #expect(vm.selectedItemIDs.isEmpty)
    }

    @Test("group collapse toggles per group key cleanly")
    func groupCollapse() {
        let vm = ProjectsViewModel()
        let groupA = "project.alpha.todo"
        let groupB = "project.alpha.done"

        #expect(!vm.isGroupCollapsed(groupA))
        #expect(!vm.isGroupCollapsed(groupB))

        vm.toggleGroupCollapsed(groupA)
        #expect(vm.isGroupCollapsed(groupA))
        #expect(!vm.isGroupCollapsed(groupB))

        vm.toggleGroupCollapsed(groupA)
        #expect(!vm.isGroupCollapsed(groupA))
    }

    @Test("shortName abbreviates last name and falls back to username when display name is blank")
    func shortNameFormatting() {
        let vm = ProjectsViewModel()
        let full = User(avatarUrl: nil, displayName: "Ada Lovelace", id: userAlice, username: "ada")
        let single = User(avatarUrl: nil, displayName: "Cher", id: userBob, username: "cher")
        let blank = User(avatarUrl: nil, displayName: "   ", id: userAlice, username: "handle")

        #expect(vm.shortName(for: full) == "Ada L.")
        #expect(vm.shortName(for: single) == "Cher")
        #expect(vm.shortName(for: blank) == "handle")
    }

    @Test("WorkItemCreationContext preserves project and status defaults")
    func creationContextDefaults() {
        let statusID = Uuid(UUID())
        let context = WorkItemCreationContext(projectID: projectAlphaID, statusID: statusID)
        #expect(context.projectID == projectAlphaID)
        #expect(context.statusID == statusID)
    }
}
