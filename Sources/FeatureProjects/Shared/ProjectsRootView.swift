import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Top-level Projects container routing between Overview, My Work, No Project triage, and individual projects.
@MainActor
public struct ProjectsRootView: View {
    private let model: AppModel
    private let externalSection: Binding<ProjectSection>?
    private let externalShowCreateProject: Binding<Bool>?
    /// Set by a host that opens the New Project form itself; this view then opens none. Two presenters of one form open neither.
    private let onCreateProject: (() -> Void)?
    private let onOpenInspector: ((WorkItem) -> Void)?

    @State private var activeSection: ProjectSection
    @State private var isCreatingProject: Bool
    @State private var createWorkItemContext: WorkItemCreationContext?
    @State private var inspectedSelection: WorkItemSelection?
    @State private var viewModel = ProjectsViewModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(
        model: AppModel,
        section: Binding<ProjectSection>? = nil,
        showCreateProject: Binding<Bool>? = nil,
        onCreateProject: (() -> Void)? = nil,
        onOpenInspector: ((WorkItem) -> Void)? = nil
    ) {
        self.model = model
        self.externalSection = section
        self.externalShowCreateProject = showCreateProject
        self.onCreateProject = onCreateProject
        self.onOpenInspector = onOpenInspector
        _activeSection = State(initialValue: section?.wrappedValue ?? model.projectSection)
        _isCreatingProject = State(initialValue: showCreateProject?.wrappedValue ?? false)
    }

    private var currentProjectID: Uuid? {
        if case .project(let id) = activeSection { return id }
        return nil
    }

    public var body: some View {
        Group {
            #if os(iOS)
            if horizontalSizeClass != .regular {
                sectionContent
                    .purlayTopFilterBar {
                        ProjectSectionPickerBar(
                            activeSection: $activeSection,
                            activeProjects: model.activeProjects,
                            allProjects: model.projects,
                            onCreateProject: createProject,
                            onCreateWorkItem: {
                                createWorkItemContext = WorkItemCreationContext(projectID: currentProjectID)
                            }
                        )
                    }
                    // Every other tab says its name in the bar. A project's page puts its own there once its title scrolls away.
                    .navigationTitle(Text(ProjectsWords.projects))
                    .navigationBarTitleDisplayMode(.inline)
            } else {
                sectionContent
            }
            #else
            sectionContent
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.surface100.ignoresSafeArea())
        .purlayWindowToolbarSeamless()
        .task(id: activeSection) {
            await model.selectProjectSection(activeSection)
        }
        .onChange(of: activeSection) { _, newValue in
            if externalSection?.wrappedValue != newValue {
                externalSection?.wrappedValue = newValue
            }
        }
        .onChange(of: externalSection?.wrappedValue) { _, newValue in
            if let newValue, newValue != activeSection {
                activeSection = newValue
            }
        }
        .onChange(of: model.projectSection) { _, newValue in
            if externalSection == nil && newValue != activeSection {
                activeSection = newValue
            }
        }
        .onChange(of: isCreatingProject) { _, newValue in
            if externalShowCreateProject?.wrappedValue != newValue {
                externalShowCreateProject?.wrappedValue = newValue
            }
        }
        .onChange(of: externalShowCreateProject?.wrappedValue) { _, newValue in
            if let newValue, newValue != isCreatingProject {
                isCreatingProject = newValue
            }
        }
        .sheet(isPresented: $isCreatingProject) {
            CreateProjectSheet(model: model) { created in
                activeSection = .project(created.id)
            }
        }
        .sheet(item: $createWorkItemContext) { context in
            CreateWorkItemSheet(
                model: model,
                defaultProjectID: context.projectID,
                defaultStatusID: context.statusID
            )
        }
        .sheet(item: $inspectedSelection) { selection in
            WorkItemDetailView(model: model, item: selection.item) {
                inspectedSelection = nil
            }
        }
    }

    private func createProject() {
        if let onCreateProject { onCreateProject() } else { isCreatingProject = true }
    }

    private var sectionContent: some View {
        Group {
            switch activeSection {
            case .overview:
                ProjectsOverviewView(
                    model: model,
                    onSelectProject: { projectID in
                        activeSection = .project(projectID)
                    },
                    onCreateProject: createProject,
                    onDismissBackground: handleBackgroundDismiss
                )
            case .myWork:
                MyWorkView(
                    model: model,
                    viewModel: viewModel,
                    onInspect: handleInspect,
                    onDismissBackground: handleBackgroundDismiss
                )
            case .noProject:
                NoProjectItemsView(
                    model: model,
                    viewModel: viewModel,
                    onInspect: handleInspect,
                    onNewWorkItem: {
                        createWorkItemContext = WorkItemCreationContext(projectID: nil)
                    },
                    onDismissBackground: handleBackgroundDismiss
                )
            case .project(let projectID):
                ProjectDetailView(
                    model: model,
                    projectID: projectID,
                    viewModel: viewModel,
                    onInspect: handleInspect,
                    onNewWorkItem: { statusID in
                        createWorkItemContext = WorkItemCreationContext(
                            projectID: projectID,
                            statusID: statusID
                        )
                    },
                    onDismissBackground: handleBackgroundDismiss
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func handleInspect(_ item: WorkItem) {
        PurlayFocus.clear()
        model.selectedWorkItem = item
        if let onOpenInspector {
            onOpenInspector(item)
        } else {
            inspectedSelection = WorkItemSelection(item)
        }
    }

    private func handleBackgroundDismiss() {
        PurlayFocus.clear()
        if model.selectedWorkItem != nil {
            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                model.selectedWorkItem = nil
            }
        }
    }
}
