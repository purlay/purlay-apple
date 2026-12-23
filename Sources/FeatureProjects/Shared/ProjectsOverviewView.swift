import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Executive portfolio overview with KPI tiles, health breakdown, and quick navigation into projects.
struct ProjectsOverviewView: View {
    let model: AppModel
    let onSelectProject: (Uuid) -> Void
    let onCreateProject: () -> Void
    var onDismissBackground: () -> Void = {}

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isFailedBannerDismissed = false

    private var overviewRows: [OverviewRow] {
        if let rows = model.projectOverview?.rows, !rows.isEmpty {
            return rows
        }
        return model.activeProjects.map { project in
            OverviewRow(
                cause: nil,
                containerItems: 0,
                date: nil,
                daysOver: nil,
                doneItems: 0,
                dueOn: project.dueOn,
                finishedAt: nil,
                health: .onTrack,
                leadId: project.leadId,
                name: project.name,
                openItems: 0,
                overdueItems: 0,
                projectId: project.id,
                reason: nil,
                stage: nil,
                stageDueOn: nil,
                totalItems: 0
            )
        }
    }

    private var activeProjectIDs: Set<Uuid> {
        Set(model.activeProjects.map(\.id))
    }

    private var activeRows: [OverviewRow] {
        overviewRows.filter { row in
            activeProjectIDs.isEmpty || activeProjectIDs.contains(row.projectId)
        }
    }

    private var openItemsTotal: Int {
        activeRows.reduce(0) { $0 + $1.openItems }
    }

    private var overdueItemsTotal: Int {
        activeRows.reduce(0) { $0 + $1.overdueItems }
    }

    private var dueTodayTotal: Int {
        let todayKey = model.projectsTodayKey
        return (model.projectDashboard?.projects ?? []).reduce(0) { total, project in
            let todayDue = project.due.first(where: { $0.day == todayKey })?.count ?? 0
            return total + todayDue
        }
    }

    /// Whether `ProjectsRootView` puts its section bar, with New Project in it, above this page.
    private var hasSectionBar: Bool {
        #if os(iOS)
        horizontalSizeClass != .regular
        #else
        false
        #endif
    }

    private func resolvedWidth(from containerWidth: CGFloat) -> CGFloat {
        if containerWidth > 0 { return containerWidth }
        #if os(macOS)
        return 900
        #else
        return horizontalSizeClass == .regular ? 900 : 390
        #endif
    }

    private func kpiColumns(for width: CGFloat) -> [GridItem] {
        let count = resolvedWidth(from: width) >= Size.sizePhone ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: Spacing.space3), count: count)
    }

    private func projectColumns(for width: CGFloat) -> [GridItem] {
        let count = resolvedWidth(from: width) >= Size.sizePhone ? 2 : 1
        return Array(repeating: GridItem(.flexible(), spacing: Spacing.space3), count: count)
    }

    private func pageHorizontalPadding(for width: CGFloat) -> Double {
        resolvedWidth(from: width) >= 600 ? Spacing.space6 : Spacing.space3
    }

    var body: some View {
        GeometryReader { proxy in
            let containerWidth = proxy.size.width
            let isCompact = containerWidth > 0 && containerWidth < 600
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: isCompact ? Spacing.space3_5 : Spacing.space5) {
                    ProjectsPageHeader(
                        title: ProjectsWords.overview,
                        count: model.activeProjects.count
                    ) {
                        if !activeRows.isEmpty {
                            healthBreakdownStrip
                        }
                    } trailing: {
                        // On a phone the bar above the page makes a project, and the health counts need the width.
                        if !hasSectionBar {
                            Button(action: onCreateProject) {
                                Label {
                                    Text(ProjectsWords.newProject)
                                } icon: {
                                    Image(systemName: "plus")
                                }
                            }
                            .purlayActionButton(.primary, shape: .capsule)
                        }
                    }

                    if model.projectsStatus == .failed && !isFailedBannerDismissed {
                        ProjectsLoadErrorBanner(
                            message: ProjectsWords.loadProjectsFailed,
                            onDismiss: { isFailedBannerDismissed = true },
                            onRetry: reloadOverview
                        )
                    }

                    LazyVGrid(columns: kpiColumns(for: containerWidth), spacing: Spacing.space3) {
                        OverviewKPICard(
                            title: ProjectsWords.activeProjectsCountLabel,
                            value: model.activeProjects.count,
                            tone: .blue,
                            systemImage: "folder.fill"
                        )

                        OverviewKPICard(
                            title: ProjectsWords.openWork,
                            value: openItemsTotal,
                            tone: .violet,
                            systemImage: "tray.full.fill"
                        )

                        OverviewKPICard(
                            title: ProjectsWords.overdueLabel,
                            value: overdueItemsTotal,
                            tone: overdueItemsTotal > 0 ? .red : .neutral,
                            systemImage: "exclamationmark.triangle.fill"
                        )

                        OverviewKPICard(
                            title: ProjectsWords.dueToday,
                            value: dueTodayTotal,
                            tone: dueTodayTotal > 0 ? .amber : .green,
                            systemImage: "calendar.badge.clock"
                        )
                    }

                    if ProjectsOverviewLoad.showsLoading(status: model.projectsStatus, hasRows: !activeRows.isEmpty) {
                        ProgressView(ProjectsWords.loadingProjects)
                            .frame(maxWidth: .infinity)
                            .padding(Spacing.space8)
                    } else if activeRows.isEmpty {
                        ProjectsEmptyStateCard(
                            systemImage: "folder.badge.plus",
                            title: ProjectsWords.noProjectsYet,
                            description: ProjectsWords.noProjectsDescription,
                            actionTitle: ProjectsWords.createProject,
                            action: onCreateProject
                        )
                    } else {
                        VStack(alignment: .leading, spacing: Spacing.space3) {
                            Text(ProjectsWords.activeProjectsHeading)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Brand.ink)

                            LazyVGrid(columns: projectColumns(for: containerWidth), spacing: Spacing.space3) {
                                ForEach(activeRows, id: \.projectId) { row in
                                    ProjectOverviewRowCard(
                                        row: row,
                                        project: model.projects.first(where: { $0.id == row.projectId }),
                                        lead: ProjectPersonLookup.user(
                                            id: row.leadId,
                                            model: model,
                                            projectID: row.projectId
                                        ),
                                        onOpen: { onSelectProject(row.projectId) }
                                    )
                                }
                            }
                        }
                    }

                    if !model.archivedProjects.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.space3) {
                            Text(ProjectsWords.archivedProjectsHeading)
                                .font(.headline)
                                .foregroundStyle(Brand.inkMuted)

                            LazyVGrid(columns: projectColumns(for: containerWidth), spacing: Spacing.space3) {
                                ForEach(model.archivedProjects, id: \.id) { project in
                                    ArchivedProjectCard(project: project) {
                                        onSelectProject(project.id)
                                    }
                                }
                            }
                        }
                        .padding(.top, Spacing.space1)
                    }
                }
                .padding(.horizontal, pageHorizontalPadding(for: containerWidth))
                .padding(.vertical, isCompact ? Spacing.space2_5 : Spacing.space4)
                .purlayCanvasBackgroundTap(minHeight: proxy.size.height, action: onDismissBackground)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.automatic)
        }
        .onChange(of: model.projectsStatus) { _, newValue in
            if newValue == .loading {
                isFailedBannerDismissed = false
            }
        }
    }

    private var healthBreakdownStrip: some View {
        ChipScrollRow {
            HStack(spacing: Spacing.space1_5) {
                ForEach(OverviewHealth.known, id: \.rawValue) { health in
                    let count = activeRows.filter { $0.health == health }.count
                    PurlayStatusPill(
                        Text("\(Text(ProjectToneMapping.title(for: health))) · \(count)"),
                        tone: ProjectToneMapping.tone(for: health),
                        showDot: true
                    )
                }
            }
        }
    }

    private func reloadOverview() {
        Task {
            await model.reloadProjectsData(for: .overview)
        }
    }
}

/// Whether the Overview waits for its first answer (IPD-13): before the first load has even started the list is not
/// known to be empty, so it says it is loading rather than "No Projects Yet".
enum ProjectsOverviewLoad {
    static func showsLoading(status: AppModel.InboxStatus, hasRows: Bool) -> Bool {
        guard !hasRows else { return false }
        switch status {
        case .idle, .loading: return true
        case .loaded, .failed: return false
        }
    }
}
