import Foundation
import PurlayContract
import PurlayKit
import PurlayWords
import Testing

@testable import Purlay

@Suite("the words of the screens, in both languages")
struct WordsTests {
    /// Every sentence a screen can say, with what it takes to say the dynamic ones.
    private static var everySentence: [LocalizedStringResource] {
        let problems: [ServerProblem] = [
            .unreachable, .notAPurlayServer, .rateLimited(retryAfter: 3),
            .appTooOld(ClientMinimum(appVersion: "9.0.0", contractVersion: nil, downloadUrl: nil)),
            .appTooOld(ClientMinimum(appVersion: nil, contractVersion: 2, downloadUrl: nil)),
            .serverTooOld(contract: 0),
            .unusableOrigin("ftp://x.test"),
        ]
        let signIns: [SignInError] = [
            .browserFailed("x"), .callbackRejected(.notOurs), .codeRejected, .rateLimited(retryAfter: nil),
            .refused(status: 403, code: .forbidden), .noSessionInAnswer, .unreachable(.offline),
            .storage(KeychainError(status: -25291, operation: "write")),
        ]
        let addresses: [ServerAddress.Problem] = [
            .empty, .unreadable, .notAWebAddress, .hasCredentials, .hasMoreThanAHost, .insecure,
        ]
        let notices: [Notice.Kind] =
            addresses.map { .invalidAddress($0) } + signIns.map { .signInFailed($0) } + [
                .sessionExpired, .sessionEndedByServer, .signedOutElsewhere,
                .serverNotTold, .signOutEverywhereFailed, .signOutFailed,
                .sessionEndsSoon(Date(timeIntervalSince1970: 0)),
                .storageProblem, .storedSessionUnreadable, .originMismatch, .loadFailed, .readFailed,
            ]
        return Words.fixed + EngineWords.fixed + [Words.continuesInBrowser("purlay.app")]
            + [
                Words.backToWorkspace("Acme"), Words.switchWorkspace("Acme"), Words.unsentWillBeDeleted(2),
                Words.deepWorkMinutesActive(5), Words.channelNameLookalike("genel"), SharedWords.gitHubCommits(3),
                Words.replacedAt("12:00"), Words.mentionCount(2),
            ]
            + problems.flatMap { [EngineWords.problem($0).title, EngineWords.problem($0).detail] }
            + signIns.compactMap(EngineWords.signIn) + notices.compactMap(EngineWords.notice)
    }

    @Test("every sentence is translated: in Turkish it is not the English one")
    func translated() {
        for sentence in Self.everySentence {
            let english = text(sentence, in: "en")
            let turkish = text(sentence, in: "tr")
            #expect(!english.isEmpty && !turkish.isEmpty)
            #expect(turkish != english, "not translated: \(english)")
        }
    }

    @Test("a sentence that takes a value says it, in each language")
    func values() {
        let minimum = ClientMinimum(appVersion: "9.0.0", contractVersion: nil, downloadUrl: nil)
        #expect(text(EngineWords.problem(.appTooOld(minimum)).detail, in: "en") == "It needs version 9.0.0 or newer.")
        #expect(text(EngineWords.problem(.appTooOld(minimum)).detail, in: "tr").contains("9.0.0"))
        let without = ClientMinimum(appVersion: nil, contractVersion: 2, downloadUrl: nil)
        #expect(text(EngineWords.problem(.appTooOld(without)).detail, in: "en") == "Update Purlay, then try again.")
        #expect(
            text(Words.continuesInBrowser("chat.örnek.test"), in: "en")
                == "You'll continue in your browser on chat.örnek.test.")
        #expect(text(Words.continuesInBrowser("chat.örnek.test"), in: "tr").contains("chat.örnek.test"))
        let ends = EngineWords.notice(.sessionEndsSoon(Date(timeIntervalSince1970: 0)))
        #expect(ends.map { text($0, in: "en") }?.contains("Your session ends on") == true)
        #expect(ends.map { text($0, in: "tr") }?.contains("sona eriyor") == true)
    }

    @Test("the person closing the sign-in page is a choice: nothing is said of it")
    func cancelled() {
        #expect(EngineWords.signIn(.cancelled) == nil)
        #expect(EngineWords.notice(.signInFailed(.cancelled)) == nil)
    }

    @Test("a refusal the entry screens have no screen for is said in its own sentence, never as the case's name")
    func ownSentence() throws {
        let words = try #require(EngineWords.notice(.loadFailed))
        #expect(text(words, in: "en") == "Could not load messages. Check your connection.")
    }

    @Test("the count of unsent messages a sign-out deletes is said in the form its number takes")
    func unsentCount() {
        #expect(text(Words.unsentWillBeDeleted(1), in: "en") == "1 unsent message will be deleted.")
        #expect(text(Words.unsentWillBeDeleted(3), in: "en") == "3 unsent messages will be deleted.")
        #expect(text(Words.unsentWillBeDeleted(3), in: "tr") == "3 gönderilmemiş mesaj silinecek.")
        #expect(text(Words.deepWorkMinutesActive(1), in: "en") == "Deep Work active · 1 minute left")
        #expect(text(Words.deepWorkMinutesActive(5), in: "en") == "Deep Work active · 5 minutes left")
    }

    @Test("two-step verification is named as the web names it, never two-factor authentication")
    func twoStepVerification() {
        #expect(text(Words.setUpTwoStepVerification, in: "en") == "Set Up Two-Step Verification")
        #expect(text(Words.setUpTwoStepVerification, in: "tr") == "İki Adımlı Doğrulamayı Kur")
    }

    @Test("Turkish addresses the person as siz")
    func siz() {
        #expect(
            text(Words.continuesInBrowser("purlay.app"), in: "tr")
                == "Tarayıcınızda purlay.app üzerinden devam edeceksiniz.")
    }

    @Test("a sign-out asks first only when it would delete unsent messages")
    func asksOnlyWithUnsent() {
        #expect(!WorkspaceShell.asksBeforeSigningOut(unsent: 0))
        #expect(WorkspaceShell.asksBeforeSigningOut(unsent: 1))
    }
}
