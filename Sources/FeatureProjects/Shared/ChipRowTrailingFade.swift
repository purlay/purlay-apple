import PurlayTokens
import SwiftUI

extension View {
    /// Fades the trailing edge of a row of chips that scrolls sideways, so a chip cut off there says that the row goes on
    /// instead of ending in a hard edge. After the fade, `hiddenTail` of the row is clear: beside round buttons, a chip
    /// that only just starts is hidden whole, not shown as a sliver against them. Off while the row fits (`isActive`).
    func chipRowTrailingFade(hiddenTail: CGFloat = 0, isActive: Bool = true) -> some View {
        mask {
            if isActive {
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Spacing.space8)
                    Color.clear.frame(width: hiddenTail)
                }
            } else {
                Rectangle()
            }
        }
    }
}
