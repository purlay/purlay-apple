import Foundation
import PurlayContract
import Testing

@testable import FeatureProjects

@Suite("Calendar agenda: a day's heading and a row's days")
struct CalendarAgendaWordsTests {
    private let monday = CivilDay.number("2026-12-21") ?? Int.min

    private func context(_ locale: String) -> CalendarContext {
        CalendarContext(
            today: monday, format: CalendarFormat(locale: Locale(identifier: locale)), statusesByID: [:],
            mayChange: false, canEdit: false, keyFor: { _ in nil })
    }

    private func item(startsOn: String?, dueOn: String?) -> WorkItem {
        let now = Timestamp(Date(timeIntervalSince1970: 0))
        return WorkItem(
            assigneeId: nil, body: "", bodyFormat: .markdown, commentCount: 0, completedAt: nil, createdAt: now,
            createdBy: nil, depth: 0, dueOn: dueOn, estimateMinutes: nil, id: Uuid(UUID()), number: 1,
            parentId: nil, priority: .none, projectId: nil, rank: nil, remainingMinutes: nil, startsOn: startsOn,
            state: .open, statusId: nil, title: "Item", typeId: nil, updatedAt: now, updatedBy: nil)
    }

    private func english(_ resource: LocalizedStringResource?) -> String? {
        guard var resource else { return nil }
        resource.locale = Locale(identifier: "en_US")
        return String(localized: resource)
    }

    @Test(
        "a day's heading is the locale's own full date without the year, the weekday where the locale puts it",
        arguments: [
            ("en_US", "Monday, December 21"),
            ("en_GB", "Monday 21 December"),
            // With the year this locale puts the weekday last ("21 December 2026 Monday"), the finding's cause.
            ("en_TR", "Monday, December 21"),
            ("tr_TR", "21 Aralık Pazartesi"),
        ])
    func dayHeading(locale: String, expected: String) {
        #expect(context(locale).format.dayHeading(monday) == expected)
    }

    @Test("a row on its start day says both its start and its due day")
    func startingRowSaysBothDays() throws {
        let entry = try #require(
            CalendarLayout.entry(for: item(startsOn: "2026-12-21", dueOn: "2026-12-24"), showSpans: true))
        #expect(english(context("en_US").agendaDetail(entry, on: monday)) == "Starts Dec 21 · due Dec 24")
    }

    @Test("a row on its due day says both its due day and the day it started")
    func dueRowSaysBothDays() throws {
        let entry = try #require(
            CalendarLayout.entry(for: item(startsOn: "2026-12-15", dueOn: "2026-12-21"), showSpans: true))
        #expect(english(context("en_US").agendaDetail(entry, on: monday)) == "Due Dec 21 · started Dec 15")
    }

    @Test("a row of a single day says nothing more than its heading does")
    func singleDayRowSaysNothing() throws {
        let entry = try #require(CalendarLayout.entry(for: item(startsOn: nil, dueOn: "2026-12-21"), showSpans: true))
        #expect(context("en_US").agendaDetail(entry, on: monday) == nil)
    }

    @Test("a row of an item with only a start day says when it starts")
    func startOnlyRowSaysStart() throws {
        let entry = try #require(CalendarLayout.entry(for: item(startsOn: "2026-12-21", dueOn: nil), showSpans: true))
        #expect(english(context("en_US").agendaDetail(entry, on: monday)) == "Starts on Dec 21")
    }
}
