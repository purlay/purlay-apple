import Foundation
import PurlayContract
import PurlayWords

/// What the Timeline says in words (D-398): the scale's labels, an item's days, and each row's sentence for a tooltip and for
/// VoiceOver. Days are workspace days at midnight UTC, formatted in GMT so the device's own zone never moves one.
struct TimelineSpeech {
    let locale: Locale
    let today: Int

    private func style(_ base: Date.FormatStyle) -> Date.FormatStyle {
        var style = base
        style.locale = locale
        style.timeZone = .gmt
        return style
    }

    /// "Dec 12", or "Jan 5, 2027" for a day of another year than today's, so a sentence never leaves the year to guessing.
    func day(_ number: Int) -> String {
        let sameYear = TimelineDays.civil(number).year == TimelineDays.civil(today).year
        let base: Date.FormatStyle =
            sameYear ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year()
        return TimelineDays.date(number).formatted(style(base))
    }

    func monthYear(_ number: Int) -> String {
        TimelineDays.date(number).formatted(style(.dateTime.month(.wide).year()))
    }

    func month(_ number: Int, wide: Bool) -> String {
        TimelineDays.date(number).formatted(style(.dateTime.month(wide ? .wide : .abbreviated)))
    }

    func year(_ number: Int) -> String {
        TimelineDays.date(number).formatted(style(.dateTime.year()))
    }

    func quarter(_ number: Int) -> String {
        TimelineDays.date(number).formatted(style(.dateTime.quarter(.abbreviated)))
    }

    func weekdayAndDay(_ number: Int) -> String {
        TimelineDays.date(number).formatted(style(.dateTime.weekday(.abbreviated).day()))
    }

    func dayOfMonth(_ number: Int) -> String {
        TimelineDays.date(number).formatted(style(.dateTime.day()))
    }

    /// The days a span covers, "Dec 1 – Dec 4", or the one day.
    func span(_ start: Int, _ end: Int) -> String {
        guard start < end else { return day(start) }
        let sameYear =
            TimelineDays.civil(start).year == TimelineDays.civil(end).year
            && TimelineDays.civil(start).year == TimelineDays.civil(today).year
        let interval = Date.IntervalFormatStyle(locale: locale, timeZone: .gmt)
        let style = sameYear ? interval.month(.abbreviated).day() : interval.month(.abbreviated).day().year()
        return (TimelineDays.date(start)..<TimelineDays.date(end)).formatted(style)
    }

    /// "Dec 7 – Dec 14, 8 days": what a resize shows over its edge.
    func spanWithLength(_ start: Int, _ end: Int) -> String {
        span(start, end) + ", " + String(localized: ProjectsWords.timelineDays(end - start + 1))
    }

    /// When an item is: its days, its due day, its assumed start, its open start, or no dates.
    func when(_ span: TimelineSpan?) -> String {
        guard let span else { return String(localized: ProjectsWords.timelineNoDatesRow) }
        switch span.kind {
        case .bar:
            return spanWithLength(span.start, span.end)
        case .milestone:
            return String(localized: ProjectsWords.timelineDueOn(day(span.end)))
        case .assumed:
            return String(localized: ProjectsWords.timelineAssumed(due: day(span.end), start: day(span.start)))
        case .open:
            return String(localized: ProjectsWords.timelineStartsOn(day(span.start)))
        }
    }

    /// A leaf's sentence: key, title, status, when.
    func itemSentence(key: String?, title: String, status: String?, span: TimelineSpan?) -> String {
        [key.map { "\($0) \(title)" } ?? title, status, when(span)]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    /// A stage's sentence: its title, how much is under it and done, and the days that work spans.
    func stageSentence(key: String?, title: String, rollup: TimelineRollup) -> String {
        var parts = [
            key.map { "\($0) \(title)" } ?? title,
            String(localized: ProjectsWords.itemsCount(rollup.total)),
            String(localized: ProjectsWords.timelineItemsDone(rollup.done)),
        ]
        if let start = rollup.start, let end = rollup.end { parts.append(span(start, end)) }
        return parts.joined(separator: ", ")
    }
}
