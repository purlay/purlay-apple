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
    let speech: TimelineSpeech
    let focus: FocusState<Uuid?>.Binding
    let onOpen: () -> Void
    let onToggle: () -> Void
    let onCopyID: () -> Void
    let onCommit: (TimelineDates) -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    /// An outline deeper than this is drawn at this depth, so the title keeps its room.
    private static let deepestIndent = 6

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
        .contextMenu { menu }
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
                        .frame(width: Spacing.space4, height: rowHeight)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    Text(row.isOpen ? ProjectsWords.timelineHideSubItems : ProjectsWords.timelineShowSubItems))
            } else {
                Color.clear.frame(width: Spacing.space4)
            }
            if let itemKey {
                Text(verbatim: itemKey)
                    .font(.caption.monospaced())
                    .foregroundStyle(Brand.inkSubtle)
                    .lineLimit(1)
                    .fixedSize()
            }
            Text(row.item.title)
                .font(row.isParent ? .callout.weight(.semibold) : .callout)
                .foregroundStyle(row.item.state == .done ? Brand.inkMuted : Brand.ink)
                .lineLimit(1)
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
        .contentShape(.rect)
        .onTapGesture(perform: onOpen)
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
                canDrag: canDrag,
                canMove: true,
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
    }

    @ViewBuilder
    private var actions: some View {
        if row.isParent {
            Button(action: onToggle) {
                Text(row.isOpen ? ProjectsWords.timelineHideSubItems : ProjectsWords.timelineShowSubItems)
            }
        } else if row.span != nil {
            let dates = TimelineDates(startsOn: row.item.startsOn, dueOn: row.item.dueOn)
            Button {
                if let next = TimelineMove.moved(dates, by: -1) { onCommit(next) }
            } label: {
                Text(ProjectsWords.timelineMoveEarlier)
            }
            Button {
                if let next = TimelineMove.moved(dates, by: 1) { onCommit(next) }
            } label: {
                Text(ProjectsWords.timelineMoveLater)
            }
        }
        if itemKey != nil {
            Button(action: onCopyID) {
                Text(ProjectsWords.timelineCopyID)
            }
        }
    }
}
