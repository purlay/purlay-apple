#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

private struct RequestCreateProjectKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable () -> Void)? = nil
}

private struct RequestCreateWorkItemKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable (Uuid?) -> Void)? = nil
}

extension EnvironmentValues {
    public var requestCreateProject: (@MainActor @Sendable () -> Void)? {
        get { self[RequestCreateProjectKey.self] }
        set { self[RequestCreateProjectKey.self] = newValue }
    }

    /// Asks the app to open its New Work Item sheet, in the project given (nil: no project): the toolbar's way to it on a
    /// Projects screen, the sheet being the Projects module's, which this package does not see.
    public var requestCreateWorkItem: (@MainActor @Sendable (Uuid?) -> Void)? {
        get { self[RequestCreateWorkItemKey.self] }
        set { self[RequestCreateWorkItemKey.self] = newValue }
    }
}

/// Projects navigation inside the left sidebar: Overview, My Work, No Project, Active Projects, Archived Projects, and + New Project.
struct ProjectsSidebarSection: View {
    let model: AppModel
    @Binding var archivedExpanded: Bool
    @Environment(\.requestCreateProject) private var requestCreateProject
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var activeProjectNamespace

    private var myOpenCount: Int {
        model.projectOverview?.myOpenCount ?? model.myWorkItems.count
    }

    private var noProjectCount: Int {
        model.projectOverview?.noProjectCount ?? model.noProjectItems.count
    }

    var body: some View {
        Section {
            VStack(spacing: Spacing.space0_5) {
                ProjectDestinationRow(
                    title: ProjectsWords.overview,
                    systemImage: "gauge.with.dots.needle.33percent",
                    selected: model.projectSection == .overview,
                    activeNamespace: activeProjectNamespace
                ) {
                    Task { await model.selectProjectSection(.overview) }
                }
                ProjectDestinationRow(
                    title: ProjectsWords.myWork,
                    systemImage: "checkmark.circle",
                    selected: model.projectSection == .myWork,
                    count: myOpenCount,
                    activeNamespace: activeProjectNamespace
                ) {
                    Task { await model.selectProjectSection(.myWork) }
                }
                ProjectDestinationRow(
                    title: ProjectsWords.noProject,
                    systemImage: "tray",
                    selected: model.projectSection == .noProject,
                    count: noProjectCount,
                    activeNamespace: activeProjectNamespace
                ) {
                    Task { await model.selectProjectSection(.noProject) }
                }
            }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: model.projectSection)
        }
        .listRowInsets(EdgeInsets(top: 2, leading: -Spacing.space1, bottom: 2, trailing: -Spacing.space1))
        .listRowBackground(Color.clear)

        Section {
            if model.activeProjects.isEmpty {
                Text(ProjectsWords.noProjectsYet)
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
                    .padding(.vertical, Spacing.space1)
            } else {
                ForEach(model.activeProjects, id: \.id) { project in
                    ProjectNavRow(
                        project: project,
                        health: health(for: project.id),
                        selected: model.projectSection == .project(project.id),
                        activeNamespace: activeProjectNamespace
                    ) {
                        Task { await model.selectProjectSection(.project(project.id)) }
                    }
                    .listRowInsets(
                        EdgeInsets(top: 1.5, leading: -Spacing.space1, bottom: 1.5, trailing: -Spacing.space1)
                    )
                    .listRowBackground(Color.clear)
                }
            }
            NewProjectRow(enabled: requestCreateProject != nil) {
                requestCreateProject?()
            }
            .listRowInsets(EdgeInsets(top: 2, leading: -Spacing.space1, bottom: 2, trailing: -Spacing.space1))
            .listRowBackground(Color.clear)
        } header: {
            HStack {
                Text(ProjectsWords.activeProjectsHeading)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Brand.inkMuted)
                Spacer()
                if let requestCreateProject {
                    NewProjectHeaderButton(action: requestCreateProject)
                }
            }
            .padding(.top, Spacing.space2)
        }

        if !model.archivedProjects.isEmpty {
            Section(isExpanded: $archivedExpanded) {
                ForEach(model.archivedProjects, id: \.id) { project in
                    ProjectNavRow(
                        project: project,
                        health: health(for: project.id),
                        selected: model.projectSection == .project(project.id),
                        archived: true,
                        activeNamespace: activeProjectNamespace
                    ) {
                        Task { await model.selectProjectSection(.project(project.id)) }
                    }
                    .listRowInsets(
                        EdgeInsets(top: 1.5, leading: -Spacing.space1, bottom: 1.5, trailing: -Spacing.space1)
                    )
                    .listRowBackground(Color.clear)
                }
            } header: {
                Text(ProjectsWords.archivedProjectsHeading)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Brand.inkMuted)
                    .padding(.top, Spacing.space2)
            }
        }
    }

    private func health(for projectID: Uuid) -> OverviewHealth? {
        model.projectOverview?.rows.first { $0.projectId == projectID }?.health
    }
}

private struct ProjectDestinationRow: View {
    let title: LocalizedStringResource
    let systemImage: String
    let selected: Bool
    var count: Int = 0
    let activeNamespace: Namespace.ID
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space2 + Stroke.strokeFocus) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .symbolVariant(selected ? .fill : .none)
                    .foregroundStyle(selected ? Brand.accentText : Brand.inkMuted)
                    .frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 14, weight: selected ? .semibold : .regular))
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)
                Spacer(minLength: Spacing.space2)
                if count > 0 {
                    PurlayBadge(Text(count > 99 ? "99+" : count.formatted()), prominent: selected)
                }
            }
            .padding(.horizontal, Spacing.space2)
            .frame(minHeight: Size.sizeRow)
            .contentShape(.rect)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navSelected)
                        .matchedGeometryEffect(id: "sidebar.project.active", in: activeNamespace)
                } else if hovering {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navHover)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: selected)
        // The button stays the element, so VoiceOver says it is one and can press it; the label and the count are set on it.
        .accessibilityLabel(title)
        .accessibilityValue(count > 0 ? Text(ProjectsWords.itemsCount(count)) : Text(""))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct ProjectNavRow: View {
    let project: Project
    let health: OverviewHealth?
    let selected: Bool
    var archived = false
    let activeNamespace: Namespace.ID
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var healthTone: PurlayTone {
        switch health {
        case .onTrack: .green
        case .atRisk: .amber
        case .late: .red
        case .done: .blue
        case .unknown, nil: .neutral
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space2) {
                Circle()
                    .fill(healthTone.dot)
                    .frame(width: Size.sizeDot, height: Size.sizeDot)
                    .opacity(archived ? 0.45 : 1)
                    .accessibilityHidden(true)
                Text(project.name)
                    .font(.system(size: 14, weight: selected ? .semibold : .regular))
                    .foregroundStyle(archived ? Brand.inkMuted : Brand.ink)
                    .lineLimit(1)
                Spacer(minLength: Spacing.space1)
                Text(project.key)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(selected ? Brand.accentText : Brand.inkMuted)
                    .padding(.horizontal, Spacing.space1_5)
                    .padding(.vertical, Spacing.space0_5)
                    .background(selected ? Brand.accentSoft : Brand.surface200, in: .capsule)
            }
            .padding(.horizontal, Spacing.space2)
            .frame(minHeight: Size.sizeRow)
            .contentShape(.rect)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navSelected)
                        .matchedGeometryEffect(id: "sidebar.project.active", in: activeNamespace)
                } else if hovering {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navHover)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: selected)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct NewProjectRow: View {
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space2 + Stroke.strokeFocus) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(enabled ? Brand.accentText : Brand.inkSubtle)
                    .frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
                Text(ProjectsWords.newProject)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(enabled ? Brand.accentText : Brand.inkSubtle)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.space2)
            .frame(minHeight: Size.sizeRow)
            .contentShape(.rect)
            .background(
                hovering && enabled ? Brand.navHover : .clear,
                in: .rect(cornerRadius: Radius.radiusMd)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}

private struct NewProjectHeaderButton: View {
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hovering ? Brand.ink : Brand.inkMuted)
                .frame(width: Size.sizeSmall, height: Size.sizeSmall)
                .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusChip))
                .contentShape(.rect(cornerRadius: Radius.radiusChip))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .accessibilityLabel(Text(ProjectsWords.newProject))
        .help(Text(ProjectsWords.newProject))
    }
}
#endif
