import Foundation

/// A time zone as a person reads it: its city ("Istanbul") and its name in their language ("Turkey Time"), never the
/// database's "Europe/Istanbul".
enum TimeZoneName {
    /// The place the zone is named after: the identifier's last part, with spaces.
    static func city(_ identifier: String) -> String {
        let last = identifier.split(separator: "/").last.map(String.init) ?? identifier
        return last.replacingOccurrences(of: "_", with: " ")
    }

    /// The zone's own name in `locale`, or nil when the system has none for it.
    static func name(_ identifier: String, locale: Locale = .current) -> String? {
        TimeZone(identifier: identifier)?.localizedName(for: .generic, locale: locale)
    }

    /// The city and the zone's name together, or the city alone when the zone has no name of its own.
    static func full(_ identifier: String, locale: Locale = .current) -> String {
        let city = city(identifier)
        guard let name = name(identifier, locale: locale), name != city else { return city }
        return "\(city) · \(name)"
    }

    /// Whether a search finds the zone: by its identifier, its city or its name.
    static func matches(_ identifier: String, query: String, locale: Locale = .current) -> Bool {
        identifier.localizedStandardContains(query) || city(identifier).localizedStandardContains(query)
            || (name(identifier, locale: locale)?.localizedStandardContains(query) ?? false)
    }
}
