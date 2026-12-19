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

    /// The message's lines joined by spaces, each without the mark it begins with; empty lines are dropped. A fenced code block
    /// is its code on one run, as inline code, without the fences or the language named after them.
    public static func flattened(_ content: String) -> String {
        var words: [String] = []
        var code: [String]?
        for raw in content.split(whereSeparator: \.isNewline) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if isFence(trimmed) {
                if let block = code {
                    words.append(inlineCode(block))
                    code = nil
                } else {
                    code = []
                }
            } else if code != nil {
                if !trimmed.isEmpty { code?.append(trimmed) }
            } else {
                words.append(line(trimmed))
            }
        }
        // A fence never closed still ends with the message.
        if let block = code { words.append(inlineCode(block)) }
        return words.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// A line that opens or closes a code block: three backticks or tildes, then at most the language. Backticks after the
    /// opening ones (```` ```let x``` ````) make a line of inline code instead, read as any other line.
    private static func isFence(_ line: String) -> Bool {
        guard let mark = line.first, mark == "`" || mark == "~" else { return false }
        guard line.hasPrefix(String(repeating: mark, count: 3)) else { return false }
        return !line.drop { $0 == mark }.contains("`")
    }

    /// Code as one inline run; code that holds a backtick itself is left as its words, since a run could not hold it.
    private static func inlineCode(_ lines: [String]) -> String {
        let joined = lines.joined(separator: " ")
        guard !joined.isEmpty else { return "" }
        return joined.contains("`") ? joined : "`\(joined)`"
    }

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
