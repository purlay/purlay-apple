import Foundation
import PurlayContract

/// A workspace day as whole days from 1970-01-01, read from and written to its civil `YYYY-MM-DD` key (D-406).
///
/// The arithmetic is the proleptic Gregorian calendar on integers, so no clock and no time zone takes part: a day is the
/// workspace's day wherever the device is.
enum CivilDay {
    /// Days in a week.
    static let week = 7

    /// The day a `YYYY-MM-DD` key names, or `nil` for a key that is not a real day.
    static func number(_ key: String?) -> Int? {
        guard let key, key.count == 10 else { return nil }
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
            let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
            (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        let number = from(year: year, month: month, day: day)
        let back = components(number)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return number
    }

    /// The `YYYY-MM-DD` key of a day.
    static func key(_ number: Int) -> String {
        let parts = components(number)
        return padded(parts.year, 4) + "-" + padded(parts.month, 2) + "-" + padded(parts.day, 2)
    }

    /// The day of a year, a month (1–12) and a day of the month.
    static func from(year: Int, month: Int, day: Int) -> Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let monthFromMarch = (month + 9) % 12
        let dayOfYear = (153 * monthFromMarch + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The year, month (1–12) and day of the month of a day.
    static func components(_ number: Int) -> (year: Int, month: Int, day: Int) {
        let shifted = number + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthFromMarch = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthFromMarch + 2) / 5 + 1
        let month = monthFromMarch < 10 ? monthFromMarch + 3 : monthFromMarch - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    /// The weekday as Foundation counts it: 1 is Sunday, 7 is Saturday. 1970-01-01 was a Thursday.
    static func weekday(_ number: Int) -> Int {
        ((number % week + week) % week + 4) % week + 1
    }

    /// The first day of the week holding `number`, the week starting on `firstWeekday` (1 Sunday … 7 Saturday).
    static func weekStart(of number: Int, firstWeekday: Int) -> Int {
        number - (weekday(number) - firstWeekday + week) % week
    }

    /// The first day of the month `months` from the one holding `number` (0 for its own).
    static func monthStart(of number: Int, adding months: Int = 0) -> Int {
        let parts = components(number)
        let index = parts.year * 12 + (parts.month - 1) + months
        let year = index >= 0 ? index / 12 : (index - 11) / 12
        return from(year: year, month: index - year * 12 + 1, day: 1)
    }

    /// The month a day is in, as a number that orders: year × 12 + month.
    static func monthIndex(_ number: Int) -> Int {
        let parts = components(number)
        return parts.year * 12 + parts.month - 1
    }

    /// The same day of the month `months` away, or that month's last day when it is shorter.
    static func adding(months: Int, to number: Int) -> Int {
        let start = monthStart(of: number, adding: months)
        let length = monthStart(of: start, adding: 1) - start
        return start + min(components(number).day, length) - 1
    }

    /// A day as a `Date` at midnight UTC, to be formatted in UTC so a device's zone never moves it.
    static func date(_ number: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(number) * 86_400)
    }

    private static func padded(_ value: Int, _ width: Int) -> String {
        let raw = String(max(0, value))
        return raw.count >= width ? raw : String(repeating: "0", count: width - raw.count) + raw
    }
}

/// Month or week: what the Calendar draws.
enum CalendarMode: String, CaseIterable, Identifiable, Sendable {
    case month
    case week

    var id: String { rawValue }
}

/// An item on the Calendar: the days it is drawn over, and how.
struct CalendarEntry: Hashable, Sendable, Identifiable {
    let item: WorkItem
    let first: Int
    let last: Int
    /// Drawn from its start to its due day: both are known and spans are on.
    let ranged: Bool
    /// Its start and due days as it has them, whatever it is drawn as.
    let start: Int?
    let due: Int?

    var id: Uuid { item.id }
    /// The item's number orders ties so a draw is stable; one without a number goes last.
    var order: Int { item.number ?? Int.max }
}

/// One part of an item in one week: the columns it covers (0 at the week's first day), what it goes on past, its lane. An
/// item a full day interrupts has more than one part in a week, so a part is known by its item and its first column.
struct CalendarSegment: Hashable, Sendable, Identifiable {
    struct ID: Hashable, Sendable {
        let item: Uuid
        let from: Int
    }

    let entry: CalendarEntry
    let from: Int
    let to: Int
    let continuesBefore: Bool
    let continuesAfter: Bool
    /// The lane from the top; -1 for one that is not drawn.
    let lane: Int

    var id: ID { ID(item: entry.id, from: from) }
    /// Not drawn: the day's "+n more" counts it.
    var hidden: Bool { lane < 0 }
    var span: Int { to - from + 1 }

    /// This part without the days `dropped` says, which are not drawn: the runs between them keep its lane and say they go
    /// on where a dropped day is beside them.
    func split(dropping dropped: (Int) -> Bool) -> [CalendarSegment] {
        var parts: [CalendarSegment] = []
        var column = from
        while column <= to {
            let drop = dropped(column)
            var end = column
            while end < to && dropped(end + 1) == drop { end += 1 }
            parts.append(
                CalendarSegment(
                    entry: entry, from: column, to: end, continuesBefore: column > from || continuesBefore,
                    continuesAfter: end < to || continuesAfter, lane: drop ? -1 : lane))
            column = end + 1
        }
        return parts
    }
}

/// An item cut to one week, before it has a lane.
struct CalendarCut {
    let entry: CalendarEntry
    let from: Int
    let to: Int
    let continuesBefore: Bool
    let continuesAfter: Bool

    var columns: ClosedRange<Int> { from...to }

    /// The part of it over `columns` in `lane` (-1 for not drawn), going on past whichever of its ends it does not reach.
    func part(_ columns: ClosedRange<Int>, lane: Int) -> CalendarSegment {
        CalendarSegment(
            entry: entry, from: columns.lowerBound, to: columns.upperBound,
            continuesBefore: columns.lowerBound > from || continuesBefore,
            continuesAfter: columns.upperBound < to || continuesAfter, lane: lane)
    }

    /// Whether the item is drawn over more than one day, whatever part of it this week holds.
    var isSpan: Bool { entry.first < entry.last }

    /// A span takes the first lanes, so it is one continuous bar across the week and a busy day never cuts it in pieces
    /// (that day's chips go to "+n more"); among spans and among chips what ends in the week comes first, so a due day is
    /// kept before one that goes on (D-406); what goes on past it, the longer first. Ties by number.
    static func precedes(_ left: CalendarCut, _ right: CalendarCut) -> Bool {
        if left.isSpan != right.isSpan { return left.isSpan }
        if left.continuesAfter != right.continuesAfter { return !left.continuesAfter }
        if left.continuesAfter {
            if left.from != right.from { return left.from < right.from }
            if left.entry.last != right.entry.last { return left.entry.last > right.entry.last }
        } else {
            if left.to != right.to { return left.to < right.to }
            if left.from != right.from { return left.from < right.from }
        }
        return left.entry.order < right.entry.order
    }
}

/// Which of a week's days each lane holds something on, up to `capacity` lanes (`nil` for no cap).
struct CalendarLanes {
    let capacity: Int?
    private var taken: [[Bool]] = []

    init(capacity: Int?) {
        self.capacity = capacity
    }

    private func isFree(_ lane: Int, _ column: Int) -> Bool {
        lane >= taken.count || !taken[lane][column]
    }

    private func allows(_ lane: Int) -> Bool {
        capacity.map { lane < $0 } ?? true
    }

    /// The first lane free on every one of `columns`; with no cap there always is one.
    func firstFree(_ columns: ClosedRange<Int>) -> Int? {
        var lane = 0
        while allows(lane) {
            if columns.allSatisfy({ isFree(lane, $0) }) { return lane }
            lane += 1
        }
        return nil
    }

    /// The lane free from `from` for the most days up to `to`, the top one of equals, and the last of those days; nil when
    /// every lane holds something on `from`.
    func longestFree(from: Int, to: Int) -> (lane: Int, end: Int)? {
        var best: (lane: Int, end: Int)?
        var lane = 0
        while allows(lane) && lane <= taken.count {
            if isFree(lane, from) {
                var end = from
                while end < to && isFree(lane, end + 1) { end += 1 }
                if best.map({ end > $0.end }) ?? true { best = (lane, end) }
            }
            lane += 1
        }
        return best
    }

    mutating func take(_ columns: ClosedRange<Int>, lane: Int) {
        while taken.count <= lane { taken.append(Array(repeating: false, count: CivilDay.week)) }
        for column in columns { taken[lane][column] = true }
    }
}

/// One week's chips in lanes, and what each day holds and cannot show.
struct CalendarWeekLayout: Equatable, Sendable {
    let segments: [CalendarSegment]
    /// How many items touch each of the week's days.
    let counts: [Int]
    /// How many of them each day's "+n more" says: those not drawn.
    let more: [Int]
    /// The lanes in use.
    let lanes: Int

    var visible: [CalendarSegment] { segments.filter { !$0.hidden } }
}

/// A day of a phone's agenda: a day with something starting or falling due on it (the chosen day always), and those items.
struct CalendarAgendaDay: Hashable, Sendable, Identifiable {
    let day: Int
    let entries: [CalendarEntry]

    var id: Int { day }

    /// The day's rows, each known by its day and its item: an item that starts on one day and is due on another is in two
    /// sections, and one identity for both left the second section empty (IPD-03).
    var rows: [CalendarAgendaRow] {
        entries.map { CalendarAgendaRow(day: day, entry: $0) }
    }
}

/// One item under one day of the agenda.
struct CalendarAgendaRow: Hashable, Sendable, Identifiable {
    let day: Int
    let entry: CalendarEntry

    var id: String { "\(day):\(entry.id.value)" }
}

/// A key that moves the chosen day.
enum CalendarDayKey: Sendable {
    case previousDay, nextDay, previousWeek, nextWeek, weekStart, weekEnd, previousPage, nextPage
}

/// The Calendar's arithmetic (D-406), pure: no SwiftUI, no clock.
///
/// - What an item is drawn as: from its start to its due day when it has both and "Show spans" is on, else on its due day,
///   else on its start. A container (a type that `contains`) is never drawn; an item with neither day is in No dates.
/// - A week's lanes: each item that touches the week is cut to it, laid in the first lane free for all its days, a span
///   first so it is one bar across the week, then what falls due in the week. A month's week holds as many lanes as its
///   height does, the last one kept for "+n more" on a day that has more than it can show. One that finds no lane free over
///   all its days is drawn over the days that have room and counted in "+n more" on the others; the web hides it from the
///   whole week.
/// - A move shifts both days by the same number of days, so an item keeps its length.
enum CalendarLayout {
    /// A month is drawn as six weeks, so switching months never changes the grid's height.
    static let monthWeeks = 6
    /// The agenda on a phone reaches this many days past the chosen one.
    static let agendaDays = 21
    /// A month's week holds at least this many lanes, the last of them for "+n more".
    static let leastLanes = 2

    /// The days an item is drawn over; `nil` for one with neither day.
    static func entry(for item: WorkItem, showSpans: Bool) -> CalendarEntry? {
        let start = CivilDay.number(item.startsOn)
        let due = CivilDay.number(item.dueOn)
        switch (start, due) {
        case (let start?, let due?):
            let ranged = showSpans && start <= due
            return CalendarEntry(
                item: item, first: ranged ? start : due, last: due, ranged: ranged, start: start, due: due)
        case (nil, let due?):
            return CalendarEntry(item: item, first: due, last: due, ranged: false, start: nil, due: due)
        case (let start?, nil):
            return CalendarEntry(item: item, first: start, last: start, ranged: false, start: start, due: nil)
        case (nil, nil):
            return nil
        }
    }

    /// Every drawn item, in the order given; containers left out.
    static func entries(
        _ items: [WorkItem], isContainer: (WorkItem) -> Bool, showSpans: Bool
    ) -> [CalendarEntry] {
        items.compactMap { item in
            isContainer(item) ? nil : entry(for: item, showSpans: showSpans)
        }
    }

    /// The items with neither a start nor a due day, containers left out, by number.
    static func undated(_ items: [WorkItem], isContainer: (WorkItem) -> Bool) -> [WorkItem] {
        items
            .filter { !isContainer($0) && CivilDay.number($0.startsOn) == nil && CivilDay.number($0.dueOn) == nil }
            .sorted { ($0.number ?? Int.max) < ($1.number ?? Int.max) }
    }

    /// The first day of each week a month is drawn over: six, from the week its first day is in.
    static func monthWeekStarts(anchor: Int, firstWeekday: Int) -> [Int] {
        let first = CivilDay.weekStart(of: CivilDay.monthStart(of: anchor), firstWeekday: firstWeekday)
        return (0..<monthWeeks).map { first + $0 * CivilDay.week }
    }

    /// The days of the week starting on `first`.
    static func days(ofWeek first: Int) -> [Int] {
        Array(first..<(first + CivilDay.week))
    }

    /// The entries by the week they touch, in one pass, so a week's layout reads only its own.
    static func bucketByWeek(_ entries: [CalendarEntry], weekStarts: [Int]) -> [[CalendarEntry]] {
        var buckets = Array(repeating: [CalendarEntry](), count: weekStarts.count)
        guard let firstWeek = weekStarts.first, !weekStarts.isEmpty else { return buckets }
        for entry in entries {
            let from = max(0, floorDivide(entry.first - firstWeek, CivilDay.week))
            let to = min(weekStarts.count - 1, floorDivide(entry.last - firstWeek, CivilDay.week))
            guard from <= to else { continue }
            for index in from...to { buckets[index].append(entry) }
        }
        return buckets
    }

    /// One week's chips in lanes. `maxLanes` is how many lanes the week's height holds (the last kept for "+n more" where a
    /// day has more than that), or `nil` for as many as it takes (the week view).
    ///
    /// A cut that finds no lane free over all its days is not dropped whole: it is drawn over the days where a lane is free
    /// and counted in "+n more" on the others, so a span is never hidden from a day that has room for it (REG-04). One day
    /// full of due chips used to hide every span across it from the whole week, leaving its other days empty under
    /// "+n more".
    static func layoutWeek(weekStart: Int, entries: [CalendarEntry], maxLanes: Int?) -> CalendarWeekLayout {
        var counts = Array(repeating: 0, count: CivilDay.week)
        var cuts: [CalendarCut] = []
        let weekEnd = weekStart + CivilDay.week - 1
        for entry in entries where entry.last >= weekStart && entry.first <= weekEnd {
            let cut = CalendarCut(
                entry: entry, from: max(entry.first, weekStart) - weekStart, to: min(entry.last, weekEnd) - weekStart,
                continuesBefore: entry.first < weekStart, continuesAfter: entry.last > weekEnd)
            for column in cut.columns { counts[column] += 1 }
            cuts.append(cut)
        }
        cuts.sort(by: CalendarCut.precedes)

        var lanes = CalendarLanes(capacity: maxLanes)
        var parts: [CalendarSegment] = []
        var leftover: [CalendarCut] = []
        // Whole first: every cut that fits a lane over all its days takes it, so a chip is cut no more than it must be.
        for cut in cuts {
            if let lane = lanes.firstFree(cut.columns) {
                lanes.take(cut.columns, lane: lane)
                parts.append(cut.part(cut.columns, lane: lane))
            } else {
                leftover.append(cut)
            }
        }
        // Then what did not fit, a run of days at a time, in the lane that stays free longest.
        for cut in leftover {
            var column = cut.from
            while column <= cut.to {
                if let free = lanes.longestFree(from: column, to: cut.to) {
                    lanes.take(column...free.end, lane: free.lane)
                    parts.append(cut.part(column...free.end, lane: free.lane))
                    column = free.end + 1
                } else {
                    var end = column
                    while end < cut.to && lanes.longestFree(from: end + 1, to: end + 1) == nil { end += 1 }
                    parts.append(cut.part(column...end, lane: -1))
                    column = end + 1
                }
            }
        }
        // A day with something not drawn gives its last lane to "+n more": a part there gives up that day and keeps the
        // rest. A day it gives up already has something not drawn, so no other day is changed and one pass is enough.
        if let maxLanes {
            var hiddenOn = Array(repeating: false, count: CivilDay.week)
            for part in parts where part.hidden {
                for column in part.from...part.to { hiddenOn[column] = true }
            }
            parts = parts.flatMap { part -> [CalendarSegment] in
                guard !part.hidden, part.lane == maxLanes - 1 else { return [part] }
                return part.split { hiddenOn[$0] }
            }
        }

        var shown = Array(repeating: 0, count: CivilDay.week)
        var used = 0
        for part in parts where !part.hidden {
            used = max(used, part.lane + 1)
            for column in part.from...part.to { shown[column] += 1 }
        }
        let more = zip(counts, shown).map { $0 - $1 }
        return CalendarWeekLayout(segments: parts, counts: counts, more: more, lanes: used)
    }

    /// How many lanes a month's week holds: its height under the day's number, over a lane's height, at least two.
    static func laneCapacity(rowHeight: Double, headerHeight: Double, laneHeight: Double) -> Int {
        guard laneHeight > 0 else { return leastLanes }
        let fit = Int(((rowHeight - headerHeight) / laneHeight).rounded(.down))
        return max(leastLanes, fit)
    }

    /// The week's column under a point `x` from the week's leading edge, kept inside the week.
    static func column(at x: Double, columnWidth: Double) -> Int {
        guard columnWidth > 0, x.isFinite else { return 0 }
        return min(CivilDay.week - 1, max(0, Int((x / columnWidth).rounded(.down))))
    }

    /// The entries that touch a day, what falls due that day first, then by number.
    static func entries(on day: Int, in entries: [CalendarEntry]) -> [CalendarEntry] {
        entries
            .filter { $0.first <= day && $0.last >= day }
            .sorted { left, right in
                let leftDue = left.last == day
                let rightDue = right.last == day
                if leftDue != rightDue { return leftDue }
                return left.order < right.order
            }
    }

    /// The days an item has after it moves `count` days: each it has is shifted, so its length is kept.
    static func moved(_ dates: WorkItemDays, by count: Int) -> WorkItemDays {
        WorkItemDays(
            startsOn: CivilDay.number(dates.startsOn).map { CivilDay.key($0 + count) },
            dueOn: CivilDay.number(dates.dueOn).map { CivilDay.key($0 + count) })
    }

    /// The days an item has once dropped on `dropDay`, grabbed on `grabDay`: moved by the days between them; one with no days
    /// (from No dates, `grabDay` is `nil`) is due on the drop day.
    static func dropped(_ dates: WorkItemDays, grabDay: Int?, dropDay: Int) -> WorkItemDays {
        let hasDays = CivilDay.number(dates.startsOn) != nil || CivilDay.number(dates.dueOn) != nil
        guard hasDays, let grabDay else {
            return WorkItemDays(startsOn: dates.startsOn, dueOn: CivilDay.key(dropDay))
        }
        return moved(dates, by: dropDay - grabDay)
    }

    /// The days an item has once put on one day: a due day keeps its distance to its start; a start alone moves to it.
    static func placed(_ dates: WorkItemDays, on day: Int) -> WorkItemDays {
        if let due = CivilDay.number(dates.dueOn) { return moved(dates, by: day - due) }
        if let start = CivilDay.number(dates.startsOn) { return moved(dates, by: day - start) }
        return WorkItemDays(startsOn: nil, dueOn: CivilDay.key(day))
    }

    /// Where a key moves the chosen day; a page is a month in the month view and a week in the week view.
    static func day(after key: CalendarDayKey, from day: Int, firstWeekday: Int, mode: CalendarMode) -> Int {
        switch key {
        case .previousDay: day - 1
        case .nextDay: day + 1
        case .previousWeek: day - CivilDay.week
        case .nextWeek: day + CivilDay.week
        case .weekStart: CivilDay.weekStart(of: day, firstWeekday: firstWeekday)
        case .weekEnd: CivilDay.weekStart(of: day, firstWeekday: firstWeekday) + CivilDay.week - 1
        case .previousPage: mode == .month ? CivilDay.adding(months: -1, to: day) : day - CivilDay.week
        case .nextPage: mode == .month ? CivilDay.adding(months: 1, to: day) : day + CivilDay.week
        }
    }

    /// A phone's agenda: each day from `from` for three weeks with an item starting or falling due on it, the chosen day
    /// always, its items what falls due first.
    static func agenda(_ entries: [CalendarEntry], from: Int) -> [CalendarAgendaDay] {
        let until = from + agendaDays
        var byDay: [Int: [CalendarEntry]] = [:]
        for entry in entries {
            let days = Set([entry.start, entry.due].compactMap { $0 })
            for day in days where day >= from && day < until {
                byDay[day, default: []].append(entry)
            }
        }
        return (from..<until).compactMap { day in
            guard let held = byDay[day] else {
                return day == from ? CalendarAgendaDay(day: day, entries: []) : nil
            }
            let sorted = held.sorted { left, right in
                let leftDue = left.due == day
                let rightDue = right.due == day
                if leftDue != rightDue { return leftDue }
                return left.order < right.order
            }
            return CalendarAgendaDay(day: day, entries: sorted)
        }
    }

    /// How many items fall due on each day of `days`, and whether one of them is late (open, its due day before today).
    static func dueMarks(
        _ entries: [CalendarEntry], days: ClosedRange<Int>, today: Int, isOpen: (WorkItem) -> Bool
    ) -> [Int: (count: Int, late: Bool)] {
        var marks: [Int: (count: Int, late: Bool)] = [:]
        for entry in entries {
            guard let due = entry.due, days.contains(due) else { continue }
            let late = due < today && isOpen(entry.item)
            let held = marks[due] ?? (0, false)
            marks[due] = (held.count + 1, held.late || late)
        }
        return marks
    }

    /// The days an open item is late: from its due day to today; 0 for one not late.
    static func daysLate(_ entry: CalendarEntry, today: Int, isOpen: Bool) -> Int {
        guard isOpen, let due = entry.due, due < today else { return 0 }
        return today - due
    }

    /// The project's current stage, where a task made on the Calendar goes: of the open containers at the top, the one due
    /// first, else the first made (the web's `currentStageOf`).
    static func currentStage(_ items: [WorkItem], isContainer: (WorkItem) -> Bool) -> WorkItem? {
        let open = items.filter { $0.parentId == nil && $0.state == .open && isContainer($0) }
        let dated = open.filter { CivilDay.number($0.dueOn) != nil }
        return (dated.isEmpty ? open : dated).min { left, right in
            if left.dueOn != right.dueOn { return (left.dueOn ?? "") < (right.dueOn ?? "") }
            return (left.number ?? Int.max) < (right.number ?? Int.max)
        }
    }

    private static func floorDivide(_ value: Int, _ divisor: Int) -> Int {
        value >= 0 ? value / divisor : -((-value + divisor - 1) / divisor)
    }
}

/// What a chip carries when it is dragged: the item, and the day it was grabbed on (none for one from No dates). It travels
/// as plain text in the app, so a drop of anything else is refused when it is read.
struct CalendarDragPayload: Hashable, Sendable {
    private static let prefix = "purlay-calendar-item"

    let itemID: Uuid
    let grabDay: Int?

    var encoded: String {
        [Self.prefix, itemID.value, grabDay.map(String.init) ?? "-"].joined(separator: "|")
    }

    init(itemID: Uuid, grabDay: Int?) {
        self.itemID = itemID
        self.grabDay = grabDay
    }

    init?(_ text: String) {
        let parts = text.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == Self.prefix, let id = Uuid(String(parts[1])) else { return nil }
        if parts[2] == "-" {
            grabDay = nil
        } else if let day = Int(parts[2]) {
            grabDay = day
        } else {
            return nil
        }
        itemID = id
    }
}
