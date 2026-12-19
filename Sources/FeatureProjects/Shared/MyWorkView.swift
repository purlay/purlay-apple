import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Personal work planner grouped into the four collapsible `MyWorkBucket` table containers with bulk selection and bucket moves.
struct MyWorkView: View {
    let model: AppModel
    @Bindable var viewModel: ProjectsViewModel
    let onInspect: (WorkItem) -> Void
    var onDismissBackground: () -> Void = {}

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isFailedBannerDismissed = false
    /// The word after a move, with the way back to the bucket it left (IPD-05).
    @State private var undoNotice: ProjectsUndoNotice?
    /// The bucket a dragged row is over, so its group shows where the row goes.
    @State private var targetedBucket: MyWorkBucket?

    /// Rows are dragged where a drag starts with a pointer or a touch at once: on a Mac and an iPad. On a phone a press
    /// opens the menu, which keeps the bucket move ("Plan For…").
    private var acceptsRowDrag: Bool {
        #if os(macOS)
        return true
        #else
        return horizontalSizeClass == .regular
        #endif
    }

    private var filteredItems: [WorkItem] {
        viewModel.filteredItems(
            model.myWorkItems,
            projects: model.projects,
            currentUserID: model.me?.user.id,
            todayKey: model.projectsTodayKey
        )
    }

    private var groupedBuckets: [MyWorkBucket: [WorkItem]] {
        viewModel.groupMyWorkItems(filteredItems, placements: model.myWorkPlacements)
    }

    private var controlMinHeight: Double {
        #if os(macOS)
        return Size.sizeControl
        #else
        return Size.sizeControlTouch
        #endif
    }

    private func pageHorizontalPadding(for width: CGFloat) -> Double {
        let resolved: CGFloat
        if width > 0 {
            resolved = width
        } else {
            #if os(macOS)
            resolved = 900
            #else
            resolved = horizontalSizeClass == .regular ? 900 : 390
            #endif
        }
        return resolved >= 600 ? Spacing.space6 : Spacing.space3
    }

    var body: some View {
        GeometryReader { proxy in
            let horizontalPadding = pageHorizontalPadding(for: proxy.size.width)
            let isCompact = proxy.size.width > 0 && proxy.size.width < 600
            let tableWidth = max(0, proxy.size.width - horizontalPadding * 2)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: isCompact ? Spacing.space3 : Spacing.space4) {
                    ProjectsPageHeader(
                        title: ProjectsWords.myWork,
                        count: filteredItems.count
                    ) {
                        EmptyView()
                    } trailing: {
                        if !model.myWorkItems.isEmpty {
                            Button(action: toggleSelectionMode) {
                                Label {
                                    Text(
                                        viewModel.isSelecting ? ProjectsWords.clearSelection : ProjectsWords.selectItems
                                    )
                                } icon: {
                                    Image(systemName: viewModel.isSelecting ? "xmark" : "checkmark.circle")
                                }
                            }
                            .purlayActionButton(
                                viewModel.isSelecting ? .primary : .secondary,
                                compact: true,
                                shape: .capsule
                            )
                        }
                    }

                    if model.myWorkStatus == .failed && !isFailedBannerDismissed {
                        ProjectsLoadErrorBanner(
                            message: ProjectsWords.loadProjectsFailed,
                            onDismiss: { isFailedBannerDismissed = true },
                            onRetry: reloadMyWork
                        )
                    }

                    WorkItemFilterBar(viewModel: viewModel, showMineToggle: false)

                    if model.myWorkStatus == .loading && model.myWorkItems.isEmpty {
                        ProgressView(ProjectsWords.loadingProjects)
                            .frame(maxWidth: .infinity)
                            .padding(Spacing.space8)
                    } else if model.myWorkItems.isEmpty {
                        ProjectsEmptyStateCard(
                            systemImage: "checkmark.seal",
                            title: ProjectsWords.myWorkEmpty,
                            description: ProjectsWords.myWorkEmptyDescription
                        )
                    } else if filteredItems.isEmpty && viewModel.hasActiveFilters {
                        ProjectsEmptyStateCard(
                            systemImage: "line.3.horizontal.decrease.circle",
                            title: ProjectsWords.noMatchingItems,
                            description: ProjectsWords.noMatchingItemsHint,
                            actionTitle: ProjectsWords.resetFilters,
                            action: viewModel.resetFilters
                        )
                    } else {
                        LazyVStack(alignment: .leading, spacing: Spacing.space4) {
                            ForEach(MyWorkBucket.allCases) { bucket in
                                let items = groupedBuckets[bucket] ?? []
                                if !items.isEmpty || !viewModel.hasActiveFilters {
                                    let groupKey = "mywork.\(bucket.rawValue)"
                                    WorkItemTableGroup(
                                        title: Text(ProjectToneMapping.title(for: bucket)),
                                        systemImage: ProjectToneMapping.systemImage(for: bucket),
                                        tone: ProjectToneMapping.tone(for: bucket),
                                        count: items.count,
                                        availableWidth: tableWidth,
                                        isCollapsible: true,
                                        isCollapsed: viewModel.isGroupCollapsed(groupKey),
                                        onToggleCollapse: { viewModel.toggleGroupCollapsed(groupKey) },
                                        rows: {
                                            bucketRows(items, in: bucket, availableWidth: tableWidth)
                                        }
                                    )
                                    .overlay {
                                        if targetedBucket == bucket {
                                            RoundedRectangle(cornerRadius: Radius.radiusCard)
                                                .strokeBorder(Brand.boardDropRing, lineWidth: Stroke.strokeFocus)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .dropDestination(for: String.self) { payloads, _ in
                                        drop(payloads, into: bucket)
                                    } isTargeted: { isTargeted in
                                        targetedBucket = isTargeted ? bucket : nil
                                    }
                                }
                            }
                        }
                    }

                    if !(model.myWorkStatus == .loading && model.myWorkItems.isEmpty) {
                        MyWorkDoneLatelySection(model: model, viewModel: viewModel, onInspect: onInspect)
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, isCompact ? Spacing.space2_5 : Spacing.space4)
                .purlayCanvasBackgroundTap(minHeight: proxy.size.height, action: onDismissBackground)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.automatic)
            .projectsUndoNotice($undoNotice)
        }
        .purlayBottomBar {
            if viewModel.isSelecting && !viewModel.selectedItemIDs.isEmpty {
                bulkActionBar
            }
        }
        .onChange(of: model.myWorkStatus) { _, newValue in
            if newValue == .loading {
                isFailedBannerDismissed = false
            }
        }
        .task(id: projectsWithoutDetail) { await loadMissingDetails() }
    }

    @ViewBuilder
    private func bucketRows(_ items: [WorkItem], in bucket: MyWorkBucket, availableWidth: CGFloat) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            let assignee = ProjectPersonLookup.user(
                id: item.assigneeId,
                model: model,
                projectID: item.projectId
            )
            let isRowSelected =
                viewModel.isSelecting
                ? viewModel.selectedItemIDs.contains(item.id)
                : model.selectedWorkItem?.id == item.id

            if index > 0 {
                Rectangle()
                    .fill(Brand.workDivider)
                    .frame(height: Stroke.strokeHairline)
            }

            let row = WorkItemRow(
                item: item,
                itemKey: viewModel.formattedKey(for: item, projects: model.projects),
                status: statusFor(item: item),
                assignee: assignee,
                assigneeShortName: assignee.map { viewModel.shortName(for: $0) },
                blockedBy: model.myWorkBlocked[item.id.value],
                todayKey: model.projectsTodayKey,
                density: viewModel.cardDensity,
                isSelecting: viewModel.isSelecting,
                isSelected: isRowSelected,
                availableWidth: availableWidth,
                onToggleComplete: {
                    handlePrimaryRowControl(for: item)
                },
                onTap: {
                    if viewModel.isSelecting {
                        viewModel.toggleSelection(for: item.id)
                    } else {
                        onInspect(item)
                    }
                }
            )
            Group {
                if acceptsRowDrag {
                    row.draggable(BoardDragPayload.encode([item.id]))
                } else {
                    row
                }
            }
            .workItemActions(
                model: model,
                item: item,
                itemKey: viewModel.formattedKey(for: item, projects: model.projects),
                onOpen: { onInspect(item) }
            ) {
                Menu {
                    ForEach(MyWorkBucket.allCases) { target in
                        Button {
                            move(item, from: bucket, to: target)
                        } label: {
                            Label {
                                Text(ProjectToneMapping.title(for: target))
                            } icon: {
                                Image(
                                    systemName: target == bucket
                                        ? "checkmark"
                                        : ProjectToneMapping.systemImage(for: target)
                                )
                            }
                        }
                    }
                } label: {
                    Label {
                        Text(ProjectsWords.moveToBucket)
                    } icon: {
                        Image(systemName: "arrow.right.circle")
                    }
                }
            }
        }
    }

    private var bulkActionBar: some View {
        HStack(spacing: Spacing.space2_5) {
            Text(ProjectsWords.selectedItemsCount(viewModel.selectedItemIDs.count))
                .font(.callout.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)

            Spacer(minLength: 0)

            PurlayDropdownMenu(arrowEdge: .top, minWidth: 200) { isOpen in
                ProjectsMenuChipLabel(isActive: isOpen, isProminent: true, minHeight: controlMinHeight) {
                    Label {
                        Text(ProjectsWords.moveToBucket)
                    } icon: {
                        Image(systemName: "arrow.right.circle.fill")
                    }
                }
            } content: { dismiss in
                ForEach(MyWorkBucket.allCases) { bucket in
                    PurlayDropdownItem(systemImage: ProjectToneMapping.systemImage(for: bucket)) {
                        bulkPlace(in: bucket)
                        dismiss()
                    } label: {
                        Text(ProjectToneMapping.title(for: bucket))
                    }
                }
            }

            Button(action: viewModel.clearSelection) {
                Text(SharedWords.cancel)
            }
            .purlayActionButton(.secondary, shape: .capsule)
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2_5)
        .purlaySurface(.floatingControl, in: .rect(cornerRadius: Radius.radiusOverlay))
        .padding(.horizontal, Spacing.space4)
        .padding(.bottom, Spacing.space2)
    }

    /// The projects My Work's items belong to whose statuses are not read yet: their names fill the Work Status column.
    private var projectsWithoutDetail: [Uuid] {
        Array(Set(model.myWorkItems.compactMap(\.projectId))).filter { model.projectDetails[$0] == nil }
            .sorted { $0.description < $1.description }
    }

    private func loadMissingDetails() async {
        for projectID in projectsWithoutDetail {
            await model.loadProjectDetail(projectID)
        }
    }

    private func statusFor(item: WorkItem) -> ProjectStatus? {
        guard let projectID = item.projectId, let statusID = item.statusId else { return nil }
        return model.projectDetails[projectID]?.statuses.first(where: { $0.id == statusID })
    }

    private func toggleSelectionMode() {
        if viewModel.isSelecting {
            viewModel.clearSelection()
        } else {
            viewModel.isSelecting = true
        }
    }

    private func handlePrimaryRowControl(for item: WorkItem) {
        if viewModel.isSelecting {
            viewModel.toggleSelection(for: item.id)
        } else {
            toggleComplete(item)
        }
    }

    private func toggleComplete(_ item: WorkItem) {
        let nextState: WorkItemState = item.state == .done ? .open : .done
        Task {
            await model.updateWorkItem(item, state: nextState)
        }
    }

    /// Plans a dragged row for the bucket it is dropped on. Rows already there are left as they are.
    private func drop(_ payloads: [String], into bucket: MyWorkBucket) -> Bool {
        let ids = Set(payloads.flatMap(BoardDragPayload.decode))
        var moved = false
        for item in model.myWorkItems where ids.contains(item.id) {
            guard let source = currentBucket(of: item), source != bucket else { continue }
            move(item, from: source, to: bucket)
            moved = true
        }
        return moved
    }

    private func currentBucket(of item: WorkItem) -> MyWorkBucket? {
        MyWorkBucket.allCases.first { bucket in
            groupedBuckets[bucket]?.contains { $0.id == item.id } == true
        }
    }

    /// Plans an item for a bucket through the engine, the one call the menu's "Plan For…" makes too. Once the server has
    /// taken it, the word after it offers the way back to the bucket it left, and is the only way back: My work keeps no
    /// entry on the system's undo stack, so a banner's Undo can never leave one behind that Cmd+Z would run later. A
    /// refused move shows the engine's error alone, never "Moved" beside it.
    private func move(_ item: WorkItem, from source: MyWorkBucket, to target: MyWorkBucket) {
        guard source != target else { return }
        Task {
            guard await model.placeMyWorkItem(item, in: target) else { return }
            let next = ProjectsUndoNotice(
                message: ProjectsWords.myWorkMoved(String(localized: ProjectToneMapping.title(for: target))),
                undo: {
                    Task { await model.placeMyWorkItem(item, in: source) }
                })
            undoNotice = next
            AccessibilityNotification.Announcement(String(localized: next.message)).post()
        }
    }

    private func bulkPlace(in bucket: MyWorkBucket) {
        let items = viewModel.selectedItems(from: model.myWorkItems)
        guard !items.isEmpty else { return }
        viewModel.clearSelection()
        Task {
            await model.placeMyWorkItems(items, in: bucket)
        }
    }

    private func reloadMyWork() {
        Task {
            await model.reloadMyWork()
        }
    }
}
