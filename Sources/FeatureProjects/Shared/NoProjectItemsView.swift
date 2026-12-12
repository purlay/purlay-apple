import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Triage queue for work items not yet assigned to a project inside a structured tabular container.
struct NoProjectItemsView: View {
    let model: AppModel
    @Bindable var viewModel: ProjectsViewModel
    let onInspect: (WorkItem) -> Void
    let onNewWorkItem: () -> Void
    var onDismissBackground: () -> Void = {}

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var quickAddTitle = ""
    @State private var isCreating = false
    @State private var isFailedBannerDismissed = false

    private var filteredItems: [WorkItem] {
        viewModel.filteredItems(
            model.noProjectItems,
            projects: model.projects,
            currentUserID: model.me?.user.id,
            todayKey: model.projectsTodayKey
        )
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
                        title: ProjectsWords.noProject,
                        count: filteredItems.count
                    ) {
                        EmptyView()
                    } trailing: {
                        Button(action: onNewWorkItem) {
                            Label {
                                Text(ProjectsWords.newWorkItem)
                            } icon: {
                                Image(systemName: "plus")
                            }
                        }
                        .purlayActionButton(.primary, shape: .capsule)
                    }

                    if model.workItemsStatus == .failed && !isFailedBannerDismissed {
                        ProjectsLoadErrorBanner(
                            message: ProjectsWords.loadProjectsFailed,
                            onDismiss: { isFailedBannerDismissed = true },
                            onRetry: reloadItems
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

                    if model.workItemsStatus == .loading && model.noProjectItems.isEmpty {
                        ProgressView(ProjectsWords.loadingProjects)
                            .frame(maxWidth: .infinity)
                            .padding(Spacing.space8)
                    } else if filteredItems.isEmpty && viewModel.hasActiveFilters {
                        ProjectsEmptyStateCard(
                            systemImage: "line.3.horizontal.decrease.circle",
                            title: ProjectsWords.noMatchingItems,
                            description: ProjectsWords.noMatchingItemsHint,
                            actionTitle: ProjectsWords.resetFilters,
                            action: viewModel.resetFilters
                        )
                    } else if filteredItems.isEmpty {
                        ProjectsEmptyStateCard(
                            systemImage: "tray",
                            title: ProjectsWords.noProjectEmpty,
                            description: ProjectsWords.noProjectEmptyDescription,
                            actionTitle: ProjectsWords.newWorkItem,
                            action: onNewWorkItem
                        )
                    } else {
                        WorkItemTableGroup(
                            title: Text(ProjectsWords.noProject),
                            systemImage: "tray",
                            tone: .neutral,
                            count: filteredItems.count,
                            availableWidth: tableWidth,
                            isCollapsible: false,
                            showsStatusColumn: false,
                            onAddItem: onNewWorkItem
                        ) {
                            ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
                                let assignee = ProjectPersonLookup.user(id: item.assigneeId, model: model)
                                if index > 0 {
                                    Rectangle()
                                        .fill(Brand.workDivider)
                                        .frame(height: Stroke.strokeHairline)
                                }
                                WorkItemRow(
                                    item: item,
                                    itemKey: nil,
                                    status: nil,
                                    assignee: assignee,
                                    assigneeShortName: assignee.map { viewModel.shortName(for: $0) },
                                    blockedBy: model.myWorkBlocked[item.id.value],
                                    todayKey: model.projectsTodayKey,
                                    density: viewModel.cardDensity,
                                    isSelected: model.selectedWorkItem?.id == item.id,
                                    availableWidth: tableWidth,
                                    showsStatusColumn: false,
                                    onToggleComplete: { toggleComplete(item) },
                                    onTap: { onInspect(item) }
                                )
                                .contextMenu {
                                    if !model.activeProjects.isEmpty {
                                        Menu {
                                            ForEach(model.activeProjects, id: \.id) { project in
                                                Button("\(project.key) · \(project.name)") {
                                                    assign(item, to: project.id)
                                                }
                                            }
                                        } label: {
                                            Label {
                                                Text(ProjectsWords.projects)
                                            } icon: {
                                                Image(systemName: "folder")
                                            }
                                        }
                                    }

                                    Menu {
                                        ForEach(WorkItemPriority.known, id: \.rawValue) { priority in
                                            Button {
                                                updatePriority(item, to: priority)
                                            } label: {
                                                Label {
                                                    Text(ProjectToneMapping.title(for: priority))
                                                } icon: {
                                                    Image(
                                                        systemName: item.priority == priority
                                                            ? "checkmark"
                                                            : ProjectToneMapping.systemImage(for: priority)
                                                    )
                                                }
                                            }
                                        }
                                    } label: {
                                        Label {
                                            Text(ProjectsWords.priorityLabel)
                                        } icon: {
                                            Image(systemName: "flag")
                                        }
                                    }

                                    Button {
                                        toggleComplete(item)
                                    } label: {
                                        Label {
                                            Text(
                                                item.state == .done
                                                    ? ProjectsWords.reopenItem : ProjectsWords.markComplete)
                                        } icon: {
                                            Image(
                                                systemName: item.state == .done
                                                    ? "arrow.uturn.backward.circle" : "checkmark.circle")
                                        }
                                    }
                                }
                            }
                        }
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

    private func submitQuickAdd() {
        let title = quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 200, !isCreating else { return }
        isCreating = true
        Task {
            defer { isCreating = false }
            if await model.createWorkItem(title: title, projectID: nil) != nil {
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

    private func assign(_ item: WorkItem, to projectID: Uuid) {
        Task {
            await model.updateWorkItem(item, projectID: .some(projectID))
        }
    }

    private func updatePriority(_ item: WorkItem, to priority: WorkItemPriority) {
        Task {
            await model.updateWorkItem(item, priority: priority)
        }
    }

    private func reloadItems() {
        Task {
            await model.reloadWorkItems(projectID: nil)
        }
    }
}
