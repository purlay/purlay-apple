import CoreGraphics
import Foundation
import PurlayContract

/// The Timeline's arithmetic (D-397, D-398, D-407, D-408, D-412), pure: no view, no clock. Days are workspace days
/// (`YYYY-MM-DD`) counted as whole days from 1970-01-01, so a place on the grid is a product and a weekday a remainder.
enum TimelineDays {
    static let daysInWeek = 7
    /// What an estimate's working day is, in minutes: an estimate of more than this is more than one day.
    static let workdayMinutes = 480
    /// An item with a start and no due day is drawn this many days long, its end left open.
    static let openSpanDays = 3

    /// The day a `YYYY-MM-DD` key names, or nil for anything else.
    static func number(_ key: String?) -> Int? {
        guard let key, key.count == 10 else { return nil }
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
            (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        return number(year: year, month: month, day: day)
    }

    /// Days from 1970-01-01 to a civil date of the proleptic Gregorian calendar.
    static func number(year: Int, month: Int, day: Int) -> Int {
        let shifted = month <= 2 ? year - 1 : year
        let era = (shifted >= 0 ? shifted : shifted - 399) / 400
        let yearOfEra = shifted - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The civil date a day number is.
    static func civil(_ number: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = number + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthPart = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthPart + 2) / 5 + 1
        let month = monthPart < 10 ? monthPart + 3 : monthPart - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    /// The `YYYY-MM-DD` key of a day number.
    static func key(_ number: Int) -> String {
        let date = civil(number)
        return padded(date.year, 4) + "-" + padded(date.month, 2) + "-" + padded(date.day, 2)
    }

    /// The weekday, 0 for Sunday to 6 for Saturday. 1970-01-01 was a Thursday.
    static func weekday(_ number: Int) -> Int {
        ((number + 4) % daysInWeek + daysInWeek) % daysInWeek
    }

    /// Saturday and Sunday, until the workspace has a working week of its own (D-397).
    static func isWeekend(_ number: Int) -> Bool {
        let day = weekday(number)
        return day == 0 || day == 6
    }

    /// The first day of the week `number` is in, for a week that starts on `weekStart` (0 for Sunday).
    static func weekOf(_ number: Int, weekStart: Int) -> Int {
        number - ((weekday(number) - weekStart) % daysInWeek + daysInWeek) % daysInWeek
    }

    static func monthStart(_ number: Int) -> Int {
        let date = civil(number)
        return self.number(year: date.year, month: date.month, day: 1)
    }

    static func monthsLater(_ number: Int, months: Int) -> Int {
        let date = civil(number)
        let index = date.year * 12 + (date.month - 1) + months
        let year = index >= 0 ? index / 12 : (index - 11) / 12
        return self.number(year: year, month: index - year * 12 + 1, day: 1)
    }

    static func quarterStart(_ number: Int) -> Int {
        let date = civil(number)
        return self.number(year: date.year, month: date.month - (date.month - 1) % 3, day: 1)
    }

    static func yearStart(_ number: Int) -> Int {
        self.number(year: civil(number).year, month: 1, day: 1)
    }

    /// Midnight of the day in UTC, for formatting it with a GMT formatter so the device's zone never moves it.
    static func date(_ number: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(number) * 86_400)
    }

    private static func padded(_ value: Int, _ width: Int) -> String {
        let raw = String(max(0, value))
        return raw.count >= width ? raw : String(repeating: "0", count: width - raw.count) + raw
    }
}

/// What an item is drawn as on the grid, its first and last day included.
struct TimelineSpan: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Both days: a bar over them.
        case bar
        /// A due day and an estimate: a hatched bar whose start is counted back in working days.
        case assumed
        /// A due day alone.
        case milestone
        /// A start alone: a bar of three days whose end is not known.
        case open
    }

    let kind: Kind
    let start: Int
    let end: Int

    var length: Int { end - start + 1 }

    /// An estimate in working days, part of a day counting as a day; nil for no estimate or a zero one.
    static func estimateDays(_ minutes: Int?) -> Int? {
        guard let minutes, minutes > 0 else { return nil }
        return (minutes + TimelineDays.workdayMinutes - 1) / TimelineDays.workdayMinutes
    }

    /// The day `count` working days end on `due`, counting `due` itself when it is a working day.
    static func workingStart(due: Int, count: Int) -> Int {
        var day = due
        var counted = TimelineDays.isWeekend(due) ? 0 : 1
        while counted < count {
            day -= 1
            if !TimelineDays.isWeekend(day) { counted += 1 }
        }
        return day
    }

    static func of(startsOn: String?, dueOn: String?, estimateMinutes: Int?) -> TimelineSpan? {
        let start = TimelineDays.number(startsOn)
        let due = TimelineDays.number(dueOn)
        switch (start, due) {
        case (let start?, let due?):
            return TimelineSpan(kind: .bar, start: min(start, due), end: max(start, due))
        case (nil, let due?):
            guard let days = estimateDays(estimateMinutes) else {
                return TimelineSpan(kind: .milestone, start: due, end: due)
            }
            return TimelineSpan(kind: .assumed, start: workingStart(due: due, count: days), end: due)
        case (let start?, nil):
            return TimelineSpan(kind: .open, start: start, end: start + TimelineDays.openSpanDays - 1)
        case (nil, nil):
            return nil
        }
    }

    static func of(_ item: WorkItem) -> TimelineSpan? {
        of(startsOn: item.startsOn, dueOn: item.dueOn, estimateMinutes: item.estimateMinutes)
    }
}

/// The four widths of a day the scale offers, closest first.
enum TimelineZoom: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month
    case quarter

    var id: String { rawValue }

    /// A day's width at this zoom, in points.
    var dayWidth: CGFloat {
        switch self {
        case .day: 48
        case .week: 16
        case .month: 4
        case .quarter: 2
        }
    }

    /// One step closer (`+`), or the closest when already there.
    var closer: TimelineZoom {
        switch self {
        case .day, .week: .day
        case .month: .week
        case .quarter: .month
        }
    }

    /// One step farther (`−`), or the farthest when already there.
    var farther: TimelineZoom {
        switch self {
        case .day: .week
        case .week: .month
        case .month, .quarter: .quarter
        }
    }
}

/// One label of the scale: the day it starts on and how many days it spans.
struct TimelineTick: Equatable, Sendable {
    let day: Int
    let days: Int
}

/// How wide the outline's column is. A phone gives the chart the larger share and lets names wrap instead (TL-3).
enum TimelineOutline {
    /// The share of a phone's width the outline takes.
    static let phoneShare: CGFloat = 0.4
    /// With an accessibility text size the outline may grow, never past this share of the width (A11Y-03).
    static let accessibilityShare: CGFloat = 0.5
    static let accessibilityGrowth: CGFloat = 1.5

    /// `base` is the token's width for the screen class; on a compact screen it is also held to `phoneShare` of the width.
    static func width(base: CGFloat, isCompact: Bool, availableWidth: CGFloat, isAccessibilitySize: Bool) -> CGFloat {
        let known = availableWidth > 0
        let resting = isCompact && known ? min(base, availableWidth * phoneShare) : base
        guard isAccessibilitySize, known else { return resting }
        return max(resting, min(availableWidth * accessibilityShare, resting * accessibilityGrowth))
    }
}

/// Which of the rows a phone draws a backdrop behind: the page scrolls the rows, so only the part in sight is drawn.
enum TimelineRowsWindow {
    /// `rows` is the rows' frame in the page's scroll view, whose own height is `page`; the part in sight is returned in the
    /// rows' coordinates, widened by `margin` on each side so a fast scroll never outruns the drawing.
    static func inSight(rows: CGRect, page: CGFloat, margin: CGFloat) -> ClosedRange<CGFloat> {
        let top = min(rows.height, max(0, -rows.minY - margin))
        let bottom = max(top, min(rows.height, page - rows.minY + margin))
        return top.rounded(.down)...bottom.rounded(.up)
    }
}

enum TimelineScale {
    /// The scale's two lines over the days `from` to `to`: months over days or weeks, years over months or quarters.
    static func ticks(
        zoom: TimelineZoom, from: Int, to: Int, weekStart: Int
    ) -> (top: [TimelineTick], bottom: [TimelineTick]) {
        let months = between(from, to, start: TimelineDays.monthStart) { TimelineDays.monthsLater($0, months: 1) }
        switch zoom {
        case .day:
            return (months, between(from, to, start: { $0 }, next: { $0 + 1 }))
        case .week:
            let weeks = between(
                from, to, start: { TimelineDays.weekOf($0, weekStart: weekStart) },
                next: { $0 + TimelineDays.daysInWeek })
            return (months, weeks)
        case .month:
            return (years(from, to), months)
        case .quarter:
            let quarters = between(from, to, start: TimelineDays.quarterStart) {
                TimelineDays.monthsLater($0, months: 3)
            }
            return (years(from, to), quarters)
        }
    }

    /// Each Saturday whose weekend touches the days `from` to `to`: the grid shades it and the Sunday after.
    static func weekends(from: Int, to: Int) -> [Int] {
        var saturday = from - ((TimelineDays.weekday(from) - 6) % 7 + 7) % 7
        if saturday + 1 < from { saturday += TimelineDays.daysInWeek }
        var found: [Int] = []
        while saturday <= to {
            found.append(saturday)
            saturday += TimelineDays.daysInWeek
        }
        return found
    }

    /// Where a label of the scale's day line starts, or nil when it cannot be shown whole. A label whose stretch began
    /// before the viewport slides in from the edge while the rest of the stretch has room for it; one that would be cut
    /// by either edge is left out, so no half-word shows ("7" for "Dec 7", TL-4).
    static func labelX(
        start: CGFloat, span: CGFloat, labelWidth: CGFloat, viewport: CGFloat, inset: CGFloat, centered: Bool
    ) -> CGFloat? {
        guard labelWidth + inset <= span else { return nil }
        var x = centered ? start + (span - labelWidth) / 2 : start + inset
        if !centered { x = max(x, inset) }
        guard x + labelWidth + inset <= start + span || centered else { return nil }
        guard x >= 0, x + labelWidth <= viewport else { return nil }
        return x
    }

    private static func years(_ from: Int, _ to: Int) -> [TimelineTick] {
        between(from, to, start: TimelineDays.yearStart) { TimelineDays.monthsLater($0, months: 12) }
    }

    private static func between(
        _ from: Int, _ to: Int, start: (Int) -> Int, next: (Int) -> Int
    ) -> [TimelineTick] {
        var ticks: [TimelineTick] = []
        var day = start(from)
        while day <= to {
            let after = next(day)
            ticks.append(TimelineTick(day: day, days: after - day))
            day = after
        }
        return ticks
    }
}

/// Where days are on the grid: the first day drawn and the width of one.
struct TimelineGeometry: Equatable, Sendable {
    let first: Int
    let last: Int
    let dayWidth: CGFloat

    var dayCount: Int { last - first + 1 }
    var width: CGFloat { CGFloat(dayCount) * dayWidth }

    /// The left edge of a day.
    func x(_ day: Int) -> CGFloat { CGFloat(day - first) * dayWidth }

    /// The day under a point `x` into the grid.
    func day(at x: CGFloat) -> Int { first + Int((x / dayWidth).rounded(.down)) }

    /// The left edge and width of a span, never narrower than `minimum` so a day stays visible at the farthest zoom.
    func frame(of span: TimelineSpan, minimum: CGFloat) -> (x: CGFloat, width: CGFloat) {
        (x(span.start), max(minimum, CGFloat(span.length) * dayWidth))
    }

    /// Days the grid shows before the first item and after the last, and around today.
    static let leadDays = 21
    static let trailDays = 42
    static let todayBefore = 14
    static let todayAfter = 30
    static let emptyBefore = 30
    static let emptyAfter = 90

    /// The days the grid spans: every span with room around it, today always within, from a week's first day.
    static func range(spans: [TimelineSpan], today: Int, weekStart: Int) -> (first: Int, last: Int) {
        var low = spans.map(\.start).min() ?? (today - emptyBefore)
        var high = spans.map(\.end).max() ?? (today + emptyAfter)
        low = min(low, today - todayBefore)
        high = max(high, today + todayAfter)
        return (TimelineDays.weekOf(low - leadDays, weekStart: weekStart), high + trailDays)
    }
}

/// A bar's two ends: the start day on the left, the due day on the right.
enum TimelineEdge: Sendable {
    case start
    case end
}

/// What a drag or a key does to an item's days (D-407, D-408, D-412).
enum TimelineMove {
    /// The whole days a pointer moved `distance` points is: a bar sits on a day, never between two.
    static func daysDragged(distance: CGFloat, dayWidth: CGFloat) -> Int {
        guard dayWidth > 0 else { return 0 }
        return Int((distance / dayWidth).rounded())
    }

    /// The days an edge is dragged, stopped a day short of the other edge: a bar is never shorter than one day.
    static func edgeDays(_ days: Int, edge: TimelineEdge, length: Int) -> Int {
        switch edge {
        case .start: min(days, length - 1)
        case .end: max(days, 1 - length)
        }
    }

    /// Both days moved `count` days; a day the item does not have stays absent (an assumed start is never written).
    static func moved(_ dates: WorkItemDays, by count: Int) -> WorkItemDays? {
        guard count != 0, dates.startsOn != nil || dates.dueOn != nil else { return nil }
        return WorkItemDays(
            startsOn: shifted(dates.startsOn, by: count),
            dueOn: shifted(dates.dueOn, by: count))
    }

    /// One end moved `count` days and the other kept: the start stops on the due day and the due day on the start. An end the
    /// item has no day for is not moved, and a move that comes to nothing is nil.
    static func resized(_ dates: WorkItemDays, edge: TimelineEdge, by count: Int) -> WorkItemDays? {
        switch edge {
        case .start:
            guard let was = TimelineDays.number(dates.startsOn) else { return nil }
            var start = was + count
            if let due = TimelineDays.number(dates.dueOn) { start = min(start, due) }
            return start == was ? nil : WorkItemDays(startsOn: TimelineDays.key(start), dueOn: dates.dueOn)
        case .end:
            guard let was = TimelineDays.number(dates.dueOn) else { return nil }
            var due = was + count
            if let start = TimelineDays.number(dates.startsOn) { due = max(due, start) }
            return due == was ? nil : WorkItemDays(startsOn: dates.startsOn, dueOn: TimelineDays.key(due))
        }
    }

    /// The keys on a focused bar: Left and Right a day, Shift a week; Option the due day alone, Command the start alone.
    static func afterKey(
        _ dates: WorkItemDays, forward: Bool, shift: Bool, option: Bool, command: Bool
    ) -> WorkItemDays? {
        // Command with Option is the system's; it is left to it.
        if command && option { return nil }
        let count = (forward ? 1 : -1) * (shift ? TimelineDays.daysInWeek : 1)
        if command { return resized(dates, edge: .start, by: count) }
        if option { return resized(dates, edge: .end, by: count) }
        return moved(dates, by: count)
    }

    /// Both days moved together so the item is due on `day` (or starts on it, when it has no due day): Move to Today, as
    /// the Calendar's does it. Nil when it is already there or has no day to move.
    static func placed(_ dates: WorkItemDays, on day: Int) -> WorkItemDays? {
        guard let anchor = TimelineDays.number(dates.dueOn) ?? TimelineDays.number(dates.startsOn) else { return nil }
        return moved(dates, by: day - anchor)
    }

    private static func shifted(_ key: String?, by count: Int) -> String? {
        TimelineDays.number(key).map { TimelineDays.key($0 + count) }
    }
}

/// What a branch rolls up: the days everything under it spans, and how many of the items under it are done.
struct TimelineRollup: Equatable, Sendable {
    var start: Int?
    var end: Int?
    var done: Int
    var total: Int
}

/// Everything the grid draws, made once per change of the items, today, the zoom or a fold: a scroll or a drag reads it.
struct TimelinePlan: Sendable {
    struct Row: Identifiable, Sendable {
        let item: WorkItem
        let depth: Int
        let isParent: Bool
        let isOpen: Bool
        /// A leaf's own days; a parent's are its `rollup`.
        let span: TimelineSpan?
        let rollup: TimelineRollup?

        var id: Uuid { item.id }
    }

    let rows: [Row]
    /// Leaf items with neither day, for the No dates tray.
    let undated: [WorkItem]
    let geometry: TimelineGeometry
    let today: Int
    let weekStart: Int
    /// Whether anything at all is on a day.
    let hasDates: Bool

    /// The outline as the List draws its tree. An item whose parent is not among `items` (filtered out) is a root.
    static func make(
        items: [WorkItem], todayKey: String, zoom: TimelineZoom, weekStart: Int, collapsed: Set<Uuid>
    ) -> TimelinePlan {
        let today = TimelineDays.number(todayKey) ?? 0
        let present = Set(items.map(\.id))
        var children: [Uuid: [WorkItem]] = [:]
        var roots: [WorkItem] = []
        for item in items {
            if let parent = item.parentId, parent != item.id, present.contains(parent) {
                children[parent, default: []].append(item)
            } else {
                roots.append(item)
            }
        }

        var rollups: [Uuid: TimelineRollup] = [:]
        var visiting: Set<Uuid> = []
        func rollup(_ id: Uuid) -> TimelineRollup? {
            if let known = rollups[id] { return known }
            guard let below = children[id], !below.isEmpty, visiting.insert(id).inserted else { return nil }
            var made = TimelineRollup(start: nil, end: nil, done: 0, total: 0)
            for child in below {
                made.total += 1
                if child.state == .done { made.done += 1 }
                let inner = rollup(child.id)
                let own = TimelineSpan.of(child)
                for (start, end) in [(own?.start, own?.end), (inner?.start, inner?.end)] {
                    guard let start, let end else { continue }
                    made.start = min(made.start ?? start, start)
                    made.end = max(made.end ?? end, end)
                }
                if let inner {
                    made.done += inner.done
                    made.total += inner.total
                }
            }
            rollups[id] = made
            return made
        }

        var rows: [Row] = []
        var spans: [TimelineSpan] = []
        var undated: [WorkItem] = []
        var walked: Set<Uuid> = []
        func walk(_ level: [WorkItem], depth: Int) {
            for item in level where walked.insert(item.id).inserted {
                let isParent = !(children[item.id] ?? []).isEmpty
                let isOpen = isParent && !collapsed.contains(item.id)
                let summary = isParent ? rollup(item.id) : nil
                let span = isParent ? nil : TimelineSpan.of(item)
                if let span { spans.append(span) }
                if let summary, let start = summary.start, let end = summary.end {
                    spans.append(TimelineSpan(kind: .bar, start: start, end: end))
                }
                if !isParent && span == nil { undated.append(item) }
                rows.append(
                    Row(item: item, depth: depth, isParent: isParent, isOpen: isOpen, span: span, rollup: summary))
                if isParent {
                    if isOpen {
                        walk(children[item.id] ?? [], depth: depth + 1)
                    } else {
                        collectHidden(children[item.id] ?? [])
                    }
                }
            }
        }
        // A folded branch's items are not rows, but their days still widen the grid and the undated still go to the tray.
        func collectHidden(_ level: [WorkItem]) {
            for item in level where walked.insert(item.id).inserted {
                let below = children[item.id] ?? []
                if below.isEmpty {
                    if let span = TimelineSpan.of(item) { spans.append(span) } else { undated.append(item) }
                } else {
                    collectHidden(below)
                }
            }
        }
        walk(roots, depth: 0)
        // Anything a parent loop kept from the roots still gets its row.
        walk(items.filter { !walked.contains($0.id) }, depth: 0)

        let range = TimelineGeometry.range(spans: spans, today: today, weekStart: weekStart)
        return TimelinePlan(
            rows: rows,
            undated: undated,
            geometry: TimelineGeometry(first: range.first, last: range.last, dayWidth: zoom.dayWidth),
            today: today,
            weekStart: weekStart,
            hasDates: !spans.isEmpty)
    }
}

/// The day a zoom keeps in the middle of the grid (IPD-14): the focused bar's start, else today when it is in sight, else
/// the day in the middle of what was in sight.
enum TimelineZoomAnchor {
    static func day(focused: Int?, today: Int, visible: ClosedRange<Int>) -> Int {
        if let focused { return focused }
        if visible.contains(today) { return today }
        return visible.lowerBound + (visible.upperBound - visible.lowerBound) / 2
    }
}

/// A key that walks the Timeline's outline as the List's tree is walked (D-398).
enum TimelineWalkKey: Sendable {
    case up, down, home, end, pageUp, pageDown, left, right
}

/// What a walking key does: move the focus to a row, open or close a branch, or nothing.
enum TimelineWalk: Equatable, Sendable {
    case focus(Uuid)
    case toggle(Uuid)
    case none

    /// Up and Down a row, Home and End the first and last, Page Up and Down `page` rows; Right opens a closed branch and
    /// steps into an open one, Left closes an open branch and steps out to the row's parent. With nothing focused, a key
    /// down the list starts at the first row and one up it at the last.
    static func after(_ key: TimelineWalkKey, from focused: Uuid?, rows: [TimelinePlan.Row], page: Int) -> TimelineWalk
    {
        guard !rows.isEmpty else { return .none }
        guard let focused, let index = rows.firstIndex(where: { $0.id == focused }) else {
            switch key {
            case .down, .home, .pageDown, .right: return .focus(rows[0].id)
            case .up, .end, .pageUp, .left: return .focus(rows[rows.count - 1].id)
            }
        }
        let row = rows[index]
        let last = rows.count - 1
        func to(_ target: Int) -> TimelineWalk {
            let clamped = min(last, max(0, target))
            return clamped == index ? .none : .focus(rows[clamped].id)
        }
        switch key {
        case .up: return to(index - 1)
        case .down: return to(index + 1)
        case .home: return to(0)
        case .end: return to(last)
        case .pageUp: return to(index - max(1, page))
        case .pageDown: return to(index + max(1, page))
        case .right:
            guard row.isParent else { return .none }
            if !row.isOpen { return .toggle(row.id) }
            return index < last && rows[index + 1].depth > row.depth ? .focus(rows[index + 1].id) : .none
        case .left:
            if row.isParent && row.isOpen { return .toggle(row.id) }
            guard let parent = rows[..<index].lastIndex(where: { $0.depth < row.depth }) else { return .none }
            return .focus(rows[parent].id)
        }
    }
}

extension TimelineZoom {
    /// A pinch past this much closer or farther steps to the next zoom (D-398).
    static let pinchStep: CGFloat = 1.25

    /// The zoom a finished pinch of `magnification` lands on: one step closer for a spread, one farther for a pinch, this
    /// one for a pinch too small to mean either.
    func afterPinch(_ magnification: CGFloat) -> TimelineZoom {
        if magnification >= Self.pinchStep { return closer }
        if magnification <= 1 / Self.pinchStep { return farther }
        return self
    }
}
