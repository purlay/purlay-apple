import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct NewMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let scope: ChatScope
    let words: ChatStrings
    let onStarted: (Uuid) -> Void

    @State private var query = ""
    @State private var selectedIDs: [Uuid] = []
    @State private var loading = true
    @State private var busy = false

    private var model: AppModel { scope.model }
    private var meID: Uuid? { model.me?.user.id }

    private var candidates: [User] {
        let base = model.workspacePeople.filter { person in
            guard person.id != meID else { return false }
            guard !query.isEmpty else { return true }
            let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return person.displayName.lowercased().contains(needle)
                || person.username.lowercased().contains(needle)
        }
        return base
    }

    private var selectedUsers: [User] {
        selectedIDs.compactMap { id in model.workspacePeople.first { $0.id == id } }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !selectedUsers.isEmpty {
                    selectedStrip
                    Divider().overlay(Brand.hairline(contrast))
                }

                Group {
                    if loading && model.workspacePeople.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if candidates.isEmpty {
                        ContentUnavailableView {
                            Label {
                                Text(words.noMembersYet)
                            } icon: {
                                Image(systemName: "person.2")
                            }
                        }
                    } else {
                        List(candidates, id: \.id) { person in
                            let chosen = selectedIDs.contains(person.id)
                            Button {
                                toggle(person.id)
                            } label: {
                                HStack(spacing: Spacing.space3) {
                                    AvatarView(
                                        name: person.displayName,
                                        seed: person.id.value,
                                        size: 36,
                                        presence: model.chat.presence[person.id])
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: person.displayName)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(Brand.ink)
                                        Text(verbatim: "@\(person.username)")
                                            .font(.caption)
                                            .foregroundStyle(Brand.subtleInk(contrast))
                                    }
                                    Spacer()
                                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(chosen ? Brand.accentText : Brand.borderStrong)
                                }
                                .frame(minHeight: Size.sizeTouch)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .purlayPointerHover()
                            .listRowBackground(Brand.surface100)
                        }
                        .scrollContentBackground(.hidden)
                        #if os(iOS)
                        .listStyle(.insetGrouped)
                        #endif
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.newMessage))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .searchable(text: $query, prompt: Text(words.searchPeople))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.cancel)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await startConversation() }
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(words.startChat)
                        }
                    }
                    .disabled(selectedUsers.isEmpty || busy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
        .purlayAnimation(.snappy, value: selectedIDs)
        .sensoryFeedback(.selection, trigger: selectedIDs)
        .task {
            loading = true
            _ = await model.refreshPeople()
            loading = false
        }
    }

    private var selectedStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space2) {
                ForEach(selectedUsers, id: \.id) { user in
                    Button {
                        toggle(user.id)
                    } label: {
                        HStack(spacing: Spacing.space1) {
                            Text(verbatim: user.displayName)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Brand.accentText)
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Brand.accentText)
                        }
                        .padding(.horizontal, Spacing.space3)
                        .padding(.vertical, 6)
                        .background(Brand.accentSubtle, in: Capsule())
                        .frame(minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                }
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space1)
        }
    }

    private func toggle(_ id: Uuid) {
        if let index = selectedIDs.firstIndex(of: id) {
            selectedIDs.remove(at: index)
        } else if selectedIDs.count < max(1, ContractConstants.conversationPeopleMax - 1) {
            selectedIDs.append(id)
        }
    }

    private func startConversation() async {
        guard !selectedUsers.isEmpty, !busy else { return }
        busy = true
        defer { busy = false }
        let ok = await model.openConversation(with: selectedUsers)
        if ok, let opened = model.selectedChannel {
            dismiss()
            onStarted(opened)
        }
    }
}
