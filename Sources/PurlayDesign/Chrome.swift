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
    private static let washHeight: CGFloat = 300

    /// The wash at its strongest, at the top edge. Dark surfaces take more of it to read as blue at all; with Increase
    /// Contrast the canvas is the plain surface.
    private var washOpacity: Double {
        if contrast == .increased { return 0 }
        return colorScheme == .dark ? 0.28 : 0.16
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                Brand.surface100
                    .overlay(alignment: .top) {
                        LinearGradient(
                            colors: [Brand.accent.opacity(washOpacity), Brand.accent.opacity(0)],
                            startPoint: .top, endPoint: .bottom
                        )
                        .frame(height: Self.washHeight)
                    }
                    .ignoresSafeArea()
            }
    }
}

extension View {
    /// A list row that opens something beside its list (an iPad's detail column): the one open now wears a soft accent, as a
    /// sidebar's chosen row does, and VoiceOver says it is selected. Unselected, the row has no ground of its own.
    public func purlaySelectableRow(_ isSelected: Bool) -> some View {
        listRowBackground(
            RoundedRectangle(cornerRadius: Radius.radiusLg, style: .continuous)
                .fill(isSelected ? Brand.accentSubtle : Color.clear)
                .padding(.horizontal, Spacing.space2)
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension EnvironmentValues {
    /// Whether a list stands beside a detail column that shows what it opens (an iPad's split view). A column of a split view
    /// is compact even on iPad, so the size class cannot tell.
    @Entry public var purlayListBesideDetail = false
}
