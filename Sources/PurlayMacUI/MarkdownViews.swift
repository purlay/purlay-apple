#if os(macOS)
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A message's body, drawn from the tree the reader makes of it. A body past a bound is drawn as typed (D-101).
struct MessageBody: View {
    let text: String

    var body: some View {
        Group {
            switch MarkdownReader.cached(text) {
            case .tree(let blocks): BlockList(blocks: blocks)
            case .typed: Text(text).textSelection(.enabled)
            }
        }
        .typeStyle(Typography.body)
        .foregroundStyle(Brand.ink)
    }
}

private struct BlockList: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in BlockView(block: block) }
        }
    }
}

private struct BlockView: View {
    let block: MarkdownBlock

    var body: some View {
        switch block {
        case .paragraph(let inlines):
            Text(MarkdownText.attributed(inlines)).textSelection(.enabled)
        case .heading(let inlines):
            Text(MarkdownText.attributed(inlines))
                .font(.system(size: Typography.title.size, weight: .semibold))
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
        case .code(let language, let value):
            if let lang = language?.lowercased(), lang == "csv" || lang == "tsv",
                let table = CSVParser.parse(value)
            {
                CSVBlockView(table: table, raw: value, language: lang)
            } else {
                CodeBlock(language: language, text: value)
            }
        case .quote(let children):
            HStack(alignment: .top, spacing: Spacing.space3) {
                Capsule().fill(Brand.borderDefault).frame(width: Stroke.strokeMarker + Stroke.strokeHairline)
                BlockList(blocks: children).foregroundStyle(Brand.inkMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .list(let start, let items):
            VStack(alignment: .leading, spacing: Spacing.space1) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                        Marker(start: start, index: index, checked: item.checked)
                        BlockList(blocks: item.blocks)
                    }
                }
            }
        case .table(let alignments, let rows):
            TableBlock(alignments: alignments, rows: rows)
        case .rule:
            Rectangle().fill(Brand.borderSubtle).frame(height: Stroke.strokeHairline)
                .padding(.vertical, Spacing.space1)
        }
    }
}

private struct Marker: View {
    let start: Int?
    let index: Int
    let checked: Bool?

    var body: some View {
        if let checked {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .foregroundStyle(checked ? Brand.accent : Brand.inkMuted)
                .accessibilityLabel(checked ? Text(SharedWords.done) : Text("Not done"))
        } else if let start {
            Text("\(start + index).").monospacedDigit().foregroundStyle(Brand.inkMuted)
        } else {
            Text("•").foregroundStyle(Brand.inkMuted)
        }
    }
}

/// A fenced block: a quiet well with its language and a copy button in a slim header, SF Mono at the code size, scrolling
/// sideways rather than wrapping, and folded past a screenful with the way to see the rest.
private struct CodeBlock: View {
    let language: String?
    let text: String
    @State private var expanded = false
    @State private var copied = false
    @State private var hovering = false
    @State private var showMoreHovering = false
    /// The code in colour: plain until the scan is done, with the same layout, so nothing moves when the colours arrive.
    @State private var coloured: AttributedString?
    @State private var colouredFor: Highlight?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var displayText: String {
        guard let lang = language?.lowercased(), lang == "json" || lang == "jsonc" else { return text }
        guard !text.contains("\n"),
            let data = text.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            JSONSerialization.isValidJSONObject(object),
            let formatted = try? JSONSerialization.data(
                withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
            let string = String(data: formatted, encoding: .utf8)
        else { return text }
        return string
    }

    private var lines: Int {
        displayText.reduce(into: 1) { count, character in if character == "\n" { count += 1 } }
    }
    /// Long enough that folding it saves the reader a scroll through the feed.
    private var foldable: Bool { lines > Int(Size.sizeCodeClamp / Typography.code.lineHeightPoints) + 2 }
    private var folded: Bool { foldable && !expanded }

    var body: some View {
        let renderedText = displayText
        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollView(.horizontal) {
                Text(coloured ?? AttributedString(renderedText))
                    .typeStyle(Typography.code)
                    .foregroundStyle(Brand.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, Spacing.space3)
                    .padding(.bottom, Spacing.space3)
            }
            .scrollIndicators(.automatic)
            .frame(maxHeight: folded ? Size.sizeCodeClamp : nil, alignment: .top)
            .clipped()
            .overlay(alignment: .bottom) {
                if folded {
                    LinearGradient(
                        colors: [Brand.codeBg.opacity(0), Brand.codeBg],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: Size.sizeHeader)
                    .allowsHitTesting(false)
                }
            }
            if foldable {
                Button {
                    withAnimation(reduceMotion ? nil : NavigationMotion.animation(reduceMotion: false)) {
                        expanded.toggle()
                    }
                } label: {
                    Label(
                        expanded ? "Show Less" : "Show All \(lines) Lines",
                        systemImage: expanded ? "chevron.up" : "chevron.down"
                    )
                    .typeStyle(Typography.caption)
                    .frame(maxWidth: .infinity, minHeight: Size.sizeControl - Spacing.space1)
                    .background(showMoreHovering ? Brand.workHover : .clear)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(showMoreHovering ? Brand.ink : Brand.inkMuted)
                .onHover { showMoreHovering = $0 }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: showMoreHovering)
                .overlay(alignment: .top) {
                    Rectangle().fill(Brand.borderSubtle).frame(height: Stroke.strokeHairline)
                }
            }
        }
        .background(Brand.codeBg, in: .rect(cornerRadius: Radius.radiusLg))
        .clipShape(.rect(cornerRadius: Radius.radiusLg))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusLg)
                .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
        }
        .onHover { hovering = $0 }
        .task(id: Highlight(text: renderedText, language: language)) {
            let wanted = Highlight(text: renderedText, language: language)
            guard colouredFor != wanted else { return }
            // What was coloured belongs to the words before an edit: they are shown plain until the new ones are coloured.
            coloured = nil
            let tokens = await Self.tokens(renderedText, language: language)
            guard !Task.isCancelled else { return }
            coloured = tokens.contains(where: { $0.kind != .plain }) ? Self.attributed(tokens) : nil
            colouredFor = wanted
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(language.map { "\($0) code" } ?? String(localized: "Code")))
    }

    private struct Highlight: Equatable {
        let text: String
        let language: String?
    }

    /// Off the main actor: a long block scanned while the feed scrolls would hold the scrolling up.
    @concurrent private nonisolated static func tokens(_ text: String, language: String?) async -> [SyntaxToken] {
        SyntaxHighlighter.tokens(text, language: language)
    }

    private static func attributed(_ tokens: [SyntaxToken]) -> AttributedString {
        var out = AttributedString()
        for token in tokens {
            var piece = AttributedString(token.text)
            if let color = color(of: token.kind) { piece.foregroundColor = color }
            out += piece
        }
        return out
    }

    private static func color(of kind: SyntaxKind) -> Color? {
        switch kind {
        case .plain: nil
        case .keyword: Colors.syntaxKeyword.color
        case .string, .added: Colors.syntaxString.color
        case .number: Colors.syntaxNumber.color
        case .comment: Colors.syntaxComment.color
        case .function, .hunk: Colors.syntaxFunction.color
        case .type: Colors.syntaxFunction.color
        case .operator: Colors.syntaxOperator.color
        case .removed: Colors.dangerText.color
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.space2) {
            Text(language?.lowercased() ?? "")
                .typeStyle(Typography.caption)
                .foregroundStyle(Brand.inkMuted)
            Spacer(minLength: Spacing.space2)
            Button {
                Clipboard.copy(displayText)
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .typeStyle(Typography.caption)
                    .foregroundStyle(copied ? Brand.successText : Brand.inkMuted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .purlayActionButton(.ghost, compact: true)
            .opacity(hovering || copied ? 1 : 0)
            .allowsHitTesting(hovering || copied)
            .help("Copy code")
            .accessibilityLabel(copied ? "Copied" : "Copy code")
        }
        .frame(minHeight: Size.sizeControl - Spacing.space1)
        .padding(.horizontal, Spacing.space3)
        .animation(reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationHover), value: hovering)
        .animation(reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationHover), value: copied)
    }
}

private struct TableBlock: View {
    let alignments: [MarkdownAlignment?]
    let rows: [[[MarkdownInline]]]

    var body: some View {
        ScrollView(.horizontal) { grid }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .background(Brand.surface050, in: .rect(cornerRadius: Radius.radiusLg))
            .clipShape(.rect(cornerRadius: Radius.radiusLg))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusLg)
                    .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
            }
    }

    /// A wide table scrolls sideways in its frame rather than pushing the feed wider than the window.
    private var grid: some View {
        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                        Text(MarkdownText.attributed(cell))
                            .fontWeight(index == 0 ? .semibold : .regular)
                            .foregroundStyle(Brand.ink)
                            .gridColumnAlignment(alignment(column))
                            .textSelection(.enabled)
                            .padding(.horizontal, Spacing.space3)
                            .padding(.vertical, Spacing.space2)
                    }
                }
                .background(index == 0 ? Brand.surface200.opacity(0.65) : .clear)
                if index < rows.count - 1 {
                    Rectangle()
                        .fill(Brand.borderSubtle)
                        .frame(height: Stroke.strokeHairline)
                        .gridCellColumns(max(row.count, 1))
                }
            }
        }
    }

    private func alignment(_ column: Int) -> HorizontalAlignment {
        switch column < alignments.count ? alignments[column] : nil {
        case .right: .trailing
        case .center: .center
        default: .leading
        }
    }
}

private struct CSVBlockView: View {
    let table: CSVTable
    let raw: String
    let language: String

    @State private var showingRaw = false
    @State private var expanded = false
    @State private var copied = false
    @State private var hovering = false
    @State private var showMoreHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let collapsedRowLimit = 12
    private var foldable: Bool { table.rows.count > Self.collapsedRowLimit }
    private var visibleRows: [[String]] {
        if expanded || !foldable { return table.rows }
        return Array(table.rows.prefix(Self.collapsedRowLimit))
    }

    var body: some View {
        if showingRaw {
            VStack(alignment: .leading, spacing: Spacing.space1_5) {
                HStack {
                    Button("Table view", systemImage: "tablecells") {
                        withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                            showingRaw = false
                        }
                    }
                    .purlayActionButton(.secondary, compact: true, shape: .capsule)
                    Spacer()
                }
                CodeBlock(language: language, text: raw)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                header
                Rectangle().fill(Brand.borderSubtle).frame(height: Stroke.strokeHairline)
                ScrollView(.horizontal) {
                    Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                        GridRow {
                            ForEach(Array(table.headers.enumerated()), id: \.offset) { colIndex, headerTitle in
                                Text(verbatim: headerTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Brand.ink)
                                    .textSelection(.enabled)
                                    .padding(.horizontal, Spacing.space3)
                                    .padding(.vertical, Spacing.space2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if colIndex < table.headers.count - 1 {
                                    Rectangle()
                                        .fill(Brand.borderSubtle.opacity(0.6))
                                        .frame(width: Stroke.strokeHairline)
                                }
                            }
                        }
                        .background(Brand.surface200.opacity(0.85))

                        Rectangle()
                            .fill(Brand.borderDefault)
                            .frame(height: Stroke.strokeHairline)
                            .gridCellColumns(max(table.headers.count * 2 - 1, 1))

                        ForEach(Array(visibleRows.enumerated()), id: \.offset) { rowIndex, row in
                            GridRow {
                                ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                                    Text(verbatim: cell)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(Brand.ink)
                                        .textSelection(.enabled)
                                        .padding(.horizontal, Spacing.space3)
                                        .padding(.vertical, Spacing.space1_5)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if colIndex < row.count - 1 {
                                        Rectangle()
                                            .fill(Brand.borderSubtle.opacity(0.45))
                                            .frame(width: Stroke.strokeHairline)
                                    }
                                }
                            }
                            .background(rowIndex.isMultiple(of: 2) ? Brand.surface000 : Brand.surface050)

                            if rowIndex < visibleRows.count - 1 {
                                Rectangle()
                                    .fill(Brand.borderSubtle.opacity(0.75))
                                    .frame(height: Stroke.strokeHairline)
                                    .gridCellColumns(max(table.headers.count * 2 - 1, 1))
                            }
                        }
                    }
                }
                .scrollIndicators(.automatic)

                if foldable {
                    Button {
                        withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                            expanded.toggle()
                        }
                    } label: {
                        Label(
                            expanded ? "Show Less" : "Show All \(table.rows.count) Lines",
                            systemImage: expanded ? "chevron.up" : "chevron.down"
                        )
                        .typeStyle(Typography.caption)
                        .frame(maxWidth: .infinity, minHeight: Size.sizeControl - Spacing.space1)
                        .background(showMoreHovering ? Brand.workHover : .clear)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(showMoreHovering ? Brand.ink : Brand.inkMuted)
                    .onHover { showMoreHovering = $0 }
                    .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: showMoreHovering)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Brand.borderSubtle).frame(height: Stroke.strokeHairline)
                    }
                }
            }
            .background(Brand.surface000, in: .rect(cornerRadius: Radius.radiusLg))
            .clipShape(.rect(cornerRadius: Radius.radiusLg))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusLg)
                    .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
            }
            .onHover { hovering = $0 }
            .task(id: copied) {
                guard copied else { return }
                try? await Task.sleep(for: .seconds(1.5))
                copied = false
            }
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.space2) {
            Text(verbatim: language.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.accentText)
                .padding(.horizontal, Spacing.space2)
                .padding(.vertical, Spacing.space0_5)
                .background(Brand.accentSoft, in: .capsule)

            Text(verbatim: "\(table.rows.count) × \(table.headers.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Brand.inkMuted)

            Spacer(minLength: Spacing.space2)

            Button {
                withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                    showingRaw = true
                }
            } label: {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Raw view")
            .accessibilityLabel("Raw view")

            Button {
                Clipboard.copy(raw)
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .typeStyle(Typography.caption)
                    .foregroundStyle(copied ? Brand.successText : Brand.inkMuted)
                    .contentTransition(.symbolEffect(.replace))
            }
            .purlayActionButton(.ghost, compact: true)
            .opacity(hovering || copied ? 1 : 0.72)
            .help("Copy code")
            .accessibilityLabel(copied ? "Copied" : "Copy code")
        }
        .frame(minHeight: Size.sizeControl)
        .padding(.horizontal, Spacing.space3)
        .background(Brand.surface100)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: copied)
    }
}

/// Inline content as one run of styled text, so it wraps and is selected as one piece.
enum MarkdownText {
    static func attributed(_ inlines: [MarkdownInline]) -> AttributedString {
        var out = AttributedString()
        for inline in inlines { out.append(piece(inline, intent: [], link: nil)) }
        return out
    }

    private static func piece(_ inline: MarkdownInline, intent: InlinePresentationIntent, link: URL?)
        -> AttributedString
    {
        switch inline {
        case .text(let value): styled(value, intent, link)
        case .code(let value): code(value, link)
        case .lineBreak: AttributedString("\n")
        case .emphasis(let children): joined(children, intent.union(.emphasized), link)
        case .strong(let children): joined(children, intent.union(.stronglyEmphasized), link)
        case .strikethrough(let children): joined(children, intent.union(.strikethrough), link)
        case .link(let address, let children): joined(children, intent, URL(string: address))
        }
    }

    private static func joined(_ children: [MarkdownInline], _ intent: InlinePresentationIntent, _ link: URL?)
        -> AttributedString
    {
        var out = AttributedString()
        for child in children { out.append(piece(child, intent: intent, link: link)) }
        return out
    }

    /// Inline code as a chip in the sentence: SF Mono a step under the body, on its own tint, with a hair of room either side
    /// (narrow no-break spaces, so the chip never breaks from its words).
    private static func code(_ value: String, _ link: URL?) -> AttributedString {
        var run = AttributedString("\u{202F}\(value)\u{202F}")
        run.font = .system(size: Typography.code.size - 1, weight: .regular, design: .monospaced)
        run.backgroundColor = Brand.surface200
        if let link { run.link = link }
        return run
    }

    private static func styled(_ value: String, _ intent: InlinePresentationIntent, _ link: URL?) -> AttributedString {
        var run = AttributedString(value)
        if !intent.isEmpty { run.inlinePresentationIntent = intent }
        if let link { run.link = link }
        return run
    }
}
#endif
