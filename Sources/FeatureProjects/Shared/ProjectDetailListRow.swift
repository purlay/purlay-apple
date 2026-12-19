import PurlayContract
import PurlayKit
import PurlayWords
import SwiftUI

/// One row of a List (a project's, or No project's): the work item row with the List's columns, its selection and the
/// hold that chooses it on a phone. The context menu is attached by the screen (`workItemActions`), since it differs
/// between a project, No project and My work.
struct ProjectDetailListRow: View {
    let item: WorkItem
    let itemKey: String?
    let status: ProjectStatus?
    let allStatuses: [ProjectStatus]
    let assignee: User?
    let assigneeShortName: String?
    let blockedBy: BlockedBy?
    let todayKey: String
    let density: ProjectsViewModel.CardDensity
    var availableWidth: CGFloat = 900
    var showsStatusColumn: Bool = true
    var visibleColumns: Set<WorkItemColumn> = WorkItemColumn.defaultVisible
    var isSelecting: Bool = false
    var isSelected: Bool = false
    var onMoveStatus: ((ProjectStatus) -> Void)?
    var isStatusRefused: ((ProjectStatus) -> Bool)?
    let onToggleComplete: () -> Void
    let onTap: () -> Void
    var onChoose: (() -> Void)?

    var body: some View {
        WorkItemRow(
            item: item,
            itemKey: itemKey,
            status: status,
            allStatuses: allStatuses,
            assignee: assignee,
            assigneeShortName: assigneeShortName,
            blockedBy: blockedBy,
            todayKey: todayKey,
            density: density,
            isSelecting: isSelecting,
            isSelected: isSelected,
            availableWidth: availableWidth,
            showsStatusColumn: showsStatusColumn,
            visibleColumns: visibleColumns,
            onToggleComplete: onToggleComplete,
            onMoveStatus: onMoveStatus,
            isStatusRefused: isStatusRefused,
            onTap: onTap,
            onChoose: onChoose
        )
    }
}
