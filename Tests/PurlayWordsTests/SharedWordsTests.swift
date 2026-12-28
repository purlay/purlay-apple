import Foundation
import PurlayContract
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
        let named = [
            SharedWords.blockPerson("Bob"), SharedWords.blockTitle("Bob"), SharedWords.unblockPerson("Bob"),
            SharedWords.blockedOn(Date(timeIntervalSince1970: 0)), SharedWords.reportPersonTitle("Bob"),
            SharedWords.reportThenBlock("Bob"), SharedWords.reported(person: true, by: "Bob"),
            SharedWords.reported(person: false, by: "Bob"),
        ]
        let emoji =
            [SharedWords.recentEmoji, SharedWords.suggestedReactions]
            + EmojiCategory.allCases.map(SharedWords.name(of:))
        for sentence in SharedWords.fixed + SharedWords.fixedActions + SharedWords.fixedModeration + named + emoji
            + [SharedWords.unread(2)]
        {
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

    @Test("a refusal that is about the words or the person says so; the rest is each screen's own")
    func refusals() throws {
        let word = try #require(SharedWords.sendRefusal(SendFailure.forbiddenWord("heck")))
        #expect(text(word, in: "en") == "“heck” is not allowed in this workspace.")
        #expect(text(word, in: "tr") == "“heck” bu çalışma alanında kullanılamaz.")
        let blocked = try #require(SharedWords.sendRefusal(SendFailure.code(.personBlocked)))
        let closed = try #require(SharedWords.sendRefusal(SendFailure.code(.conversationUnavailable)))
        #expect(text(blocked, in: "en") != text(closed, in: "en"))
        // The other side is never told that they are blocked.
        #expect(!text(closed, in: "en").lowercased().contains("block") && !text(closed, in: "tr").contains("ngel"))
        #expect(SharedWords.sendRefusal(SendFailure.network) == nil)
        #expect(SharedWords.sendRefusal(SendFailure.code(.rateLimited)) == nil)
        #expect(SharedWords.scheduledRefusal("PERSON_BLOCKED") != nil)
        // The server keeps the code of a scheduled message's refusal and not the word.
        let scheduled = try #require(SharedWords.scheduledRefusal("FORBIDDEN_WORD"))
        #expect(
            text(scheduled, in: "en") == "It has a word that is not allowed in this workspace. Edit it to send it.")
        #expect(
            text(scheduled, in: "tr")
                == "İçinde bu çalışma alanında kullanılamayan bir sözcük var. Göndermek için düzenleyin.")
        #expect(SharedWords.scheduledRefusal("ONLY_ADMINS_POST") == nil && SharedWords.scheduledRefusal(nil) == nil)
        #expect(SharedWords.reportProblem(.sent) == nil)
    }
}
