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

    /// The message's lines on one run, each without the mark it begins with; empty lines are dropped. Lines run on with a
    /// space, as prose does, except next to a list's item or a heading that does not end its sentence: there a dot sets them
    /// apart, so the items of a list do not read as one sentence. A fenced code block is its code on one run, as inline
    /// code, without the fences or the language named after them.
    public static func flattened(_ content: String) -> String {
        var lines: [Line] = []
        var block: (fence: Fence, code: [String])?
        for raw in content.split(whereSeparator: \.isNewline) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            let fence = Fence(trimmed)
            if let open = block {
                if fence?.closes(open.fence) == true {
                    lines.append(Line(text: inlineCode(open.code), isItem: false))
                    block = nil
                } else if !trimmed.isEmpty {
                    block?.code.append(trimmed)
                }
            } else if let fence, fence.canOpen {
                block = (fence, [])
            } else {
                lines.append(line(trimmed))
            }
        }
        // A fence never closed still ends with the message.
        if let block { lines.append(Line(text: inlineCode(block.code), isItem: false)) }
        var joined = ""
        var previous: Line?
        for line in lines where !line.text.isEmpty {
            if let previous {
                let apart = (previous.isItem || line.isItem) && !endsSentence(previous.text)
                joined += apart ? itemSeparator : " "
            }
            joined += line.text
            previous = line
        }
        return joined
    }

    /// A line of three or more backticks or tildes, then whatever follows them. CommonMark 4.5: a block opens on such a
    /// line when no backtick follows its marks (```` ```let x``` ```` is a line of inline code instead), and closes on a
    /// line of the same mark, at least as many of them, and nothing after.
    private struct Fence {
        let mark: Character
        let count: Int
        let rest: Substring

        init?(_ line: String) {
            guard let mark = line.first, mark == "`" || mark == "~" else { return nil }
            let run = line.prefix { $0 == mark }
            guard run.count >= 3 else { return nil }
            self.mark = mark
            self.count = run.count
            self.rest = line.dropFirst(run.count)
        }

        var canOpen: Bool { !rest.contains("`") }

        func closes(_ opening: Fence) -> Bool {
            mark == opening.mark && count >= opening.count && rest.allSatisfy(\.isWhitespace)
        }
    }

    /// Code as one inline run; code that holds a backtick itself is left as its words, since a run could not hold it.
    private static func inlineCode(_ lines: [String]) -> String {
        let joined = lines.joined(separator: " ")
        guard !joined.isEmpty else { return "" }
        return joined.contains("`") ? joined : "`\(joined)`"
    }

    /// A line's words, and whether it was a list's item or a heading.
    private struct Line {
        let text: String
        let isItem: Bool
    }

    private static let itemSeparator = " · "
    private static let sentenceEnds: Set<Character> = [".", "!", "?", ":", ";", ",", "…"]
    /// What can close a line after its last word: emphasis, code, a bracket or a quotation mark.
    private static let closers: Set<Character> = ["*", "_", "`", "~", ")", "]", "\"", "'", "”", "’", "»"]

    private static func endsSentence(_ text: String) -> Bool {
        guard let last = text.last(where: { !closers.contains($0) }) else { return false }
        return sentenceEnds.contains(last)
    }

    private static func line(_ line: String) -> Line {
        var rest = Substring(line)
        var isItem = false
        // A heading's hashes or a quote's brackets, then the space after them.
        if let first = rest.first, first == "#" || first == ">" {
            let marks = rest.prefix { $0 == first }
            let after = rest.dropFirst(marks.count)
            if after.isEmpty || after.first == " " {
                rest = after.drop { $0 == " " }
                isItem = first == "#"
            }
        }
        // A list's dash, star or plus, and a checkbox after it.
        if let first = rest.first, "-*+".contains(first), rest.dropFirst().first == " " {
            rest = rest.dropFirst(2)
            isItem = true
            for box in ["[ ] ", "[x] ", "[X] "] where rest.hasPrefix(box) {
                rest = rest.dropFirst(box.count)
            }
        }
        // A numbered item keeps its number, which says something, and is an item all the same.
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        if !digits.isEmpty, let mark = rest.dropFirst(digits.count).first, mark == "." || mark == ")",
            rest.dropFirst(digits.count + 1).first == " "
        {
            isItem = true
        }
        return Line(text: String(rest), isItem: isItem)
    }
}
