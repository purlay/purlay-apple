import Foundation
import PurlayContract
import Testing

@testable import FeatureProjects

@Suite("Calendar layout")
struct CalendarLayoutTests {
    private static let sunday = 1
    private static let monday = 2

    private func day(_ key: String) -> Int {
        CivilDay.number(key) ?? Int.min
    }

    private func item(
        number: Int, startsOn: String? = nil, dueOn: String? = nil, state: WorkItemState = .open,
        typeID: Uuid? = nil, parentID: Uuid? = nil
    ) -> WorkItem {
        let now = Timestamp(Date(timeIntervalSince1970: 0))
        return WorkItem(
            assigneeId: nil, body: "", bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: now,
            createdBy: nil, depth: 0, dueOn: dueOn, estimateMinutes: nil, id: Uuid(UUID()), number: number,
            parentId: parentID, priority: .none, projectId: nil, rank: nil, remainingMinutes: nil, startsOn: startsOn,
            state: state, statusId: nil, title: "Item \(number)", typeId: typeID, updatedAt: now, updatedBy: nil)
    }

    private func entry(_ item: WorkItem, spans: Bool = true) -> CalendarEntry? {
        CalendarLayout.entry(for: item, showSpans: spans)
    }

    // MARK: Civil days

    @Test("a key is read and written back without any time zone, across leap days and eras")
    func civilDayRoundTrip() {
        #expect(CivilDay.number("1970-01-01") == 0)
        #expect(CivilDay.number("2024-02-29").map(CivilDay.key) == "2024-02-29")
        #expect(CivilDay.number("2023-02-29") == nil)
        #expect(CivilDay.number("2026-13-01") == nil)
        #expect(CivilDay.number("26-12-01") == nil)
        #expect(CivilDay.key(day("1969-12-31")) == "1969-12-31")
        #expect(day("2027-01-01") - day("2026-12-31") == 1)
        #expect(CivilDay.weekday(day("2026-12-19")) == 7)
        #expect(CivilDay.weekday(day("2026-12-20")) == 1)
    }

    @Test("a month later keeps the day of the month, or the month's last day when it is shorter")
    func addingMonths() {
        #expect(CivilDay.key(CivilDay.adding(months: 1, to: day("2026-01-31"))) == "2026-02-28")
        #expect(CivilDay.key(CivilDay.adding(months: -1, to: day("2026-01-15"))) == "2025-12-15")
        #expect(CivilDay.key(CivilDay.adding(months: 12, to: day("2024-02-29"))) == "2025-02-28")
        #expect(CivilDay.key(CivilDay.monthStart(of: day("2026-12-19"), adding: -12)) == "2025-12-01")
    }

    // MARK: The month grid

    @Test("a month is six weeks from the week its first day is in, starting Monday as Turkish does")
    func monthGridMonday() {
        let weeks = CalendarLayout.monthWeekStarts(anchor: day("2026-12-19"), firstWeekday: Self.monday)
        #expect(weeks.count == 6)
        #expect(CivilDay.key(weeks[0]) == "2026-11-30")
        #expect(weeks.allSatisfy { CivilDay.weekday($0) == Self.monday })
        #expect(CivilDay.key(weeks[5] + 6) == "2027-01-10")
    }

    @Test("a month starting Sunday as US English does, and a month whose first day is the week's first")
    func monthGridSunday() {
        let december = CalendarLayout.monthWeekStarts(anchor: day("2026-12-01"), firstWeekday: Self.sunday)
        #expect(CivilDay.key(december[0]) == "2026-11-29")
        #expect(december.allSatisfy { CivilDay.weekday($0) == Self.sunday })
        let november = CalendarLayout.monthWeekStarts(anchor: day("2026-11-30"), firstWeekday: Self.sunday)
        #expect(CivilDay.key(november[0]) == "2026-11-01")
        #expect(CivilDay.key(november[5] + 6) == "2026-12-12")
    }

    // MARK: What an item is drawn as

    @Test("an item is a span with both days and spans on, else a chip on its due day, else on its start")
    func drawnAs() throws {
        let both = item(number: 1, startsOn: "2026-12-14", dueOn: "2026-12-17")
        let span = try #require(entry(both))
        #expect(span.ranged && span.first == day("2026-12-14") && span.last == day("2026-12-17"))
        let chip = try #require(entry(both, spans: false))
        #expect(!chip.ranged && chip.first == day("2026-12-17") && chip.last == chip.first)
        let startOnly = try #require(entry(item(number: 2, startsOn: "2026-12-03")))
        #expect(startOnly.first == day("2026-12-03") && startOnly.due == nil)
        #expect(entry(item(number: 3)) == nil)
    }

    @Test("containers are never drawn and the No dates tray holds only work with neither day")
    func containersAndUndated() {
        let stageType = Uuid(UUID())
        let stage = item(number: 1, dueOn: "2026-12-20", typeID: stageType)
        let undatedStage = item(number: 2, typeID: stageType)
        let dated = item(number: 3, dueOn: "2026-12-20")
        let undated = item(number: 4)
        let isContainer: (WorkItem) -> Bool = { $0.typeId == stageType }
        let items = [stage, undatedStage, dated, undated]
        #expect(
            CalendarLayout.entries(items, isContainer: isContainer, showSpans: true).map(\.item.id) == [dated.id])
        #expect(CalendarLayout.undated(items, isContainer: isContainer).map(\.id) == [undated.id])
    }

    @Test("the current stage is the open container at the top due first, else the first made")
    func currentStage() {
        let stageType = Uuid(UUID())
        let isContainer: (WorkItem) -> Bool = { $0.typeId == stageType }
        let late = item(number: 5, dueOn: "2027-02-01", typeID: stageType)
        let soon = item(number: 7, dueOn: "2027-01-01", typeID: stageType)
        let undated = item(number: 1, typeID: stageType)
        let done = item(number: 2, dueOn: "2026-01-01", state: .done, typeID: stageType)
        #expect(CalendarLayout.currentStage([late, soon, undated, done], isContainer: isContainer)?.id == soon.id)
        #expect(CalendarLayout.currentStage([undated, done], isContainer: isContainer)?.id == undated.id)
        #expect(CalendarLayout.currentStage([item(number: 9)], isContainer: isContainer) == nil)
    }

    // MARK: Spans cut at each week's edge

    @Test("a span is cut at each week's edge and says it goes on past it")
    func spanSplitting() throws {
        let weeks = CalendarLayout.monthWeekStarts(anchor: day("2026-12-01"), firstWeekday: Self.monday)
        let long = try #require(entry(item(number: 1, startsOn: "2026-12-03", dueOn: "2026-12-16")))
        let buckets = CalendarLayout.bucketByWeek([long], weekStarts: weeks)
        #expect(buckets.map(\.count) == [1, 1, 1, 0, 0, 0])

        let first = CalendarLayout.layoutWeek(weekStart: weeks[0], entries: buckets[0], maxLanes: nil)
        let part = try #require(first.segments.first)
        #expect(part.from == 3 && part.to == 6 && !part.continuesBefore && part.continuesAfter)

        let middle = try #require(
            CalendarLayout.layoutWeek(weekStart: weeks[1], entries: buckets[1], maxLanes: nil).segments.first)
        #expect(middle.from == 0 && middle.to == 6 && middle.continuesBefore && middle.continuesAfter)

        let last = try #require(
            CalendarLayout.layoutWeek(weekStart: weeks[2], entries: buckets[2], maxLanes: nil).segments.first)
        #expect(last.from == 0 && last.to == 2 && last.continuesBefore && !last.continuesAfter)
    }

    @Test("an item outside the grid is in no week, and one reaching past it is cut to the grid")
    func bucketsAtTheGridsEdges() throws {
        let weeks = CalendarLayout.monthWeekStarts(anchor: day("2026-12-01"), firstWeekday: Self.monday)
        let before = try #require(entry(item(number: 1, dueOn: "2026-10-01")))
        let across = try #require(entry(item(number: 2, startsOn: "2026-10-01", dueOn: "2026-12-01")))
        let buckets = CalendarLayout.bucketByWeek([before, across], weekStarts: weeks)
        #expect(buckets.map(\.count) == [1, 0, 0, 0, 0, 0])
    }

    @Test("a span takes the first lanes so it stays one bar, and chips follow it, what falls due first")
    func spansFirstLanes() throws {
        let weekStart = day("2026-12-14")
        let span = try #require(entry(item(number: 1, startsOn: "2026-12-14", dueOn: "2026-12-30")))
        let later = try #require(entry(item(number: 3, dueOn: "2026-12-17")))
        let due = try #require(entry(item(number: 2, dueOn: "2026-12-16")))
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: [later, due, span], maxLanes: 3)
        #expect(layout.segments.first { $0.entry.id == span.id }?.lane == 0)
        #expect(layout.segments.first { $0.entry.id == due.id }?.lane == 1)
        #expect(layout.segments.first { $0.entry.id == later.id }?.lane == 1)
    }

    // MARK: "+n more"

    @Test("a day with more than its lanes gives the last lane to +n more, counting what is not drawn")
    func overflowCounting() throws {
        let weekStart = day("2026-12-14")
        let onWednesday = try (1...4).map { try #require(entry(item(number: $0, dueOn: "2026-12-16"))) }
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: onWednesday, maxLanes: 3)
        #expect(layout.counts[2] == 4)
        #expect(layout.visible.count == 2)
        #expect(layout.more == [0, 0, 2, 0, 0, 0, 0])
        #expect(layout.visible.allSatisfy { $0.lane < 2 })
    }

    @Test("a day that fits its lanes exactly shows them all and says no +n more")
    func exactFit() throws {
        let weekStart = day("2026-12-14")
        let three = try (1...3).map { try #require(entry(item(number: $0, dueOn: "2026-12-15"))) }
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: three, maxLanes: 3)
        #expect(layout.more.allSatisfy { $0 == 0 })
        #expect(layout.visible.count == 3)
    }

    @Test("a span in the last lane over a day that needs +n more gives up that day and is drawn over the others")
    func overflowCutsSpanInLastLane() throws {
        let weekStart = day("2026-12-14")
        // Two spans Monday–Wednesday take both lanes; two chips on Wednesday overflow it, so the span in the last lane leaves
        // Wednesday to its "+n more" and stays on Monday and Tuesday.
        let first = try #require(entry(item(number: 1, startsOn: "2026-12-14", dueOn: "2026-12-16")))
        let second = try #require(entry(item(number: 2, startsOn: "2026-12-14", dueOn: "2026-12-16")))
        let extra = try (3...4).map { try #require(entry(item(number: $0, dueOn: "2026-12-16"))) }
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: [first, second] + extra, maxLanes: 2)
        let kept = try #require(layout.visible.first { $0.entry.id == first.id })
        #expect(kept.from == 0 && kept.to == 2 && kept.lane == 0)
        let drawn = try #require(layout.visible.first { $0.entry.id == second.id })
        #expect(drawn.from == 0 && drawn.to == 1 && drawn.lane == 1 && drawn.continuesAfter)
        #expect(layout.more == [0, 0, 3, 0, 0, 0, 0])
        #expect(layout.visible.allSatisfy { $0.lane == 0 || $0.to < 2 })
    }

    @Test("a span across a full day is one bar, never leaving a day of it empty under +n more")
    func spanAcrossFullDayKeepsItsOtherDays() throws {
        // The demo's week of 2026-12-20 (REG-04): eight items due Monday, a span from the week before and one starting on
        // Sunday both cross Monday. They were hidden from the whole week, so Sunday read "+2 more" over nothing.
        let weekStart = day("2026-12-20")
        let before = try #require(entry(item(number: 101, startsOn: "2026-12-17", dueOn: "2026-12-26")))
        let sunday = try #require(entry(item(number: 106, startsOn: "2026-12-20", dueOn: "2026-12-24")))
        let busy = try (120...127).map { try #require(entry(item(number: $0, dueOn: "2026-12-21"))) }
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: [before, sunday] + busy, maxLanes: 4)

        #expect(layout.more[0] == 0)
        // Both spans are one bar through Monday; the day's chips go to "+n more" instead.
        #expect(layout.visible.filter { $0.entry.id == before.id }.map { [$0.from, $0.to] } == [[0, 6]])
        #expect(layout.visible.filter { $0.entry.id == sunday.id }.map { [$0.from, $0.to] } == [[0, 4]])
        #expect(layout.more[1] == 7)
        #expect(layout.visible.filter { $0.from <= 1 && $0.to >= 1 }.count == 3)
        #expect(layout.more[2...].allSatisfy { $0 == 0 })
    }

    @Test("a span across a busy day is one continuous bar in a week, its chips going to +n more", arguments: [3, 4])
    func spanAcrossBusyDayIsOneBar(maxLanes: Int) throws {
        // The iPad's week of 2026-12-20 (C-3): PRJ-101 (Dec 18-26) and PRJ-106 (Dec 21-25) cross Tuesday, which has eight
        // items due. Each was a chip on Monday, nothing on Tuesday and a bar from Wednesday.
        let weekStart = day("2026-12-20")
        let long = try #require(entry(item(number: 101, startsOn: "2026-12-18", dueOn: "2026-12-26")))
        let short = try #require(entry(item(number: 106, startsOn: "2026-12-21", dueOn: "2026-12-25")))
        let busy = try (120...127).map { try #require(entry(item(number: $0, dueOn: "2026-12-22"))) }
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: busy + [short, long], maxLanes: maxLanes)

        let longParts = layout.visible.filter { $0.entry.id == long.id }
        #expect(longParts.map { [$0.from, $0.to] } == [[0, 6]])
        #expect(longParts.first?.continuesBefore == true)
        let shortParts = layout.visible.filter { $0.entry.id == short.id }
        #expect(shortParts.map { [$0.from, $0.to] } == [[1, 5]])
        // Tuesday shows both bars and the chips that fit above "+n more", and counts the rest.
        #expect(layout.visible.filter { $0.from <= 2 && $0.to >= 2 }.count == maxLanes - 1)
        #expect(layout.more[2] == 10 - (maxLanes - 1))
    }

    @Test("more spans than a week has lanes still draw on the days with room, never a day empty under +n more")
    func spansBeyondTheLanesKeepTheDaysWithRoom() throws {
        let weekStart = day("2026-12-20")
        let spans = try (1...3).map { number in
            try #require(entry(item(number: number, startsOn: "2026-12-21", dueOn: "2026-12-23")))
        }
        let late = try #require(entry(item(number: 9, startsOn: "2026-12-23", dueOn: "2026-12-25")))
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: spans + [late], maxLanes: 3)
        // Three spans fill the three lanes Monday to Wednesday; on Wednesday the last of them and the span starting there
        // do not fit, and the span still shows on the days after it, where a lane is free.
        #expect(layout.more == [0, 0, 0, 2, 0, 0, 0])
        #expect(layout.visible.contains { $0.entry.id == late.id && $0.from == 4 && $0.to == 5 })
    }

    @Test(
        "whatever a week holds, each day shows or counts every item once, fills its lanes before +n more, and draws none over it"
    )
    func laneInvariants() {
        var seed: UInt64 = 0x5EED
        func next(_ bound: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(bound))
        }
        let weekStart = day("2026-12-14")
        for _ in 0..<400 {
            let maxLanes = 2 + next(3)
            let entries: [CalendarEntry] = (0..<(1 + next(14))).compactMap { index in
                let first = weekStart - 3 + next(13)
                let last = first + (next(3) == 0 ? next(10) : 0)
                return entry(
                    item(
                        number: index, startsOn: first == last ? nil : CivilDay.key(first),
                        dueOn: CivilDay.key(last)))
            }
            let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: entries, maxLanes: maxLanes)
            for column in 0..<CivilDay.week {
                let over = layout.segments.filter { $0.from <= column && $0.to >= column }
                #expect(over.count == layout.counts[column])
                let drawn = over.filter { !$0.hidden }
                #expect(Set(drawn.map(\.lane)).count == drawn.count)
                #expect(layout.more[column] == over.count - drawn.count)
                if layout.more[column] > 0 {
                    #expect(drawn.allSatisfy { $0.lane < maxLanes - 1 })
                    #expect(drawn.count == maxLanes - 1)
                }
            }
            #expect(Set(layout.segments.map(\.id)).count == layout.segments.count)
        }
    }

    @Test("the week view has no cap: every item gets a lane")
    func weekViewUncapped() throws {
        let weekStart = day("2026-12-14")
        let many = try (1...9).map { try #require(entry(item(number: $0, dueOn: "2026-12-18"))) }
        let layout = CalendarLayout.layoutWeek(weekStart: weekStart, entries: many, maxLanes: nil)
        #expect(layout.lanes == 9 && layout.more.allSatisfy { $0 == 0 })
    }

    @Test("a week's lanes are what its height holds under the day number, at least two")
    func laneCapacity() {
        #expect(CalendarLayout.laneCapacity(rowHeight: 120, headerHeight: 28, laneHeight: 22) == 4)
        #expect(CalendarLayout.laneCapacity(rowHeight: 120, headerHeight: 80, laneHeight: 30) == 2)
        #expect(CalendarLayout.laneCapacity(rowHeight: 120, headerHeight: 28, laneHeight: 0) == 2)
    }

    // MARK: Moves

    @Test("a drag moves start and due by the days from the grab day to the drop day, keeping the length")
    func dragDelta() {
        let span = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-17")
        let moved = CalendarLayout.dropped(span, grabDay: day("2026-12-16"), dropDay: day("2026-12-21"))
        #expect(moved == WorkItemDays(startsOn: "2026-12-19", dueOn: "2026-12-22"))
        let back = CalendarLayout.dropped(span, grabDay: day("2026-12-14"), dropDay: day("2026-11-30"))
        #expect(back == WorkItemDays(startsOn: "2026-11-30", dueOn: "2026-12-03"))
    }

    @Test("a due-only item moves its due, a start-only its start, and one from No dates becomes due on the day")
    func dragOneDay() {
        let dueOnly = WorkItemDays(startsOn: nil, dueOn: "2026-12-31")
        #expect(
            CalendarLayout.dropped(dueOnly, grabDay: day("2026-12-31"), dropDay: day("2027-01-02"))
                == WorkItemDays(startsOn: nil, dueOn: "2027-01-02"))
        let startOnly = WorkItemDays(startsOn: "2026-12-01", dueOn: nil)
        #expect(
            CalendarLayout.dropped(startOnly, grabDay: day("2026-12-01"), dropDay: day("2026-11-28"))
                == WorkItemDays(startsOn: "2026-11-28", dueOn: nil))
        let none = WorkItemDays(startsOn: nil, dueOn: nil)
        #expect(
            CalendarLayout.dropped(none, grabDay: nil, dropDay: day("2026-12-24"))
                == WorkItemDays(startsOn: nil, dueOn: "2026-12-24"))
    }

    @Test("put on a day, a span keeps its distance from start to due")
    func placedOnDay() {
        let span = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-17")
        #expect(
            CalendarLayout.placed(span, on: day("2026-12-19"))
                == WorkItemDays(startsOn: "2026-12-16", dueOn: "2026-12-19"))
        #expect(
            CalendarLayout.placed(WorkItemDays(startsOn: nil, dueOn: nil), on: day("2026-12-19"))
                == WorkItemDays(startsOn: nil, dueOn: "2026-12-19"))
    }

    @Test("a drop's point finds the week's column under it, kept inside the week")
    func dropColumn() {
        #expect(CalendarLayout.column(at: 0, columnWidth: 100) == 0)
        #expect(CalendarLayout.column(at: 250, columnWidth: 100) == 2)
        #expect(CalendarLayout.column(at: 699.5, columnWidth: 100) == 6)
        #expect(CalendarLayout.column(at: 900, columnWidth: 100) == 6)
        #expect(CalendarLayout.column(at: -4, columnWidth: 100) == 0)
        #expect(CalendarLayout.column(at: 50, columnWidth: 0) == 0)
    }

    @Test("a drag's payload is read back, and text that is not one is refused")
    func payload() {
        let id = Uuid(UUID())
        #expect(CalendarDragPayload(CalendarDragPayload(itemID: id, grabDay: 20_441).encoded)?.grabDay == 20_441)
        #expect(CalendarDragPayload(CalendarDragPayload(itemID: id, grabDay: nil).encoded)?.grabDay == nil)
        #expect(CalendarDragPayload(CalendarDragPayload(itemID: id, grabDay: -3).encoded)?.itemID == id)
        #expect(CalendarDragPayload("hello") == nil)
        #expect(CalendarDragPayload("purlay-calendar-item|not-a-uuid|3") == nil)
    }

    @Test("keys move the chosen day by a day, a week, to the week's edges, and a page of a month or a week")
    func keyMoves() {
        let saturday = day("2026-12-19")
        func moved(_ key: CalendarDayKey, _ mode: CalendarMode = .month) -> String {
            CivilDay.key(CalendarLayout.day(after: key, from: saturday, firstWeekday: Self.monday, mode: mode))
        }
        #expect(moved(.previousDay) == "2026-12-18")
        #expect(moved(.nextWeek) == "2026-12-26")
        #expect(moved(.weekStart) == "2026-12-14")
        #expect(moved(.weekEnd) == "2026-12-20")
        #expect(moved(.nextPage) == "2027-01-19")
        #expect(moved(.previousPage, .week) == "2026-12-12")
    }

    // MARK: The phone's agenda

    @Test("an item that starts on one day and is due on another has a row under each, each known apart")
    func agendaRowsAreKnownByDayAndItem() throws {
        let span = item(number: 1, startsOn: "2026-12-20", dueOn: "2026-12-24")
        let spanEntry = try #require(entry(span))
        let agenda = CalendarLayout.agenda([spanEntry], from: day("2026-12-19"))
        let rows = agenda.flatMap(\.rows)
        #expect(rows.count == 2)
        #expect(Set(rows.map(\.id)).count == 2)
        #expect(rows.map(\.entry.id) == [span.id, span.id])
        #expect(agenda.first { $0.day == day("2026-12-24") }?.rows.count == 1)
    }

    @Test("the agenda lists the chosen day and each day with something starting or due, for three weeks")
    func agendaGrouping() throws {
        let from = day("2026-12-19")
        let due = try #require(entry(item(number: 2, dueOn: "2026-12-22")))
        let span = try #require(entry(item(number: 1, startsOn: "2026-12-20", dueOn: "2026-12-22")))
        let past = try #require(entry(item(number: 3, dueOn: "2026-12-18")))
        let far = try #require(entry(item(number: 4, dueOn: "2027-01-09")))
        let agenda = CalendarLayout.agenda([due, span, past, far], from: from)
        #expect(agenda.map { CivilDay.key($0.day) } == ["2026-12-19", "2026-12-20", "2026-12-22"])
        #expect(agenda[0].entries.isEmpty)
        #expect(agenda[1].entries.map(\.id) == [span.id])
        #expect(agenda[2].entries.map(\.id) == [span.id, due.id])
    }

    @Test("a day's list holds what touches it, what falls due on it first")
    func entriesOnDay() throws {
        let span = try #require(entry(item(number: 1, startsOn: "2026-12-14", dueOn: "2026-12-18")))
        let due = try #require(entry(item(number: 5, dueOn: "2026-12-16")))
        let other = try #require(entry(item(number: 2, dueOn: "2026-12-17")))
        let list = CalendarLayout.entries(on: day("2026-12-16"), in: [span, due, other])
        #expect(list.map(\.id) == [due.id, span.id])
    }

    @Test("a month's dots count what falls due each day, red when an open one is late")
    func dueMarks() throws {
        let today = day("2026-12-19")
        let late = try #require(entry(item(number: 1, dueOn: "2026-12-10")))
        let doneLate = try #require(entry(item(number: 2, dueOn: "2026-12-11", state: .done)))
        let soon = try #require(entry(item(number: 3, dueOn: "2026-12-24")))
        let marks = CalendarLayout.dueMarks(
            [late, doneLate, soon], days: day("2026-12-01")...day("2026-12-31"), today: today,
            isOpen: { $0.state != .done })
        #expect(marks[day("2026-12-10")]?.late == true)
        #expect(marks[day("2026-12-11")]?.late == false)
        #expect(marks[day("2026-12-24")]?.count == 1)
        #expect(CalendarLayout.daysLate(late, today: today, isOpen: true) == 9)
        #expect(CalendarLayout.daysLate(soon, today: today, isOpen: true) == 0)
    }
}
