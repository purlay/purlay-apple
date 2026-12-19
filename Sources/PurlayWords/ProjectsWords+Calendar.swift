import Foundation

/// What a project's Calendar says (D-397, D-406): its range, its days and chips for a screen reader, its day list and tray.
extension ProjectsWords {
    public static let calendarRange = LocalizedStringResource("Range", bundle: .module)
    public static let calendarMonth = LocalizedStringResource("Month", bundle: .module)
    public static let calendarWeek = LocalizedStringResource("Week", bundle: .module)
    public static let calendarShowSpans = LocalizedStringResource("Show Spans", bundle: .module)
    public static let calendarToday = LocalizedStringResource("Go to Today", bundle: .module)
    public static let calendarPreviousMonth = LocalizedStringResource("Previous Month", bundle: .module)
    public static let calendarNextMonth = LocalizedStringResource("Next Month", bundle: .module)
    public static let calendarPreviousWeek = LocalizedStringResource("Previous Week", bundle: .module)
    public static let calendarNextWeek = LocalizedStringResource("Next Week", bundle: .module)
    public static let calendarNoDates = LocalizedStringResource("No Dates", bundle: .module)
    public static let calendarNoDatesHint = LocalizedStringResource(
        "Items without a start or a due date. Drag one onto a day to make it due then.", bundle: .module)
    public static let calendarNoDatesHintRead = LocalizedStringResource(
        "Items without a start or a due date.", bundle: .module)
    public static let calendarNoDatesEmpty = LocalizedStringResource("Everything has a date.", bundle: .module)
    public static let calendarOpen = LocalizedStringResource("Open Item", bundle: .module)
    public static let calendarCopyID = LocalizedStringResource("Copy ID", bundle: .module)
    public static let calendarMoveToToday = LocalizedStringResource("Move to Today", bundle: .module)
    public static let calendarClearDates = LocalizedStringResource("Clear Dates", bundle: .module)
    public static let calendarMoveDayEarlier = LocalizedStringResource("Move One Day Earlier", bundle: .module)
    public static let calendarMoveDayLater = LocalizedStringResource("Move One Day Later", bundle: .module)
    public static let calendarDayListEmpty = LocalizedStringResource("Nothing on this day.", bundle: .module)
    public static let calendarDayListKeys = LocalizedStringResource(
        "⌥← and ⌥→ move the chosen item a day.", bundle: .module)
    public static let calendarEmptyBody = LocalizedStringResource(
        "Drag an item from No Dates onto a day, or use + on a day to add one.", bundle: .module)
    public static let calendarAgendaNothing = LocalizedStringResource("Nothing due", bundle: .module)

    /// The week view's head: "Week of 14 Dec 2026".
    public static func calendarWeekOf(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("Week of \(date)", bundle: .module)
    }

    /// A day's list, named by its date.
    public static func calendarDayList(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("Items on \(date)", bundle: .module)
    }

    /// The "+" on a day.
    public static func calendarAddOn(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("Add an item due \(date)", bundle: .module)
    }

    /// The day list's add line.
    public static func calendarAddPlaceholder(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("New item due \(date)", bundle: .module)
    }

    /// A range with nothing dated in it.
    public static func calendarEmptyTitle(_ range: String) -> LocalizedStringResource {
        LocalizedStringResource("Nothing is dated in \(range)", bundle: .module)
    }

    /// A day's cell for a screen reader: its date and how many items touch it.
    public static func calendarDayLabel(_ date: String, count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(date), \(count) items", bundle: .module)
    }

    /// Today's cell for a screen reader.
    public static func calendarTodayLabel(_ date: String, count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(date), today, \(count) items", bundle: .module)
    }

    /// A day's "+n more", on the day.
    public static func calendarMore(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("+\(count) more items", bundle: .module)
    }

    /// A day's "+n more" for a screen reader.
    public static func calendarMoreLabel(_ count: Int, date: String) -> LocalizedStringResource {
        LocalizedStringResource("On \(date), \(count) more items", bundle: .module)
    }

    /// When a chip is: due on a day.
    public static func calendarWhenDue(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("due \(date)", bundle: .module)
    }

    /// When a chip is: from its start to its due day.
    public static func calendarWhenSpan(_ start: String, _ due: String) -> LocalizedStringResource {
        LocalizedStringResource("\(start) to \(due)", bundle: .module)
    }

    /// When a chip is: a start alone.
    public static func calendarWhenStarts(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("starts \(date)", bundle: .module)
    }

    /// The agenda's header of today.
    public static func calendarAgendaToday(_ date: String) -> LocalizedStringResource {
        LocalizedStringResource("Today, \(date)", bundle: .module)
    }

    /// An agenda row of an item due that day that started before.
    public static func calendarAgendaDue(_ started: String) -> LocalizedStringResource {
        LocalizedStringResource("Due · started \(started)", bundle: .module)
    }

    /// An agenda row of an item starting that day, due later.
    public static func calendarAgendaStarts(_ due: String) -> LocalizedStringResource {
        LocalizedStringResource("Starts · due \(due)", bundle: .module)
    }

    /// A day of the phone's month with an open item past its due day, for VoiceOver (A11Y-11).
    public static let calendarDayHasLate = LocalizedStringResource("Has late work", bundle: .module)
}
