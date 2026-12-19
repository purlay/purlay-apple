import Foundation
import PurlayKit
import Testing

@testable import PurlayMacUI

@MainActor
@Suite("a list's dates")
struct DateTextTests {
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
}
