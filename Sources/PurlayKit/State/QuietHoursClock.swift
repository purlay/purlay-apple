import Foundation

/// Quiet hours are minutes after midnight on the profile's clock; a time picker holds a `Date`. This is the one place the two
/// are turned into each other, for the iPhone's and the Mac's settings.
public enum QuietHoursClock {
    /// The minutes after midnight of a picker's time.
    public static func minutes(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// The picker's time today for minutes after midnight; a value outside the day is held to its ends.
    public static func date(minutes: Int, calendar: Calendar = .current, now: Date = .now) -> Date {
        let clamped = max(0, min(23 * 60 + 59, minutes))
        return calendar.date(bySettingHour: clamped / 60, minute: clamped % 60, second: 0, of: now) ?? now
    }
}
