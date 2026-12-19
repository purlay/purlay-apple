import Foundation
import PurlayContract
import PurlayTokens
import Testing

@testable import FeatureProjects

@MainActor
@Suite("List layout, density, dates and Done lately")
struct ListLayoutTests {
    @Test("the density maps to the row heights of D-436 on a desk and a tablet")
    func densityOnDesk() {
        #expect(WorkItemRowMetrics.minHeight(density: .compact, isPhoneWidth: false) == 32)
        #expect(WorkItemRowMetrics.minHeight(density: .comfortable, isPhoneWidth: false) == 40)
        #expect(WorkItemRowMetrics.minHeight(density: .spacious, isPhoneWidth: false) == 48)
    }

    @Test("a phone's rows are 64 at every density")
    func densityOnPhone() {
        for density in ProjectsViewModel.CardDensity.allCases {
            #expect(WorkItemRowMetrics.minHeight(density: density, isPhoneWidth: true) == 64)
        }
    }

    @Test("comfortable is the default density of a List")
    func defaultDensity() {
        #expect(ProjectsViewModel().cardDensity == .comfortable)
    }

    @Test("a start day after the due day is refused, the same day and a missing day are fine")
    func startAndDueValidation() {
        #expect(WorkItemDateRange.isValid(startsOn: "2026-12-20", dueOn: "2026-12-19") == false)
        #expect(WorkItemDateRange.isValid(startsOn: "2026-12-19", dueOn: "2026-12-19"))
        #expect(WorkItemDateRange.isValid(startsOn: "2026-12-18", dueOn: "2026-12-19"))
        #expect(WorkItemDateRange.isValid(startsOn: nil, dueOn: "2026-12-19"))
        #expect(WorkItemDateRange.isValid(startsOn: "2026-12-20", dueOn: nil))
        #expect(WorkItemDateRange.isValid(startsOn: nil, dueOn: nil))
    }

    @Test("Done lately shows ten rows and counts the rest")
    func doneLatelyCap() {
        let few = DoneLatelyCap.split(Array(0..<4))
        #expect(few.shown.count == 4)
        #expect(few.more == 0)

        let exact = DoneLatelyCap.split(Array(0..<10))
        #expect(exact.shown.count == 10)
        #expect(exact.more == 0)

        let many = DoneLatelyCap.split(Array(0..<14))
        #expect(many.shown == Array(0..<10))
        #expect(many.more == 4)
    }

    @Test("the trailing columns follow the standard order and the Fields choice")
    func trailingColumnsOrder() {
        let wide = WorkItemTableLayout(availableWidth: 1_000, horizontalSizeClass: nil)
        let all: Set<WorkItemColumn> = [.assignee, .start, .due, .priority, .estimate]
        #expect(wide.trailingColumns(visible: all) == [.assignee, .start, .due, .priority, .estimate])
        #expect(
            wide.trailingColumns(visible: WorkItemColumn.defaultVisible) == [.assignee, .due, .priority, .estimate])
    }

    @Test("Priority and the optional columns leave a narrow table")
    func narrowTableDropsOptionalColumns() {
        let narrow = WorkItemTableLayout(availableWidth: 390, horizontalSizeClass: nil)
        let all: Set<WorkItemColumn> = [.assignee, .start, .due, .priority, .estimate]
        #expect(narrow.trailingColumns(visible: all) == [.assignee, .due])
    }

    @Test("each column's head sorts by its own key")
    func columnSortKeys() {
        #expect(WorkItemColumn.start.sortKey == .start)
        #expect(WorkItemColumn.due.sortKey == .due)
        #expect(WorkItemColumn.priority.sortKey == .priority)
        #expect(WorkItemColumn.estimate.sortKey == .estimate)
        #expect(WorkItemColumn.assignee.sortKey == .assignee)
    }

    @Test("Fields toggles a column and the default puts it back")
    func fieldsToggle() {
        let vm = ProjectsViewModel()
        #expect(vm.visibleColumns.contains(.start) == false)
        vm.toggleColumn(.start)
        #expect(vm.visibleColumns.contains(.start))
        vm.toggleColumn(.start)
        #expect(vm.visibleColumns.contains(.start) == false)
        vm.toggleColumn(.estimate)
        vm.resetColumns()
        #expect(vm.visibleColumns == WorkItemColumn.defaultVisible)
    }

    @Test("a head click on the view model cycles the sort")
    func viewModelHeadClick() {
        let vm = ProjectsViewModel()
        vm.tapSortHead(.title, extendingSort: false)
        #expect(vm.sortChain.choices == [WorkItemSortChoice(key: .title, direction: .ascending)])
        vm.tapSortHead(.title, extendingSort: false)
        vm.tapSortHead(.title, extendingSort: false)
        #expect(vm.sortChain.isManual)
    }
}
