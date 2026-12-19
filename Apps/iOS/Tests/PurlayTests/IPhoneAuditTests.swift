import Foundation
import Testing
import UserNotifications

@testable import Purlay

@Suite("the iPhone audit's fixes: when a time is, a time zone's name, the notices card")
struct IPhoneAuditTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .gmt
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
    }

    @Test("a time today says Today, in each language, and a day further off says its date")
    func relativeDay() throws {
        let now = try date(19, 5, 0)
        let english = DayAndTime.text(
            try date(19, 6, 57), now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(english.contains("Today"))
        #expect(english.contains("6:57"))
        let turkish = DayAndTime.text(
            try date(19, 6, 57), now: now, calendar: calendar, locale: Locale(identifier: "tr_TR"))
        #expect(turkish.contains("Bugün"))
        let tomorrow = DayAndTime.text(
            try date(20, 9, 0), now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(tomorrow.contains("Tomorrow"))
        let later = DayAndTime.text(
            try date(23, 9, 0), now: now, calendar: calendar, locale: Locale(identifier: "en_US"))
        #expect(later.contains("Dec") && !later.contains("Today") && !later.contains("Tomorrow"))
    }

    @Test("a time zone is said by its city and its name, never as the database writes it")
    func timeZoneName() {
        #expect(TimeZoneName.city("Europe/Istanbul") == "Istanbul")
        #expect(TimeZoneName.city("America/Argentina/Buenos_Aires") == "Buenos Aires")
        let english = TimeZoneName.full("Europe/Istanbul", locale: Locale(identifier: "en_US"))
        #expect(english.hasPrefix("Istanbul · "))
        #expect(!english.contains("/"))
        #expect(TimeZoneName.matches("Europe/Istanbul", query: "istanbul", locale: Locale(identifier: "en_US")))
        #expect(!TimeZoneName.matches("Europe/Istanbul", query: "Tokyo", locale: Locale(identifier: "en_US")))
    }

    @Test("the notices card shows only to a person not yet asked, by a server that sends pushes, until Not Now")
    func notificationsCard() {
        #expect(PushNotices.offersCard(authorization: .notDetermined, serverSendsPushes: true, dismissed: false))
        #expect(!PushNotices.offersCard(authorization: .notDetermined, serverSendsPushes: true, dismissed: true))
        #expect(!PushNotices.offersCard(authorization: .notDetermined, serverSendsPushes: false, dismissed: false))
        #expect(!PushNotices.offersCard(authorization: nil, serverSendsPushes: true, dismissed: false))
        for answered: UNAuthorizationStatus in [.authorized, .denied, .provisional, .ephemeral] {
            #expect(!PushNotices.offersCard(authorization: answered, serverSendsPushes: true, dismissed: false))
        }
    }

    @Test("Undo stays longer when VoiceOver has to find it")
    func undoDuration() {
        #expect(UndoBanner.duration(voiceOver: true) > UndoBanner.duration(voiceOver: false))
    }
}
