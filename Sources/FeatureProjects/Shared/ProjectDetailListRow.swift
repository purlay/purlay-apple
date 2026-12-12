import PurlayContract
import PurlayKit
import PurlayWords
import SwiftUI

/// List row wrapper for `ProjectDetailView` with quick status and completion context actions.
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
    var isSelected: Bool = false
    let onToggleComplete: () -> Void
    let onMoveStatus: (ProjectStatus) -> Void
    let onTap: () -> Void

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
            isSelected: isSelected,
            availableWidth: availableWidth,
            onToggleComplete: onToggleComplete,
            onMoveStatus: onMoveStatus,
            onTap: onTap
        )
        .contextMenu {
            if !allStatuses.isEmpty {
                Menu {
                    ForEach(allStatuses, id: \.id) { target in
                        Button {
                            onMoveStatus(target)
                        } label: {
                            Label {
                                Text(target.name)
                            } icon: {
                                Image(
                                    systemName: item.statusId == target.id
                                        ? "checkmark"
                                        : ProjectToneMapping.systemImage(for: target.glyph)
                                )
                            }
                        }
                    }
                } label: {
                    Label {
                        Text(ProjectsWords.statusLabel)
                    } icon: {
                        Image(systemName: "circle.lefthalf.filled")
                    }
                }
            }

            Button(action: onToggleComplete) {
                Label {
                    Text(item.state == .done ? ProjectsWords.reopenItem : ProjectsWords.markComplete)
                } icon: {
                    Image(systemName: item.state == .done ? "arrow.uturn.backward.circle" : "checkmark.circle")
                }
            }
        }
    }
}
