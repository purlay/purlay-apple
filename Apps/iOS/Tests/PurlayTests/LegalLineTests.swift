import Foundation
import PurlayContract
import PurlayKit
import Testing

@testable import Purlay

@MainActor
@Suite("What a person accepts by signing in")
struct LegalLineTests {
    private func links(privacy: String? = nil, terms: String? = nil) -> ServerLinks {
        ServerLinks(
            InstanceInfo(
                allowedEmailDomains: [], displayName: "Purlay", privacyUrl: privacy, requireAccountApproval: false,
                supportUrl: nil, termsUrl: terms))
    }

    private func addresses(_ words: AttributedString?) -> [String] {
        words?.runs.compactMap { $0.link?.absoluteString } ?? []
    }

    @Test("both pages the server publishes are named and linked, in each language", arguments: ["en", "tr"])
    func both(language: String) throws {
        let words = try #require(
            LegalLine.words(
                links(privacy: "https://example.com/privacy", terms: "https://example.com/terms"),
                locale: Locale(identifier: language)))
        #expect(addresses(words) == ["https://example.com/terms", "https://example.com/privacy"])
        let said = String(words.characters)
        #expect(said.contains(language == "tr" ? "kabul etmiş olursunuz" : "you accept the Terms of Service"))
        #expect(!said.contains("[") && !said.contains("terms:"), "the markdown is read, not shown: \(said)")
    }

    @Test("a page the server does not publish is not mentioned, and with neither nothing is said")
    func missing() {
        let english = Locale(identifier: "en")
        let terms = LegalLine.words(links(terms: "https://example.com/t"), locale: english)
        #expect(addresses(terms) == ["https://example.com/t"])
        let privacy = LegalLine.words(links(privacy: "https://example.com/p"), locale: english)
        #expect(addresses(privacy) == ["https://example.com/p"])
        #expect(LegalLine.words(links(), locale: english) == nil)
    }
}
