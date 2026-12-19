import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Collapsible table container for a status or planning bucket group with header, aligned column headers, continuous rows, and inline add action.
struct WorkItemTableGroup<Rows: View>: View {
    let title: Text
    let systemImage: String
    let tone: PurlayTone
    let count: Int
    var availableWidth: CGFloat = 900
    var isCollapsible: Bool = true
    var isCollapsed: Bool = false
    var onToggleCollapse: (() -> Void)?
    var showsStatusColumn: Bool = true
    var visibleColumns: Set<WorkItemColumn> = WorkItemColumn.defaultVisible
    var sortChain: WorkItemSortChain = WorkItemSortChain()
    var onSort: ((WorkItemSortKey, Bool) -> Void)?
    var onAddItem: (() -> Void)?
    @ViewBuilder var rows: () -> Rows

    @State private var isHeaderHovered = false
    @State private var isAddHovered = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var tableLayout: WorkItemTableLayout {
        WorkItemTableLayout(
            availableWidth: availableWidth,
            horizontalSizeClass: horizontalSizeClass,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    private var isWideTable: Bool {
        tableLayout.isWideTable
    }

    private var headerMinHeight: Double {
        #if os(macOS)
        return 44
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var addRowMinHeight: Double {
        #if os(macOS)
        return 40
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var containerBorder: Color {
        contrast == .increased ? Brand.borderStrong : Brand.workBorder
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader

            if !isCollapsed {
                VStack(alignment: .leading, spacing: 0) {
                    if count > 0 {
                        if isWideTable {
                            Rectangle()
                                .fill(Brand.workDivider)
                                .frame(height: Stroke.strokeHairline)

                            WorkItemTableHeader(
                                availableWidth: availableWidth,
                                showsStatusColumn: showsStatusColumn,
                                visibleColumns: visibleColumns,
                                sortChain: sortChain,
                                onSort: onSort
                            )
                        } else {
                            Rectangle()
                                .fill(Brand.workDivider)
                                .frame(height: Stroke.strokeHairline)
                        }

                        rows()
                    }

                    if let onAddItem {
                        Rectangle()
                            .fill(Brand.workDivider)
                            .frame(height: Stroke.strokeHairline)

                        Button(action: onAddItem) {
                            HStack(spacing: Spacing.space2) {
                                Image(systemName: "plus")
                                    .purlayFont(Typography.control, weight: .semibold)
                                Text(ProjectsWords.createItem)
                                    .purlayFont(size: 13.5, weight: .medium)
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(isAddHovered ? Brand.ink : Brand.inkMuted)
                            .padding(.horizontal, Spacing.space4)
                            .frame(maxWidth: .infinity, minHeight: addRowMinHeight, alignment: .leading)
                            .background(isAddHovered ? Brand.workHover : .clear)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            isAddHovered = hovering
                        }
                        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isAddHovered)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(Brand.workSurface)
        .clipShape(.rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(containerBorder, lineWidth: Stroke.strokeHairline)
        }
        .purlayTokenShadow(Shadows.shadowCard, intensity: 0.16)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isCollapsed)
    }

    private var groupHeader: some View {
        HStack(spacing: Spacing.space2) {
            if isCollapsible, let onToggleCollapse {
                Button {
                    withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                        onToggleCollapse()
                    }
                } label: {
                    headerLeadingContent
                        .frame(maxWidth: .infinity, minHeight: headerMinHeight, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    isHeaderHovered = hovering
                }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHeaderHovered)
                .accessibilityAddTraits(.isHeader)
                .accessibilityValue(Text(isCollapsed ? ProjectsWords.foldCollapsed : ProjectsWords.foldExpanded))
            } else {
                headerLeadingContent
                    .frame(maxWidth: .infinity, minHeight: headerMinHeight, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }

            if let onAddItem, isWideTable {
                Button {
                    onAddItem()
                } label: {
                    Label {
                        Text(ProjectsWords.createItem)
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
                .labelStyle(.iconOnly)
                .purlayActionButton(.ghost, compact: true, shape: .circle)
            }
        }
        .padding(.horizontal, Spacing.space4)
        .frame(minHeight: headerMinHeight)
        .background(isHeaderHovered && isCollapsible ? Brand.workHover : Brand.workSurface)
    }

    private var headerLeadingContent: some View {
        HStack(spacing: Spacing.space2) {
            if isCollapsible {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.inkSubtle)
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    .frame(width: 14)
                    .accessibilityHidden(true)
            }

            Image(systemName: systemImage)
                .purlayFont(Typography.heading, weight: .semibold)
                .foregroundStyle(tone.ink)
                .accessibilityHidden(true)

            title
                .purlayType(Typography.heading)
                .foregroundStyle(Brand.ink)
                .lineLimit(1)

            Text(count, format: .number)
                .purlayFont(Typography.fine, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(tone.ink)
                .padding(.horizontal, Spacing.space2)
                .padding(.vertical, 2.5)
                .background(tone.background, in: .capsule)
                .overlay {
                    Capsule()
                        .strokeBorder(tone.edge, lineWidth: Stroke.strokeHairline)
                }

            Spacer(minLength: 0)
        }
    }
}
