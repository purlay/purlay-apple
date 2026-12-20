import PurlayTokens
import SwiftUI

/// Which ends of a sideways row of chips have more of the row past them.
struct ChipRowEdges: Equatable {
    var leading: Bool
    var trailing: Bool

    static let none = ChipRowEdges(leading: false, trailing: false)

    /// Less than half a point past an end counts as at it, so a row at rest or barely bounced shows no fade there.
    static func of(offset: CGFloat, viewport: CGFloat, content: CGFloat) -> ChipRowEdges {
        guard viewport > 0 else { return .none }
        return ChipRowEdges(leading: offset > 0.5, trailing: offset + viewport < content - 0.5)
    }
}

/// The widths of a chip row's edge mask: what each end with more of the row past it fades over, and, at the trailing end,
/// the points before the row's edge that stay clear. The row always sits beside pinned buttons, so a chip that only just
/// starts is hidden whole there, never shown as a sliver against them.
enum ChipRowMask {
    static let fade: CGFloat = Spacing.space8
    static let clearTail: CGFloat = Spacing.space6

    /// The width at the leading edge a chip is hidden or fading over.
    static func leadingReach(_ edges: ChipRowEdges) -> CGFloat { edges.leading ? fade : 0 }

    /// The width at the trailing edge a chip is hidden or fading over.
    static func trailingReach(_ edges: ChipRowEdges) -> CGFloat { edges.trailing ? fade + clearTail : 0 }
}

/// A row of chips that scrolls sideways. Each end where more of the row lies past the edge fades out, so a chip cut off
/// there says that the row goes on; an end the row has reached keeps a hard edge, so its last chip reads whole.
struct ChipScrollRow<Chips: View>: View {
    @ViewBuilder let chips: () -> Chips

    @State private var edges = ChipRowEdges.none

    var body: some View {
        ScrollView(.horizontal) {
            chips()
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: ChipRowEdges.self) { geometry in
            ChipRowEdges.of(
                offset: geometry.contentOffset.x + geometry.contentInsets.leading,
                viewport: geometry.containerSize.width,
                content: geometry.contentSize.width + geometry.contentInsets.leading + geometry.contentInsets.trailing
            )
        } action: { _, next in
            edges = next
        }
        .mask {
            HStack(spacing: 0) {
                if edges.leading {
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: ChipRowMask.fade)
                }
                Rectangle()
                if edges.trailing {
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: ChipRowMask.fade)
                    Color.clear.frame(width: ChipRowMask.clearTail)
                }
            }
        }
    }
}
