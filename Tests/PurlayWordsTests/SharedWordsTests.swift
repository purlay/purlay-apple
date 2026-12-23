import Foundation
import PurlayKit
import PurlayWords
import Testing

/// The sentences both apps' screens say, read from PurlayWords' own catalogue in each language.
@Suite("the words both apps' screens share")
struct SharedWordsTests {
    private func text(_ resource: LocalizedStringResource, in language: String) -> String {
        var resource = resource
        resource.locale = Locale(identifier: language)
        return String(localized: resource)
    }

    @Test("every sentence is translated: in Turkish it is not the English one")
    func translated() {
        let emoji =
            [SharedWords.recentEmoji, SharedWords.suggestedReactions]
            + EmojiCategory.allCases.map(SharedWords.name(of:))
        for sentence in SharedWords.fixed + SharedWords.fixedActions + [SharedWords.unread(2)] + emoji {
            let english = text(sentence, in: "en")
            let turkish = text(sentence, in: "tr")
            #expect(!english.isEmpty && !turkish.isEmpty)
            #expect(turkish != english, "not translated: \(english)")
        }
    }

    @Test("the words the two apps used to say differently are one: the Mac's, which shipped")
    func oneWording() {
        #expect(text(SharedWords.cancel, in: "tr") == "İptal")
        #expect(text(SharedWords.jumpToLatest, in: "tr") == "En Yeniye Git")
        #expect(text(SharedWords.signOutEverywhere, in: "tr") == "Her Yerde Oturumu Kapat")
    }

    @Test("two-step verification has the web's name in both apps")
    func twoStepVerification() {
        #expect(text(SharedWords.twoStepVerificationRequired, in: "en") == "Two-Step Verification Required")
        #expect(text(SharedWords.twoStepVerificationRequired, in: "tr") == "İki Adımlı Doğrulama Gerekli")
    }

    @Test("an open question is described, not commanded: Turkish has a word for each")
    func openIsAState() {
        #expect(text(SharedWords.stateOpen, in: "en") == "Open")
        #expect(text(SharedWords.stateOpen, in: "tr") == "Açık")
    }

    @Test("an unread count says its number, in each language")
    func unread() {
        #expect(text(SharedWords.unread(1), in: "en") == "1 unread")
        #expect(text(SharedWords.unread(3), in: "tr") == "3 okunmamış")
    }
}
