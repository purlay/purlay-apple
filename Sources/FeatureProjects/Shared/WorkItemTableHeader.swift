import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Compact table column header bar aligned with `WorkItemRow` columns on macOS and regular-width iPadOS.
struct WorkItemTableHeader: View {
    var availableWidth: CGFloat = 900
    var showsStatusColumn: Bool = true
    var showsPriorityColumn: Bool = true
    var showsAssigneeColumn: Bool = true
    var showsDueColumn: Bool = true

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var layout: WorkItemTableLayout {
        WorkItemTableLayout(availableWidth: availableWidth, horizontalSizeClass: horizontalSizeClass)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.space3) {
                Text(ProjectsWords.itemTitlePlaceholder)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if showsStatusColumn {
                    Text(ProjectsWords.statusLabel)
                        .frame(width: layout.statusColumnWidth, alignment: .leading)
                }

                if showsPriorityColumn && layout.showsPriorityColumn {
                    Text(ProjectsWords.priorityLabel)
                        .frame(width: layout.priorityColumnWidth, alignment: .leading)
                }

                if showsAssigneeColumn {
                    Group {
                        if layout.showsAssigneeName {
                            Text(ProjectsWords.assigneeLabel)
                        } else {
                            Image(systemName: "person")
                                .accessibilityLabel(ProjectsWords.assigneeLabel)
                        }
                    }
                    .frame(width: layout.assigneeColumnWidth, alignment: .leading)
                }

                if showsDueColumn {
                    Text(ProjectsWords.dueDateLabel)
                        .frame(width: layout.dueColumnWidth, alignment: .trailing)
                }
            }
            .font(.system(size: Typography.fine.size, weight: .semibold))
            .tracking(0.3)
            .foregroundStyle(Brand.inkMuted)
            .lineLimit(1)
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space2_5)
            .background(Brand.workHead)

            Rectangle()
                .fill(Brand.workDivider)
                .frame(height: Stroke.strokeHairline)
        }
    }
}
