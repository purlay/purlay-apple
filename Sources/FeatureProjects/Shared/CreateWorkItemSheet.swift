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
    private let defaultProjectID: Uuid?
    /// What the last refused create said, until the person puts it away: the engine's notice, taken from the window so it
    /// is said once, or a plain failure when the engine said nothing new.
    @State private var refusal: Notice.Kind?
    private let defaultStatusID: Uuid?

    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var descriptionText = ""
    @State private var selectedProjectID: Uuid?
    @State private var selectedStatusID: Uuid?
    @State private var selectedPriority: WorkItemPriority = .none
    @State private var selectedAssigneeID: Uuid?
    @State private var hasStartDate = false
    @State private var startDate: Date
    @State private var hasDueDate = false
    @State private var dueDate: Date
    @State private var isSubmitting = false
    @State private var isConfirmingDiscard = false

    /// The date check's place in the form, scrolled to when the days stop making sense (IPD-15).
    private static let dateProblemID = "create.dates.problem"

    public init(
        model: AppModel,
        defaultProjectID: Uuid? = nil,
        defaultStatusID: Uuid? = nil,
        onCreated: ((WorkItem) -> Void)? = nil
    ) {
        self.model = model
        self.onCreated = onCreated
        self.defaultProjectID = defaultProjectID
        self.defaultStatusID = defaultStatusID
        _selectedProjectID = State(initialValue: defaultProjectID)
        _selectedStatusID = State(initialValue: defaultStatusID)
        let today = ProjectDateKey.startOfDay(
            daysBefore: 0,
            today: model.projectsTodayKey,
            timeZoneIdentifier: model.workspaceTimeZone
        )
        _startDate = State(initialValue: today)
        _dueDate = State(initialValue: today)
    }

    /// The workspace's calendar: the pickers read and write its days, so a day is never shifted (D-375, D-397).
    private var workspaceZone: TimeZone {
        TimeZone(identifier: model.workspaceTimeZone) ?? .current
    }

    private var startsOnKey: String? {
        hasStartDate ? ProjectDateKey.string(from: startDate, timeZone: workspaceZone) : nil
    }

    private var dueOnKey: String? {
        hasDueDate ? ProjectDateKey.string(from: dueDate, timeZone: workspaceZone) : nil
    }

    private var isDateRangeValid: Bool {
        WorkItemDateRange.isValid(startsOn: startsOnKey, dueOn: dueOnKey)
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Closing asks first once the person has put something in: words, days, or a choice that is not what the form started
    /// with (IPD-15).
    private var hasTypedInput: Bool {
        !trimmedTitle.isEmpty
            || !descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || hasStartDate || hasDueDate
            || selectedAssigneeID != nil
            || selectedPriority != .none
            || selectedProjectID != defaultProjectID
            || selectedStatusID != (defaultStatusID ?? availableStatuses.first?.id)
    }

    private var canCreate: Bool {
        !trimmedTitle.isEmpty && trimmedTitle.count <= 200 && !isSubmitting && isDateRangeValid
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
                // The engine's notice is drawn under this sheet; the refusal it said while creating is shown here too.
                if let refusal, let words = EngineWords.notice(refusal) {
                    PurlayNoticeBanner(
                        message: Text(words),
                        dismissLabel: Text(EngineWords.dismiss),
                        onDismiss: { self.refusal = nil }
                    )
                    .padding(.horizontal, Spacing.space4)
                    .padding(.top, Spacing.space2)
                }
                ScrollViewReader { proxy in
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
                                Text(ProjectsWords.createItemProject)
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
                            Toggle(isOn: $hasStartDate) {
                                Text(ProjectsWords.startDateLabel)
                            }

                            if hasStartDate {
                                DatePicker(selection: $startDate, displayedComponents: .date) {
                                    Text(ProjectsWords.startDateLabel)
                                }
                            }

                            Toggle(isOn: $hasDueDate) {
                                Text(ProjectsWords.dueDateLabel)
                            }

                            if hasDueDate {
                                DatePicker(selection: $dueDate, displayedComponents: .date) {
                                    Text(ProjectsWords.dueDateLabel)
                                }
                            }

                            if !isDateRangeValid {
                                Label {
                                    Text(ProjectsWords.startAfterDue)
                                } icon: {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                }
                                .font(.callout)
                                .foregroundStyle(Brand.dangerText)
                                .id(Self.dateProblemID)
                            }
                        }
                    }
                    .environment(\.timeZone, workspaceZone)
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    .background(Brand.surface100)
                    .listRowBackground(Brand.workSurface)
                    .onChange(of: isDateRangeValid) { _, isValid in
                        guard !isValid else { return }
                        // The check sits under the second picker, often below the sheet's fold: bring it into sight
                        // and say it, so the disabled Create button is explained.
                        withAnimation {
                            proxy.scrollTo(Self.dateProblemID, anchor: .bottom)
                        }
                        AccessibilityNotification.Announcement(String(localized: ProjectsWords.startAfterDue)).post()
                    }
                }
            }
            .background(Brand.surface100)
            .navigationTitle(ProjectsWords.newWorkItem)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.cancel)) {
                        if hasTypedInput {
                            isConfirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .confirmationDialog(
                        Text(ProjectsWords.discardItemTitle),
                        isPresented: $isConfirmingDiscard,
                        titleVisibility: .visible
                    ) {
                        Button(role: .destructive) {
                            dismiss()
                        } label: {
                            Text(ProjectsWords.discardItem)
                        }
                        Button(role: .cancel) {
                        } label: {
                            Text(ProjectsWords.keepEditing)
                        }
                    } message: {
                        Text(ProjectsWords.discardItemMessage)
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
                // The project chosen when the sheet opens needs its first status too, its detail loaded or not.
                if let selectedProjectID, model.projectDetails[selectedProjectID] == nil {
                    await model.loadProjectDetail(selectedProjectID)
                }
                syncStatusForSelectedProject(selectedProjectID)
            }
        }
        // A swipe down must not drop what was typed without the same question.
        .interactiveDismissDisabled(hasTypedInput)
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
        let startsOn = startsOnKey
        let dueOn = dueOnKey

        refusal = nil
        let saidBefore = Set(model.notices.map(\.id))

        Task {
            defer { isSubmitting = false }
            if let created = await model.createWorkItem(
                title: trimmedTitle,
                body: descriptionText,
                projectID: selectedProjectID,
                statusID: selectedStatusID,
                assigneeID: selectedAssigneeID,
                priority: selectedPriority,
                startsOn: startsOn,
                dueOn: dueOn
            ) {
                onCreated?(created)
                dismiss()
            } else {
                // A refusal is said by the engine, in the server's words; the sheet shows it and stays open to try again.
                let said = model.notices.last { !saidBefore.contains($0.id) }
                if let said { model.dismiss(said) }
                let kind = said?.kind ?? .projectFailed
                refusal = kind
                // Taken from the window before it could be read out there: said here instead.
                if let words = EngineWords.notice(kind) {
                    AccessibilityNotification.Announcement(String(localized: words)).post()
                }
            }
        }
    }
}
