import Foundation

/// When something is due (a reminder, a scheduled send): "Today at 06:57", "Tomorrow at 09:00", and a date only further off, in
/// the person's language, so a time today never reads as a day to look up.
enum DayAndTime {
    static func text(
        _ date: Date, now: Date = .now, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
        )
        .day
        if let days, abs(days) <= 1, let shown = sameDistanceFromToday(date, days: days, calendar: calendar) {
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            formatter.doesRelativeDateFormatting = true
            return formatter.string(from: shown)
        }
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return date.formatted(style.day().month().hour().minute())
    }

    /// `doesRelativeDateFormatting` measures from the real today, not from `now`. The same time of day, `days` away from
    /// the real today, makes it say the word `now` calls for (Today, Tomorrow, Yesterday).
    private static func sameDistanceFromToday(_ date: Date, days: Int, calendar: Calendar) -> Date? {
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        guard let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: .now)) else {
            return nil
        }
        return calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: day)
    }
}
