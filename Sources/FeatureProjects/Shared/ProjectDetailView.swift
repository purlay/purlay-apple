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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var quickAddTitle = ""
    @State private var isCreating = false
    @State private var isFailedBannerDismissed = false
    /// The word after a Timeline or Calendar change, at the foot of the screen with its Undo (IPD-09).
    @State private var undoNotice: ProjectsUndoNotice?
    /// The name's bottom edge in the page's content, and whether it has scrolled under the bars (PA-1).
    @State private var titleBottom: CGFloat = 0
    @State private var showsTitleInBar = false

    nonisolated private static let scrollContentSpace = "projectDetail.content"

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
                        WorkItemFilterBar(viewModel: viewModel, showsListOptions: viewModel.viewMode == .list)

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
                            onInspect: onInspect,
                            notice: $undoNotice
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
                            onNewWorkItem: onNewWorkItem,
                            notice: $undoNotice
                        )
                    } else {
                        listContent(availableWidth: contentWidth)
                    }

                    if model.workItemsTruncated {
                        ProjectsTruncatedNote()
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, isCompact ? Spacing.space2_5 : Spacing.space4)
                .purlayCanvasBackgroundTap(minHeight: proxy.size.height, action: onDismissBackground)
                .coordinateSpace(name: Self.scrollContentSpace)
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                ScrolledTitle.showsInBar(
                    visibleTop: geometry.contentOffset.y + geometry.contentInsets.top,
                    titleBottom: titleBottom
                )
            } action: { _, shows in
                showsTitleInBar = shows
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.automatic)
            .projectsUndoNotice($undoNotice)
        }
        .onChange(of: viewModel.viewMode) { _, _ in
            undoNotice = nil
        }
        .scrolledTitleInBar(projectName, isShown: showsTitleInBar)
        .purlayBottomBar {
            if viewModel.isSelecting && viewModel.viewMode == .list {
                selectionBar
            }
        }
        .onChange(of: model.workItemsStatus) { _, newValue in
            if newValue == .loading {
                isFailedBannerDismissed = false
            }
        }
    }

    private var selectionBar: some View {
        WorkItemSelectionBar(
            count: viewModel.selectedItemIDs.count,
            onMarkComplete: markSelectedComplete,
            onAssignToMe: assignSelectedToMe,
            onCancel: viewModel.clearSelection
        )
    }

    /// At an accessibility text size the New Work Item button goes under the title, at its own width; otherwise it
    /// stands beside it and drops to its icon where its words do not fit (A11Y-07).
    private var pageHeaderLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space3))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.space3))
    }

    /// A phone's header: the key, name and progress on one line and the description on the next, so the work starts
    /// higher (IPD-06). New Work Item is the pinned bar's there, so the header does not repeat it.
    private var usesCondensedHeader: Bool {
        #if os(iOS)
        return horizontalSizeClass != .regular && !dynamicTypeSize.isAccessibilitySize
        #else
        return false
        #endif
    }

    @ViewBuilder
    private var pageHeader: some View {
        if usesCondensedHeader {
            VStack(alignment: .leading, spacing: Spacing.space1) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                    if let projectKey {
                        PurlayBadge(Text(projectKey), prominent: true)
                    }
                    projectTitle
                    Spacer(minLength: Spacing.space2)
                    if let counts = detail?.itemCounts {
                        progressMeter(counts)
                    }
                }
                projectDescriptionText(lineLimit: 1)
            }
        } else {
            pageHeaderLayout {
                VStack(alignment: .leading, spacing: Spacing.space1_5) {
                    HStack(spacing: Spacing.space2) {
                        if let projectKey {
                            PurlayBadge(Text(projectKey), prominent: true)
                        }
                        if let counts = detail?.itemCounts {
                            progressMeter(counts)
                        }
                    }
                    projectTitle
                    projectDescriptionText(lineLimit: 2)
                }

                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: Spacing.space2)
                }

                ViewThatFits(in: .horizontal) {
                    newWorkItemButton(iconOnly: false)
                    newWorkItemButton(iconOnly: true)
                }
                .layoutPriority(dynamicTypeSize.isAccessibilitySize ? 0 : 1)
            }
        }
    }

    /// The project's name, whose bottom edge says when it has scrolled under the bars and goes to the navigation bar.
    private var projectTitle: some View {
        Text(projectName)
            .purlayType(titleStyle)
            .foregroundStyle(Brand.ink)
            .accessibilityAddTraits(.isHeader)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .named(Self.scrollContentSpace)).maxY
            } action: { bottom in
                titleBottom = bottom
            }
    }

    @ViewBuilder
    private func projectDescriptionText(lineLimit: Int) -> some View {
        if !projectDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            MessagePreview.text(projectDescription)
                .font(.callout)
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(lineLimit)
        }
    }

    private func progressMeter(_ counts: ProjectItemCounts) -> some View {
        let total = max(1, counts.total)
        let fraction = Double(min(counts.done, total)) / Double(total)
        return HStack(spacing: Spacing.space2) {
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
                .lineLimit(1)
        }
        .fixedSize()
    }

    private func newWorkItemButton(iconOnly: Bool) -> some View {
        Button {
            onNewWorkItem(sortedStatuses.first?.id)
        } label: {
            Label {
                Text(ProjectsWords.newWorkItem)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "plus")
            }
            .labelStyle(WordsOrIconLabelStyle(iconOnly: iconOnly))
        }
        .purlayActionButton(.primary, shape: iconOnly ? .circle : .capsule)
        .fixedSize()
        .help(Text(ProjectsWords.newWorkItem))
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
        let sortContext = WorkItemSortContext.make(items: allItems, statuses: sortedStatuses, model: model)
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
                let rows = viewModel.sortedItems(filteredItems, context: sortContext)
                WorkItemTableGroup(
                    title: Text(projectName),
                    systemImage: "tray.full",
                    tone: .neutral,
                    count: rows.count,
                    availableWidth: availableWidth,
                    isCollapsible: false,
                    visibleColumns: viewModel.visibleColumns,
                    sortChain: viewModel.sortChain,
                    onSort: sortHandler,
                    onAddItem: { onNewWorkItem(nil) },
                    rows: {
                        tableRows(for: rows, status: nil, availableWidth: availableWidth)
                    }
                )
            }
        } else {
            LazyVStack(alignment: .leading, spacing: Spacing.space4) {
                ForEach(sortedStatuses, id: \.id) { status in
                    let groupItems = viewModel.sortedItems(
                        filteredItems.filter { $0.statusId == status.id },
                        context: sortContext
                    )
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
                            visibleColumns: viewModel.visibleColumns,
                            sortChain: viewModel.sortChain,
                            onSort: sortHandler,
                            onAddItem: { onNewWorkItem(status.id) },
                            rows: {
                                tableRows(for: groupItems, status: status, availableWidth: availableWidth)
                            }
                        )
                    }
                }

                let uncategorized = viewModel.sortedItems(uncategorizedFilteredItems, context: sortContext)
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
                        visibleColumns: viewModel.visibleColumns,
                        sortChain: viewModel.sortChain,
                        onSort: sortHandler,
                        onAddItem: { onNewWorkItem(nil) },
                        rows: {
                            tableRows(for: uncategorized, status: nil, availableWidth: availableWidth)
                        }
                    )
                }
            }
        }
    }

    /// Heads sort only where the List is a table (a desk or a tablet); a phone sorts from its Sort menu.
    private var sortHandler: ((WorkItemSortKey, Bool) -> Void)? {
        { key, extending in viewModel.tapSortHead(key, extendingSort: extending) }
    }

    @ViewBuilder
    private func tableRows(
        for items: [WorkItem],
        status: ProjectStatus?,
        availableWidth: CGFloat
    ) -> some View {
        let isPhone = availableWidth > 0 && availableWidth < 600
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            let assignee = ProjectPersonLookup.user(
                id: item.assigneeId,
                model: model,
                projectID: projectID
            )
            let itemKey = viewModel.formattedKey(for: item, projects: model.projects)
            if index > 0 {
                Rectangle()
                    .fill(Brand.workDivider)
                    .frame(height: Stroke.strokeHairline)
            }
            ProjectDetailListRow(
                item: item,
                itemKey: itemKey,
                status: status,
                allStatuses: sortedStatuses,
                assignee: assignee,
                assigneeShortName: assignee.map { viewModel.shortName(for: $0) },
                blockedBy: model.myWorkBlocked[item.id.value],
                todayKey: model.projectsTodayKey,
                density: viewModel.cardDensity,
                availableWidth: availableWidth,
                visibleColumns: viewModel.visibleColumns,
                isSelecting: viewModel.isSelecting,
                isSelected: isChosen(item),
                onMoveStatus: { target in moveStatus(item, to: target) },
                isStatusRefused: { target in refusesMove(item, to: target) },
                onToggleComplete: { handlePrimaryControl(item) },
                onTap: { handleRowTap(item) },
                onChoose: isPhone ? { viewModel.selectItems([item.id]) } : nil
            )
            .workItemActions(
                model: model,
                item: item,
                itemKey: itemKey,
                isMenuEnabled: !isPhone,
                onOpen: { onInspect(item) }
            )
        }
    }

    private func refusesMove(_ item: WorkItem, to target: ProjectStatus) -> Bool {
        ProjectBoardRules.refuses(
            [item.id], into: target, projectItems: allItems, types: detail?.types ?? [])
    }

    private func isChosen(_ item: WorkItem) -> Bool {
        viewModel.isSelecting
            ? viewModel.selectedItemIDs.contains(item.id)
            : model.selectedWorkItem?.id == item.id
    }

    private func handlePrimaryControl(_ item: WorkItem) {
        if viewModel.isSelecting {
            viewModel.toggleSelection(for: item.id)
        } else {
            toggleComplete(item)
        }
    }

    private func handleRowTap(_ item: WorkItem) {
        if viewModel.isSelecting {
            viewModel.toggleSelection(for: item.id)
        } else {
            onInspect(item)
        }
    }

    private func markSelectedComplete() {
        let items = viewModel.selectedItems(from: filteredItems).filter { $0.state != .done }
        viewModel.clearSelection()
        Task {
            for item in items {
                await model.updateWorkItem(item, state: .done)
            }
        }
    }

    private func assignSelectedToMe() {
        guard let me = model.me?.user.id else { return }
        let items = viewModel.selectedItems(from: filteredItems)
        viewModel.clearSelection()
        Task {
            for item in items {
                await model.updateWorkItem(item, assigneeID: .some(me))
            }
        }
    }

    private func boardContent(availableWidth: CGFloat) -> some View {
        let uncategorized = uncategorizedFilteredItems
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Spacing.space3) {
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
            .fixedSize(horizontal: false, vertical: true)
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
