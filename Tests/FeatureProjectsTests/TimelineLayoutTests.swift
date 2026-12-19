import Foundation
import PurlayContract
import Testing

@testable import FeatureProjects

@Suite("Timeline layout")
struct TimelineLayoutTests {
    private func item(
        _ title: String,
        parent: Uuid? = nil,
        startsOn: String? = nil,
        dueOn: String? = nil,
        estimate: Int? = nil,
        state: WorkItemState = .`open`
    ) -> WorkItem {
        let now = Timestamp(.now)
        return WorkItem(
            assigneeId: nil, body: "", bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: now,
            createdBy: nil, depth: parent == nil ? 0 : 1, dueOn: dueOn, estimateMinutes: estimate, id: Uuid(UUID()),
            number: 1, parentId: parent, priority: .none, projectId: nil, rank: "a0", remainingMinutes: nil,
            startsOn: startsOn, state: state, statusId: nil, title: title, typeId: nil, updatedAt: now, updatedBy: nil)
    }

    // MARK: Days

    @Test("a day key is a whole number of days from 1970-01-01 and back")
    func dayNumbers() {
        #expect(TimelineDays.number("1970-01-01") == 0)
        #expect(TimelineDays.number("2026-12-19") == 20_806)
        #expect(TimelineDays.number("2024-02-29") == 19_782)
        #expect(TimelineDays.key(20_806) == "2026-12-19")
        #expect(TimelineDays.key(19_782) == "2024-02-29")
        #expect(TimelineDays.key(-1) == "1969-12-31")
        #expect(TimelineDays.number("2026-13-01") == nil)
        #expect(TimelineDays.number("yesterday") == nil)
        #expect(TimelineDays.number(nil) == nil)
    }

    @Test("Saturday and Sunday are the weekend and the weekdays are not")
    func weekendDetection() {
        #expect(TimelineDays.weekday(0) == 4)
        #expect(TimelineDays.isWeekend(20_806))
        #expect(TimelineDays.isWeekend(20_807))
        #expect(!TimelineDays.isWeekend(20_805))
        #expect(!TimelineDays.isWeekend(20_801))
        #expect(TimelineDays.isWeekend(-5))
    }

    @Test("the grid shades each weekend that touches the days, a Sunday at the start included")
    func weekendsInRange() {
        // Sunday 2026-12-20 to Monday 2027-01-04: the weekend that began the day before, and two more.
        #expect(TimelineScale.weekends(from: 20_807, to: 20_822) == [20_806, 20_813, 20_820])
        // Monday to Friday has none.
        #expect(TimelineScale.weekends(from: 20_801, to: 20_805).isEmpty)
    }

    @Test("a week starts on the day the language says")
    func weekStarts() {
        #expect(TimelineDays.weekOf(20_806, weekStart: 1) == 20_801)
        #expect(TimelineDays.weekOf(20_806, weekStart: 0) == 20_800)
        #expect(TimelineDays.weekOf(20_807, weekStart: 1) == 20_801)
    }

    // MARK: Spans

    @Test("both days make a bar over them")
    func barSpan() {
        let span = TimelineSpan.of(startsOn: "2026-12-14", dueOn: "2026-12-18", estimateMinutes: 600)
        #expect(span == TimelineSpan(kind: .bar, start: 20_801, end: 20_805))
        #expect(span?.length == 5)
    }

    @Test("a due day alone is a milestone, and a start alone an open bar of three days")
    func milestoneAndOpen() {
        #expect(
            TimelineSpan.of(startsOn: nil, dueOn: "2026-12-18", estimateMinutes: nil)
                == TimelineSpan(kind: .milestone, start: 20_805, end: 20_805))
        #expect(
            TimelineSpan.of(startsOn: nil, dueOn: "2026-12-18", estimateMinutes: 0)?.kind == .milestone)
        #expect(
            TimelineSpan.of(startsOn: "2026-12-14", dueOn: nil, estimateMinutes: 480)
                == TimelineSpan(kind: .open, start: 20_801, end: 20_803))
        #expect(TimelineSpan.of(startsOn: nil, dueOn: nil, estimateMinutes: 480) == nil)
    }

    @Test("a due day and an estimate assume a start in working days of eight hours, skipping the weekend")
    func assumedStart() {
        #expect(TimelineSpan.estimateDays(480) == 1)
        #expect(TimelineSpan.estimateDays(481) == 2)
        #expect(TimelineSpan.estimateDays(960) == 2)
        #expect(TimelineSpan.estimateDays(nil) == nil)
        // Three working days ending Friday 2026-12-18: Wednesday to Friday.
        #expect(
            TimelineSpan.of(startsOn: nil, dueOn: "2026-12-18", estimateMinutes: 3 * 480)
                == TimelineSpan(kind: .assumed, start: 20_803, end: 20_805))
        // Two working days ending Monday 2026-12-14: back over the weekend to Friday.
        #expect(TimelineSpan.workingStart(due: 20_801, count: 2) == 20_798)
        // A due day on a Saturday is not a working day: one day of work is the Friday before.
        #expect(TimelineSpan.workingStart(due: 20_806, count: 1) == 20_805)
    }

    @Test("a start after the due day still draws one bar between them")
    func swappedDays() {
        #expect(
            TimelineSpan.of(startsOn: "2026-12-18", dueOn: "2026-12-14", estimateMinutes: nil)
                == TimelineSpan(kind: .bar, start: 20_801, end: 20_805))
    }

    // MARK: Zoom and the place of a day

    @Test("each zoom has its width of a day, and plus and minus step between them")
    func zoomScales() {
        #expect(TimelineZoom.allCases.map(\.dayWidth) == [48, 16, 4, 2])
        #expect(TimelineZoom.week.closer == .day)
        #expect(TimelineZoom.day.closer == .day)
        #expect(TimelineZoom.week.farther == .month)
        #expect(TimelineZoom.quarter.farther == .quarter)
    }

    @Test("a day's place is its distance from the first day times a day's width, and a place maps back to its day")
    func dateToX() {
        let geometry = TimelineGeometry(first: 20_800, last: 20_830, dayWidth: 16)
        #expect(geometry.x(20_800) == 0)
        #expect(geometry.x(20_806) == 96)
        #expect(geometry.day(at: 96) == 20_806)
        #expect(geometry.day(at: 111.9) == 20_806)
        #expect(geometry.day(at: 112) == 20_807)
        #expect(geometry.width == CGFloat(31 * 16))
        let bar = geometry.frame(of: TimelineSpan(kind: .bar, start: 20_801, end: 20_805), minimum: 6)
        #expect(bar.x == 16 && bar.width == 80)
        let narrow = TimelineGeometry(first: 20_800, last: 20_830, dayWidth: 2)
        #expect(narrow.frame(of: TimelineSpan(kind: .milestone, start: 20_801, end: 20_801), minimum: 6).width == 6)
    }

    @Test("the scale counts days or weeks under months, and months or quarters under years")
    func scaleTicks() {
        let days = TimelineScale.ticks(zoom: .day, from: 20_801, to: 20_803, weekStart: 1)
        #expect(days.bottom.map(\.day) == [20_801, 20_802, 20_803])
        #expect(days.top == [TimelineTick(day: TimelineDays.number("2026-12-01") ?? 0, days: 31)])
        let weeks = TimelineScale.ticks(zoom: .week, from: 20_806, to: 20_815, weekStart: 1)
        #expect(weeks.bottom.map(\.day) == [20_801, 20_808, 20_815])
        #expect(weeks.bottom.allSatisfy { $0.days == 7 })
        let quarters = TimelineScale.ticks(zoom: .quarter, from: 20_806, to: 20_822, weekStart: 1)
        #expect(quarters.bottom.map { TimelineDays.key($0.day) } == ["2026-10-01", "2027-01-01"])
        #expect(quarters.top.map { TimelineDays.key($0.day) } == ["2026-01-01", "2027-01-01"])
        let months = TimelineScale.ticks(zoom: .month, from: 20_806, to: 20_822, weekStart: 1)
        #expect(months.bottom.map(\.days) == [31, 31])
    }

    @Test("the grid holds every item with room around it, today always within, from a week's first day")
    func range() {
        let today = 20_806
        let empty = TimelineGeometry.range(spans: [], today: today, weekStart: 1)
        #expect(empty.last == today + TimelineGeometry.emptyAfter + TimelineGeometry.trailDays)
        #expect(TimelineDays.weekday(empty.first) == 1)
        #expect(empty.first <= today - TimelineGeometry.emptyBefore - TimelineGeometry.leadDays)
        let far = TimelineGeometry.range(
            spans: [TimelineSpan(kind: .bar, start: today + 200, end: today + 210)], today: today, weekStart: 1)
        #expect(far.first <= today - TimelineGeometry.todayBefore)
        #expect(far.last == today + 210 + TimelineGeometry.trailDays)
    }

    // MARK: Dragging and keys

    @Test("a drag snaps to whole days, and an edge stops a day short of the other")
    func dragSnapping() {
        #expect(TimelineMove.daysDragged(distance: 7, dayWidth: 16) == 0)
        #expect(TimelineMove.daysDragged(distance: 9, dayWidth: 16) == 1)
        #expect(TimelineMove.daysDragged(distance: -40, dayWidth: 16) == -3)
        #expect(TimelineMove.daysDragged(distance: 40, dayWidth: 0) == 0)
        #expect(TimelineMove.edgeDays(10, edge: .start, length: 4) == 3)
        #expect(TimelineMove.edgeDays(-10, edge: .end, length: 4) == -3)
        #expect(TimelineMove.edgeDays(-2, edge: .start, length: 4) == -2)
    }

    @Test("a move shifts the days the item has, and never writes one it does not")
    func moving() {
        let both = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-18")
        #expect(
            TimelineMove.moved(both, by: 3) == WorkItemDays(startsOn: "2026-12-17", dueOn: "2026-12-21"))
        let dueOnly = WorkItemDays(startsOn: nil, dueOn: "2026-12-18")
        #expect(TimelineMove.moved(dueOnly, by: -1) == WorkItemDays(startsOn: nil, dueOn: "2026-12-17"))
        #expect(TimelineMove.moved(both, by: 0) == nil)
        #expect(TimelineMove.moved(WorkItemDays(startsOn: nil, dueOn: nil), by: 1) == nil)
    }

    @Test("a resize moves one end and never makes the bar shorter than a day")
    func resizing() {
        let both = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-18")
        #expect(
            TimelineMove.resized(both, edge: .start, by: 10)
                == WorkItemDays(startsOn: "2026-12-18", dueOn: "2026-12-18"))
        #expect(
            TimelineMove.resized(both, edge: .end, by: 2)
                == WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-20"))
        #expect(
            TimelineMove.resized(both, edge: .end, by: -9)
                == WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-14"))
        let oneDay = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-14")
        #expect(TimelineMove.resized(oneDay, edge: .start, by: 1) == nil)
        #expect(TimelineMove.resized(WorkItemDays(startsOn: nil, dueOn: "2026-12-18"), edge: .start, by: 1) == nil)
    }

    @Test("Left and Right move a day, Shift a week, Option only the due day, Command only the start")
    func keyboardMoves() {
        let both = WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-18")
        #expect(
            TimelineMove.afterKey(both, forward: true, shift: false, option: false, command: false)
                == WorkItemDays(startsOn: "2026-12-15", dueOn: "2026-12-19"))
        #expect(
            TimelineMove.afterKey(both, forward: false, shift: true, option: false, command: false)
                == WorkItemDays(startsOn: "2026-12-07", dueOn: "2026-12-11"))
        #expect(
            TimelineMove.afterKey(both, forward: true, shift: false, option: true, command: false)
                == WorkItemDays(startsOn: "2026-12-14", dueOn: "2026-12-19"))
        #expect(
            TimelineMove.afterKey(both, forward: false, shift: false, option: false, command: true)
                == WorkItemDays(startsOn: "2026-12-13", dueOn: "2026-12-18"))
        #expect(
            TimelineMove.afterKey(both, forward: true, shift: true, option: false, command: true)
                == WorkItemDays(startsOn: "2026-12-18", dueOn: "2026-12-18"))
        #expect(TimelineMove.afterKey(both, forward: true, shift: false, option: true, command: true) == nil)
    }

    // MARK: The plan

    @Test("a stage spans its children's days and counts what is done under it")
    func stageSpan() {
        let stage = item("Stage", dueOn: "2027-03-01")
        let first = item("First", parent: stage.id, startsOn: "2026-12-14", dueOn: "2026-12-16", state: .done)
        let second = item("Second", parent: stage.id, dueOn: "2026-12-22")
        let undated = item("Undated", parent: stage.id)
        let plan = TimelinePlan.make(
            items: [stage, first, second, undated], todayKey: "2026-12-19", zoom: .week, weekStart: 1, collapsed: [])
        #expect(plan.rows.map(\.item.title) == ["Stage", "First", "Second", "Undated"])
        #expect(plan.rows.map(\.depth) == [0, 1, 1, 1])
        let stageRow = plan.rows[0]
        #expect(stageRow.isParent && stageRow.span == nil)
        #expect(stageRow.rollup == TimelineRollup(start: 20_801, end: 20_809, done: 1, total: 3))
        #expect(plan.undated.map(\.title) == ["Undated"])
        #expect(plan.hasDates)
    }

    @Test("a folded stage hides its rows, and an item whose parent was filtered out is a root")
    func foldingAndOrphans() {
        let stage = item("Stage")
        let child = item("Child", parent: stage.id, dueOn: "2026-12-22")
        let orphan = item("Orphan", parent: Uuid(UUID()), startsOn: "2026-12-14")
        let plan = TimelinePlan.make(
            items: [stage, child, orphan], todayKey: "2026-12-19", zoom: .day, weekStart: 1, collapsed: [stage.id])
        #expect(plan.rows.map(\.item.title) == ["Stage", "Orphan"])
        #expect(plan.rows[0].isParent && !plan.rows[0].isOpen)
        #expect(plan.rows[1].depth == 0)
        #expect(plan.geometry.dayWidth == 48)
    }

    @Test("with nothing dated the plan says so and still centres on today")
    func nothingDated() {
        let plan = TimelinePlan.make(
            items: [item("A"), item("B")], todayKey: "2026-12-19", zoom: .week, weekStart: 1, collapsed: [])
        #expect(!plan.hasDates)
        #expect(plan.undated.count == 2)
        #expect(plan.today == 20_806)
        #expect(plan.geometry.first < plan.today && plan.geometry.last > plan.today)
    }

    // MARK: Moves without a drag

    @Test("Move to Today makes the item due today, as the Calendar's does, and keeps its length")
    func moveToTodayKeepsLength() throws {
        let today = try #require(TimelineDays.number("2026-12-19"))
        let both = WorkItemDays(startsOn: "2026-12-01", dueOn: "2026-12-05")
        #expect(TimelineMove.placed(both, on: today) == WorkItemDays(startsOn: "2026-12-15", dueOn: "2026-12-19"))
        let startAlone = WorkItemDays(startsOn: "2027-01-04", dueOn: nil)
        #expect(TimelineMove.placed(startAlone, on: today) == WorkItemDays(startsOn: "2026-12-19", dueOn: nil))
        let already = WorkItemDays(startsOn: "2026-12-18", dueOn: "2026-12-19")
        #expect(TimelineMove.placed(already, on: today) == nil)
        #expect(TimelineMove.placed(WorkItemDays(startsOn: nil, dueOn: nil), on: today) == nil)
    }

    @Test("a zoom keeps the focused bar, else today when in sight, else the middle of what was in sight")
    func zoomAnchor() {
        #expect(TimelineZoomAnchor.day(focused: 40, today: 10, visible: 0...20) == 40)
        #expect(TimelineZoomAnchor.day(focused: nil, today: 10, visible: 0...20) == 10)
        #expect(TimelineZoomAnchor.day(focused: nil, today: 50, visible: 0...20) == 10)
        #expect(TimelineZoomAnchor.day(focused: nil, today: 50, visible: 100...131) == 115)
    }

    // MARK: Keys

    @Test("the keys walk the outline as the List's tree: rows up and down, ends, pages, into and out of a branch")
    func walkingTheOutline() {
        let stage = item("Stage")
        let first = item("First", parent: stage.id, dueOn: "2026-12-20")
        let second = item("Second", parent: stage.id)
        let loose = item("Loose", startsOn: "2026-12-21", dueOn: "2026-12-22")
        let plan = TimelinePlan.make(
            items: [stage, first, second, loose], todayKey: "2026-12-19", zoom: .week, weekStart: 0, collapsed: [])
        let rows = plan.rows
        func walk(_ key: TimelineWalkKey, _ from: WorkItem?) -> TimelineWalk {
            TimelineWalk.after(key, from: from?.id, rows: rows, page: 2)
        }

        #expect(walk(.down, nil) == .focus(stage.id))
        #expect(walk(.up, nil) == .focus(loose.id))
        #expect(walk(.down, stage) == .focus(first.id))
        #expect(walk(.up, stage) == .none)
        #expect(walk(.end, first) == .focus(loose.id))
        #expect(walk(.home, loose) == .focus(stage.id))
        #expect(walk(.pageDown, stage) == .focus(second.id))
        #expect(walk(.pageUp, loose) == .focus(first.id))
        // Into and out of a branch: Right steps into an open one, Left closes it, and a child's Left goes to its parent.
        #expect(walk(.right, stage) == .focus(first.id))
        #expect(walk(.left, stage) == .toggle(stage.id))
        #expect(walk(.left, second) == .focus(stage.id))
        #expect(walk(.left, loose) == .none)
        #expect(walk(.right, second) == .none)

        let folded = TimelinePlan.make(
            items: [stage, first, second, loose], todayKey: "2026-12-19", zoom: .week, weekStart: 0,
            collapsed: [stage.id])
        #expect(TimelineWalk.after(.right, from: stage.id, rows: folded.rows, page: 2) == .toggle(stage.id))
        #expect(TimelineWalk.after(.down, from: stage.id, rows: folded.rows, page: 2) == .focus(loose.id))
    }

    @Test("a pinch steps the zoom one closer for a spread, one farther for a pinch, and keeps it for a small one")
    func pinchSteps() {
        #expect(TimelineZoom.week.afterPinch(1.6) == .day)
        #expect(TimelineZoom.week.afterPinch(0.6) == .month)
        #expect(TimelineZoom.week.afterPinch(1.1) == .week)
        #expect(TimelineZoom.week.afterPinch(0.9) == .week)
        #expect(TimelineZoom.quarter.afterPinch(0.5) == .quarter)
        #expect(TimelineZoom.day.afterPinch(2) == .day)
    }
}
