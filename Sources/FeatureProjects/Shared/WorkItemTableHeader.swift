import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Compact table column header bar aligned with `WorkItemRow` columns on macOS and regular-width iPadOS. Each head that
/// a sort can read is a button: a click cycles the sort, a Shift-click extends it (D-432).
struct WorkItemTableHeader: View {
    var availableWidth: CGFloat = 900
    var showsStatusColumn: Bool = true
    var visibleColumns: Set<WorkItemColumn> = WorkItemColumn.defaultVisible
    var sortChain: WorkItemSortChain = WorkItemSortChain()
    /// Nil where the table cannot be sorted; the heads are then plain labels.
    var onSort: ((WorkItemSortKey, Bool) -> Void)?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: WorkItemTableLayout {
        WorkItemTableLayout(
            availableWidth: availableWidth,
            horizontalSizeClass: horizontalSizeClass,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    private var fit: WorkItemTableFit {
        layout.fit(visible: visibleColumns, showsStatusColumn: showsStatusColumn)
    }

    /// A head that sorts is a touch target on iOS and iPadOS (IPD-16); the Mac's heads stay a compact band.
    private var headMinHeight: Double {
        #if os(macOS)
        return 0
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var bandVerticalPadding: Double {
        #if os(macOS)
        return Spacing.space2_5
        #else
        return 0
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.space3) {
                head(.title, ProjectsWords.sortKeyItem, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if showsStatusColumn {
                    head(.status, ProjectsWords.statusLabel, alignment: .leading)
                        .frame(width: layout.statusColumnWidth, alignment: .leading)
                }

                ForEach(fit.columns) { column in
                    columnHead(column)
                        .frame(
                            width: layout.width(of: column, showsAssigneeName: fit.showsAssigneeName),
                            alignment: column == .due || column == .estimate ? .trailing : .leading
                        )
                }
            }
            .purlayFont(Typography.fine, weight: .semibold)
            .tracking(0.3)
            .foregroundStyle(Brand.inkMuted)
            .lineLimit(1)
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, bandVerticalPadding)
            .background(Brand.workHead)

            Rectangle()
                .fill(Brand.workDivider)
                .frame(height: Stroke.strokeHairline)
        }
    }

    @ViewBuilder
    private func columnHead(_ column: WorkItemColumn) -> some View {
        switch column {
        case .assignee:
            if fit.showsAssigneeName {
                head(.assignee, ProjectsWords.sortKeyAssignee, alignment: .leading)
            } else {
                Image(systemName: "person")
                    .accessibilityLabel(ProjectsWords.sortKeyAssignee)
                    .accessibilityAddTraits(.isHeader)
            }
        case .start:
            head(.start, ProjectsWords.sortKeyStart, alignment: .leading)
        case .due:
            head(.due, ProjectsWords.sortKeyDue, alignment: .trailing)
        case .priority:
            head(.priority, ProjectsWords.sortKeyPriority, alignment: .leading)
        case .estimate:
            head(.estimate, ProjectsWords.sortKeyEstimate, alignment: .trailing)
        }
    }

    @ViewBuilder
    private func head(_ key: WorkItemSortKey, _ name: LocalizedStringResource, alignment: Alignment) -> some View {
        if let onSort {
            let choice = sortChain.choice(for: key)
            Button {
                onSort(key, WorkItemModifierKeys.isShiftHeld)
            } label: {
                HStack(spacing: Spacing.space1) {
                    if alignment == .trailing { Spacer(minLength: 0) }
                    Text(name)
                    if let choice {
                        Image(systemName: choice.direction == .ascending ? "arrow.up" : "arrow.down")
                            .purlayFont(Typography.fine, weight: .semibold)
                        if let position = sortChain.position(of: key), sortChain.choices.count > 1 {
                            Text(position, format: .number)
                                .purlayFont(Typography.fine, weight: .semibold)
                                .monospacedDigit()
                        }
                    }
                    if alignment == .leading { Spacer(minLength: 0) }
                }
                .foregroundStyle(choice == nil ? Brand.inkMuted : Brand.ink)
                .frame(minHeight: headMinHeight)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(headLabel(key, name: name, choice: choice))
            .accessibilityAddTraits(sortChain.choices.first?.key == key ? .isHeader : [])
        } else {
            Text(name)
                .frame(maxWidth: .infinity, minHeight: headMinHeight, alignment: alignment)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func headLabel(_ key: WorkItemSortKey, name: LocalizedStringResource, choice: WorkItemSortChoice?) -> Text {
        guard let choice else { return Text(name) }
        let direction = choice.direction == .ascending ? ProjectsWords.sortAscending : ProjectsWords.sortDescending
        guard sortChain.choices.count > 1, let position = sortChain.position(of: key) else {
            return Text("\(Text(name)), \(Text(direction))")
        }
        return Text("\(Text(name)), \(Text(direction)), \(Text(ProjectsWords.sortKeyPosition(position)))")
    }
}
