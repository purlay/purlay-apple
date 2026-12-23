import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct CreateChannelSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let scope: ChatScope
    let words: ChatStrings
    let onCreated: (Uuid) -> Void

    @State private var name = ""
    @State private var topic = ""
    @State private var isPrivate = false
    @State private var busy = false
    @State private var errorMessage: LocalizedStringResource?

    private var normalizedName: String? { ChannelName.finished(name) }
    /// The workspace's channels the person can see, by name: a direct message has none.
    private var standing: ChannelName.Standing {
        let names = scope.model.chat.channels.values
            .filter { $0.workspaceId == scope.workspace && $0.type != .directMessage }
            .compactMap(\.name)
        return ChannelName.standing(name, among: names)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $name) {
                        Text(words.channelName)
                    }
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    #endif
                    .onChange(of: name) { _, _ in errorMessage = nil }

                    if let normalizedName {
                        Text(verbatim: "#\(normalizedName)")
                            .font(.caption.monospaced())
                            .foregroundStyle(Brand.accentText)
                        switch standing {
                        case .taken:
                            Text(words.channelNameTaken)
                                .font(.caption)
                                .foregroundStyle(Brand.dangerText)
                        case .lookalike(let twin):
                            Label {
                                Text(words.channelNameLookalike(twin))
                            } icon: {
                                Image(systemName: "exclamationmark.triangle")
                            }
                            .font(.caption)
                            .foregroundStyle(Brand.warningText)
                        case .free:
                            EmptyView()
                        }
                    } else if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(words.channelNameInvalid)
                            .font(.caption)
                            .foregroundStyle(Brand.dangerText)
                    }

                    TextField(text: $topic, axis: .vertical) {
                        Text(words.channelTopic)
                    }
                    .lineLimit(1...3)
                }
                .listRowBackground(Brand.surface100)

                Section {
                    Toggle(isOn: $isPrivate) {
                        Label {
                            Text(words.privateChannel)
                        } icon: {
                            Image(systemName: isPrivate ? "lock.fill" : "lock")
                                .foregroundStyle(Brand.accentText)
                        }
                    }
                } footer: {
                    Text(words.privateChannelHint)
                        .foregroundStyle(Brand.subtleInk(contrast))
                }
                .listRowBackground(Brand.surface100)

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(Brand.dangerText)
                    }
                    .listRowBackground(Brand.surface100)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.newChannel))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await create() }
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(words.create)
                        }
                    }
                    .disabled(normalizedName == nil || standing == .taken || busy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        // A form is read against its own ground: what is under the sheet does not show through its fields.
        .presentationBackground(Brand.surface000)
    }

    private func create() async {
        guard normalizedName != nil, !busy else { return }
        busy = true
        defer { busy = false }
        switch await scope.model.createChannel(name: name, topic: topic, isPrivate: isPrivate) {
        case .created(let channelID):
            dismiss()
            onCreated(channelID)
        case .invalidName:
            errorMessage = words.channelNameInvalid
        case .nameTaken:
            errorMessage = words.channelNameTaken
        case .forbiddenWord(let word):
            errorMessage = SharedWords.forbiddenWord(word)
        case .failed:
            errorMessage = words.channelCreateFailed
        }
    }
}
