import Foundation

/// When something was or will be, said the same way on every page: a list says when a message was sent (the time today, the
/// day before that), and a moment that matters to the minute (a reminder, a scheduled send, an edit) says its day and time.
/// Every date the Mac shows in a list or a row comes from here, so two pages never say the same instant differently.
enum DateText {
    enum Kind: Equatable { case time, day }

    /// What a list says of an instant: today's by the time it happened, any other by its day.
    static func kind(of date: Date, now: Date, calendar: Calendar) -> Kind {
        calendar.isDate(date, inSameDayAs: now) ? .time : .day
    }

    /// When a message or a file was sent, in a list.
    static func listed(
        _ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        switch kind(of: date, now: now, calendar: calendar) {
        case .time: date.formatted(style(date: .omitted, time: .shortened, calendar: calendar, locale: locale))
        case .day: day(date, calendar: calendar, locale: locale)
        }
    }

    /// A day on its own (a search's From and Before).
    static func day(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(style(date: .abbreviated, time: .omitted, calendar: calendar, locale: locale))
    }

    /// A moment to the minute: a reminder, a scheduled send, an edit, a status that clears.
    static func moment(_ date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        date.formatted(style(date: .abbreviated, time: .shortened, calendar: calendar, locale: locale))
    }

    private static func style(
        date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle, calendar: Calendar, locale: Locale
    ) -> Date.FormatStyle {
        Date.FormatStyle(date: date, time: time, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
}
