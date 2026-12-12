import Foundation

/// An emoji written by its name after a colon (`:smi` lists matching emoji and picks replace the token).
/// Only triggers at word start once at least two characters are typed, so times (`10:30`), URLs, or lone colons stay quiet.
public enum EmojiShortcode {
    public struct Query: Equatable, Sendable {
        /// UTF-16 offset of the leading colon; replaced text spans from here to the caret.
        public let start: Int
        public let words: String

        public init(start: Int, words: String) {
            self.start = start
            self.words = words
        }
    }

    public static let shownMax = 8
    private static let wordsMin = 2

    public static func query(_ text: String, caret: Int) -> Query? {
        let units = Array(text.utf16)
        guard caret > 0, caret <= units.count else { return nil }
        var index = caret - 1
        while index >= 0 {
            let unit = units[index]
            if unit == UInt16(UInt8(ascii: ":")) { break }
            guard let scalar = Unicode.Scalar(unit), isNameCharacter(scalar) else { return nil }
            index -= 1
        }
        guard index >= 0 else { return nil }
        if index > 0 {
            guard let before = Unicode.Scalar(units[index - 1]), CharacterSet.whitespacesAndNewlines.contains(before)
            else { return nil }
        }
        let words = String(decoding: units[(index + 1)..<caret], as: UTF16.self)
        guard words.count >= wordsMin else { return nil }
        return Query(start: index, words: words)
    }

    /// Returns the text with the chosen emoji replacing `:words`, and the updated caret UTF-16 offset.
    public static func insert(
        _ symbol: String,
        for query: Query,
        in text: String,
        caret: Int,
        trailingSpace: Bool = false
    ) -> (text: String, caret: Int) {
        let units = Array(text.utf16)
        let head = String(decoding: units[..<query.start], as: UTF16.self)
        let tail = String(decoding: units[caret...], as: UTF16.self)
        let suffix = trailingSpace ? " " : ""
        return (head + symbol + suffix + tail, query.start + symbol.utf16.count + suffix.utf16.count)
    }

    /// Matching reactions from `ReactionEmojiCatalog`, prioritizing anchored prefix name matches before keyword hits.
    public static func matches(_ query: Query) -> [ReactionEmoji] {
        let words = query.words.replacingOccurrences(of: "_", with: " ")
        let found = ReactionEmojiCatalog.matching(words)
        let named = found.filter {
            $0.name.range(of: words, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil
        }
        let rest = found.filter {
            $0.name.range(of: words, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) == nil
        }
        return Array((named + rest).prefix(shownMax))
    }

    /// Letters of any script, digits, and shortcode joiner characters (`_`, `-`, `+`).
    private static func isNameCharacter(_ scalar: Unicode.Scalar) -> Bool {
        CharacterSet.alphanumerics.contains(scalar) || scalar == "_" || scalar == "-" || scalar == "+"
    }
}
