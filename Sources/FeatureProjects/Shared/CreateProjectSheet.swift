import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Modal form for creating a new workspace project with template, key suggestion, and optional dates.
@MainActor
public struct CreateProjectSheet: View {
    private enum TemplateChoice: String, CaseIterable, Identifiable {
        case software
        case product
        case operations

        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .software: ProjectsWords.templateSoftware
            case .product: ProjectsWords.templateProduct
            case .operations: ProjectsWords.templateOperations
            }
        }
    }

    private let model: AppModel
    private let onCreated: ((ProjectDetail) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.timeZone) private var timeZone

    @State private var name = ""
    @State private var projectKey = ""
    @State private var didEditKeyManually = false
    @State private var selectedTemplate: TemplateChoice = .software
    @State private var selectedLeadID: Uuid?
    @State private var hasStartDate = false
    @State private var startDate = Date.now
    @State private var hasDueDate = false
    @State private var dueDate = Date.now
    @State private var isSubmitting = false
    @State private var errorMessage: LocalizedStringResource?

    public init(model: AppModel, onCreated: ((ProjectDetail) -> Void)? = nil) {
        self.model = model
        self.onCreated = onCreated
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canCreate: Bool {
        !trimmedName.isEmpty && !isSubmitting
    }

    private var people: [User] {
        ProjectPersonLookup.allPeople(model: model)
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
                        TextField("", text: $name, prompt: Text(ProjectsWords.projectName))
                            .onChange(of: name) { _, newValue in
                                if !didEditKeyManually {
                                    projectKey = suggestedKey(from: newValue)
                                }
                            }

                        TextField("", text: $projectKey, prompt: Text(ProjectsWords.projectKey))
                            .onChange(of: projectKey) { _, newValue in
                                let normalized = normalizeKey(newValue)
                                if normalized != newValue {
                                    projectKey = normalized
                                }
                                if normalized != suggestedKey(from: name) {
                                    didEditKeyManually = !normalized.isEmpty
                                }
                            }
                    }

                    Section {
                        Picker(selection: $selectedTemplate) {
                            ForEach(TemplateChoice.allCases) { choice in
                                Text(choice.title)
                                    .tag(choice)
                            }
                        } label: {
                            Text(ProjectsWords.template)
                        }

                        Picker(selection: $selectedLeadID) {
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
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
                .background(Brand.surface100)
                .listRowBackground(Brand.workSurface)
            }
            .background(Brand.surface100)
            .navigationTitle(ProjectsWords.newProject)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.cancel)) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) {
                        Text(ProjectsWords.createProject)
                    }
                    .disabled(!canCreate)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: Size.sizeDialog, minHeight: 420)
        #endif
    }

    private func suggestedKey(from rawName: String) -> String {
        let words =
            rawName
            .uppercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if words.count > 1 {
            return String(words.prefix(4).compactMap(\.first))
        }
        let alnum = rawName.uppercased().filter { $0.isLetter || $0.isNumber }
        return String(alnum.prefix(4))
    }

    private func normalizeKey(_ raw: String) -> String {
        let filtered = raw.uppercased().filter { $0.isLetter || $0.isNumber }
        return String(filtered.prefix(8))
    }

    private func submit() {
        guard canCreate else { return }
        isSubmitting = true
        errorMessage = nil
        let startsOnKey = hasStartDate ? ProjectDateKey.string(from: startDate, timeZone: timeZone) : nil
        let dueOnKey = hasDueDate ? ProjectDateKey.string(from: dueDate, timeZone: timeZone) : nil
        let keyArgument = projectKey.isEmpty ? nil : projectKey

        Task {
            defer { isSubmitting = false }
            if let created = await model.createProject(
                name: trimmedName,
                key: keyArgument,
                templateID: selectedTemplate.rawValue,
                leadID: selectedLeadID,
                startsOn: startsOnKey,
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
