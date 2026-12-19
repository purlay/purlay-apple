import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The Calendar on a phone (D-406): a month to choose a day from, a dot for each item due (red for a late one), and under it
/// the agenda from the chosen day, three weeks of days with something starting or due, each under a sticky day header.
struct CalendarAgendaView: View {
    let weekStarts: [Int]
    let monthIndex: Int
    let entries: [CalendarEntry]
    @Binding var chosenDay: Int
    let context: CalendarContext
    let actions: CalendarActions

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The chosen day's circle grows with the text, up to the column's width (A11Y-04).
    @ScaledMetric(relativeTo: .subheadline) private var dayCircle: Double = Size.sizeSmall

    private var marks: [Int: (count: Int, late: Bool)] {
        guard let first = weekStarts.first, let last = weekStarts.last else { return [:] }
        return CalendarLayout.dueMarks(
            entries, days: first...(last + CivilDay.week - 1), today: context.today, isOpen: context.isOpen)
    }

    var body: some View {
        let marks = marks
        VStack(alignment: .leading, spacing: Spacing.space3) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(CalendarLayout.days(ofWeek: weekStarts.first ?? chosenDay), id: \.self) { day in
                        Text(verbatim: context.format.weekdayShort(day))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Brand.subtleInk(contrast))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.bottom, Spacing.space1)
                ForEach(weekStarts, id: \.self) { weekStart in
                    HStack(spacing: 0) {
                        ForEach(CalendarLayout.days(ofWeek: weekStart), id: \.self) { day in
                            dayButton(day, mark: marks[day])
                        }
                    }
                }
            }

            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                ForEach(CalendarLayout.agenda(entries, from: chosenDay)) { agendaDay in
                    Section {
                        if agendaDay.entries.isEmpty {
                            Text(ProjectsWords.calendarAgendaNothing)
                                .font(.subheadline)
                                .foregroundStyle(Brand.inkMuted)
                                .frame(maxWidth: .infinity, minHeight: Size.sizeControlTouch, alignment: .leading)
                        } else {
                            ForEach(agendaDay.rows) { row in
                                agendaRow(row.entry, on: row.day)
                            }
                        }
                    } header: {
                        header(agendaDay.day)
                    }
                }
            }
        }
    }

    private func dayButton(_ day: Int, mark: (count: Int, late: Bool)?) -> some View {
        let isChosen = day == chosenDay
        let isToday = day == context.today
        let isQuiet = CivilDay.monthIndex(day) != monthIndex
        let count = mark?.count ?? 0
        let date = context.format.long(day)
        return Button {
            chosenDay = day
        } label: {
            VStack(spacing: Spacing.space0_5) {
                Text(verbatim: context.format.dayOfMonth(day))
                    .font(.subheadline.weight(isToday || isChosen ? .semibold : .regular))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(numberInk(isToday: isToday, isChosen: isChosen, isQuiet: isQuiet))
                    .padding(Spacing.space0_5)
                    .frame(maxWidth: dayCircle)
                    .frame(height: dayCircle)
                    .background {
                        // A circle inscribed in the number's square: never wider than the column.
                        if isChosen {
                            Circle().fill(Brand.accent)
                        } else if isToday {
                            Circle().fill(Brand.timelineToday)
                        }
                    }
                HStack(spacing: Spacing.space0_5) {
                    ForEach(0..<min(count, 3), id: \.self) { _ in
                        Circle()
                            .fill(mark?.late == true ? Brand.danger : Brand.inkSubtle)
                            .frame(width: Spacing.space1, height: Spacing.space1)
                    }
                }
                .frame(height: Spacing.space1)
            }
            .frame(maxWidth: .infinity, minHeight: Size.sizeControlTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Text(
                isToday
                    ? ProjectsWords.calendarTodayLabel(date, count: count)
                    : ProjectsWords.calendarDayLabel(date, count: count))
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func numberInk(isToday: Bool, isChosen: Bool, isQuiet: Bool) -> Color {
        if isChosen { return Brand.onAccent }
        if isToday { return Brand.timelineTodayInk }
        return isQuiet ? Brand.subtleInk(contrast) : Brand.ink
    }

    private func headerTitle(_ day: Int) -> Text {
        let date = context.format.long(day)
        if day == context.today {
            return Text(ProjectsWords.calendarAgendaToday(date))
        }
        return Text(verbatim: date)
    }

    private func header(_ day: Int) -> some View {
        headerTitle(day)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Brand.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.space1_5)
            .background(Brand.workPage)
            .accessibilityAddTraits(.isHeader)
    }

    private func agendaRow(_ entry: CalendarEntry, on day: Int) -> some View {
        let item = entry.item
        let tone = context.tone(of: item)
        let late = context.daysLate(entry)
        return Button {
            actions.inspect(item)
        } label: {
            HStack(spacing: Spacing.space2) {
                Image(systemName: context.glyph(of: item))
                    .font(.subheadline)
                    .foregroundStyle(tone.dot)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.space0_5) {
                    // At an accessibility text size the key sits above the title, which takes the lines it needs.
                    keyTitleLayout {
                        if let key = context.keyFor(item) {
                            Text(verbatim: key)
                                .font(.caption.monospaced())
                                .foregroundStyle(Brand.inkSubtle)
                                .fixedSize()
                        }
                        Text(verbatim: item.title)
                            .font(.subheadline)
                            .foregroundStyle(Brand.ink)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    }
                    if let detail = detail(entry, on: day) {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(Brand.quietInk(contrast))
                    }
                }
                Spacer(minLength: Spacing.space1)
                if late > 0 {
                    Text(ProjectsWords.daysOverdue(late))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.dangerText)
                        .fixedSize()
                }
            }
            .padding(.vertical, Spacing.space1_5)
            .frame(maxWidth: .infinity, minHeight: Size.sizeControlTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            CalendarItemMenu(item: item, context: context, actions: actions)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: context.label(for: entry)))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { actions.inspect(item) }
        // A finger cannot drag on a phone's agenda; VoiceOver and Voice Control move the days from here (A11Y-05).
        .calendarMoveActions(item: item, context: context, actions: actions)
    }

    private var keyTitleLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space0_5))
            : AnyLayout(HStackLayout(spacing: Spacing.space1_5))
    }

    /// What a row says of its days: due that day after starting earlier, or starting that day and due later.
    private func detail(_ entry: CalendarEntry, on day: Int) -> LocalizedStringResource? {
        if entry.due == day, let start = entry.start, start < day {
            return ProjectsWords.calendarAgendaDue(context.format.short(start))
        }
        if entry.start == day, let due = entry.due, due > day {
            return ProjectsWords.calendarAgendaStarts(context.format.short(due))
        }
        return nil
    }
}
