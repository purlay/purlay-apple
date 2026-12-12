import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Modal form for creating a work item in a selected project or in the No Project queue.
@MainActor
public struct CreateWorkItemSheet: View {
    private let model: AppModel
    private let onCreated: ((WorkItem) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.timeZone) private var timeZone

    @State private var title = ""
    @State private var descriptionText = ""
    @State private var selectedProjectID: Uuid?
    @State private var selectedStatusID: Uuid?
    @State private var selectedPriority: WorkItemPriority = .none
    @State private var selectedAssigneeID: Uuid?
    @State private var hasDueDate = false
    @State private var dueDate = Date.now
    @State private var isSubmitting = false
    @State private var errorMessage: LocalizedStringResource?

    public init(
        model: AppModel,
        defaultProjectID: Uuid? = nil,
        defaultStatusID: Uuid? = nil,
        onCreated: ((WorkItem) -> Void)? = nil
    ) {
        self.model = model
        self.onCreated = onCreated
        _selectedProjectID = State(initialValue: defaultProjectID)
        _selectedStatusID = State(initialValue: defaultStatusID)
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canCreate: Bool {
        !trimmedTitle.isEmpty && trimmedTitle.count <= 200 && !isSubmitting
    }

    private var availableStatuses: [ProjectStatus] {
        guard let selectedProjectID else { return [] }
        return (model.projectDetails[selectedProjectID]?.statuses ?? []).sorted { $0.position < $1.position }
    }

    private var people: [User] {
        ProjectPersonLookup.allPeople(model: model, projectID: selectedProjectID)
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let errorMessage {
                    PurlayNoticeBanner(
                        message: Text(errorMessage),
                        dismissLabel: Text(EngineWords.dismiss),
                        onDismiss: { self.errorMessage = nil }
                    )
                    .padding(.horizontal, Spacing.space4)
                    .padding(.top, Spacing.space2)
                }

                Form {
                    Section {
                        TextField("", text: $title, prompt: Text(ProjectsWords.itemTitlePlaceholder))

                        if !trimmedTitle.isEmpty {
                            HStack {
                                Spacer(minLength: 0)
                                Text("\(trimmedTitle.count)/200")
                                    .font(.caption2.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(trimmedTitle.count >= 180 ? Brand.dangerText : Brand.inkSubtle)
                            }
                        }

                        TextField(
                            "",
                            text: $descriptionText,
                            prompt: Text(ProjectsWords.itemDescriptionPlaceholder),
                            axis: .vertical
                        )
                        .lineLimit(3...6)
                    }

                    Section {
                        Picker(selection: $selectedProjectID) {
                            Text(ProjectsWords.noProject)
                                .tag(Uuid?.none)

                            ForEach(model.activeProjects, id: \.id) { project in
                                Text("\(project.key) · \(project.name)")
                                    .tag(Uuid?.some(project.id))
                            }
                        } label: {
                            Text(ProjectsWords.projects)
                        }
                        .onChange(of: selectedProjectID) { _, newProjectID in
                            syncStatusForSelectedProject(newProjectID)
                        }

                        if !availableStatuses.isEmpty {
                            Picker(selection: $selectedStatusID) {
                                ForEach(availableStatuses, id: \.id) { status in
                                    Text(status.name)
                                        .tag(Uuid?.some(status.id))
                                }
                            } label: {
                                Text(ProjectsWords.statusLabel)
                            }
                        }

                        Picker(selection: $selectedPriority) {
                            ForEach(WorkItemPriority.known, id: \.rawValue) { priority in
                                Label {
                                    Text(ProjectToneMapping.title(for: priority))
                                } icon: {
                                    Image(systemName: ProjectToneMapping.systemImage(for: priority))
                                }
                                .tag(priority)
                            }
                        } label: {
                            Text(ProjectsWords.priorityLabel)
                        }

                        Picker(selection: $selectedAssigneeID) {
                            Text(ProjectsWords.unassigned)
                                .tag(Uuid?.none)

                            ForEach(people, id: \.id) { person in
                                Text(person.displayName)
                                    .tag(Uuid?.some(person.id))
                            }
                        } label: {
                            Text(ProjectsWords.assigneeLabel)
                        }
                    }

                    Section {
                        Toggle(isOn: $hasDueDate) {
                            Text(ProjectsWords.dueDateLabel)
                        }

                        if hasDueDate {
                            DatePicker(selection: $dueDate, displayedComponents: .date) {
                                Text(ProjectsWords.dueDateLabel)
                            }
                        }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .background(Brand.surface100)
                .listRowBackground(Brand.workSurface)
            }
            .background(Brand.surface100)
            .navigationTitle(ProjectsWords.newWorkItem)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.cancel)) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) {
                        Text(ProjectsWords.createItem)
                    }
                    .disabled(!canCreate)
                }
            }
            .task(id: selectedProjectID) {
                if let selectedProjectID, model.projectDetails[selectedProjectID] == nil {
                    await model.loadProjectDetail(selectedProjectID)
                    syncStatusForSelectedProject(selectedProjectID)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: Size.sizeDialog, minHeight: 420)
        #endif
    }

    private func syncStatusForSelectedProject(_ projectID: Uuid?) {
        guard let projectID else {
            selectedStatusID = nil
            return
        }
        let statuses = (model.projectDetails[projectID]?.statuses ?? []).sorted { $0.position < $1.position }
        if let current = selectedStatusID, statuses.contains(where: { $0.id == current }) {
            return
        }
        selectedStatusID = statuses.first?.id
    }

    private func submit() {
        guard canCreate else { return }
        isSubmitting = true
        errorMessage = nil
        let dueOnKey = hasDueDate ? ProjectDateKey.string(from: dueDate, timeZone: timeZone) : nil

        Task {
            defer { isSubmitting = false }
            if let created = await model.createWorkItem(
                title: trimmedTitle,
                body: descriptionText,
                projectID: selectedProjectID,
                statusID: selectedStatusID,
                assigneeID: selectedAssigneeID,
                priority: selectedPriority,
                dueOn: dueOnKey
            ) {
                onCreated?(created)
                dismiss()
            } else {
                errorMessage = EngineWords.notice(.projectFailed)
            }
        }
    }
}
