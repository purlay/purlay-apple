import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Reusable search and filter strip for work item lists and project boards.
struct WorkItemFilterBar: View {
    @Bindable var viewModel: ProjectsViewModel
    var showMineToggle: Bool = true
    /// The List's Sort and Fields menus (D-432, D-433); My work has its own order and fields.
    var showsListOptions: Bool = false

    @FocusState private var isSearchFocused: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// One row on a wide screen; at an accessibility text size the chips and menus grow past it, so they stack as on a
    /// phone and the search keeps its width.
    private var isWideLayout: Bool {
        #if os(macOS)
        return true
        #else
        return horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
        #endif
    }

    /// The chips and the List's menus share a line, except at an accessibility text size, where the menus take their own
    /// so the chips keep room to be read.
    private var chipsAndOptionsLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space2))
            : AnyLayout(HStackLayout(spacing: Spacing.space2))
    }

    private var chipMinHeight: Double {
        #if os(macOS)
        return 34
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var searchMinHeight: Double {
        #if os(macOS)
        return 36
        #else
        return Size.sizeControlTouch
        #endif
    }

    var body: some View {
        if isWideLayout {
            HStack(spacing: Spacing.space2_5) {
                searchField
                    .frame(maxWidth: Size.sizeSearch + Spacing.space6)

                ChipScrollRow {
                    filterChipsRow
                }

                if showsListOptions {
                    listOptions
                }

                if viewModel.hasActiveFilters {
                    Button(action: viewModel.resetFilters) {
                        Text(ProjectsWords.resetFilters)
                    }
                    .purlayActionButton(.ghost, compact: true, shape: .capsule)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                HStack(spacing: Spacing.space2) {
                    searchField

                    if viewModel.hasActiveFilters {
                        Button(action: viewModel.resetFilters) {
                            Text(ProjectsWords.resetFilters)
                        }
                        .purlayActionButton(.ghost, compact: true, shape: .capsule)
                    }
                }

                chipsAndOptionsLayout {
                    ChipScrollRow {
                        filterChipsRow
                    }

                    if showsListOptions {
                        listOptions
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Spacing.space2) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(isSearchFocused ? Brand.accentText : Brand.inkSubtle)
                .accessibilityHidden(true)

            TextField("", text: $viewModel.searchText, prompt: Text(ProjectsWords.searchWorkItemsPrompt))
                .textFieldStyle(.plain)
                .purlayFont(Typography.row, weight: .regular)
                .foregroundStyle(Brand.ink)
                .focused($isSearchFocused)
                #if os(macOS)
            .onExitCommand {
                isSearchFocused = false
                PurlayFocus.clear()
            }
                #endif

            if !viewModel.searchText.isEmpty {
                Button {
                    clearSearch()
                } label: {
                    Label {
                        Text(ProjectsWords.clearSelection)
                    } icon: {
                        Image(systemName: "xmark.circle.fill")
                    }
                }
                .labelStyle(.iconOnly)
                .purlayActionButton(.ghost, compact: true, shape: .circle)
            }
        }
        .padding(.horizontal, Spacing.space2_5)
        .frame(minHeight: searchMinHeight)
        .background(Brand.workHead, in: .rect(cornerRadius: Radius.radiusControl))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusControl)
                .strokeBorder(
                    isSearchFocused
                        ? Brand.composerFocus
                        : (contrast == .increased ? Brand.borderStrong : Brand.workBorder),
                    lineWidth: isSearchFocused ? 1.5 : Stroke.strokeHairline
                )
        }
        .contentShape(.rect(cornerRadius: Radius.radiusControl))
        .onTapGesture {
            isSearchFocused = true
        }
    }

    private var filterChipsRow: some View {
        HStack(spacing: Spacing.space2) {
            if showMineToggle {
                FilterChipToggle(
                    title: ProjectsWords.filterMineOnly,
                    systemImage: "person",
                    isSelected: $viewModel.mineOnly,
                    minHeight: chipMinHeight
                )
            }

            FilterChipToggle(
                title: ProjectsWords.filterOverdueOnly,
                systemImage: "exclamationmark.circle",
                isSelected: $viewModel.overdueOnly,
                minHeight: chipMinHeight
            )

            FilterChipToggle(
                title: ProjectsWords.hideCompleted,
                systemImage: "eye.slash",
                isSelected: $viewModel.hideCompleted,
                minHeight: chipMinHeight
            )

            PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 190) { isOpen in
                ProjectsMenuChipLabel(
                    isActive: isOpen || viewModel.selectedPriority != nil,
                    compact: true,
                    minHeight: chipMinHeight
                ) {
                    HStack(spacing: Spacing.space1) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                        if let priority = viewModel.selectedPriority {
                            Text(ProjectToneMapping.title(for: priority))
                        } else {
                            Text(ProjectsWords.filterByPriority)
                        }
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isOpen)
                    }
                }
            } content: { dismiss in
                PurlayDropdownItem(isSelected: viewModel.selectedPriority == nil) {
                    viewModel.selectedPriority = nil
                    dismiss()
                } label: {
                    Text(SharedWords.all)
                }

                PurlayDropdownDivider()

                ForEach(WorkItemPriority.known, id: \.rawValue) { priority in
                    PurlayDropdownItem(
                        systemImage: ProjectToneMapping.systemImage(for: priority),
                        iconTint: ProjectToneMapping.tone(for: priority).ink,
                        isSelected: viewModel.selectedPriority == priority
                    ) {
                        viewModel.selectedPriority = priority
                        dismiss()
                    } label: {
                        Text(ProjectToneMapping.title(for: priority))
                    }
                }
            }

        }
    }

    /// The List's Sort and Fields menus stay at the row's end, outside the chips that scroll, so they are always in reach
    /// on an iPad, where the chips run past the edge (IPD-16).
    private var listOptions: some View {
        HStack(spacing: Spacing.space2) {
            WorkItemSortMenu(viewModel: viewModel, minHeight: chipMinHeight)
            WorkItemFieldsMenu(viewModel: viewModel, minHeight: chipMinHeight)
        }
    }

    private func clearSearch() {
        viewModel.searchText = ""
    }
}
