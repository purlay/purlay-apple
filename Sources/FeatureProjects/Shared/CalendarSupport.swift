import Foundation
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayWords
import SwiftUI

/// A workspace day in words, in the person's language. Formatted in UTC from the day's own midnight, so the device's time
/// zone never moves a day (D-375, D-406).
struct CalendarFormat {
    let locale: Locale

    private var base: Date.FormatStyle {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = locale
        return Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt)
    }

    /// "December 2026".
    func monthTitle(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.month(.wide).year())
    }

    /// "Saturday, December 19, 2026".
    func long(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.weekday(.wide).day().month(.wide).year())
    }

    /// A day's heading in the agenda, in the locale's own order and without the year, which the month above it says:
    /// "Saturday, December 19" (en_US), "Saturday 19 December" (en_GB), "19 Aralık Cumartesi" (tr_TR). With the year,
    /// some locales (en_TR among them) put the weekday last.
    func dayHeading(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.weekday(.wide).day().month(.wide))
    }

    /// "Dec 19, 2026".
    func medium(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.day().month(.abbreviated).year())
    }

    /// "Dec 19".
    func short(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.day().month(.abbreviated))
    }

    /// "Sat".
    func weekdayShort(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.weekday(.abbreviated))
    }

    /// "19".
    func dayOfMonth(_ day: Int) -> String {
        CivilDay.date(day).formatted(base.day())
    }
}

/// What every part of the Calendar reads off the project: today, each item's look and words, and what may be changed here.
struct CalendarContext {
    let today: Int
    let format: CalendarFormat
    let statusesByID: [Uuid: ProjectStatus]
    /// The person may change dates: a member. A guest reads the Calendar and is offered no move (D-406).
    let mayChange: Bool
    /// Dates are dragged and items added on the grid: a member's, on a Mac or an iPad; a phone's agenda reads.
    let canEdit: Bool
    let keyFor: (WorkItem) -> String?

    func status(of item: WorkItem) -> ProjectStatus? {
        item.statusId.flatMap { statusesByID[$0] }
    }

    func tone(of item: WorkItem) -> PurlayTone {
        status(of: item).map { ProjectToneMapping.tone(for: $0.tone) } ?? .neutral
    }

    func glyph(of item: WorkItem) -> String {
        status(of: item).map { ProjectToneMapping.systemImage(for: $0.glyph) } ?? "circle"
    }

    func isOpen(_ item: WorkItem) -> Bool {
        item.state != .done
    }

    func daysLate(_ entry: CalendarEntry) -> Int {
        CalendarLayout.daysLate(entry, today: today, isOpen: isOpen(entry.item))
    }

    /// When an item is, in words: from its start to its due day, its due day, or its start.
    func when(_ entry: CalendarEntry) -> LocalizedStringResource? {
        switch (entry.start, entry.due) {
        case (let start?, let due?) where start < due:
            ProjectsWords.calendarWhenSpan(format.medium(start), format.medium(due))
        case (_, let due?):
            ProjectsWords.calendarWhenDue(format.medium(due))
        case (let start?, nil):
            ProjectsWords.calendarWhenStarts(format.medium(start))
        case (nil, nil):
            nil
        }
    }

    /// What an agenda row under a day says of its days, both of them: starting that day and due later, or due that day
    /// after starting earlier, or starting that day with no due day. A row of a single due day says nothing more: its
    /// heading is the day.
    func agendaDetail(_ entry: CalendarEntry, on day: Int) -> LocalizedStringResource? {
        if entry.start == day, entry.due == nil {
            return ProjectsWords.calendarAgendaStarts(format.short(day))
        }
        if entry.start == day, let due = entry.due, due > day {
            return ProjectsWords.calendarAgendaStartsDue(start: format.short(day), due: format.short(due))
        }
        if entry.due == day, let start = entry.start, start < day {
            return ProjectsWords.calendarAgendaDueStarted(due: format.short(day), started: format.short(start))
        }
        return nil
    }

    /// A chip's name for a screen reader: its key and title, its status, when it is, how late it is.
    func label(for entry: CalendarEntry) -> String {
        let item = entry.item
        var parts = [[keyFor(item), item.title].compactMap { $0 }.joined(separator: " ")]
        if let status = status(of: item) { parts.append(status.name) }
        if let when = when(entry) { parts.append(String(localized: when)) }
        let late = daysLate(entry)
        if late > 0 { parts.append(String(localized: ProjectsWords.daysOverdue(late))) }
        return parts.joined(separator: ", ")
    }
}

/// What the Calendar's parts ask of the screen.
struct CalendarActions {
    let inspect: (WorkItem) -> Void
    /// Give an item new days (a drag, a key, a menu), said with Undo once the server took it.
    let change: (WorkItem, WorkItemDays) -> Void
    let copyID: (WorkItem) -> Void
    /// A drop of a dragged chip or tray item on a day; false for what is not one.
    let drop: (CalendarDragPayload, Int) -> Bool
    /// Add an item due on a day; true once it is made.
    let create: (String, Int) async -> Bool
}

extension View {
    /// The pointer's highlight on an iPad; the Mac draws its own hover.
    @ViewBuilder
    func calendarPointerHover() -> some View {
        #if os(iOS)
        hoverEffect(.highlight)
        #else
        self
        #endif
    }
}
