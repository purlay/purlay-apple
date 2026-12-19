import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The small card a column's menu opens to set its work-in-progress limit (D-396 item 8): the limit from 1 to 99, whether a
/// full column warns or refuses one card more, Save, and Remove Limit when there is one.
struct BoardWipLimitEditor: View {
    let status: ProjectStatus
    let projectID: Uuid
    let model: AppModel
    let onDone: () -> Void

    @State private var limit: Int
    @State private var refuses: Bool
    @State private var isSaving = false

    init(status: ProjectStatus, projectID: Uuid, model: AppModel, onDone: @escaping () -> Void) {
        self.status = status
        self.projectID = projectID
        self.model = model
        self.onDone = onDone
        _limit = State(initialValue: min(99, max(1, status.wipLimit ?? 5)))
        _refuses = State(initialValue: status.wipMode == .hard)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space3) {
            VStack(alignment: .leading, spacing: Spacing.space0_5) {
                Text(ProjectsWords.wipLimitTitle)
                    .purlayType(Typography.heading)
                    .foregroundStyle(Brand.ink)
                Text(verbatim: status.name)
                    .purlayType(Typography.control)
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(1)
            }

            Stepper(value: $limit, in: 1...99) {
                HStack {
                    Text(ProjectsWords.wipLimitField)
                    Spacer(minLength: Spacing.space2)
                    Text(limit, format: .number)
                        .monospacedDigit()
                        .fontWeight(.semibold)
                }
            }
            .accessibilityValue(Text(limit, format: .number))

            VStack(alignment: .leading, spacing: Spacing.space1_5) {
                Text(ProjectsWords.wipModeHeading)
                    .purlayType(Typography.control)
                    .foregroundStyle(Brand.inkMuted)
                Picker(selection: $refuses) {
                    Text(ProjectsWords.wipModeWarn).tag(false)
                    Text(ProjectsWords.wipModeRefuse).tag(true)
                } label: {
                    Text(ProjectsWords.wipModeHeading)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(refuses ? ProjectsWords.wipModeRefuseHint : ProjectsWords.wipModeWarnHint)
                    .purlayType(Typography.fine)
                    .foregroundStyle(Brand.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Spacing.space2) {
                if status.wipLimit != nil {
                    Button(role: .destructive) {
                        save(limit: nil)
                    } label: {
                        Text(ProjectsWords.wipRemove)
                    }
                    .disabled(isSaving)
                }
                Spacer(minLength: 0)
                Button(role: .cancel, action: onDone) {
                    Text(SharedWords.cancel)
                }
                .keyboardShortcut(.cancelAction)
                Button {
                    save(limit: limit)
                } label: {
                    Text(ProjectsWords.wipSave)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(isSaving)
            }
        }
        .padding(Spacing.space4)
        .frame(minWidth: Size.sizeMenuMove, idealWidth: Size.sizeSwitcher)
    }

    private func save(limit: Int?) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            // A refusal is said by the engine; the card stays open so the person can try again.
            if await model.setWipLimit(
                projectID: projectID, statusID: status.id, limit: limit, mode: refuses ? .hard : .soft)
            {
                onDone()
            }
        }
    }
}
