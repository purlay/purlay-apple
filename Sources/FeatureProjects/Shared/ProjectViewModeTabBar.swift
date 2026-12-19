import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Underline view-mode switcher (`List` | `Board` | `Timeline` | `Calendar`) paired with a right-aligned density menu (row density on the List).
struct ProjectViewModeTabBar: View {
    @Binding var viewMode: ProjectsViewModel.ViewMode
    @Binding var cardDensity: ProjectsViewModel.CardDensity

    @Namespace private var tabNamespace
    @State private var hoveredMode: ProjectsViewModel.ViewMode?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var modes: [ProjectsViewModel.ViewMode] {
        ProjectsViewModel.ViewMode.allCases
    }

    private var isCompactWidth: Bool {
        #if os(macOS)
        return false
        #else
        return horizontalSizeClass == .compact
        #endif
    }

    private var tabMinHeight: Double {
        #if os(macOS)
        return 38
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var densityMinHeight: Double {
        #if os(macOS)
        return Size.sizeControl
        #else
        return Size.sizeControlTouch
        #endif
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.space3) {
            HStack(spacing: Spacing.space1) {
                ForEach(modes) { mode in
                    tabButton(for: mode)
                }
            }

            Spacer(minLength: Spacing.space2)

            if viewMode.usesDensity {
                densityMenu
            }
        }
        .background(alignment: .bottom) {
            Rectangle()
                .fill(Brand.workDivider)
                .frame(height: Stroke.strokeHairline)
        }
    }

    private var densityMenu: some View {
        PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 176) { isOpen in
            ProjectsMenuChipLabel(isActive: isOpen, compact: true, minHeight: densityMinHeight) {
                HStack(spacing: Spacing.space1_5) {
                    Image(systemName: "rectangle.grid.1x2")
                    if !isCompactWidth {
                        Text(densityTitle)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isOpen)
                    }
                }
            }
        } content: { dismiss in
            ForEach(ProjectsViewModel.CardDensity.allCases) { density in
                PurlayDropdownItem(isSelected: cardDensity == density) {
                    cardDensity = density
                    dismiss()
                } label: {
                    Text(viewMode == .list ? density.rowTitle : density.title)
                }
            }
        }
        .accessibilityLabel(densityTitle)
        .padding(.bottom, Spacing.space1_5)
    }

    /// The List's density is the row's (D-436); the Board's stays the card's.
    private var densityTitle: LocalizedStringResource {
        viewMode == .list ? ProjectsWords.rowDensity : ProjectsWords.density
    }

    private func tabButton(for mode: ProjectsViewModel.ViewMode) -> some View {
        let isSelected = viewMode == mode
        let isHovered = hoveredMode == mode

        return Button {
            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                viewMode = mode
            }
        } label: {
            Label {
                Text(mode.title)
            } icon: {
                Image(systemName: mode.systemImage)
                    .foregroundStyle(isSelected ? Brand.accentText : (isHovered ? Brand.ink : Brand.inkMuted))
            }
            .font(.system(size: Typography.row.size, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected || isHovered ? Brand.ink : Brand.inkMuted)
            .padding(.horizontal, Spacing.space3)
            .frame(minHeight: tabMinHeight)
            .background {
                if isHovered && !isSelected {
                    RoundedRectangle(cornerRadius: Radius.radiusControl)
                        .fill(Brand.workHover)
                        .padding(.vertical, Spacing.space1)
                }
            }
            .overlay(alignment: .bottom) {
                if isSelected {
                    Rectangle()
                        .fill(Brand.accent)
                        .frame(height: 2)
                        .matchedGeometryEffect(id: "project.viewmode.underline", in: tabNamespace)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredMode = hovering ? mode : (hoveredMode == mode ? nil : hoveredMode)
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hoveredMode)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
