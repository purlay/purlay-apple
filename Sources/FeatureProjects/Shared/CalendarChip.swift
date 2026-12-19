import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// One item in one week: a span across its days in its status's tint, or a quiet chip on its day with the status's dot. A
/// late one has an alert mark and a red edge on its right; a span cut at the week's edge has square corners on the side it goes on past.
struct CalendarChip: View {
    let segment: CalendarSegment
    /// The day of the segment's first column, so a drag knows which day it was grabbed on.
    let firstDay: Int
    let showsKey: Bool
    let context: CalendarContext
    let actions: CalendarActions

    @State private var isHovered = false
    @Environment(\.colorSchemeContrast) private var contrast

    private var item: WorkItem { segment.entry.item }

    private var shape: UnevenRoundedRectangle {
        let leading = segment.continuesBefore ? 0 : Radius.radiusSm
        let trailing = segment.continuesAfter ? 0 : Radius.radiusSm
        return UnevenRoundedRectangle(
            topLeadingRadius: leading, bottomLeadingRadius: leading, bottomTrailingRadius: trailing,
            topTrailingRadius: trailing, style: .continuous)
    }

    var body: some View {
        let tone = context.tone(of: item)
        let ranged = segment.entry.ranged
        let late = context.daysLate(segment.entry) > 0
        HStack(spacing: Spacing.space1) {
            if ranged {
                Image(systemName: context.glyph(of: item))
                    .font(.caption2)
                    .foregroundStyle(tone.ink)
                    .accessibilityHidden(true)
            } else {
                Circle()
                    .fill(tone.dot)
                    .frame(width: Spacing.space1_5, height: Spacing.space1_5)
            }
            // Late is said by a mark as well as the red edge, never by colour alone (A11Y-11).
            if late {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(Brand.dangerText)
                    .accessibilityHidden(true)
            }
            if showsKey, let key = context.keyFor(item) {
                Text(verbatim: key)
                    .font(.caption2.monospaced())
                    .foregroundStyle(ranged ? tone.ink : Brand.subtleInk(contrast))
                    .lineLimit(1)
                    .fixedSize()
            }
            Text(verbatim: item.title)
                .font(.caption)
                .foregroundStyle(ranged ? tone.ink : Brand.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, Spacing.space1_5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(shape.fill(ranged ? tone.background : (isHovered ? Brand.workHover : Brand.workSurface)))
        .overlay(alignment: .trailing) {
            if late {
                Rectangle()
                    .fill(Brand.danger)
                    .frame(width: Spacing.space0_5)
            }
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                ranged ? tone.edge : (contrast == .increased ? Brand.borderStrong : Brand.workBorder),
                lineWidth: 1)
        )
        .overlay {
            if context.canEdit {
                dragHandles(tone: tone)
            }
        }
        .contentShape(shape)
        .onTapGesture { actions.inspect(item) }
        .onHover { isHovered = $0 }
        .calendarPointerHover()
        .help(Text(verbatim: item.title))
        .contextMenu {
            CalendarItemMenu(item: item, context: context, actions: actions)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: context.label(for: segment.entry)))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { actions.inspect(item) }
        .calendarMoveActions(item: item, context: context, actions: actions)
    }

    /// A drag handle over each day the chip covers, so the move counts from the day it was grabbed on.
    private func dragHandles(tone: PurlayTone) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<segment.span, id: \.self) { offset in
                Color.clear
                    .contentShape(Rectangle())
                    .draggable(CalendarDragPayload(itemID: item.id, grabDay: firstDay + offset).encoded) {
                        CalendarDragPreview(title: item.title, tone: tone)
                    }
            }
        }
    }
}

/// What a dragged chip looks like under the pointer.
struct CalendarDragPreview: View {
    let title: String
    let tone: PurlayTone

    var body: some View {
        HStack(spacing: Spacing.space1) {
            Circle()
                .fill(tone.dot)
                .frame(width: Spacing.space1_5, height: Spacing.space1_5)
            Text(verbatim: title)
                .font(.caption)
                .foregroundStyle(tone.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, Spacing.space1)
        .frame(maxWidth: Size.sizeCalendarLift, alignment: .leading)
        .background(tone.background, in: RoundedRectangle(cornerRadius: Radius.radiusSm, style: .continuous))
    }
}

/// An item's menu on the Calendar: open it, copy its key, move it a day either way or to today, clear its days.
struct CalendarItemMenu: View {
    let item: WorkItem
    let context: CalendarContext
    let actions: CalendarActions

    var body: some View {
        Button {
            actions.inspect(item)
        } label: {
            Label {
                Text(ProjectsWords.calendarOpen)
            } icon: {
                Image(systemName: "arrow.up.forward.square")
            }
        }
        if context.keyFor(item) != nil {
            Button {
                actions.copyID(item)
            } label: {
                Label {
                    Text(ProjectsWords.calendarCopyID)
                } icon: {
                    Image(systemName: "doc.on.doc")
                }
            }
        }
        if context.mayChange {
            moves
        }
    }

    @ViewBuilder
    private var moves: some View {
        Divider()
        if item.startsOn != nil || item.dueOn != nil {
            // The phone's agenda cannot be dragged: a day either way is here as well as for VoiceOver.
            Button {
                actions.change(item, CalendarLayout.moved(WorkItemDays(item), by: -1))
            } label: {
                Label {
                    Text(ProjectsWords.calendarMoveDayEarlier)
                } icon: {
                    Image(systemName: "chevron.backward")
                }
            }
            Button {
                actions.change(item, CalendarLayout.moved(WorkItemDays(item), by: 1))
            } label: {
                Label {
                    Text(ProjectsWords.calendarMoveDayLater)
                } icon: {
                    Image(systemName: "chevron.forward")
                }
            }
        }
        Button {
            actions.change(item, CalendarLayout.placed(WorkItemDays(item), on: context.today))
        } label: {
            Label {
                Text(ProjectsWords.calendarMoveToToday)
            } icon: {
                Image(systemName: "calendar.badge.clock")
            }
        }
        if item.startsOn != nil || item.dueOn != nil {
            Button(role: .destructive) {
                actions.change(item, WorkItemDays(startsOn: nil, dueOn: nil))
            } label: {
                Label {
                    Text(ProjectsWords.calendarClearDates)
                } icon: {
                    Image(systemName: "calendar.badge.minus")
                }
            }
        }
    }
}

extension View {
    /// The keyboard's and a screen reader's way to a drag: move an item's days one day either way.
    @ViewBuilder
    func calendarMoveActions(item: WorkItem, context: CalendarContext, actions: CalendarActions) -> some View {
        if context.mayChange {
            movableByAccessibility(item: item, context: context, actions: actions)
        } else {
            self
        }
    }

    private func movableByAccessibility(
        item: WorkItem, context: CalendarContext, actions: CalendarActions
    ) -> some View {
        accessibilityAction(named: Text(ProjectsWords.calendarMoveDayEarlier)) {
            actions.change(item, CalendarLayout.moved(WorkItemDays(item), by: -1))
        }
        .accessibilityAction(named: Text(ProjectsWords.calendarMoveDayLater)) {
            actions.change(item, CalendarLayout.moved(WorkItemDays(item), by: 1))
        }
        .accessibilityAction(named: Text(ProjectsWords.calendarMoveToToday)) {
            actions.change(item, CalendarLayout.placed(WorkItemDays(item), on: context.today))
        }
    }
}
