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
