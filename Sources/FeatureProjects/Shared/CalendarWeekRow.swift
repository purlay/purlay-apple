import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The measures one week of the grid is drawn with.
struct CalendarWeekMetrics {
    let columnWidth: Double
    let rowHeight: Double
    let dayHeaderHeight: Double
    let laneHeight: Double
    /// How many lanes the week holds, the last for "+n more"; `nil` for the week view, which grows.
    let maxLanes: Int?

    func laneOffset(_ lane: Int) -> Double {
        dayHeaderHeight + Double(lane) * laneHeight
    }
}

/// One week of the grid: seven day cells, its chips in lanes over them, and each day's "+n more".
struct CalendarWeekRow: View {
    let weekStart: Int
    let layout: CalendarWeekLayout
    let metrics: CalendarWeekMetrics
    /// The month drawn, as `CivilDay.monthIndex`; a day outside it is quiet. `nil` in the week view.
    let monthIndex: Int?
    let chosenDay: Int
    let isGridFocused: Bool
    let showsKeys: Bool
    let context: CalendarContext
    let actions: CalendarActions
    let onChoose: (Int) -> Void
    let onOpenDay: (Int, Bool) -> Void

    private let inset = Spacing.space0_5

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(Array(CalendarLayout.days(ofWeek: weekStart).enumerated()), id: \.element) { column, day in
                    CalendarDayCell(
                        day: day,
                        count: layout.counts[column],
                        isToday: day == context.today,
                        isChosen: day == chosenDay,
                        isGridFocused: isGridFocused,
                        isQuiet: monthIndex.map { CivilDay.monthIndex(day) != $0 } ?? false,
                        headerHeight: metrics.dayHeaderHeight,
                        context: context,
                        onChoose: { onChoose(day) },
                        onOpen: { adding in onOpenDay(day, adding) },
                        onDrop: { payload in actions.drop(payload, day) }
                    )
                    .frame(width: metrics.columnWidth, height: metrics.rowHeight)
                }
            }

            ForEach(layout.visible) { segment in
                CalendarChip(
                    segment: segment,
                    firstDay: weekStart + segment.from,
                    showsKey: showsKeys || segment.span > 1,
                    context: context,
                    actions: actions
                )
                .frame(
                    width: max(0, Double(segment.span) * metrics.columnWidth - inset * 2),
                    height: max(0, metrics.laneHeight - inset * 2)
                )
                .offset(
                    x: Double(segment.from) * metrics.columnWidth + inset,
                    y: metrics.laneOffset(segment.lane) + inset)
            }

            if let maxLanes = metrics.maxLanes {
                ForEach(Array(layout.more.enumerated()), id: \.offset) { column, more in
                    if more > 0 {
                        moreButton(day: weekStart + column, count: more)
                            .frame(
                                width: max(0, metrics.columnWidth - inset * 2),
                                height: max(0, metrics.laneHeight - inset * 2)
                            )
                            .offset(
                                x: Double(column) * metrics.columnWidth + inset,
                                y: metrics.laneOffset(maxLanes - 1) + inset)
                    }
                }
            }
        }
        .frame(width: metrics.columnWidth * Double(CivilDay.week), height: metrics.rowHeight, alignment: .topLeading)
        // A drop over a chip or a "+n more" reaches no cell, so the week takes it and finds the day under the pointer.
        .dropDestination(for: String.self) { texts, location in
            guard context.canEdit, let payload = texts.lazy.compactMap(CalendarDragPayload.init).first else {
                return false
            }
            let column = CalendarLayout.column(at: location.x, columnWidth: metrics.columnWidth)
            return actions.drop(payload, weekStart + column)
        }
    }

    private func moreButton(day: Int, count: Int) -> some View {
        Button {
            onOpenDay(day, false)
        } label: {
            Text(ProjectsWords.calendarMore(count))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, Spacing.space1_5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .calendarPointerHover()
        .accessibilityLabel(Text(ProjectsWords.calendarMoreLabel(count, date: context.format.long(day))))
    }
}

/// A day of the grid: its number (today's in the blue pill), a "+" while the pointer is on it or it is chosen, a drop target
/// for chips and tray items. A tap chooses it; a tap on the chosen day opens its list.
struct CalendarDayCell: View {
    let day: Int
    let count: Int
    let isToday: Bool
    let isChosen: Bool
    let isGridFocused: Bool
    let isQuiet: Bool
    let headerHeight: Double
    let context: CalendarContext
    let onChoose: () -> Void
    let onOpen: (Bool) -> Void
    let onDrop: (CalendarDragPayload) -> Bool

    @State private var isHovered = false
    @State private var isTargeted = false
    @Environment(\.colorSchemeContrast) private var contrast

    private var isWeekend: Bool {
        let weekday = CivilDay.weekday(day)
        return weekday == 1 || weekday == 7
    }

    private var background: Color {
        if isTargeted { return Brand.accentSubtle }
        if isQuiet { return Brand.workHead }
        return isWeekend ? Brand.timelineWeekend : Brand.workSurface
    }

    private var dayLabel: LocalizedStringResource {
        let date = context.format.long(day)
        return isToday
            ? ProjectsWords.calendarTodayLabel(date, count: count)
            : ProjectsWords.calendarDayLabel(date, count: count)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(background)

            HStack(spacing: Spacing.space1) {
                dayNumber
                Spacer(minLength: 0)
                if context.canEdit && (isHovered || isChosen) {
                    addButton
                }
            }
            .padding(.horizontal, Spacing.space1_5)
            .frame(height: headerHeight)
        }
        .overlay {
            Rectangle()
                .strokeBorder(Brand.hairline(contrast), lineWidth: Spacing.spaceHair / 2)
        }
        .overlay {
            if isChosen || isTargeted {
                Rectangle()
                    .strokeBorder(
                        isTargeted ? Brand.accent : (isGridFocused ? Brand.focusRing : Brand.borderStrong),
                        lineWidth: isGridFocused || isTargeted ? Spacing.space0_5 : Spacing.spaceHair)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if isChosen { onOpen(false) } else { onChoose() }
        }
        .onHover { isHovered = $0 }
        .dropDestination(for: String.self) { texts, _ in
            guard context.canEdit, let payload = texts.lazy.compactMap(CalendarDragPayload.init).first else {
                return false
            }
            return onDrop(payload)
        } isTargeted: { targeted in
            isTargeted = targeted && context.canEdit
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(dayLabel))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onOpen(false) }
        .accessibilityAction(named: Text(ProjectsWords.calendarAddOn(context.format.long(day)))) {
            if context.canEdit { onOpen(true) }
        }
    }

    @ViewBuilder
    private var dayNumber: some View {
        let number = Text(verbatim: context.format.dayOfMonth(day))
            .font(.caption.weight(isToday ? .semibold : .regular))
            .monospacedDigit()
        if isToday {
            number
                .foregroundStyle(Brand.timelineTodayInk)
                .padding(.horizontal, Spacing.space1_5)
                .padding(.vertical, Spacing.spaceHair)
                .background(Capsule().fill(Brand.timelineToday))
        } else {
            number
                .foregroundStyle(isQuiet ? Brand.subtleInk(contrast) : Brand.ink)
                .padding(.horizontal, Spacing.space1_5)
        }
    }

    /// On a touch screen the "+" takes a finger's target (A11Y-13) past its drawn square, into the day's corner.
    private var addHitOutset: Double {
        #if os(iOS)
        return (Size.sizeControlTouch - Size.sizeSmall) / 2
        #else
        return 0
        #endif
    }

    private var addButton: some View {
        Button {
            onOpen(true)
        } label: {
            Image(systemName: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.quietInk(contrast))
                .frame(width: Size.sizeSmall, height: Size.sizeSmall)
                .contentShape(Rectangle().inset(by: -addHitOutset))
        }
        .buttonStyle(.plain)
        .calendarPointerHover()
        .help(Text(ProjectsWords.calendarAddOn(context.format.long(day))))
        .accessibilityLabel(Text(ProjectsWords.calendarAddOn(context.format.long(day))))
    }
}
