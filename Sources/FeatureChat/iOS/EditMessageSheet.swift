import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct EditMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let message: Message
    let words: ChatStrings

    @State private var text: String
    @State private var saving = false
    @FocusState private var focused: Bool

    init(model: AppModel, message: Message, words: ChatStrings) {
        self.model = model
        self.message = message
        self.words = words
        _text = State(initialValue: message.content)
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var tooLong: Bool {
        trimmed.count > ContractConstants.messageContentMax
    }

    private var canSave: Bool {
        !saving && !trimmed.isEmpty && trimmed != message.content && !tooLong
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.space3) {
                TextField(text: $text, axis: .vertical) {
                    Text(words.writeMessage)
                }
                .lineLimit(3...12)
                .focused($focused)
                .padding(Spacing.space3)
                .background(Brand.surface050, in: .rect(cornerRadius: Radius.radiusXl))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusXl, style: .continuous)
                        .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                }

                if tooLong {
                    Text(words.messageTooLong)
                        .font(.footnote)
                        .foregroundStyle(Brand.dangerText)
                }

                NoticeLine(model: model) { kind in
                    if case .forbiddenWord = kind { true } else { kind == .editFailed }
                }

                Spacer(minLength: 0)
            }
            .padding(Spacing.space4)
            .purlayCanvas()
            .navigationTitle(Text(words.editMessage))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if saving {
                            ProgressView()
                        } else {
                            Text(words.saveChanges)
                        }
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear { focused = true }
            .interactiveDismissDisabled(saving)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() async {
        saving = true
        defer { saving = false }
        if await model.edit(message, to: trimmed) {
            dismiss()
        }
    }
}
