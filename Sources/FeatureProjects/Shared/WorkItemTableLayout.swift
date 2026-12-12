import PurlayTokens
import SwiftUI

/// Width-adaptive column layout metrics shared between `WorkItemTableGroup`, `WorkItemTableHeader`, and `WorkItemRow`.
struct WorkItemTableLayout: Sendable {
    let availableWidth: CGFloat

    init(availableWidth: CGFloat, horizontalSizeClass: UserInterfaceSizeClass?) {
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
        !isCompact
    }

    var showsPriorityColumn: Bool {
        availableWidth >= 760
    }

    var showsAssigneeName: Bool {
        availableWidth >= 760
    }

    var statusColumnWidth: Double {
        availableWidth >= 900 ? Size.sizeListStatus : Size.sizeListStatusNarrow
    }

    var priorityColumnWidth: Double {
        availableWidth >= 900 ? Size.sizeListPrio : Size.sizeListPrioNarrow
    }

    var assigneeColumnWidth: Double {
        availableWidth < 760 ? Size.sizeListWhoNarrow : Size.sizeListWho
    }

    var dueColumnWidth: Double {
        if availableWidth >= 900 { return Size.sizeListDue }
        if availableWidth >= 760 { return Size.sizeListDueNarrow }
        return Size.sizeListDueLaptop
    }
}
