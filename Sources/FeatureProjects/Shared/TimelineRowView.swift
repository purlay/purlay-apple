import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// One line of the Timeline: the outline's cell on the left, held in sight while the grid scrolls sideways, and the item's
/// lane of days, a bar for a leaf and a summary line over its work for a stage (D-398).
struct TimelineRowView: View {
    let row: TimelinePlan.Row
    let itemKey: String?
    let status: ProjectStatus?
    let geometry: TimelineGeometry
    let outlineWidth: CGFloat
    let rowHeight: CGFloat
    let barHeight: CGFloat
    let canDrag: Bool
    /// A phone's outline is narrow: the key is left to VoiceOver and the menu, and the title wraps to two lines (TL-3).
    let isCompact: Bool
    /// The person may change dates: never a guest, who reads the Timeline (D-398).
    let mayChange: Bool
    let speech: TimelineSpeech
    let focus: FocusState<Uuid?>.Binding
    let onOpen: () -> Void
    let onToggle: () -> Void
    let onCopyID: () -> Void
    /// Copies the item's address on the web; nil while the app does not know it.
    let onCopyLink: (() -> Void)?
    let onCommit: (WorkItemDays) -> Void
    /// Moves the item so it starts today (or is due today, with no start): a drag's alternative (A11Y-10, IPD-04).
    let onMoveToToday: () -> Void
    /// Opens the sheet that sets its start and due days: a drag's alternative for any distance.
    let onChangeDates: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// A row with a bar: a leaf on the grid. The bar is the row's focus; a stage spans its work and moves with it.
    private var hasBar: Bool { !row.isParent && row.span != nil }

    /// A row whose days this person can move from here.
    private var isMovable: Bool { hasBar && mayChange }

    private var isFocused: Bool { focus.wrappedValue == row.id }

    /// The chevron's hit area on a touch screen reaches the touch target (A11Y-13) without widening the outline.
    private var chevronHitWidth: CGFloat {
        #if os(macOS)
        return Spacing.space4
        #else
        return Size.sizeControlTouch
        #endif
    }

    /// An outline deeper than this is drawn at this depth, so the title keeps its room.
    private static let deepestIndent = 6

    private var wrapsTitle: Bool { isCompact || dynamicTypeSize.isAccessibilitySize }

    /// Two wrapped lines of a phone's title have to fit the row, so it takes the footnote's size there.
    private var titleFont: Font {
        let base: Font = isCompact ? .footnote : .callout
        return row.isParent ? base.weight(.semibold) : base
    }

    private var tone: PurlayTone {
        status.map { ProjectToneMapping.tone(for: $0.tone) } ?? .neutral
    }

    private var sentence: String {
        if let rollup = row.rollup {
            return speech.stageSentence(key: itemKey, title: row.item.title, rollup: rollup)
        }
        return speech.itemSentence(key: itemKey, title: row.item.title, status: status?.name, span: row.span)
    }

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: outlineWidth)
            lane
                .frame(width: geometry.width, height: rowHeight, alignment: .leading)
        }
        .frame(height: rowHeight)
        .overlay(alignment: .leading) {
            outlineCell
                .visualEffect { content, proxy in
                    // Held at the left edge of the grid's viewport while the days scroll under it.
                    content.offset(x: -proxy.frame(in: .scrollView).minX)
                }
        }
        .contextMenu {
            menu
        } preview: {
            menuPreview
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(sentence))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
        .accessibilityActions { actions }
    }

    // MARK: The outline

    private var outlineCell: some View {
        HStack(spacing: Spacing.space1_5) {
            if row.isParent {
                Button(action: onToggle) {
                    Image(systemName: row.isOpen ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Brand.inkSubtle)
                        .frame(width: chevronHitWidth, height: max(rowHeight, chevronHitWidth))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                // Drawn in the chevron's own column: the wider hit area overlaps the indent and the key, not the layout.
                .padding(.horizontal, (Spacing.space4 - chevronHitWidth) / 2)
                .frame(width: Spacing.space4, height: rowHeight)
                .accessibilityLabel(
                    Text(row.isOpen ? ProjectsWords.timelineHideSubItems : ProjectsWords.timelineShowSubItems)
                )
                .accessibilityValue(Text(row.isOpen ? ProjectsWords.foldExpanded : ProjectsWords.foldCollapsed))
            } else {
                Color.clear.frame(width: Spacing.space4)
            }
            // At an accessibility text size or on a phone the key gives its room to the title; VoiceOver still says it.
            if let itemKey, !dynamicTypeSize.isAccessibilitySize, !isCompact {
                Text(verbatim: itemKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(Brand.inkSubtle)
                    .lineLimit(1)
                    .fixedSize()
            }
            Text(row.item.title)
                .font(titleFont)
                .foregroundStyle(row.item.state == .done ? Brand.inkMuted : Brand.ink)
                .lineLimit(wrapsTitle ? 2 : 1)
                .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.8 : 1)
            Spacer(minLength: 0)
        }
        .padding(.leading, Spacing.space2 + CGFloat(min(row.depth, Self.deepestIndent)) * Spacing.space4)
        .padding(.trailing, Spacing.space2)
        .frame(width: outlineWidth, height: rowHeight, alignment: .leading)
        .background(Brand.workSurface)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(contrast == .increased ? Brand.borderStrong : Brand.workDivider)
                .frame(width: Stroke.strokeHairline)
        }
        .overlay {
            if isFocused && !hasBar {
                RoundedRectangle(cornerRadius: Radius.radius1)
                    .strokeBorder(Brand.focusRing, lineWidth: Stroke.strokeFocus)
                    .padding(Stroke.strokeFocus)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        .modifier(OutlineFocus(takesFocus: !hasBar, focus: focus, id: row.id))
        .onTapGesture {
            if !hasBar { focus.wrappedValue = row.id }
            onOpen()
        }
        .help(Text(sentence))
    }

    // MARK: The lane

    @ViewBuilder
    private var lane: some View {
        if let rollup = row.rollup {
            summary(rollup)
        } else if let span = row.span {
            TimelineBarView(
                item: row.item,
                span: span,
                geometry: geometry,
                tone: tone,
                barHeight: barHeight,
                rowHeight: rowHeight,
                canDrag: canDrag && mayChange,
                canMove: mayChange,
                sentence: sentence,
                speech: speech,
                focus: focus,
                onOpen: onOpen,
                onCommit: onCommit)
        } else {
            Color.clear
        }
    }

    /// A stage spans its work: a line over its children's days, its ends marked, and how much of it is done.
    @ViewBuilder
    private func summary(_ rollup: TimelineRollup) -> some View {
        if let start = rollup.start, let end = rollup.end {
            let frame = geometry.frame(
                of: TimelineSpan(kind: .bar, start: start, end: end), minimum: Spacing.space1_5)
            HStack(spacing: Spacing.space1_5) {
                ZStack {
                    Capsule()
                        .fill(Brand.timelineSummary)
                        .frame(height: Spacing.space1_5)
                    HStack {
                        Rectangle().fill(Brand.timelineSummary).frame(width: Stroke.strokeFocus)
                        Spacer(minLength: 0)
                        Rectangle().fill(Brand.timelineSummary).frame(width: Stroke.strokeFocus)
                    }
                    .frame(height: barHeight * 0.6)
                }
                .frame(width: frame.width)
                Text(verbatim: "\(rollup.done)/\(rollup.total)")
                    .font(.caption2.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Brand.inkMuted)
                    .fixedSize()
            }
            .frame(height: rowHeight)
            .offset(x: frame.x)
            .contentShape(.rect)
            .onTapGesture(perform: onOpen)
            .help(Text(sentence))
        } else {
            Color.clear
        }
    }

    // MARK: Menus

    @ViewBuilder
    private var menu: some View {
        Button(action: onOpen) {
            Label {
                Text(ProjectsWords.timelineOpenItem)
            } icon: {
                Image(systemName: "arrow.up.forward.square")
            }
        }
        if itemKey != nil {
            Button(action: onCopyID) {
                Label {
                    Text(ProjectsWords.timelineCopyID)
                } icon: {
                    Image(systemName: "number")
                }
            }
        }
        if let onCopyLink {
            Button(action: onCopyLink) {
                Label {
                    Text(ProjectsWords.timelineCopyLink)
                } icon: {
                    Image(systemName: "link")
                }
            }
        }
        if isMovable {
            Divider()
            Button {
                commitMove(by: -1)
            } label: {
                Label {
                    Text(ProjectsWords.timelineMoveEarlier)
                } icon: {
                    Image(systemName: "arrow.left")
                }
            }
            Button {
                commitMove(by: 1)
            } label: {
                Label {
                    Text(ProjectsWords.timelineMoveLater)
                } icon: {
                    Image(systemName: "arrow.right")
                }
            }
            Button(action: onMoveToToday) {
                Label {
                    Text(ProjectsWords.timelineMoveToToday)
                } icon: {
                    Image(systemName: "calendar.badge.clock")
                }
            }
            Button(action: onChangeDates) {
                Label {
                    Text(ProjectsWords.timelineChangeDatesMenu)
                } icon: {
                    Image(systemName: "calendar")
                }
            }
        }
    }

    /// What a held row lifts: the item's key, title and days, not the whole lane of the grid.
    private var menuPreview: some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            if let itemKey {
                Text(verbatim: itemKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(Brand.inkSubtle)
            }
            Text(row.item.title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .lineLimit(3)
            Text(verbatim: speech.when(row.span))
                .font(.caption)
                .foregroundStyle(Brand.inkMuted)
        }
        .padding(Spacing.space3)
        .frame(width: Size.sizeTimelineTray, alignment: .leading)
        .background(Brand.workSurface)
    }

    private func commitMove(by days: Int) {
        let dates = WorkItemDays(startsOn: row.item.startsOn, dueOn: row.item.dueOn)
        if let next = TimelineMove.moved(dates, by: days) { onCommit(next) }
    }

    @ViewBuilder
    private var actions: some View {
        if row.isParent {
            Button(action: onToggle) {
                Text(row.isOpen ? ProjectsWords.timelineHideSubItems : ProjectsWords.timelineShowSubItems)
            }
        } else if isMovable {
            Button {
                commitMove(by: -1)
            } label: {
                Text(ProjectsWords.timelineMoveEarlier)
            }
            Button {
                commitMove(by: 1)
            } label: {
                Text(ProjectsWords.timelineMoveLater)
            }
            Button(action: onMoveToToday) {
                Text(ProjectsWords.timelineMoveToToday)
            }
            Button(action: onChangeDates) {
                Text(ProjectsWords.timelineChangeDatesMenu)
            }
        }
        if itemKey != nil {
            Button(action: onCopyID) {
                Text(ProjectsWords.timelineCopyID)
            }
        }
        if let onCopyLink {
            Button(action: onCopyLink) {
                Text(ProjectsWords.timelineCopyLink)
            }
        }
    }
}

/// A row with no bar (a stage, an item with no days) takes the focus on its outline cell, so every row can be walked to
/// (D-398). A row with a bar is focused on the bar alone: one view per row is bound to its focus.
private struct OutlineFocus: ViewModifier {
    let takesFocus: Bool
    let focus: FocusState<Uuid?>.Binding
    let id: Uuid

    func body(content: Content) -> some View {
        if takesFocus {
            content
                .focusable(true, interactions: .edit)
                .focused(focus, equals: id)
                .focusEffectDisabled()
        } else {
            content
        }
    }
}
