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
        let wide = WorkItemTableLayout(availableWidth: 1_200, horizontalSizeClass: nil)
        let all: Set<WorkItemColumn> = [.assignee, .start, .due, .priority, .estimate]
        #expect(
            wide.fit(visible: all, showsStatusColumn: true).columns == [.assignee, .start, .due, .priority, .estimate])
        #expect(
            wide.fit(visible: WorkItemColumn.defaultVisible, showsStatusColumn: true).columns
                == [.assignee, .due, .priority, .estimate])
        #expect(wide.fit(visible: all, showsStatusColumn: true).showsAssigneeName)
    }

    @Test("columns give way in order: Estimate, Start, the assignee's name, Priority, the assignee, Due")
    func columnsYieldInOrder() {
        let all: Set<WorkItemColumn> = [.assignee, .start, .due, .priority, .estimate]
        let width: (WorkItemColumn, Bool) -> Double = { column, showsName in
            column == .assignee && !showsName ? 40 : 100
        }
        func fit(_ rowWidth: Double) -> WorkItemTableFit {
            WorkItemTableFit.fitting(visible: all, rowWidth: rowWidth, reservedWidth: 300, width: width)
        }
        let spacing = WorkItemTableFit.columnSpacing
        // Everything: 300 + 5 × (100 + spacing).
        let everything = 300 + 5 * (100 + spacing)
        #expect(fit(everything).columns == [.assignee, .start, .due, .priority, .estimate])
        #expect(fit(everything - 1).columns == [.assignee, .start, .due, .priority])
        #expect(fit(300 + 4 * (100 + spacing) - 1).columns == [.assignee, .due, .priority])
        let nameless = fit(300 + 3 * (100 + spacing) - 1)
        #expect(nameless.columns == [.assignee, .due, .priority])
        #expect(nameless.showsAssigneeName == false)
        #expect(fit(300 + (40 + spacing) + 2 * (100 + spacing) - 1).columns == [.assignee, .due])
        #expect(fit(300 + (40 + spacing) + (100 + spacing) - 1).columns == [.due])
        #expect(fit(300).columns.isEmpty)
    }

    @Test("the title keeps at least 200 points at every width a tablet's List has (IPD-01)")
    func titleKeepsItsRoom() {
        let all: Set<WorkItemColumn> = [.assignee, .start, .due, .priority, .estimate]
        let control = WorkItemTableLayout.completionControlWidth
        for width in stride(from: 600.0, through: 1_400.0, by: 10) {
            let layout = WorkItemTableLayout(availableWidth: width, horizontalSizeClass: nil)
            for showsStatus in [true, false] {
                let fit = layout.fit(visible: all, showsStatusColumn: showsStatus)
                let status = showsStatus ? layout.statusColumnWidth + WorkItemTableFit.columnSpacing : 0
                let columns = fit.columns.reduce(0.0) { sum, column in
                    sum + layout.width(of: column, showsAssigneeName: fit.showsAssigneeName)
                        + WorkItemTableFit.columnSpacing
                }
                let leading = WorkItemTableFit.leadingWidth(controlWidth: control)
                let titleWidth = width - (leading - WorkItemTableFit.titleMinimumWidth) - status - columns
                #expect(titleWidth >= WorkItemTableFit.titleMinimumWidth, "width \(width)")
            }
        }
    }

    @Test("a tablet in portrait keeps Due and Priority and drops the assignee's name before them")
    func portraitTabletKeepsDue() {
        let layout = WorkItemTableLayout(availableWidth: 772, horizontalSizeClass: .regular)
        let fit = layout.fit(visible: WorkItemColumn.defaultVisible, showsStatusColumn: true)
        #expect(fit.columns.contains(.due))
        #expect(fit.columns.contains(.estimate) == false)
    }

    @Test("an accessibility text size gives every width the stacked row")
    func accessibilitySizeStacksTheRow() {
        let wide = WorkItemTableLayout(
            availableWidth: 1_200, horizontalSizeClass: .regular, dynamicTypeSize: .accessibility2)
        #expect(wide.isWideTable == false)
        let regular = WorkItemTableLayout(
            availableWidth: 1_200, horizontalSizeClass: .regular, dynamicTypeSize: .xLarge)
        #expect(regular.isWideTable)
    }

    @Test("a due day is written as a card writes it, without slipping a day")
    func dueDayFormat() {
        let english = Locale(identifier: "en_US")
        #expect(WorkItemCardFormat.day("2026-12-23", locale: english) == "Dec 23")
        #expect(WorkItemCardFormat.day("2026-12-23", locale: Locale(identifier: "tr_TR")) == "23 Ara")
    }

    @Test("the Overview says it is loading until its first answer, never No Projects Yet")
    func overviewLoadingBeforeFirstLoad() {
        #expect(ProjectsOverviewLoad.showsLoading(status: .idle, hasRows: false))
        #expect(ProjectsOverviewLoad.showsLoading(status: .loading, hasRows: false))
        #expect(ProjectsOverviewLoad.showsLoading(status: .loaded, hasRows: false) == false)
        #expect(ProjectsOverviewLoad.showsLoading(status: .failed, hasRows: false) == false)
        #expect(ProjectsOverviewLoad.showsLoading(status: .loading, hasRows: true) == false)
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
