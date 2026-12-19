import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A Board column's head pill, as the List's group heads draw a status (D-418): its glyph, its name and its count in the
/// tone's words, tint and edge. Under a work-in-progress limit the count is `3/5`, on a solid amber or red badge once the
/// limit is passed, with its mark beside it (D-396, D-400).
struct BoardColumnPill: View {
    let title: Text
    let glyph: String
    let tone: PurlayTone
    let count: Int
    let meter: WipMeter?
    @Environment(\.colorSchemeContrast) private var contrast

    private var countWords: String {
        guard let meter else { return count.formatted() }
        return "\(meter.count.formatted())/\(meter.limit.formatted())"
    }

    var body: some View {
        HStack(spacing: Spacing.space1_5) {
            Image(systemName: glyph)
                .purlayFont(Typography.control, weight: .semibold)
                .foregroundStyle(tone.ink)
                .accessibilityHidden(true)
            title
                .purlayFont(Typography.control, weight: .semibold)
                .foregroundStyle(tone.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            countBadge
        }
        .padding(.horizontal, Spacing.space2_5)
        .padding(.vertical, Spacing.space1)
        .background(tone.background, in: .capsule)
        .overlay {
            Capsule()
                .strokeBorder(contrast == .increased ? Brand.borderStrong : tone.edge, lineWidth: Stroke.strokeHairline)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var countBadge: some View {
        switch meter?.severity {
        case .warn?:
            BoardWipBadge(
                words: countWords, glyph: "exclamationmark.triangle.fill", fill: Brand.wipWarnFill,
                ink: Brand.wipWarnInk)
        case .refuse?:
            BoardWipBadge(words: countWords, glyph: "lock.fill", fill: Brand.wipRefuseFill, ink: Brand.wipRefuseInk)
        case .calm?, nil:
            Text(verbatim: countWords)
                .purlayFont(Typography.control, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(tone.ink)
        }
    }
}

/// The solid count of a passed limit, its mark beside the number so it is never said by colour alone.
struct BoardWipBadge: View {
    let words: String
    let glyph: String
    let fill: Color
    let ink: Color

    var body: some View {
        HStack(spacing: Spacing.space0_5) {
            Image(systemName: glyph)
                .purlayFont(size: Typography.fine.size - 2, weight: .bold)
                .accessibilityHidden(true)
            Text(verbatim: words)
                .purlayFont(Typography.fine, weight: .semibold)
                .monospacedDigit()
        }
        .foregroundStyle(ink)
        .padding(.horizontal, Spacing.space1_5)
        .frame(minHeight: Size.sizeCountS + Spacing.space1)
        .background(fill, in: .capsule)
    }
}

/// The head's work-in-progress line (D-396 item 7): a place per card the limit holds, filled by the cards (one bar past
/// twelve places), and the state in words with its mark. Held empty in a column without a limit on a Board where some
/// column has one, so every column's cards start at one height.
struct BoardWipLine: View {
    let meter: WipMeter?

    private static let segmentsMax = 12

    var body: some View {
        HStack(spacing: Spacing.space2) {
            if let meter {
                bar(meter)
                words(meter)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Spacing.space5, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: meter.map(Self.sentence) ?? ""))
        .accessibilityHidden(meter == nil)
    }

    /// The whole state in words: the limit, its mode and where the column stands.
    static func sentence(_ meter: WipMeter) -> String {
        [
            String(localized: ProjectsWords.wipLimitOf(meter.limit)),
            String(localized: meter.refuses ? ProjectsWords.wipLimitRefuses : ProjectsWords.wipLimitWarns),
            String(localized: stateWords(meter)),
        ].joined(separator: ", ")
    }

    static func stateWords(_ meter: WipMeter) -> LocalizedStringResource {
        switch meter.level {
        case .room, .last: ProjectsWords.wipPlacesLeft(meter.placesLeft)
        case .at: ProjectsWords.wipAtLimit
        case .over: ProjectsWords.wipOverLimit(meter.overBy)
        }
    }

    private func ink(_ meter: WipMeter) -> Color {
        switch meter.severity {
        case .calm: Brand.inkMuted
        case .warn: Brand.warningText
        case .refuse: Brand.dangerText
        }
    }

    private func bar(_ meter: WipMeter) -> some View {
        let places = max(meter.limit, meter.count)
        let filled = meter.severity == .refuse ? Brand.dangerText : Brand.inkSubtle
        let past = meter.refuses ? Brand.dangerText : Brand.warningText
        return HStack(spacing: Spacing.space0_5) {
            if places > Self.segmentsMax {
                GeometryReader { proxy in
                    emptyPlace
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(meter.level == .over ? past : filled)
                                .frame(
                                    width: proxy.size.width * min(1, Double(meter.count) / Double(max(1, meter.limit))))
                        }
                }
            } else {
                ForEach(0..<places, id: \.self) { place in
                    if place >= meter.count {
                        emptyPlace
                    } else {
                        Capsule().fill(place >= meter.limit ? past : filled)
                    }
                }
            }
        }
        .frame(height: Spacing.space1)
        .frame(maxWidth: .infinity)
    }

    /// A place the cards have not filled is a hollow capsule in the text ink: its edge is the contrast the well needs,
    /// and the hollow says "empty" without colour (A11Y-14). The progress track is a bar's ground, too faint on a well.
    private var emptyPlace: some View {
        Capsule().strokeBorder(Brand.inkTertiary, lineWidth: Stroke.strokeHairline)
    }

    private func words(_ meter: WipMeter) -> some View {
        HStack(spacing: Spacing.space1) {
            switch meter.severity {
            case .calm:
                EmptyView()
            case .warn:
                Image(systemName: "exclamationmark.triangle.fill")
            case .refuse:
                Image(systemName: "lock.fill")
            }
            Text(Self.stateWords(meter))
                .lineLimit(1)
        }
        .purlayFont(Typography.fine, weight: .medium)
        .monospacedDigit()
        .foregroundStyle(ink(meter))
        .fixedSize()
    }
}

/// A folded column (D-418 item 4): the same well, narrow, its count over the status's pill turned on its side. A press
/// opens it again.
struct BoardFoldedStrip: View {
    let name: String
    let glyph: String
    let tone: PurlayTone
    let count: Int
    let meter: WipMeter?
    let onExpand: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: onExpand) {
            VStack(spacing: Spacing.space2) {
                countBadge
                BoardSidewaysLayout {
                    HStack(spacing: Spacing.space1_5) {
                        Image(systemName: glyph)
                            .accessibilityHidden(true)
                        Text(verbatim: name)
                            .lineLimit(1)
                    }
                    .purlayFont(Typography.control, weight: .semibold)
                    .foregroundStyle(tone.ink)
                    .padding(.horizontal, Spacing.space2_5)
                    .padding(.vertical, Spacing.space1)
                    .background(tone.background, in: .capsule)
                    .overlay {
                        Capsule().strokeBorder(tone.edge, lineWidth: Stroke.strokeHairline)
                    }
                    .rotationEffect(.degrees(90))
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, Spacing.space2)
            .frame(width: Spacing.space11)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(isHovered ? Brand.workHover : Brand.boardWell, in: .rect(cornerRadius: Radius.radius4))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radius4)
                    .strokeBorder(Brand.edgeContainer, lineWidth: Stroke.strokeHairline)
            }
            .contentShape(.rect(cornerRadius: Radius.radius4))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(Text(ProjectsWords.foldCollapsed))
        .accessibilityHint(Text(ProjectsWords.expandColumn))
        .accessibilityAddTraits(.isButton)
        .help(Text(ProjectsWords.expandColumn))
    }

    private var accessibilityLabel: Text {
        var parts = [name, String(localized: ProjectsWords.itemsCount(count))]
        if let meter { parts.append(BoardWipLine.sentence(meter)) }
        return Text(verbatim: parts.joined(separator: ", "))
    }

    @ViewBuilder private var countBadge: some View {
        let words = meter.map { "\($0.count.formatted())/\($0.limit.formatted())" } ?? count.formatted()
        switch meter?.severity {
        case .warn?:
            BoardWipBadge(
                words: words, glyph: "exclamationmark.triangle.fill", fill: Brand.wipWarnFill, ink: Brand.wipWarnInk)
        case .refuse?:
            BoardWipBadge(words: words, glyph: "lock.fill", fill: Brand.wipRefuseFill, ink: Brand.wipRefuseInk)
        case .calm?, nil:
            Text(verbatim: words)
                .purlayFont(Typography.fine, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(tone.ink)
                .padding(.horizontal, Spacing.space1_5)
                .frame(minHeight: Size.sizeCountS + Spacing.space1)
                .background(tone.background, in: .capsule)
        }
    }
}

/// Lays out one view turned a quarter: it takes the room of its own height across and its own width down, so a pill on its
/// side fits a narrow strip.
struct BoardSidewaysLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let size = subviews.first?.sizeThatFits(.unspecified) else { return .zero }
        return CGSize(width: size.height, height: size.width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .unspecified)
    }
}

/// An empty column's dashed place a card would take, the status's glyph over its words (D-418 item 5).
struct BoardEmptyPlace: View {
    let glyph: String
    let statusName: String

    var body: some View {
        VStack(spacing: Spacing.space1_5) {
            Image(systemName: glyph)
                .purlayFont(Typography.heading, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
                .accessibilityHidden(true)
            Text(ProjectsWords.emptyColumn(statusName))
                .purlayFont(Typography.control, weight: .medium)
                .foregroundStyle(Brand.inkMuted)
                .multilineTextAlignment(.center)
            Text(ProjectsWords.emptyColumnHint)
                .purlayFont(Typography.fine, weight: .regular)
                .foregroundStyle(Brand.inkSubtle)
                .multilineTextAlignment(.center)
        }
        .padding(Spacing.space4)
        .frame(maxWidth: .infinity, minHeight: Size.sizeCardRowCompact)
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radius2)
                .strokeBorder(Brand.borderDefault, style: StrokeStyle(lineWidth: Stroke.strokeHairline, dash: [4, 4]))
        }
        .accessibilityElement(children: .combine)
    }
}
