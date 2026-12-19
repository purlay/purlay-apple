import Foundation

/// Helpers for workspace civil dates (`YYYY-MM-DD`) used by Projects overview, dashboard and due dates.
public enum ProjectDateKey {
    public static func todayString(timeZoneIdentifier: String? = nil, now: Date = .now) -> String {
        var calendar = Calendar(identifier: .gregorian)
        if let id = timeZoneIdentifier, let zone = TimeZone(identifier: id) {
            calendar.timeZone = zone
        } else {
            calendar.timeZone = .current
        }
        let comps = calendar.dateComponents([.year, .month, .day], from: now)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return "\(padded(year, width: 4))-\(padded(month, width: 2))-\(padded(day, width: 2))"
    }

    public static func date(from key: String?) -> Date? {
        guard let key, key.count == 10 else { return nil }
        let parts = key.split(separator: "-")
        guard parts.count == 3,
            let year = Int(parts[0]),
            let month = Int(parts[1]),
            let day = Int(parts[2])
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    public static func string(from date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let year = comps.year ?? 2026
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        return "\(padded(year, width: 4))-\(padded(month, width: 2))-\(padded(day, width: 2))"
    }

    /// The first instant of the day `key` (`YYYY-MM-DD`) in a zone: what a date picker running in that zone holds for the
    /// day, and what `string(from:timeZone:)` turns back into the same key. A zone whose midnight is skipped by DST starts
    /// that day at its first real instant, which `startOfDay(for:)` knows.
    public static func startOfDay(of key: String?, timeZoneIdentifier: String) -> Date? {
        guard let key, key.count == 10 else { return nil }
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        // Noon exists on every day, so the day is found first and its own first instant asked of the calendar.
        guard
            let noon = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return nil }
        return calendar.startOfDay(for: noon)
    }

    /// The first instant of the day `daysBefore` days before `today` (a `YYYY-MM-DD` key) in the workspace's zone.
    public static func startOfDay(daysBefore: Int, today: String, timeZoneIdentifier: String) -> Date {
        let key = adding(days: -daysBefore, to: today) ?? today
        return startOfDay(of: key, timeZoneIdentifier: timeZoneIdentifier)
            ?? Calendar.current.startOfDay(for: .now)
    }

    /// The key `days` days after (or before, when negative) `key`, by the civil calendar.
    public static func adding(days: Int, to key: String) -> String? {
        guard let date = date(from: key) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        guard let moved = calendar.date(byAdding: .day, value: days, to: date) else { return nil }
        return string(from: moved, timeZone: calendar.timeZone)
    }

    /// Whole days from `from` to `to` (negative when `to` is earlier).
    public static func days(from: String, to: String) -> Int? {
        guard let start = date(from: from), let end = date(from: to) else { return nil }
        return Int((end.timeIntervalSince(start) / 86_400).rounded())
    }

    private static func padded(_ value: Int, width: Int) -> String {
        let raw = String(max(0, value))
        if raw.count >= width { return raw }
        return String(repeating: "0", count: width - raw.count) + raw
    }

    public enum DueUrgency: Equatable, Sendable {
        case none
        case overdue
        case today
        case upcoming
    }

    public static func urgency(dueOn: String?, today: String) -> DueUrgency {
        guard let dueOn, !dueOn.isEmpty else { return .none }
        if dueOn < today { return .overdue }
        if dueOn == today { return .today }
        return .upcoming
    }
}
