import PurlayDesign
import PurlayKit
import SwiftUI

/// What a person agrees to by signing in: the terms and the privacy policy the server publishes, each a link, and only those it
/// publishes. The App Store asks an app with people's own words in it for terms they accept (guideline 1.2).
struct LegalLine: View {
    let links: ServerLinks

    @Environment(\.locale) private var locale
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if let words = Self.words(links, locale: locale) {
            Text(words)
                .font(.footnote)
                .foregroundStyle(WelcomeView.quietInk(contrast))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("legal-line")
        }
    }

    /// The sentences with their addresses in, or nil where the server publishes neither page.
    static func words(_ links: ServerLinks, locale: Locale) -> AttributedString? {
        let sentences = [
            links.terms.map { linked(Words.acceptsTerms, to: $0, locale) },
            links.privacy.map { linked(Words.readsPrivacy, to: $0, locale) },
        ].compactMap(\.self)
        guard var words = sentences.first else { return nil }
        for sentence in sentences.dropFirst() { words += AttributedString(" ") + sentence }
        return words
    }

    /// The sentence with its one link pointed at `address`: a translation says where the link stands, never where it leads.
    private static func linked(
        _ sentence: LocalizedStringResource, to address: URL, _ locale: Locale
    ) -> AttributedString {
        var sentence = sentence
        sentence.locale = locale
        var words = AttributedString(localized: sentence)
        for run in words.runs where run.link != nil {
            words[run.range].link = address
            // The accent measures under 4.5:1 on the dark backdrop; the full ink is readable on both, and the line marks the link.
            words[run.range].foregroundColor = Brand.ink
            words[run.range].underlineStyle = .single
        }
        return words
    }
}
