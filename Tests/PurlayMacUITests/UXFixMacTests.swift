import Foundation
import PurlayKit
import Testing

@testable import PurlayMacUI

@MainActor
@Suite("the Mac's UX fixes")
struct UXFixMacTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .gmt
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    @Test("a list says today's instants by the time and any other by the day, in one style for every page")
    func listedDates() {
        let now = date(19, 21)
        #expect(DateText.kind(of: date(19, 0, 5), now: now, calendar: calendar) == .time)
        #expect(DateText.kind(of: date(18, 23, 59), now: now, calendar: calendar) == .day)
        let english = Locale(identifier: "en_US")
        let today = DateText.listed(date(19, 9, 30), now: now, calendar: calendar, locale: english)
        #expect(today.contains("9:30") && !today.contains("Dec"))
        let earlier = DateText.listed(date(3, 9, 30), now: now, calendar: calendar, locale: english)
        #expect(earlier == DateText.day(date(3, 9, 30), calendar: calendar, locale: english))
        #expect(earlier.contains("Dec") && earlier.contains("3") && !earlier.contains("9:30"))
        let moment = DateText.moment(date(3, 9, 30), calendar: calendar, locale: english)
        #expect(moment.hasPrefix(earlier) && moment.contains("9:30"))
    }

    private func fold(window: Double, inspector: Bool = true) -> WindowLayout.Fold {
        let widths = WindowLayout.Widths(window: window, sidebar: 280, inspector: 380)
        return WindowLayout.Fold(widths: widths, inspector: inspector)
    }

    @Test("a sidebar the split view folded itself as the window narrowed comes back when the window widens again")
    func splitViewFoldComesBack() {
        var decision = WindowLayout.SidebarFold()
        // The split view hides the sidebar while the window is too narrow, before this window could.
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 948), resizing: true)
        #expect(decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 948), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_180), visibility: .detailOnly) == .all)
        #expect(!decision.foldedForRoom)
        // Seen only after the resize ended, the narrow window still says it was for room.
        var late = WindowLayout.SidebarFold()
        late.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 948), resizing: false)
        #expect(late.roomChanged(fold(window: 1_180), visibility: .detailOnly) == .all)
    }

    @Test("a sidebar the split view folded where this window saw room waits for a wider window, not the next resize")
    func splitViewFoldWaitsForRoom() {
        var decision = WindowLayout.SidebarFold()
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 1_060), resizing: true)
        #expect(decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 1_050), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_060), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_120), visibility: .detailOnly) == .all)
    }

    @Test("a sidebar the person hid stays hidden through a narrower and a wider window")
    func personHiddenStaysHidden() {
        var decision = WindowLayout.SidebarFold()
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 1_180), resizing: false)
        #expect(!decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 948), visibility: .detailOnly) == nil)
        // Still hidden as the window narrows and widens: no change of columns, nothing marked.
        decision.columnsChanged(from: .detailOnly, to: .detailOnly, fold: fold(window: 948), resizing: true)
        #expect(decision.roomChanged(fold(window: 1_180), visibility: .detailOnly) == nil)
        #expect(decision.roomChanged(fold(window: 1_400, inspector: false), visibility: .detailOnly) == nil)
    }

    @Test("this window folds the sidebar for an inspector and brings it back; shown again by hand, nothing waits")
    func windowFoldAndManualShow() {
        var decision = WindowLayout.SidebarFold()
        #expect(decision.roomChanged(fold(window: 948), visibility: .all) == .detailOnly)
        decision.columnsChanged(from: .all, to: .detailOnly, fold: fold(window: 948), resizing: false)
        #expect(decision.roomChanged(fold(window: 948, inspector: false), visibility: .detailOnly) == .all)
        #expect(decision.roomChanged(fold(window: 948), visibility: .all) == .detailOnly)
        decision.columnsChanged(from: .detailOnly, to: .all, fold: fold(window: 948), resizing: false)
        #expect(!decision.foldedForRoom)
        #expect(decision.roomChanged(fold(window: 1_180), visibility: .all) == nil)
    }
}
