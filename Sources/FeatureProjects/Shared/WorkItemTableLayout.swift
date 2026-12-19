import PurlayTokens
import SwiftUI

/// Width-adaptive column layout metrics shared between `WorkItemTableGroup`, `WorkItemTableHeader`, and `WorkItemRow`.
struct WorkItemTableLayout: Sendable {
    let availableWidth: CGFloat
    /// At an accessibility text size the columns cannot hold their words, so every width gets the stacked phone row.
    let isAccessibilitySize: Bool

    init(
        availableWidth: CGFloat,
        horizontalSizeClass: UserInterfaceSizeClass?,
        dynamicTypeSize: DynamicTypeSize = .large
    ) {
        isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        if availableWidth > 0 {
            self.availableWidth = availableWidth
        } else {
            #if os(macOS)
            self.availableWidth = 900
            #else
            self.availableWidth = horizontalSizeClass == .regular ? 900 : 390
            #endif
        }
    }

    var isCompact: Bool {
        availableWidth < 600
    }

    var isWideTable: Bool {
        !isCompact && !isAccessibilitySize
    }

    var statusColumnWidth: Double {
        availableWidth >= 900 ? Size.sizeListStatus : Size.sizeListStatusNarrow
    }

    var priorityColumnWidth: Double {
        availableWidth >= 900 ? Size.sizeListPrio : Size.sizeListPrioNarrow
    }

    var dueColumnWidth: Double {
        if availableWidth >= 900 { return Size.sizeListDue }
        if availableWidth >= 760 { return Size.sizeListDueNarrow }
        return Size.sizeListDueLaptop
    }

    /// The width a trailing column takes; the assignee's depends on whether its name fits beside the avatar.
    func width(of column: WorkItemColumn, showsAssigneeName: Bool) -> Double {
        switch column {
        case .assignee: showsAssigneeName ? Size.sizeListWho : Size.sizeListWhoNarrow
        case .start, .due: dueColumnWidth
        case .priority: priorityColumnWidth
        case .estimate: Size.sizeListEstimate
        }
    }

    /// The optional columns drawn after Status and whether the assignee shows a name, from the ones a person shows and
    /// the width the row has once the title keeps its minimum. Header and rows read the same answer, so they align.
    func fit(visible: Set<WorkItemColumn>, showsStatusColumn: Bool) -> WorkItemTableFit {
        let leading = WorkItemTableFit.leadingWidth(controlWidth: Self.completionControlWidth)
        let status = showsStatusColumn ? statusColumnWidth + WorkItemTableFit.columnSpacing : 0
        return WorkItemTableFit.fitting(
            visible: visible,
            rowWidth: Double(availableWidth),
            reservedWidth: leading + status,
            width: { column, showsName in width(of: column, showsAssigneeName: showsName) }
        )
    }

    /// The completion control's width before the key and title: a touch target on iOS, a pointer control on the Mac.
    static var completionControlWidth: Double {
        #if os(macOS)
        return Size.sizeControlS
        #else
        return Size.sizeControlTouch
        #endif
    }
}

/// Which trailing columns of a List row fit a width (IPD-01). The title keeps at least `titleMinimumWidth`; when the
/// columns a person shows do not fit, they give way in `yieldOrder`: Estimate, then Start, then the assignee's name
/// (the avatar stays), then Priority, then the assignee, then Due.
struct WorkItemTableFit: Equatable, Sendable {
    var columns: [WorkItemColumn]
    var showsAssigneeName: Bool

    /// The narrowest the title may get before a column gives way.
    static let titleMinimumWidth: Double = 200
    /// The space between columns (`HStack(spacing: Spacing.space3)` in the row and its head).
    static let columnSpacing: Double = Spacing.space3
    /// The width the key chip takes at least (`WorkItemRow`).
    static let keyMinimumWidth: Double = 70

    /// Row padding, the completion control, the key chip and the title's minimum.
    static func leadingWidth(controlWidth: Double) -> Double {
        Spacing.space4 * 2 + controlWidth + Spacing.space2 + keyMinimumWidth + Spacing.space2 + titleMinimumWidth
    }

    enum Step: CaseIterable {
        case dropEstimate, dropStart, hideAssigneeName, dropPriority, dropAssignee, dropDue
    }

    static func fitting(
        visible: Set<WorkItemColumn>,
        rowWidth: Double,
        reservedWidth: Double,
        width: (WorkItemColumn, Bool) -> Double
    ) -> WorkItemTableFit {
        var fit = WorkItemTableFit(
            columns: WorkItemColumn.standardOrder.filter { visible.contains($0) },
            showsAssigneeName: true
        )
        func needed() -> Double {
            reservedWidth
                + fit.columns.reduce(0) { sum, column in
                    sum + width(column, fit.showsAssigneeName) + columnSpacing
                }
        }
        for step in Step.allCases where needed() > rowWidth {
            switch step {
            case .dropEstimate: fit.columns.removeAll { $0 == .estimate }
            case .dropStart: fit.columns.removeAll { $0 == .start }
            case .hideAssigneeName: fit.showsAssigneeName = false
            case .dropPriority: fit.columns.removeAll { $0 == .priority }
            case .dropAssignee: fit.columns.removeAll { $0 == .assignee }
            case .dropDue: fit.columns.removeAll { $0 == .due }
            }
        }
        return fit
    }
}
