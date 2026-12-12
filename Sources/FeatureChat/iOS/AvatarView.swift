import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// Deterministic person avatar with optional online or away indicator (`ChatState.Presence`).
struct AvatarView: View {
    let name: String
    let seed: String
    let size: CGFloat
    var presence: ChatState.Presence?
    var ringBackground: Color = Brand.surface100

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(Brand.avatar(for: seed))
                .frame(width: size, height: size)
                .overlay {
                    Text(verbatim: initials)
                        // The default design: the rounded one has no capital Ç, Ö, İ or Ş and falls back to a thinner face for them.
                        .font(.system(size: max(10, size * 0.38), weight: .semibold))
                        .foregroundStyle(Brand.ink)
                        .minimumScaleFactor(0.6)
                }

            if let presence, presence.online {
                Circle()
                    .fill(presence.away ? ringBackground : Brand.success)
                    .frame(width: Size.sizeDot, height: Size.sizeDot)
                    .overlay {
                        if presence.away {
                            Circle().strokeBorder(Brand.inkSubtle, lineWidth: 1.5)
                        }
                    }
                    .padding(1)
                    .background(Circle().fill(ringBackground))
                    .offset(x: 1, y: 1)
            }
        }
        .accessibilityHidden(true)
    }

    private var initials: String {
        let parts = name.split(whereSeparator: { $0.isWhitespace })
        if parts.count >= 2, let first = parts.first?.first, let last = parts.last?.first {
            return String([first, last]).uppercased()
        }
        if let first = name.first {
            return String(first).uppercased()
        }
        return "?"
    }
}
