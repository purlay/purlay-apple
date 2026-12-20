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
            // Titles never break inside a word (A11Y-07, IPD-02): the tabs keep one line, drop their titles to icons
            // where they do not fit, and become a menu where even the icons do not (a large text size on a phone).
            ViewThatFits(in: .horizontal) {
                tabs(showsTitles: true)
                tabs(showsTitles: false)
                modeMenu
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
        // Centred on the tabs' own height, so the bar is as tall with the menu as without it and the tabs never move
        // between the sections that have a density and those that do not.
        .frame(minHeight: tabMinHeight)
    }

    /// The List's density is the row's (D-436); the Board's stays the card's.
    private var densityTitle: LocalizedStringResource {
        viewMode == .list ? ProjectsWords.rowDensity : ProjectsWords.density
    }

    private func tabs(showsTitles: Bool) -> some View {
        HStack(spacing: Spacing.space1) {
            ForEach(modes) { mode in
                tabButton(for: mode, showsTitle: showsTitles)
            }
        }
        .fixedSize()
    }

    private var modeMenu: some View {
        Menu {
            Picker(selection: $viewMode) {
                ForEach(modes) { mode in
                    Label {
                        Text(mode.title)
                    } icon: {
                        Image(systemName: mode.systemImage)
                    }
                    .tag(mode)
                }
            } label: {
                Text(ProjectsWords.viewModeMenu)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: Spacing.space1_5) {
                Image(systemName: viewMode.systemImage)
                    .foregroundStyle(Brand.accentText)
                Text(viewMode.title)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(Brand.ink)
            .frame(minHeight: tabMinHeight)
            .contentShape(.rect)
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel(Text(ProjectsWords.viewModeMenu))
        .accessibilityValue(Text(viewMode.title))
    }

    private func tabButton(for mode: ProjectsViewModel.ViewMode, showsTitle: Bool) -> some View {
        let isSelected = viewMode == mode
        let isHovered = hoveredMode == mode

        return Button {
            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                viewMode = mode
            }
        } label: {
            Label {
                Text(mode.title)
                    .lineLimit(1)
            } icon: {
                Image(systemName: mode.systemImage)
                    .foregroundStyle(isSelected ? Brand.accentText : (isHovered ? Brand.ink : Brand.inkMuted))
            }
            .labelStyle(TabLabelStyle(showsTitle: showsTitle))
            .purlayFont(Typography.row, weight: isSelected ? .semibold : .medium)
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
        .help(Text(mode.title))
    }
}

/// A tab's label with its title, or its icon alone where the titles do not fit; VoiceOver reads the title either way.
private struct TabLabelStyle: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        if showsTitle {
            Label(configuration)
        } else {
            Label(configuration)
                .labelStyle(.iconOnly)
        }
    }
}
