import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Tells those who decide about a message or a person: why, a note if wished, and who reads it, said before it is sent. Once it
/// is, what is left to do about the person is the reporter's own, so blocking them is offered.
struct ReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let target: ReportTarget

    @State private var reason: ReportReason?
    @State private var note = ""
    @State private var sending = false
    @State private var outcome: ReportSending?
    @State private var blocking: User?

    private var title: LocalizedStringResource {
        switch target {
        case .message: SharedWords.reportMessageTitle
        case .person(let user): SharedWords.reportPersonTitle(user.displayName)
        }
    }

    private var readers: LocalizedStringResource {
        switch target {
        case .message: SharedWords.reportMessageReaders
        case .person: SharedWords.reportPersonReaders
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if outcome == .sent { sent } else { form }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
                        .disabled(sending)
                }
            }
        }
        .interactiveDismissDisabled(sending)
        .presentationDetents([.large])
        .presentationBackground(Brand.surface000)
    }

    private var form: some View {
        Form {
            Section {
                about
            } footer: {
                // First, so it is read before anything is chosen or sent.
                Text(readers)
                    .foregroundStyle(Brand.quietInk(contrast))
            }
            .listRowBackground(Brand.surface100)

            Section {
                Picker(selection: $reason) {
                    ForEach(AppModel.reportReasons, id: \.self) { reason in
                        Text(SharedWords.reportReason(reason))
                            .tag(ReportReason?.some(reason))
                            .accessibilityIdentifier("report.reason.\(reason.rawValue)")
                    }
                } label: {
                    Text(SharedWords.reportQuestion)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text(SharedWords.reportQuestion)
            }
            .listRowBackground(Brand.surface100)

            Section {
                // The header says what it is for as long as it is written in; a prompt would say it twice, and then go.
                TextField(text: $note, prompt: Text(verbatim: ""), axis: .vertical) {
                    Text(SharedWords.reportNote)
                }
                .lineLimit(2...8)
                .accessibilityIdentifier("report.note")
                .onChange(of: note) { _, next in
                    let kept = AppModel.reportNote(next)
                    if kept != next { note = kept }
                }
            } header: {
                Text(SharedWords.reportNote)
            }
            .listRowBackground(Brand.surface100)

            Section {
                Button {
                    Task { await send() }
                } label: {
                    Group {
                        if sending { ProgressView() } else { Text(SharedWords.sendReport) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .purlayButton(.primary)
                .disabled(reason == nil || sending)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("report.send")
            } header: {
                if let outcome, let problem = SharedWords.reportProblem(outcome) {
                    Label {
                        Text(problem)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .accessibilityHidden(true)
                    }
                    .font(.footnote)
                    .foregroundStyle(Brand.dangerText)
                    .textCase(nil)
                    .padding(.bottom, Spacing.space3)
                }
            }
        }
        .tint(Brand.accent)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Text(title))
    }

    /// What is reported: the message as it was written, or the person.
    private var about: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            if let person = target.person {
                AvatarView(name: person.displayName, seed: person.id.value, size: 36, presence: nil)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: person.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                    Group {
                        switch target {
                        case .message(let message):
                            if !message.content.isEmpty {
                                MessagePreview.text(message.content)
                            } else if let file = message.attachments.first {
                                Text(verbatim: file.fileName)
                            }
                        case .person(let user): Text(verbatim: "@\(user.username)")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Brand.quietInk(contrast))
                    .lineLimit(3)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var sent: some View {
        ContentUnavailableView {
            Label {
                Text(SharedWords.reportSent)
            } icon: {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(Brand.successText)
            }
        } description: {
            if let person = target.person, model.canBlock(person), !model.isBlocked(person.id) {
                Text(SharedWords.reportThenBlock(person.displayName))
            }
        } actions: {
            VStack(spacing: Spacing.space3) {
                if let person = target.person, model.canBlock(person), !model.isBlocked(person.id) {
                    Button(role: .destructive) {
                        blocking = person
                    } label: {
                        Text(SharedWords.blockPerson(person.displayName))
                    }
                    .purlayButton(.secondary)
                    .accessibilityIdentifier("report.thenBlock")
                }
                NoticeLine(model: model) { $0 == .blockFailed }
                Button {
                    dismiss()
                } label: {
                    Text(SharedWords.done)
                }
                .purlayButton(.primary)
            }
        }
        .blockQuestion(model: model, person: $blocking) { dismiss() }
    }

    private func send() async {
        guard let reason, !sending else { return }
        sending = true
        outcome = nil
        let answer = await model.report(target, reason: reason, note: note)
        sending = false
        outcome = answer
        #if os(iOS)
        // The screen changes under VoiceOver's focus, or a line appears above it: said either way.
        AccessibilityNotification.Announcement(
            String(localized: SharedWords.reportProblem(answer) ?? SharedWords.reportSent)
        ).post()
        #endif
    }
}
