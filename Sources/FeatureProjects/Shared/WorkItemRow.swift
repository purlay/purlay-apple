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
    /// Whether a status's column turns this item away under its limit; the status menu greys that status out (IPD-10).
    var isStatusRefused: ((ProjectStatus) -> Bool)?
    let onTap: () -> Void
    /// A held row chooses it (a phone's List, D-415). Nil where a hold means something else.
    var onChoose: (() -> Void)?

    @State private var isHovered = false
    @State private var isToggleHovered = false
    @State private var isStatusHovered = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var tableLayout: WorkItemTableLayout {
        WorkItemTableLayout(
            availableWidth: availableWidth,
            horizontalSizeClass: horizontalSizeClass,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    private var tableFit: WorkItemTableFit {
        tableLayout.fit(visible: visibleColumns, showsStatusColumn: showsStatusColumn)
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
        tableFit.columns
    }

    private var rowMinHeight: Double {
        WorkItemRowMetrics.minHeight(density: density, isPhoneWidth: !isWideTable)
    }

    private var hitTargetSize: Double {
        WorkItemTableLayout.completionControlWidth
    }

    private var rowVerticalPadding: Double {
        guard isWideTable else { return Spacing.space1_5 }
        switch density {
        case .compact: return Spacing.space1
        case .comfortable: return Spacing.space1_5
        case .spacious: return Spacing.space2
        }
    }

    /// In a table the controls are drawn at the row's own height, so compact, comfortable and spacious rows are 32, 40
    /// and 48 tall (IPD-07); their hit area still reaches the touch target, past the row's padding.
    private var tableControlHeight: Double {
        min(hitTargetSize, max(rowMinHeight - rowVerticalPadding * 2, Spacing.space5))
    }

    private var hitOutset: Double {
        max(0, (hitTargetSize - tableControlHeight) / 2)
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
        .padding(.vertical, rowVerticalPadding)
        .frame(minHeight: rowMinHeight, alignment: .center)
        .background(rowBackground)
        .contentShape(.rect)
        .onHover { hovering in
            isHovered = hovering
        }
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
                                .purlayFont(Typography.fine, weight: .semibold, design: .monospaced)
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
                                    .purlayFont(Typography.row, weight: .medium)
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
                                MessagePreview.text(item.body)
                                    .purlayFont(Typography.control, weight: .regular)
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
                .accessibilityLabel(rowSentence)
            }
            .frame(minWidth: WorkItemTableFit.titleMinimumWidth, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            if showsStatusColumn {
                statusCell
                    .frame(width: tableLayout.statusColumnWidth, alignment: .leading)
            }

            if !trailingColumns.isEmpty {
                HStack(spacing: Spacing.space3) {
                    ForEach(trailingColumns) { column in
                        cell(for: column)
                            .frame(
                                width: tableLayout.width(of: column, showsAssigneeName: tableFit.showsAssigneeName),
                                alignment: column == .due || column == .estimate ? .trailing : .leading
                            )
                    }
                }
                .contentShape(.rect)
                .onTapGesture(perform: onTap)
                // The title's button says these facts in one sentence.
                .accessibilityHidden(true)
            }
        }
    }

    private var compactRow: some View {
        HStack(alignment: .top, spacing: Spacing.space2) {
            completionButton

            // A row's touch is one gesture, never a `Button` around its content: a Button opens the item when a long press
            // lifts, so the hold never reached the row's menu or its selection (IPD-12). Where a hold chooses (D-415) it is
            // tried first and a tap only when the finger lifts before it; where it does not, a tap opens and the hold is
            // the context menu's.
            if let onChoose {
                compactTouchable
                    .gesture(
                        LongPressGesture(minimumDuration: 0.5)
                            .onEnded { _ in onChoose() }
                            .exclusively(before: TapGesture().onEnded { onTap() })
                    )
                    .accessibilityAction(named: Text(ProjectsWords.selectItems), onChoose)
            } else {
                compactTouchable
                    .onTapGesture(perform: onTap)
            }
        }
        .padding(.vertical, Spacing.space1)
    }

    /// The row's content as one element for VoiceOver: its sentence, and a default action that opens it.
    private var compactTouchable: some View {
        compactContent
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(rowSentence)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onTap)
    }

    /// At an accessibility text size the key sits above the title and the title takes every line it needs.
    private var keyTitleLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.space1_5))
    }

    private var compactTitleLineLimit: Int? {
        if dynamicTypeSize.isAccessibilitySize { return nil }
        return density == .compact ? 1 : 2
    }

    private var compactContent: some View {
        VStack(alignment: .leading, spacing: Spacing.space1_5) {
            keyTitleLayout {
                if let itemKey {
                    Text(itemKey)
                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                        .foregroundStyle(Brand.inkMuted)
                        .lineLimit(1)
                        .fixedSize()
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
                    .lineLimit(compactTitleLineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if density == .spacious && !item.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                MessagePreview.text(item.body)
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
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
                            Text(verbatim: WorkItemCardFormat.day(dueOn)),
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

    private var completionButton: some View {
        Button(action: onToggleComplete) {
            Image(systemName: completionIconName)
                .font(.body.weight(.semibold))
                .foregroundStyle(isToggleHovered ? Brand.accentText : completionIconColor)
                .frame(minWidth: hitTargetSize, minHeight: isWideTable ? tableControlHeight : hitTargetSize)
                .contentShape(Rectangle().inset(by: isWideTable ? -hitOutset : 0))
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
                    let refused = isStatusRefused?(target) ?? false
                    PurlayDropdownItem(
                        systemImage: ProjectToneMapping.systemImage(for: target.glyph),
                        iconTint: ProjectToneMapping.tone(for: target.tone).ink,
                        isSelected: item.statusId == target.id,
                        isDisabled: refused
                    ) {
                        onMoveStatus(target)
                        dismiss()
                    } label: {
                        HStack(spacing: Spacing.space2) {
                            Text(target.name)
                            if refused {
                                Spacer(minLength: Spacing.space2)
                                // The reason, beside the greyed status, so it is not said by colour alone.
                                Text(ProjectsWords.columnFull)
                                    .purlayFont(Typography.fine, weight: .regular)
                                    .foregroundStyle(Brand.inkMuted)
                            }
                        }
                    }
                }
            }
            .onHover { hovering in
                isStatusHovered = hovering
            }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isStatusHovered)
            .frame(minHeight: isWideTable ? tableControlHeight : hitTargetSize, alignment: .leading)
            .contentShape(Rectangle().inset(by: isWideTable ? -hitOutset : 0))
        } else if let status {
            PurlayStatusPill(
                Text(status.name),
                tone: ProjectToneMapping.tone(for: status.tone),
                showDot: false,
                systemImage: ProjectToneMapping.systemImage(for: status.glyph)
            )
        } else {
            Text("—")
                .purlayFont(Typography.control, weight: .regular)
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
            Text(verbatim: WorkItemCardFormat.day(startsOn))
                .purlayFont(Typography.control, weight: .regular)
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(1)
        } else {
            Text("—")
                .purlayFont(Typography.control, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    @ViewBuilder
    private var estimateCell: some View {
        if let minutes = item.estimateMinutes, minutes > 0 {
            Text(verbatim: WorkItemCardFormat.estimate(minutes))
                .purlayFont(Typography.control, weight: .regular)
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(1)
        } else {
            Text("—")
                .purlayFont(Typography.control, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    @ViewBuilder
    private var priorityCell: some View {
        if item.priority == .none {
            Text("—")
                .purlayFont(Typography.control, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
        } else {
            let tone = ProjectToneMapping.tone(for: item.priority)
            HStack(spacing: Spacing.space1_5) {
                Circle()
                    .fill(tone.dot)
                    .frame(width: 7, height: 7)

                Text(ProjectToneMapping.title(for: item.priority))
                    .purlayFont(Typography.control, weight: .medium)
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

                if tableFit.showsAssigneeName {
                    Text(assigneeShortName ?? assignee.displayName)
                        .purlayFont(Typography.control, weight: .medium)
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(assignee.displayName)
        } else if tableFit.showsAssigneeName {
            Text(ProjectsWords.unassigned)
                .purlayFont(Typography.control, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
                .lineLimit(1)
        } else {
            Text("—")
                .purlayFont(Typography.control, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
                .accessibilityLabel(ProjectsWords.unassigned)
        }
    }

    @ViewBuilder
    private var dueCell: some View {
        if let dueOn = item.dueOn, !dueOn.isEmpty {
            Text(verbatim: WorkItemCardFormat.day(dueOn))
                .purlayFont(Typography.control, weight: urgency == .overdue ? .semibold : .regular)
                .monospacedDigit()
                .foregroundStyle(dueForeground)
                .lineLimit(1)
        } else {
            Text("—")
                .purlayFont(Typography.control, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
        }
    }

    /// The row as VoiceOver says it: title, key, status, priority, blocked, the due day in words, estimate, assignee.
    private var rowSentence: Text {
        let facts = WorkItemCardFacts(item: item, urgency: urgency, isBlocked: blockedBy != nil)
        var parts = [item.title]
        if let itemKey { parts.append(itemKey) }
        if isDone { parts.append(String(localized: ProjectsWords.completedWork)) }
        if let status { parts.append(status.name) }
        if facts.showsPriority { parts.append(String(localized: ProjectToneMapping.title(for: item.priority))) }
        if facts.isBlocked { parts.append(String(localized: ProjectsWords.blockedWork)) }
        if let due = facts.due, let dueOn = item.dueOn {
            parts.append(String(localized: due.words(dueOn: dueOn)))
        }
        if let minutes = facts.estimateMinutes {
            parts.append(String(localized: ProjectsWords.estimatedAt(WorkItemCardFormat.estimate(minutes))))
        }
        if let assignee { parts.append(assignee.displayName) }
        return Text(verbatim: parts.joined(separator: ", "))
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
        return isDone ? ProjectsWords.reopenItem : ProjectsWords.markDone
    }
}
