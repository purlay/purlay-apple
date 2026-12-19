#if os(macOS)
import PurlayDesign
import PurlayTokens
import SwiftUI

/// A row of tabs on a tonal capsule track, with a sliding active pill and crisp pointer hover feedback.
struct GlassTabs<Tab: Hashable>: View {
    let tabs: [Tab]
    @Binding var selection: Tab
    let title: (Tab) -> Text
    /// A symbol beside each title, where the tabs are pages of their own rather than views of one thing.
    var image: ((Tab) -> String)? = nil
    @Namespace private var pill
    @State private var hoveredTab: Tab?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let strokeColor = contrast == .increased ? Brand.borderStrong : Brand.workBorder
        HStack(spacing: Spacing.space0_5) {
            ForEach(tabs, id: \.self) { tab in
                let chosen = tab == selection
                let hovered = hoveredTab == tab
                Button {
                    withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                        selection = tab
                    }
                } label: {
                    label(tab, chosen: chosen)
                        .lineLimit(1)
                        .font(.callout.weight(chosen ? .semibold : .regular))
                        .foregroundStyle(chosen || hovered ? Brand.ink : Brand.inkMuted)
                        .padding(.horizontal, Spacing.space3)
                        .frame(maxWidth: .infinity, minHeight: Size.sizeControlS)
                        .background {
                            if chosen {
                                Capsule()
                                    .fill(Brand.workSurface)
                                    .overlay {
                                        Capsule().strokeBorder(strokeColor, lineWidth: Stroke.strokeHairline)
                                    }
                                    .purlayTokenShadow(Shadows.shadowWorkSegment, intensity: 1.0)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            } else if hovered {
                                Capsule().fill(Brand.tintHover)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    hoveredTab = isHovered ? tab : (hoveredTab == tab ? nil : hoveredTab)
                }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hoveredTab)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(Spacing.space0_5)
        .background(Brand.workPage, in: Capsule())
        .overlay {
            Capsule().strokeBorder(strokeColor, lineWidth: Stroke.strokeHairline)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func label(_ tab: Tab, chosen: Bool) -> some View {
        if let image {
            Label {
                title(tab)
            } icon: {
                Image(systemName: image(tab))
                    .foregroundStyle(chosen ? Brand.accentText : Brand.inkMuted)
            }
        } else {
            title(tab)
        }
    }
}
#endif
