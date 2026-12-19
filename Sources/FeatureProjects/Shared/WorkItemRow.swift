import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Flat, continuous horizontal table row for a work item with pointer hover, selection tint, and aligned columns.
struct WorkItemRow: View {
    let item: WorkItem
    let itemKey: String?
    let status: ProjectStatus?
    var allStatuses: [ProjectStatus] = []
    let assignee: User?
    var assigneeShortName: String?
    let blockedBy: BlockedBy?
    let todayKey: String
    let density: ProjectsViewModel.CardDensity
    var isSelecting: Bool = false
    var isSelected: Bool = false
    var availableWidth: CGFloat = 900
    var showsStatusColumn: Bool = true
    var visibleColumns: Set<WorkItemColumn> = WorkItemColumn.defaultVisible
    let onToggleComplete: () -> Void
    var onMoveStatus: ((ProjectStatus) -> Void)?
    let onTap: () -> Void
    /// A held row chooses it (a phone's List, D-415). Nil where a hold means something else.
    var onChoose: (() -> Void)?

    @State private var isHovered = false
    @State private var isToggleHovered = false
    @State private var isStatusHovered = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tableLayout: WorkItemTableLayout {
        WorkItemTableLayout(availableWidth: availableWidth, horizontalSizeClass: horizontalSizeClass)
    }

    private var isDone: Bool {
        item.state == .done
    }

    private var urgency: ProjectDateKey.DueUrgency {
        guard !isDone else { return .none }
        return ProjectDateKey.urgency(dueOn: item.dueOn, today: todayKey)
    }

    private var isWideTable: Bool {
        tableLayout.isWideTable
    }

    private var trailingColumns: [WorkItemColumn] {
        tableLayout.trailingColumns(visible: visibleColumns)
    }

    private var rowMinHeight: Double {
        WorkItemRowMetrics.minHeight(density: density, isPhoneWidth: !isWideTable)
    }

    private var hitTargetSize: Double {
        #if os(macOS)
        return Size.sizeControlS
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var rowBackground: Color {
        if isSelected { return Brand.workSelected }
        if isHovered { return Brand.workHover }
        return .clear
    }

    private var dueForeground: Color {
        switch urgency {
        case .overdue: return Brand.dangerText
        case .today: return Brand.warningText
        case .upcoming, .none: return Brand.inkMuted
        }
    }

    var body: some View {
        Group {
            if isWideTable {
                regularRow
            } else {
                compactRow
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, density == .spacious && isWideTable ? Spacing.space2 : Spacing.space1_5)
        .frame(minHeight: rowMinHeight, alignment: .center)
        .background(rowBackground)
        .contentShape(.rect)
        .onHover { hovering in
            isHovered = hovering
        }
        .holdToChoose(onChoose)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isSelected)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isDone)
    }

    private var regularRow: some View {
        HStack(spacing: Spacing.space3) {
            HStack(spacing: Spacing.space2) {
                completionButton

                Button(action: onTap) {
                    HStack(spacing: Spacing.space2) {
                        if let itemKey {
                            Text(itemKey)
                                .font(.system(size: Typography.fine.size, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Brand.inkMuted)
                                .padding(.horizontal, Spacing.space2)
                                .padding(.vertical, 2.5)
                                .background(Brand.surface200, in: .rect(cornerRadius: Radius.radiusChip))
                                .overlay {
                                    RoundedRectangle(cornerRadius: Radius.radiusChip)
                                        .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
                                }
                                .frame(minWidth: 70, alignment: .center)
                        }

                        VStack(alignment: .leading, spacing: Spacing.space0_5) {
                            HStack(spacing: Spacing.space1_5) {
                                Text(item.title)
                                    .font(.system(size: Typography.row.size, weight: .medium))
                                    .foregroundStyle(isDone ? Brand.inkSubtle : Brand.ink)
                                    .strikethrough(isDone)
                                    .lineLimit(1)

                                if let blockedBy {
                                    WorkItemBlockedChip(blockedBy: blockedBy)
                                }
                            }

                            if density == .spacious
                                && !item.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            {
                                Text(item.body)
                                    .font(.system(size: Typography.control.size))
                                    .foregroundStyle(Brand.inkMuted)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsStatusColumn {
                statusCell
                    .frame(width: tableLayout.statusColumnWidth, alignment: .leading)
            }

            if !trailingColumns.isEmpty {
                HStack(spacing: Spacing.space3) {
                    ForEach(trailingColumns) { column in
                        cell(for: column)
                            .frame(
                                width: tableLayout.width(of: column),
                                alignment: column == .due || column == .estimate ? .trailing : .leading
                            )
                    }
                }
                .contentShape(.rect)
                .onTapGesture(perform: onTap)
            }
        }
    }

    private var compactRow: some View {
        HStack(alignment: .top, spacing: Spacing.space2) {
            completionButton

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: Spacing.space1_5) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.space1_5) {
                        if let itemKey {
                            Text(itemKey)
                                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                .foregroundStyle(Brand.inkMuted)
                                .padding(.horizontal, Spacing.space1_5)
                                .padding(.vertical, Spacing.space0_5)
                                .background(Brand.surface200, in: .rect(cornerRadius: Radius.radiusChip))
                                .overlay {
                                    RoundedRectangle(cornerRadius: Radius.radiusChip)
                                        .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
                                }
                        }

                        Text(item.title)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(isDone ? Brand.inkSubtle : Brand.ink)
                            .strikethrough(isDone)
                            .lineLimit(density == .compact ? 1 : 2)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 0)
                    }

                    if density == .spacious && !item.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(item.body)
                            .font(.caption)
                            .foregroundStyle(Brand.inkMuted)
                            .lineLimit(2)
                    }

                    HStack(alignment: .bottom, spacing: Spacing.space2) {
                        WrappingPillLayout(
                            horizontalSpacing: Spacing.space1_5,
                            verticalSpacing: Spacing.space1_5
                        ) {
                            if let status {
                                PurlayStatusPill(
                                    Text(status.name),
                                    tone: ProjectToneMapping.tone(for: status.tone),
                                    showDot: false,
                                    systemImage: ProjectToneMapping.systemImage(for: status.glyph)
                                )
                            }

                            if item.priority != .none {
                                PurlayStatusPill(
                                    Text(ProjectToneMapping.title(for: item.priority)),
                                    tone: ProjectToneMapping.tone(for: item.priority),
                                    showDot: false,
                                    systemImage: ProjectToneMapping.systemImage(for: item.priority)
                                )
                            }

                            if let blockedBy {
                                WorkItemBlockedChip(blockedBy: blockedBy)
                            }

                            if let dueOn = item.dueOn, !dueOn.isEmpty {
                                PurlayStatusPill(
                                    Text(dueOn),
                                    tone: ProjectToneMapping.tone(for: urgency),
                                    showDot: false,
                                    systemImage: urgency == .overdue ? "exclamationmark.circle.fill" : "calendar"
                                )
                            }
                        }

                        Spacer(minLength: 0)

                        if let assignee {
                            ProjectAvatarChip(user: assignee)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, Spacing.space1)
    }

    private var completionButton: some View {
        Button(action: onToggleComplete) {
            Image(systemName: completionIconName)
                .font(.body.weight(.semibold))
                .foregroundStyle(isToggleHovered ? Brand.accentText : completionIconColor)
                .frame(minWidth: hitTargetSize, minHeight: hitTargetSize)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isToggleHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isToggleHovered)
        .accessibilityLabel(completionAccessibilityLabel)
    }

    @ViewBuilder
    private var statusCell: some View {
        if let status, let onMoveStatus, !allStatuses.isEmpty {
            PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 196) { isOpen in
                PurlayStatusPill(
                    Text(status.name),
                    tone: ProjectToneMapping.tone(for: status.tone),
                    showDot: false,
                    systemImage: ProjectToneMapping.systemImage(for: status.glyph)
                )
                .overlay {
                    Capsule()
                        .strokeBorder(
                            isOpen || isStatusHovered ? Brand.buttonEdgeHover : .clear,
                            lineWidth: Stroke.strokeHairline
                        )
                }
                .scaleEffect((isOpen || isStatusHovered) && !reduceMotion ? 1.03 : 1)
            } content: { dismiss in
                ForEach(allStatuses, id: \.id) { target in
                    PurlayDropdownItem(
                        systemImage: ProjectToneMapping.systemImage(for: target.glyph),
                        iconTint: ProjectToneMapping.tone(for: target.tone).ink,
                        isSelected: item.statusId == target.id
                    ) {
                        onMoveStatus(target)
                        dismiss()
                    } label: {
                        Text(target.name)
                    }
                }
            }
            .onHover { hovering in
                isStatusHovered = hovering
            }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isStatusHovered)
            .frame(minHeight: hitTargetSize, alignment: .leading)
            .contentShape(.rect)
        } else if let status {
            PurlayStatusPill(
                Text(status.name),
                tone: ProjectToneMapping.tone(for: status.tone),
                showDot: false,
                systemImage: ProjectToneMapping.systemImage(for: status.glyph)
            )
        } else {
            Text("—")
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    @ViewBuilder
    private func cell(for column: WorkItemColumn) -> some View {
        switch column {
        case .assignee: assigneeCell
        case .start: startCell
        case .due: dueCell
        case .priority: priorityCell
        case .estimate: estimateCell
        }
    }

    @ViewBuilder
    private var startCell: some View {
        if let startsOn = item.startsOn, !startsOn.isEmpty {
            Text(startsOn)
                .font(.system(size: Typography.control.size))
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(1)
        } else {
            Text("—")
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    @ViewBuilder
    private var estimateCell: some View {
        if let minutes = item.estimateMinutes, minutes > 0 {
            Text(Self.estimateLabel(minutes))
                .font(.system(size: Typography.control.size))
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(1)
        } else {
            Text("—")
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    /// An estimate as the panel writes it (6h, 1h 30m), in the system's own abbreviations.
    static func estimateLabel(_ minutes: Int) -> String {
        Duration(secondsComponent: Int64(minutes) * 60, attosecondsComponent: 0)
            .formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    @ViewBuilder
    private var priorityCell: some View {
        if item.priority == .none {
            Text("—")
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
        } else {
            let tone = ProjectToneMapping.tone(for: item.priority)
            HStack(spacing: Spacing.space1_5) {
                Circle()
                    .fill(tone.dot)
                    .frame(width: 7, height: 7)

                Text(ProjectToneMapping.title(for: item.priority))
                    .font(.system(size: Typography.control.size, weight: .medium))
                    .foregroundStyle(tone.ink)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var assigneeCell: some View {
        if let assignee {
            HStack(spacing: Spacing.space1_5) {
                ProjectAvatarChip(user: assignee, diameter: Size.sizeAvatarSm + 4)

                if tableLayout.showsAssigneeName {
                    Text(assigneeShortName ?? assignee.displayName)
                        .font(.system(size: Typography.control.size, weight: .medium))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(assignee.displayName)
        } else if tableLayout.showsAssigneeName {
            Text(ProjectsWords.unassigned)
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
                .lineLimit(1)
        } else {
            Text("—")
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
                .accessibilityLabel(ProjectsWords.unassigned)
        }
    }

    @ViewBuilder
    private var dueCell: some View {
        if let dueOn = item.dueOn, !dueOn.isEmpty {
            Text(dueOn)
                .font(.system(size: Typography.control.size, weight: urgency == .overdue ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(dueForeground)
                .lineLimit(1)
        } else {
            Text("—")
                .font(.system(size: Typography.control.size))
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    private var completionIconName: String {
        if isSelecting {
            return isSelected ? "checkmark.circle.fill" : "circle"
        }
        return isDone ? "checkmark.circle.fill" : "circle"
    }

    private var completionIconColor: Color {
        if isSelecting {
            return isSelected ? Brand.accentText : Brand.inkSubtle
        }
        return isDone ? Brand.successText : Brand.inkSubtle
    }

    private var completionAccessibilityLabel: LocalizedStringResource {
        if isSelecting {
            return isSelected ? ProjectsWords.clearSelection : ProjectsWords.selectItems
        }
        return isDone ? ProjectsWords.reopenItem : ProjectsWords.markComplete
    }
}

extension View {
    /// Attaches the hold only where a row can be chosen by one, so a row without it keeps its taps and scrolls as before.
    @ViewBuilder
    fileprivate func holdToChoose(_ action: (() -> Void)?) -> some View {
        if let action {
            onLongPressGesture(minimumDuration: 0.5) {
                action()
            }
        } else {
            self
        }
    }
}
