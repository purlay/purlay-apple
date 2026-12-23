import PurlayTokens
import SwiftUI

/// Sliding pill segmented selector shared by Projects (List / Board) and macOS/iOS mode switchers.
public struct PurlaySegmentedPill<Option: Hashable>: View {
    private let options: [Option]
    @Binding private var selection: Option
    private let label: (Option) -> Text
    private let icon: ((Option) -> String)?
    private let track: Color
    @Namespace private var namespace
    @State private var hoveredOption: Option?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var isEnabled

    public init(
        _ options: [Option],
        selection: Binding<Option>,
        icon: ((Option) -> String)? = nil,
        track: Color = Brand.workPage,
        @ViewBuilder label: @escaping (Option) -> Text
    ) {
        self.options = options
        self._selection = selection
        self.icon = icon
        self.track = track
        self.label = label
    }

    public var body: some View {
        HStack(spacing: Spacing.space0_5) {
            ForEach(options, id: \.self) { option in
                optionButton(for: option)
            }
        }
        .padding(Spacing.space0_5)
        .background(track, in: .capsule)
        .overlay {
            Capsule()
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : Brand.edgeContainer,
                    lineWidth: Stroke.strokeHairline
                )
        }
        .accessibilityElement(children: .contain)
    }

    private var pillMinHeight: CGFloat {
        #if os(macOS)
        34
        #else
        Size.sizeControlTouch
        #endif
    }

    private func optionButton(for option: Option) -> some View {
        let isSelected = option == selection
        let isHovered = hoveredOption == option
        let strokeColor = contrast == .increased ? Brand.borderStrong : Brand.workBorder
        let foregroundColor: Color =
            if !isEnabled {
                Brand.disabledInk
            } else if isSelected || isHovered {
                Brand.ink
            } else {
                Brand.quietInk(contrast)
            }
        return Button {
            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                selection = option
            }
        } label: {
            pillLabel(for: option, selected: isSelected)
                .purlayFont(size: 13.5, weight: isSelected ? .semibold : .medium)
                .lineLimit(1)
                .foregroundStyle(foregroundColor)
                .padding(.horizontal, Spacing.space3)
                .frame(maxWidth: .infinity, minHeight: pillMinHeight)
                .background {
                    if isSelected {
                        selectedBackdrop(strokeColor: strokeColor)
                    } else if isHovered && isEnabled {
                        Capsule().fill(Brand.tintHover)
                    }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredOption = hovering ? option : (hoveredOption == option ? nil : hoveredOption)
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hoveredOption)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectedBackdrop(strokeColor: Color) -> some View {
        Capsule()
            .fill(Brand.workSurface)
            .overlay {
                Capsule()
                    .strokeBorder(strokeColor, lineWidth: Stroke.strokeHairline)
            }
            .purlayTokenShadow(Shadows.shadowWorkSegment, intensity: 1.0)
            .matchedGeometryEffect(id: "purlay.segmented.pill", in: namespace)
    }

    @ViewBuilder
    private func pillLabel(for option: Option, selected: Bool) -> some View {
        if let icon {
            Label {
                label(option)
            } icon: {
                Image(systemName: icon(option))
                    .foregroundStyle(selected ? Brand.accentText : Brand.quietInk(contrast))
            }
        } else {
            label(option)
        }
    }
}
