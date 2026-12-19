import SwiftUI

/// A message as a few lines in a list (the inbox, the open topics, the saved ones): its words on one run, with the marks that
/// only mean something in the full message (a list's dash, a checkbox, a heading's hashes, a quote's bracket) left out.
public enum MessagePreview {
    public static func text(_ content: String) -> Text {
        let plain = flattened(content)
        if let attributed = try? AttributedString(
            markdown: plain,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        {
            return Text(attributed)
        }
        return Text(verbatim: plain)
    }

    /// The message's lines on one run, each without the mark it begins with; empty lines are dropped. A line that ends its
    /// sentence runs on with a space; one that does not (a list's item, a heading) is set apart with a dot, so the items of a
    /// list do not read as one sentence.
    public static func flattened(_ content: String) -> String {
        let lines =
            content
            .split(whereSeparator: \.isNewline)
            .map { line($0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }
        var joined = ""
        for line in lines {
            if let last = joined.last {
                joined += sentenceEnds.contains(last) ? " " : itemSeparator
            }
            joined += line
        }
        return joined
    }

    private static let itemSeparator = " · "
    private static let sentenceEnds: Set<Character> = [".", "!", "?", ":", ";", ",", "…", "·"]

    private static func line(_ line: String) -> String {
        var rest = Substring(line)
        // A heading's hashes or a quote's brackets, then the space after them.
        if let first = rest.first, first == "#" || first == ">" {
            let marks = rest.prefix { $0 == first }
            let after = rest.dropFirst(marks.count)
            if after.isEmpty || after.first == " " { rest = after.drop { $0 == " " } }
        }
        // A list's dash, star or plus, and a checkbox after it.
        if let first = rest.first, "-*+".contains(first), rest.dropFirst().first == " " {
            rest = rest.dropFirst(2)
            for box in ["[ ] ", "[x] ", "[X] "] where rest.hasPrefix(box) {
                rest = rest.dropFirst(box.count)
            }
        }
        return String(rest)
    }
}
