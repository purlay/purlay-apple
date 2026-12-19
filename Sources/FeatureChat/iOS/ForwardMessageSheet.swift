import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct ForwardMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let message: Message
    let words: ChatStrings

    @State private var query = ""
    @State private var note = ""
    @State private var selectedChannelID: Uuid?
    @State private var failed = false

    private var destinations: [Channel] {
        let all = model.sidebar.flatMap(\.channels).filter { model.canPost(to: $0.id, parent: nil) }
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return all }
        return all.filter { ChannelListFilter.matches($0, query: wanted) }
    }

    private var forwardedText: String {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: String
        if let link = model.webURL(.message(message.id, in: message.channelId)) {
            body = link.absoluteString
        } else {
            body = message.content
        }
        return trimmedNote.isEmpty ? body : "\(trimmedNote)\n\n\(body)"
    }

    private var tooLong: Bool {
        forwardedText.count > ContractConstants.messageContentMax
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if destinations.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(words.noMatchingChannels)
                        } icon: {
                            Image(systemName: "number")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(destinations, id: \.id) { channel in
                        Button {
                            selectedChannelID = channel.id
                            failed = false
                        } label: {
                            HStack(spacing: Spacing.space3) {
                                Image(systemName: symbol(for: channel))
                                    .font(.body)
                                    .foregroundStyle(Brand.accentText)
                                    .frame(width: 24)
                                Text(verbatim: channel.title)
                                    .font(.body)
                                    .foregroundStyle(Brand.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if selectedChannelID == channel.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Brand.accentText)
                                }
                            }
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .purlayPointerHover()
                        .accessibilityAddTraits(selectedChannelID == channel.id ? .isSelected : [])
                        .listRowBackground(Brand.surface100)
                    }
                    .scrollContentBackground(.hidden)
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
                }

                Divider().overlay(Brand.hairline(contrast))

                VStack(alignment: .leading, spacing: Spacing.space2) {
                    TextField(text: $note, axis: .vertical) {
                        Text(words.optionalNote)
                    }
                    .lineLimit(1...4)
                    .padding(.horizontal, Spacing.space3)
                    .padding(.vertical, Spacing.space2)
                    .background(Brand.surface050, in: .rect(cornerRadius: Radius.radiusMd))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous)
                            .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                    }

                    if tooLong {
                        Text(words.messageTooLong)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    } else if failed {
                        Text(words.messageSendFailed)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                }
                .padding(Spacing.space4)
                .background(Brand.surface100.ignoresSafeArea(edges: .bottom))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.forwardMessage))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .searchable(text: $query, prompt: Text(words.searchConversations))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.cancel)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        forward()
                    } label: {
                        Text(words.forward)
                    }
                    .disabled(selectedChannelID == nil || tooLong || forwardedText.isEmpty)
                }
            }
            .onChange(of: query) { _, _ in
                if let selectedChannelID, !destinations.contains(where: { $0.id == selectedChannelID }) {
                    self.selectedChannelID = nil
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func symbol(for channel: Channel) -> String {
        switch channel.type {
        case .directMessage: channel.peers.count > 1 ? "person.2" : "person"
        case .private: "lock"
        case .public, .unknown: "number"
        }
    }

    private func forward() {
        guard let selectedChannelID else { return }
        if model.post(forwardedText, to: selectedChannelID) {
            dismiss()
        } else {
            failed = true
        }
    }
}
