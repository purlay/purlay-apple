import PurlayTokens
import SwiftUI

extension View {
    /// The canvas a signed-in screen's content rests on: the surface, with a soft wash of Purlay's blue falling from the top
    /// edge behind the system's navigation bar.
    ///
    /// The wash is a background, never a bar of its own: content scrolls over it and the system's bar (Liquid Glass from
    /// iOS 26) picks it up, so nothing is clipped and the status bar keeps the system's own ink.
    public func purlayCanvas() -> some View {
        modifier(PurlayCanvasModifier())
    }
}

private struct PurlayCanvasModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    /// How far down the wash reaches before it is the plain surface.
    private static let washHeight: CGFloat = 380

    /// The wash at its strongest, at the top edge, kept calibrated so `inkPlaceholder` keeps >= 4.5:1 AA contrast.
    private var washOpacity: Double {
        if contrast == .increased { return 0 }
        return colorScheme == .dark ? 0.12 : 0.09
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                Brand.surface100
                    .overlay(alignment: .top) {
                        LinearGradient(
                            stops: [
                                .init(color: Brand.accent.opacity(washOpacity), location: 0.0),
                                .init(color: Brand.accent.opacity(washOpacity * 0.65), location: 0.25),
                                .init(color: Brand.accent.opacity(washOpacity * 0.32), location: 0.50),
                                .init(color: Brand.accent.opacity(washOpacity * 0.10), location: 0.75),
                                .init(color: Brand.accent.opacity(0), location: 1.0),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: Self.washHeight)
                    }
                    .ignoresSafeArea()
            }
    }
}
