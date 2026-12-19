import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Horizontal section switcher and creation toolbar for `ProjectsRootView` on iOS/iPadOS.
struct ProjectSectionPickerBar: View {
    @Binding var activeSection: ProjectSection
    let activeProjects: [Project]
    let allProjects: [Project]
    let onCreateProject: () -> Void
    let onCreateWorkItem: () -> Void

    private var controlMinHeight: Double {
        #if os(macOS)
        return Size.sizeControl
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var selectedProjectName: String? {
        guard case .project(let id) = activeSection else { return nil }
        return allProjects.first(where: { $0.id == id })?.name
    }

    private var isProjectSelected: Bool {
        if case .project = activeSection { return true }
        return false
    }

    var body: some View {
        HStack(spacing: Spacing.space2) {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.space1_5) {
                    ProjectSectionChip(
                        title: ProjectsWords.overview,
                        systemImage: "square.grid.2x2",
                        isSelected: activeSection == .overview,
                        minHeight: controlMinHeight
                    ) {
                        activeSection = .overview
                    }

                    ProjectSectionChip(
                        title: ProjectsWords.myWork,
                        systemImage: "checklist",
                        isSelected: activeSection == .myWork,
                        minHeight: controlMinHeight
                    ) {
                        activeSection = .myWork
                    }

                    ProjectSectionChip(
                        title: ProjectsWords.noProject,
                        systemImage: "tray",
                        isSelected: activeSection == .noProject,
                        minHeight: controlMinHeight
                    ) {
                        activeSection = .noProject
                    }

                    if !activeProjects.isEmpty || selectedProjectName != nil {
                        Menu {
                            ForEach(activeProjects, id: \.id) { project in
                                Button {
                                    activeSection = .project(project.id)
                                } label: {
                                    HStack {
                                        Text("\(project.key) · \(project.name)")
                                        if case .project(project.id) = activeSection {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            ProjectsMenuChipLabel(
                                isActive: isProjectSelected,
                                minHeight: controlMinHeight
                            ) {
                                HStack(spacing: Spacing.space1_5) {
                                    Image(systemName: "folder")
                                    if let selectedProjectName {
                                        Text(selectedProjectName)
                                            .lineLimit(1)
                                    } else {
                                        Text(ProjectsWords.projects)
                                            .lineLimit(1)
                                    }
                                    Image(systemName: "chevron.down")
                                        .font(.caption2)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)
            // The row scrolls sideways on a phone: its trailing edge fades out before the round buttons rather than
            // cutting a chip off against them, so more reads as more and the buttons keep a clean round edge.
            .mask {
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Spacing.space8)
                    // A chip that only just starts at the edge is hidden whole, not shown as a sliver beside the buttons.
                    Color.clear
                        .frame(width: Spacing.space6)
                }
            }

            Button {
                onCreateWorkItem()
            } label: {
                Label {
                    Text(ProjectsWords.newWorkItem)
                } icon: {
                    Image(systemName: "plus.square")
                }
            }
            .labelStyle(.iconOnly)
            .purlayActionButton(.secondary, shape: .circle)

            Button {
                onCreateProject()
            } label: {
                Label {
                    Text(ProjectsWords.newProject)
                } icon: {
                    Image(systemName: "folder.badge.plus")
                }
            }
            .labelStyle(.iconOnly)
            .purlayActionButton(.primary, shape: .circle)
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space1_5)
    }
}
