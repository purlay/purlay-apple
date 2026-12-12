import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct AddPeopleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let channel: Channel
    let existingMemberIDs: Set<Uuid>
    let words: ChatStrings
    let onAdded: () -> Void

    @State private var query = ""
    @State private var selectedIDs: Set<Uuid> = []
    @State private var busy = false
    @State private var failed = false

    private var candidates: [User] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.workspacePeople
            .filter { person in
                !existingMemberIDs.contains(person.id)
                    && (trimmed.isEmpty || person.displayName.localizedStandardContains(trimmed)
                        || person.username.localizedStandardContains(trimmed))
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Group {
                if candidates.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(query.isEmpty ? words.everybodyIsHere : words.noMembersYet)
                        } icon: {
                            Image(systemName: "person.2")
                        }
                    }
                } else {
                    List(candidates, id: \.id) { person in
                        let isChosen = selectedIDs.contains(person.id)
                        Button {
                            if isChosen {
                                selectedIDs.remove(person.id)
                            } else {
                                selectedIDs.insert(person.id)
                            }
                        } label: {
                            HStack(spacing: Spacing.space3) {
                                AvatarView(
                                    name: person.displayName,
                                    seed: person.id.value,
                                    size: 34,
                                    presence: model.chat.presence[person.id])
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: person.displayName)
                                        .font(.body)
                                        .foregroundStyle(Brand.ink)
                                    Text(verbatim: "@\(person.username)")
                                        .font(.caption)
                                        .foregroundStyle(Brand.subtleInk(contrast))
                                }
                                Spacer(minLength: 0)
                                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isChosen ? Brand.accentText : Brand.subtleInk(contrast))
                            }
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .purlayPointerHover()
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                        .listRowBackground(Brand.surface100)
                    }
                    .scrollContentBackground(.hidden)
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                if failed {
                    Text(words.addPeopleFailed)
                        .font(.footnote)
                        .foregroundStyle(Brand.dangerText)
                        .padding(Spacing.space3)
                        .frame(maxWidth: .infinity)
                        .background(Brand.dangerSubtle)
                }
            }
            .navigationTitle(Text(words.addPeople))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .searchable(text: $query, prompt: Text(words.searchPeople))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.cancel)) { dismiss() }
                        .disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await addSelected() }
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(words.add)
                        }
                    }
                    .disabled(selectedIDs.isEmpty || busy)
                }
            }
            .task {
                if model.workspacePeople.isEmpty {
                    _ = await model.refreshPeople()
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func addSelected() async {
        busy = true
        failed = false
        defer { busy = false }
        var anyAdded = false
        for personID in selectedIDs {
            do {
                try await model.addMember(personID, to: channel.id)
                selectedIDs.remove(personID)
                anyAdded = true
            } catch {
                failed = true
            }
        }
        if anyAdded { onAdded() }
        if !failed { dismiss() }
    }
}
