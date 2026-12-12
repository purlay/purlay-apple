import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Renders Purlay's narrowed Markdown AST with first-class developer code blocks, links, quotes, and lists.
struct MarkdownMessageView: View {
    let text: String
    let words: ChatStrings

    var body: some View {
        switch MarkdownReader.cached(text) {
        case .tree(let blocks):
            VStack(alignment: .leading, spacing: Spacing.space2) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    MarkdownBlockView(block: block, words: words)
                }
            }
        case .typed:
            Text(verbatim: text)
                .font(.body)
                .foregroundStyle(Brand.ink)
                .textSelection(.enabled)
        }
    }
}

private struct MarkdownBlockView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let block: MarkdownBlock
    let words: ChatStrings
    var inQuote = false

    var body: some View {
        switch block {
        case .paragraph(let inlines):
            inlineText(inlines)
                .font(.body)
                .foregroundStyle(inQuote ? Brand.quietInk(contrast) : Brand.ink)
                .textSelection(.enabled)
        case .heading(let inlines):
            inlineText(inlines)
                .font(.body.weight(.semibold))
                .foregroundStyle(inQuote ? Brand.quietInk(contrast) : Brand.ink)
                .textSelection(.enabled)
        case .code(let language, let code):
            CodeBlockCard(language: language, code: code, words: words)
        case .quote(let children):
            HStack(alignment: .top, spacing: Spacing.space3) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Brand.borderStrong)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: Spacing.space1) {
                    ForEach(Array(children.enumerated()), id: \.offset) { _, child in
                        MarkdownBlockView(block: child, words: words, inQuote: true)
                    }
                }
            }
            .padding(.vertical, 2)
        case .list(let start, let items):
            VStack(alignment: .leading, spacing: Spacing.space1) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                        listMarker(index: index, start: start, checked: item.checked)
                        VStack(alignment: .leading, spacing: Spacing.space1) {
                            ForEach(Array(item.blocks.enumerated()), id: \.offset) { _, child in
                                MarkdownBlockView(block: child, words: words, inQuote: inQuote)
                            }
                        }
                    }
                }
            }
        case .table(let alignments, let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: Spacing.space4, verticalSpacing: Spacing.space2) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                                let alignment = colIndex < alignments.count ? alignments[colIndex] : nil
                                inlineText(cell)
                                    .font(rowIndex == 0 ? .subheadline.weight(.semibold) : .subheadline)
                                    .foregroundStyle(Brand.ink)
                                    .multilineTextAlignment(textAlignment(alignment))
                            }
                        }
                        if rowIndex == 0 {
                            Divider().overlay(Brand.hairline(contrast))
                        }
                    }
                }
                .padding(Spacing.space3)
            }
            .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusLg))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusLg)
                    .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
            }
        case .rule:
            Divider()
                .overlay(Brand.hairline(contrast))
                .padding(.vertical, Spacing.space1)
        }
    }

    @ViewBuilder
    private func listMarker(index: Int, start: Int?, checked: Bool?) -> some View {
        if let checked {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.subheadline)
                .foregroundStyle(checked ? Brand.accentText : Brand.inkMuted)
        } else if let start {
            Text(verbatim: "\(start + index).")
                .font(.body.monospacedDigit())
                .foregroundStyle(Brand.inkMuted)
        } else {
            Text(verbatim: "•")
                .font(.body)
                .foregroundStyle(Brand.inkMuted)
        }
    }

    private func textAlignment(_ alignment: MarkdownAlignment?) -> TextAlignment {
        switch alignment {
        case .center: .center
        case .right: .trailing
        default: .leading
        }
    }

    /// Plain words with each `@name` in the accent, so who a message calls on is seen at a glance. A name counts only at
    /// the start of a word: the "@" inside an address is left alone.
    static func withMentions(_ string: String) -> AttributedString {
        var out = AttributedString()
        var plain = ""
        var index = string.startIndex
        while index < string.endIndex {
            let character = string[index]
            let startsWord = index == string.startIndex || !isNameCharacter(string[string.index(before: index)])
            if character == "@", startsWord {
                let nameStart = string.index(after: index)
                var nameEnd = string[nameStart...].firstIndex { !isNameCharacter($0) } ?? string.endIndex
                // A full stop or a dash that ends the sentence is not the name's.
                while nameEnd > nameStart, [".", "-"].contains(string[string.index(before: nameEnd)]) {
                    nameEnd = string.index(before: nameEnd)
                }
                if nameEnd > nameStart {
                    out += AttributedString(plain)
                    plain = ""
                    var mention = AttributedString(String(string[index..<nameEnd]))
                    mention.foregroundColor = Brand.accentText
                    mention.inlinePresentationIntent = .stronglyEmphasized
                    out += mention
                    index = nameEnd
                    continue
                }
            }
            plain.append(character)
            index = string.index(after: index)
        }
        out += AttributedString(plain)
        return out
    }

    private static func isNameCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_" || character == "-" || character == "."
    }

    private func inlineText(_ inlines: [MarkdownInline]) -> Text {
        Text(attributed(inlines))
    }

    private func attributed(_ inlines: [MarkdownInline]) -> AttributedString {
        var out = AttributedString()
        for inline in inlines {
            switch inline {
            case .text(let string):
                out += Self.withMentions(string)
            case .code(let string):
                var part = AttributedString(string)
                part.font = .system(.callout, design: .monospaced)
                part.backgroundColor = Brand.surface200
                out += part
            case .emphasis(let children):
                var part = attributed(children)
                part.inlinePresentationIntent = .emphasized
                out += part
            case .strong(let children):
                var part = attributed(children)
                part.inlinePresentationIntent = .stronglyEmphasized
                out += part
            case .strikethrough(let children):
                var part = attributed(children)
                part.strikethroughStyle = .single
                out += part
            case .link(let address, let children):
                var part = attributed(children)
                if let url = URL(string: address),
                    ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "")
                {
                    part.link = url
                }
                part.foregroundColor = Brand.accentText
                out += part
            case .lineBreak:
                out += AttributedString("\n")
            }
        }
        return out
    }
}

private struct CodeBlockCard: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let language: String?
    let code: String
    let words: ChatStrings

    @State private var copied = false
    @State private var expanded = false

    private var lineCount: Int {
        max(1, code.split(separator: "\n", omittingEmptySubsequences: false).count)
    }

    private var isLong: Bool { lineCount > 12 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .background(Brand.surface050)
            Divider().overlay(Brand.hairline(contrast))
            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .font(.system(.footnote, design: .monospaced))
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .padding(Spacing.space3)
            }
            .overlay(alignment: .trailing) {
                LinearGradient(
                    colors: [Brand.codeBg.opacity(0), Brand.codeBg],
                    startPoint: .leading, endPoint: .trailing
                )
                .frame(width: 24)
                .allowsHitTesting(false)
            }
            .frame(maxHeight: (isLong && !expanded) ? Size.sizeCodeClamp : nil, alignment: .top)
            .clipped()

            if isLong {
                Divider().overlay(Brand.hairline(contrast))
                Button {
                    expanded.toggle()
                } label: {
                    Text(expanded ? words.collapseCode : words.showFullCode)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Brand.accentText)
                        .frame(maxWidth: .infinity, minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
            }
        }
        .background(Brand.codeBg, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
        .purlayAnimation(.snappy, value: expanded)
    }

    private var header: some View {
        HStack {
            Text(verbatim: language?.isEmpty == false ? (language ?? "") : "text")
                .font(.caption.monospaced())
                .foregroundStyle(Brand.subtleInk(contrast))
            Spacer()
            Button {
                copyToPasteboard(code)
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            } label: {
                Label {
                    Text(copied ? words.copiedCode : words.copyCode)
                } icon: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(copied ? Brand.successText : Brand.accentText)
                .padding(.horizontal, Spacing.space2)
                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .purlayPointerHover()
            .sensoryFeedback(.success, trigger: copied)
        }
        .padding(.leading, Spacing.space3)
        .padding(.trailing, Spacing.space1)
    }

    private var highlighted: AttributedString {
        let tokens = SyntaxHighlighter.tokens(code, language: language)
        var result = AttributedString()
        for token in tokens {
            var part = AttributedString(token.text)
            part.foregroundColor = color(for: token.kind)
            result += part
        }
        return result
    }

    private func color(for kind: SyntaxKind) -> Color {
        switch kind {
        case .plain: Brand.ink
        case .keyword: Brand.syntaxKeyword
        case .string: Brand.syntaxString
        case .number: Brand.syntaxNumber
        case .comment: Brand.syntaxComment
        case .function: Brand.syntaxFunction
        case .type: Brand.syntaxType
        case .operator: Brand.syntaxOperator
        case .added: Brand.successText
        case .removed: Brand.dangerText
        case .hunk: Brand.accentText
        }
    }

    private func copyToPasteboard(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #endif
    }
}
