import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Single-project workspace featuring an open page header, underline Board/List tabs, filters, and tabular or board views.
struct ProjectDetailView: View {
    let model: AppModel
    let projectID: Uuid
    @Bindable var viewModel: ProjectsViewModel
    let onInspect: (WorkItem) -> Void
    let onNewWorkItem: (Uuid?) -> Void
    var onDismissBackground: () -> Void = {}

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var quickAddTitle = ""
    @State private var isCreating = false
    @State private var isFailedBannerDismissed = false

    private var detail: ProjectDetail? {
        model.projectDetails[projectID]
    }

    private var projectSummary: Project? {
        model.projects.first(where: { $0.id == projectID })
    }

    private var projectName: String {
        detail?.name ?? projectSummary?.name ?? ""
    }

    private var projectKey: String? {
        detail?.key ?? projectSummary?.key
    }

    private var projectDescription: String {
        detail?.description ?? projectSummary?.description ?? ""
    }

    private var sortedStatuses: [ProjectStatus] {
        (detail?.statuses ?? []).sorted { $0.position < $1.position }
    }

    private var allItems: [WorkItem] {
        model.workItemsByProject[projectID] ?? []
    }

    private var filteredItems: [WorkItem] {
        viewModel.filteredItems(
            allItems,
            projects: model.projects,
            currentUserID: model.me?.user.id,
            todayKey: model.projectsTodayKey
        )
    }

    private var titleStyle: TypeStyle {
        #if os(macOS)
        return Typography.pageTitle
        #else
        return horizontalSizeClass == .compact ? Typography.pageTitleNarrow : Typography.pageTitle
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
            let contentWidth = max(0, proxy.size.width - horizontalPadding * 2)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: isCompact ? Spacing.space3 : Spacing.space4) {
                    pageHeader

                    ProjectViewModeTabBar(
                        viewMode: $viewModel.viewMode,
                        cardDensity: $viewModel.cardDensity
                    )

                    if model.workItemsStatus == .failed && !isFailedBannerDismissed {
                        ProjectsLoadErrorBanner(
                            message: ProjectsWords.loadProjectsFailed,
                            onDismiss: { isFailedBannerDismissed = true },
                            onRetry: reloadProject
                        )
                    }

                    VStack(alignment: .leading, spacing: Spacing.space2_5) {
                        WorkItemFilterBar(viewModel: viewModel)

                        ProjectQuickAddBar(
                            text: $quickAddTitle,
                            isSubmitting: isCreating,
                            onSubmit: submitQuickAdd
                        )
                    }

                    if model.workItemsStatus == .loading && allItems.isEmpty {
                        ProgressView(ProjectsWords.loadingProjects)
                            .frame(maxWidth: .infinity)
                            .padding(Spacing.space8)
                    } else if viewModel.hasActiveFilters && filteredItems.isEmpty {
                        ProjectsEmptyStateCard(
                            systemImage: "line.3.horizontal.decrease.circle",
                            title: ProjectsWords.noMatchingItems,
                            description: ProjectsWords.noMatchingItemsHint,
                            actionTitle: ProjectsWords.resetFilters,
                            action: viewModel.resetFilters
                        )
                    } else if viewModel.viewMode == .board && !sortedStatuses.isEmpty {
                        boardContent(availableWidth: contentWidth)
                    } else if viewModel.viewMode == .timeline {
                        ProjectTimelineView(
                            model: model,
                            projectID: projectID,
                            items: filteredItems,
                            statuses: sortedStatuses,
                            viewModel: viewModel,
                            availableWidth: contentWidth,
                            isCompact: isCompact,
                            onInspect: onInspect
                        )
                    } else if viewModel.viewMode == .calendar {
                        ProjectCalendarView(
                            model: model,
                            projectID: projectID,
                            items: filteredItems,
                            statuses: sortedStatuses,
                            viewModel: viewModel,
                            availableWidth: contentWidth,
                            isCompact: isCompact,
                            onInspect: onInspect,
                            onNewWorkItem: onNewWorkItem
                        )
                    } else {
                        listContent(availableWidth: contentWidth)
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, isCompact ? Spacing.space2_5 : Spacing.space4)
                .purlayCanvasBackgroundTap(minHeight: proxy.size.height, action: onDismissBackground)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.automatic)
        }
        .onChange(of: model.workItemsStatus) { _, newValue in
            if newValue == .loading {
                isFailedBannerDismissed = false
            }
        }
    }

    private var pageHeader: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            VStack(alignment: .leading, spacing: Spacing.space1_5) {
                HStack(spacing: Spacing.space2) {
                    if let projectKey {
                        PurlayBadge(Text(projectKey), prominent: true)
                    }

                    if let counts = detail?.itemCounts {
                        let total = max(1, counts.total)
                        let fraction = Double(min(counts.done, total)) / Double(total)
                        HStack(spacing: Spacing.space2) {
                            GeometryReader { barProxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Brand.progressTrack)
                                    if counts.done > 0 {
                                        Capsule()
                                            .fill(Brand.accent)
                                            .frame(width: max(6, barProxy.size.width * fraction))
                                    }
                                }
                            }
                            .frame(width: Size.sizeProgressSm, height: 6)

                            Text("\(counts.done)/\(counts.total)")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(Brand.inkSubtle)
                        }
                    }
                }

                Text(projectName)
                    .purlayType(titleStyle)
                    .foregroundStyle(Brand.ink)

                if !projectDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(projectDescription)
                        .font(.callout)
                        .foregroundStyle(Brand.inkMuted)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: Spacing.space2)

            Button {
                onNewWorkItem(sortedStatuses.first?.id)
            } label: {
                Label {
                    Text(ProjectsWords.newWorkItem)
                } icon: {
                    Image(systemName: "plus")
                }
            }
            .purlayActionButton(.primary, shape: .capsule)
        }
    }

    private var uncategorizedFilteredItems: [WorkItem] {
        let knownStatusIDs = Set(sortedStatuses.map(\.id))
        return filteredItems.filter { item in
            guard let statusID = item.statusId else { return true }
            return !knownStatusIDs.contains(statusID)
        }
    }

    @ViewBuilder
    private func listContent(availableWidth: CGFloat) -> some View {
        if sortedStatuses.isEmpty {
            if filteredItems.isEmpty {
                ProjectsEmptyStateCard(
                    systemImage: "tray",
                    title: ProjectsWords.openWork,
                    description: ProjectsWords.quickAddPlaceholder,
                    actionTitle: ProjectsWords.newWorkItem,
                    action: { onNewWorkItem(nil) }
                )
            } else {
                WorkItemTableGroup(
                    title: Text(projectName),
                    systemImage: "tray.full",
                    tone: .neutral,
                    count: filteredItems.count,
                    availableWidth: availableWidth,
                    isCollapsible: false,
                    onAddItem: { onNewWorkItem(nil) },
                    rows: {
                        tableRows(for: filteredItems, status: nil, availableWidth: availableWidth)
                    }
                )
            }
        } else {
            LazyVStack(alignment: .leading, spacing: Spacing.space4) {
                ForEach(sortedStatuses, id: \.id) { status in
                    let groupItems = filteredItems.filter { $0.statusId == status.id }
                    if !groupItems.isEmpty || !viewModel.hasActiveFilters {
                        let groupKey = "project.\(projectID.value).\(status.id.value)"
                        WorkItemTableGroup(
                            title: Text(status.name),
                            systemImage: ProjectToneMapping.systemImage(for: status.glyph),
                            tone: ProjectToneMapping.tone(for: status.tone),
                            count: groupItems.count,
                            availableWidth: availableWidth,
                            isCollapsible: true,
                            isCollapsed: viewModel.isGroupCollapsed(groupKey),
                            onToggleCollapse: { viewModel.toggleGroupCollapsed(groupKey) },
                            onAddItem: { onNewWorkItem(status.id) },
                            rows: {
                                tableRows(for: groupItems, status: status, availableWidth: availableWidth)
                            }
                        )
                    }
                }

                let uncategorized = uncategorizedFilteredItems
                if !uncategorized.isEmpty {
                    let groupKey = "project.\(projectID.value).uncategorized"
                    WorkItemTableGroup(
                        title: Text(ProjectsWords.openWork),
                        systemImage: "circle",
                        tone: .neutral,
                        count: uncategorized.count,
                        availableWidth: availableWidth,
                        isCollapsible: true,
                        isCollapsed: viewModel.isGroupCollapsed(groupKey),
                        onToggleCollapse: { viewModel.toggleGroupCollapsed(groupKey) },
                        onAddItem: { onNewWorkItem(nil) },
                        rows: {
                            tableRows(for: uncategorized, status: nil, availableWidth: availableWidth)
                        }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func tableRows(
        for items: [WorkItem],
        status: ProjectStatus?,
        availableWidth: CGFloat
    ) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            let assignee = ProjectPersonLookup.user(
                id: item.assigneeId,
                model: model,
                projectID: projectID
            )
            if index > 0 {
                Rectangle()
                    .fill(Brand.workDivider)
                    .frame(height: Stroke.strokeHairline)
            }
            ProjectDetailListRow(
                item: item,
                itemKey: viewModel.formattedKey(for: item, projects: model.projects),
                status: status,
                allStatuses: sortedStatuses,
                assignee: assignee,
                assigneeShortName: assignee.map { viewModel.shortName(for: $0) },
                blockedBy: model.myWorkBlocked[item.id.value],
                todayKey: model.projectsTodayKey,
                density: viewModel.cardDensity,
                availableWidth: availableWidth,
                isSelected: model.selectedWorkItem?.id == item.id,
                onToggleComplete: { toggleComplete(item) },
                onMoveStatus: { target in moveStatus(item, to: target) },
                onTap: { onInspect(item) }
            )
        }
    }

    private func boardContent(availableWidth: CGFloat) -> some View {
        let uncategorized = uncategorizedFilteredItems
        return ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: Spacing.space3) {
                ForEach(sortedStatuses, id: \.id) { status in
                    let columnItems = filteredItems.filter { $0.statusId == status.id }
                    ProjectBoardColumnView(
                        status: status,
                        items: columnItems,
                        allStatuses: sortedStatuses,
                        projects: model.projects,
                        model: model,
                        viewModel: viewModel,
                        onInspect: onInspect,
                        onToggleComplete: toggleComplete,
                        onMoveStatus: moveStatus,
                        onAddItem: { onNewWorkItem(status.id) }
                    )
                }

                if !uncategorized.isEmpty {
                    ProjectBoardColumnView(
                        status: nil,
                        items: uncategorized,
                        allStatuses: sortedStatuses,
                        projects: model.projects,
                        model: model,
                        viewModel: viewModel,
                        onInspect: onInspect,
                        onToggleComplete: toggleComplete,
                        onMoveStatus: moveStatus,
                        onAddItem: { onNewWorkItem(nil) }
                    )
                }
            }
            .frame(minWidth: availableWidth, alignment: .leading)
            .background {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: onDismissBackground)
            }
            .padding(.bottom, Spacing.space2)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.automatic)
    }

    private func submitQuickAdd() {
        let title = quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 200, !isCreating else { return }
        isCreating = true
        Task {
            defer { isCreating = false }
            let defaultStatus = sortedStatuses.first?.id
            if await model.createWorkItem(title: title, projectID: projectID, statusID: defaultStatus) != nil {
                quickAddTitle = ""
            }
        }
    }

    private func toggleComplete(_ item: WorkItem) {
        let nextState: WorkItemState = item.state == .done ? .open : .done
        Task {
            await model.updateWorkItem(item, state: nextState)
        }
    }

    private func moveStatus(_ item: WorkItem, to status: ProjectStatus) {
        Task {
            await model.updateWorkItem(item, statusID: status.id)
        }
    }

    private func reloadProject() {
        Task {
            await model.reloadProjectsData(for: .project(projectID))
        }
    }
}
