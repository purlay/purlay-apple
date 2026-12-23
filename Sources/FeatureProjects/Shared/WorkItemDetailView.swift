import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Inspector and modal editor for viewing, editing, completing, and deleting a `WorkItem`.
@MainActor
public struct WorkItemDetailView: View {
    private let model: AppModel
    private let item: WorkItem
    private let embeddedInInspector: Bool
    private let onDismiss: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var descriptionText: String
    @State private var selectedState: WorkItemState
    @State private var selectedStatusID: Uuid?
    @State private var selectedPriority: WorkItemPriority
    @State private var selectedAssigneeID: Uuid?
    @State private var hasStartDate: Bool
    @State private var startDate: Date
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var estimateMinutes: Int?
    @State private var isSaving = false
    @State private var isConfirmingDelete = false
    @State private var showUpdatedBadge = false
    @State private var errorMessage: LocalizedStringResource?

    public init(
        model: AppModel,
        item: WorkItem,
        embeddedInInspector: Bool = false,
        onDismiss: (() -> Void)? = nil
    ) {
        self.model = model
        self.item = item
        self.embeddedInInspector = embeddedInInspector
        self.onDismiss = onDismiss
        _title = State(initialValue: item.title)
        _descriptionText = State(initialValue: item.body)
        _selectedState = State(initialValue: item.state)
        _selectedStatusID = State(initialValue: item.statusId)
        _selectedPriority = State(initialValue: item.priority)
        _selectedAssigneeID = State(initialValue: item.assigneeId)
        _hasStartDate = State(initialValue: item.startsOn != nil)
        _startDate = State(initialValue: Self.pickerDay(item.startsOn, in: model))
        _hasDueDate = State(initialValue: item.dueOn != nil)
        _dueDate = State(initialValue: Self.pickerDay(item.dueOn, in: model))
        _estimateMinutes = State(initialValue: item.estimateMinutes)
    }

    /// The workspace's calendar: the pickers read and write its days, so a day is never shifted (D-375, D-397).
    private var workspaceZone: TimeZone {
        TimeZone(identifier: model.workspaceTimeZone) ?? .current
    }

    /// What a picker running in the workspace's zone holds for `key`; today when the item has no such day yet.
    private static func pickerDay(_ key: String?, in model: AppModel) -> Date {
        let zone = model.workspaceTimeZone
        return ProjectDateKey.startOfDay(of: key ?? model.projectsTodayKey, timeZoneIdentifier: zone) ?? .now
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !trimmedTitle.isEmpty && trimmedTitle.count <= 200 && !isSaving
    }

    private var itemKey: String? {
        model.workItemKey(for: item)
    }

    private var projectStatuses: [ProjectStatus] {
        guard let projectID = item.projectId else { return [] }
        return (model.projectDetails[projectID]?.statuses ?? []).sorted { $0.position < $1.position }
    }

    private var people: [User] {
        ProjectPersonLookup.allPeople(model: model, projectID: item.projectId)
    }

    private var resolvedNavigationTitle: Text {
        if let itemKey {
            return Text(itemKey)
        }
        if !trimmedTitle.isEmpty {
            return Text(trimmedTitle)
        }
        return Text(ProjectsWords.itemTitlePlaceholder)
    }

    public var body: some View {
        Group {
            if embeddedInInspector {
                VStack(spacing: 0) {
                    editorContent
                    inspectorBottomBar
                }
            } else {
                NavigationStack {
                    editorContent
                        .navigationTitle(resolvedNavigationTitle)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                PurlayCloseButton(Text(SharedWords.cancel), action: closeView)
                            }

                            ToolbarItem(placement: .confirmationAction) {
                                Button(action: saveAndClose) {
                                    Text(SharedWords.done)
                                }
                                .disabled(!canSave)
                            }
                        }
                }
                #if os(macOS)
                .frame(minWidth: Size.sizeDialog, minHeight: 420)
                #endif
            }
        }
        .background(Brand.surface100)
        .confirmationDialog(
            ProjectsWords.deleteItem,
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(role: .destructive, action: deleteItem) {
                Text(ProjectsWords.deleteItem)
            }
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: {
            // The question names what goes (IPD-17): its key and title.
            Text(ProjectsWords.deleteNamedItemConfirm(WorkItemCardFormat.deleteName(item, key: itemKey)))
        }
        .onChange(of: item.id) { _, _ in
            syncFromItem()
        }
        .task(id: item.id) {
            if let projectID = item.projectId, model.projectDetails[projectID] == nil {
                await model.loadProjectDetail(projectID)
            }
        }
    }

    private var editorContent: some View {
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
                    // One under the other at the largest text sizes, where a row broke "Mark as Done" inside a word.
                    let heading =
                        dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space2))
                        : AnyLayout(HStackLayout(spacing: Spacing.space2))
                    heading {
                        if let itemKey {
                            PurlayBadge(Text(itemKey), prominent: true)
                        }

                        Button(action: toggleCompletion) {
                            Label {
                                Text(selectedState == .done ? ProjectsWords.reopenItem : ProjectsWords.markDone)
                            } icon: {
                                Image(
                                    systemName: selectedState == .done
                                        ? "checkmark.circle.fill"
                                        : "circle"
                                )
                            }
                        }
                        .purlayActionButton(
                            selectedState == .done ? .secondary : .ghost, compact: true, shape: .capsule)

                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }

                        if showUpdatedBadge {
                            PurlayStatusPill(Text(ProjectsWords.workItemUpdated), tone: .green, showDot: true)
                        }
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }

                    TextField("", text: $title, prompt: Text(ProjectsWords.itemTitlePlaceholder))
                        .purlayType(Typography.dialogTitle)
                        .foregroundStyle(Brand.ink)

                    // Only when the limit is near: until then the count says nothing a person needs.
                    if trimmedTitle.count >= 160 {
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
                    .purlayFont(Typography.row, weight: .regular)
                    .lineLimit(4...10)
                }

                Section {
                    if !projectStatuses.isEmpty {
                        Picker(selection: $selectedStatusID) {
                            ForEach(projectStatuses, id: \.id) { status in
                                Label {
                                    Text(status.name)
                                } icon: {
                                    Image(systemName: ProjectToneMapping.systemImage(for: status.glyph))
                                }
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

                    LabeledContent {
                        HStack(spacing: Spacing.space2) {
                            TextField(
                                "", value: $estimateMinutes, format: .number,
                                prompt: Text(ProjectsWords.estimateMinutes(0))
                            )
                            .multilineTextAlignment(.trailing)
                            // The minutes as a card writes them ("3h", "1h 30m") beside the number typed (IPD-17).
                            if let minutes = estimateMinutes, minutes > 0 {
                                Text(verbatim: WorkItemCardFormat.estimate(minutes))
                                    .monospacedDigit()
                                    .foregroundStyle(Brand.inkMuted)
                                    .fixedSize()
                            }
                        }
                    } label: {
                        Text(ProjectsWords.estimateLabel)
                    }
                }

                if !embeddedInInspector {
                    Section {
                        Button(role: .destructive) {
                            isConfirmingDelete = true
                        } label: {
                            Label {
                                Text(ProjectsWords.deleteItem)
                            } icon: {
                                Image(systemName: "trash")
                                    .foregroundStyle(Brand.dangerText)
                            }
                        }
                    }
                }
            }
            .environment(\.timeZone, workspaceZone)
            .projectsGroupedForm()
        }
    }

    private var inspectorBottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Brand.workDivider)
                .frame(height: Stroke.strokeHairline)

            HStack(spacing: Spacing.space2) {
                Button(role: .destructive) {
                    isConfirmingDelete = true
                } label: {
                    Label {
                        Text(ProjectsWords.deleteItem)
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
                .purlayActionButton(.destructive, compact: true, shape: .capsule)

                Spacer(minLength: Spacing.space2)

                Button(action: saveAndClose) {
                    Text(SharedWords.done)
                }
                .purlayActionButton(.primary, compact: true, shape: .capsule)
                .disabled(!canSave)
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space2_5)
            .background(Brand.workSurface)
        }
    }

    private func syncFromItem() {
        title = item.title
        descriptionText = item.body
        selectedState = item.state
        selectedStatusID = item.statusId
        selectedPriority = item.priority
        selectedAssigneeID = item.assigneeId
        hasStartDate = item.startsOn != nil
        startDate = Self.pickerDay(item.startsOn, in: model)
        hasDueDate = item.dueOn != nil
        dueDate = Self.pickerDay(item.dueOn, in: model)
        estimateMinutes = item.estimateMinutes
        isSaving = false
        isConfirmingDelete = false
        showUpdatedBadge = false
        errorMessage = nil
    }

    private func toggleCompletion() {
        let previousState = selectedState
        let nextState: WorkItemState = selectedState == .done ? .open : .done
        selectedState = nextState
        errorMessage = nil
        Task {
            if await model.updateWorkItem(item, state: nextState) != nil {
                showUpdatedBadge = true
            } else {
                selectedState = previousState
                errorMessage = EngineWords.notice(.projectFailed)
            }
        }
    }

    private func saveAndClose() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        let startsOnValue: String? =
            hasStartDate ? ProjectDateKey.string(from: startDate, timeZone: workspaceZone) : nil
        let dueOnValue: String? = hasDueDate ? ProjectDateKey.string(from: dueDate, timeZone: workspaceZone) : nil
        // A day the person did not touch is not sent: it would write the same day back over a change made meanwhile.
        let startsOnChange: String?? = startsOnValue == item.startsOn ? nil : .some(startsOnValue)
        let dueOnChange: String?? = dueOnValue == item.dueOn ? nil : .some(dueOnValue)
        let clampedEstimate: Int? = estimateMinutes.map { max(0, $0) }

        Task {
            defer { isSaving = false }
            let updated = await model.updateWorkItem(
                item,
                title: trimmedTitle,
                body: descriptionText,
                state: selectedState,
                statusID: selectedStatusID,
                priority: selectedPriority,
                assigneeID: .some(selectedAssigneeID),
                startsOn: startsOnChange,
                dueOn: dueOnChange,
                estimateMinutes: .some(clampedEstimate)
            )
            if updated != nil {
                showUpdatedBadge = true
                closeView()
            } else {
                errorMessage = EngineWords.notice(.projectFailed)
            }
        }
    }

    private func deleteItem() {
        errorMessage = nil
        Task {
            if await model.deleteWorkItem(item) {
                closeView()
            } else {
                errorMessage = EngineWords.notice(.projectFailed)
            }
        }
    }

    private func closeView() {
        if let onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }
}
