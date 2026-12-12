import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Airy status column on the Project Board view with header controls, card stack, and inline bottom add action.
struct ProjectBoardColumnView: View {
    let status: ProjectStatus?
    let items: [WorkItem]
    let allStatuses: [ProjectStatus]
    let projects: [Project]
    let model: AppModel
    @Bindable var viewModel: ProjectsViewModel
    let onInspect: (WorkItem) -> Void
    let onToggleComplete: (WorkItem) -> Void
    let onMoveStatus: (WorkItem, ProjectStatus) -> Void
    let onAddItem: () -> Void

    @State private var isAddHovered = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var columnTone: PurlayTone {
        status.map { ProjectToneMapping.tone(for: $0.tone) } ?? .neutral
    }

    private var statusTitle: Text {
        status.map { Text($0.name) } ?? Text(ProjectsWords.openWork)
    }

    private var statusGlyph: String {
        status.map { ProjectToneMapping.systemImage(for: $0.glyph) } ?? "circle"
    }

    private var columnWidth: Double {
        #if os(macOS)
        return Size.sizeSwitcher
        #else
        return horizontalSizeClass == .regular ? Size.sizeSwitcher : Size.sizeBoardColumnNarrow
        #endif
    }

    private var addButtonMinHeight: Double {
        #if os(macOS)
        return 38
        #else
        return Size.sizeControlTouch
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2_5) {
            Rectangle()
                .fill(columnTone.dot)
                .frame(height: 3)
                .clipShape(.capsule)

            HStack(spacing: Spacing.space2) {
                Image(systemName: statusGlyph)
                    .font(.system(size: Typography.heading.size, weight: .semibold))
                    .foregroundStyle(columnTone.ink)
                    .accessibilityHidden(true)

                statusTitle
                    .purlayType(Typography.heading)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)

                Text(items.count, format: .number)
                    .font(.system(size: Typography.fine.size, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(columnTone.ink)
                    .padding(.horizontal, Spacing.space2)
                    .padding(.vertical, 2.5)
                    .background(columnTone.background, in: .capsule)
                    .overlay {
                        Capsule()
                            .strokeBorder(columnTone.edge, lineWidth: Stroke.strokeHairline)
                    }

                Spacer(minLength: 0)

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
            .padding(.horizontal, Spacing.space1)
            .padding(.top, Spacing.space0_5)

            LazyVStack(spacing: Spacing.space2_5) {
                ForEach(items, id: \.id) { item in
                    let assignee = ProjectPersonLookup.user(
                        id: item.assigneeId,
                        model: model,
                        projectID: item.projectId
                    )
                    WorkItemCard(
                        item: item,
                        itemKey: viewModel.formattedKey(for: item, projects: projects),
                        assignee: assignee,
                        assigneeShortName: assignee.map { viewModel.shortName(for: $0) },
                        blockedBy: model.myWorkBlocked[item.id.value],
                        todayKey: model.projectsTodayKey,
                        density: viewModel.cardDensity,
                        statuses: allStatuses,
                        isSelected: model.selectedWorkItem?.id == item.id,
                        onToggleComplete: { onToggleComplete(item) },
                        onMoveStatus: { target in onMoveStatus(item, target) },
                        onTap: { onInspect(item) }
                    )
                }
            }

            Button(action: onAddItem) {
                HStack(spacing: Spacing.space1_5) {
                    Image(systemName: "plus")
                        .font(.system(size: Typography.control.size, weight: .semibold))
                    Text(ProjectsWords.createItem)
                        .font(.system(size: 13.5, weight: .medium))
                }
                .foregroundStyle(isAddHovered ? Brand.ink : Brand.inkMuted)
                .frame(maxWidth: .infinity, minHeight: addButtonMinHeight)
                .background(
                    isAddHovered ? Brand.workHover : .clear,
                    in: .rect(cornerRadius: Radius.radiusPrimary)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusPrimary)
                        .strokeBorder(
                            isAddHovered ? Brand.workBorder : .clear,
                            lineWidth: Stroke.strokeHairline
                        )
                }
                .contentShape(.rect(cornerRadius: Radius.radiusPrimary))
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isAddHovered = hovering
            }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isAddHovered)
        }
        .padding(Spacing.space3)
        .frame(width: columnWidth, alignment: .top)
        .background(columnTone.boardTint, in: .rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : columnTone.edge,
                    lineWidth: Stroke.strokeHairline
                )
        }
    }
}
