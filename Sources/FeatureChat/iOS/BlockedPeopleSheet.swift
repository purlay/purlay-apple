import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Whom the person blocks, latest first, each with the way out of it. A block holds in every workspace of the server, so the list
/// is the account's.
public struct BlockedPeopleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let model: AppModel

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Brand.surface000.ignoresSafeArea())
                .navigationTitle(Text(SharedWords.blockedPeople))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        PurlayCloseButton(Text(SharedWords.close)) { dismiss() }
                    }
                }
                .task { await model.loadBlockedPeople() }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    @ViewBuilder
    private var content: some View {
        switch model.blockedPeopleStatus {
        case .idle, .loading:
            ProgressView { Text(SharedWords.blockedPeopleLoading) }
        case .failed:
            ContentUnavailableView {
                Label {
                    Text(SharedWords.blockedPeopleFailed)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            } actions: {
                Button {
                    Task { await model.loadBlockedPeople() }
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayButton(.primary)
            }
        case .loaded:
            if model.blockedPeople.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(SharedWords.blockedPeopleNone)
                    } icon: {
                        Image(systemName: "hand.raised")
                    }
                } description: {
                    Text(SharedWords.blockedPeopleHint)
                }
            } else {
                List {
                    Section {
                        ForEach(model.blockedPeople, id: \.user.id) { blocked in
                            row(blocked)
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: Spacing.space2) {
                            NoticeLine(model: model) { $0 == .unblockFailed }
                            Text(SharedWords.blockedPeopleHint)
                        }
                    }
                    .listRowBackground(Brand.surface100)
                }
                .tint(Brand.accent)
                .scrollContentBackground(.hidden)
                .refreshable { await model.loadBlockedPeople() }
            }
        }
    }

    private func row(_ blocked: BlockedPerson) -> some View {
        // The name gives way to the button until it cannot: then the button goes under it.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space3) {
                person(blocked)
                Spacer(minLength: Spacing.space2)
                unblock(blocked)
            }
            VStack(alignment: .leading, spacing: Spacing.space2) {
                person(blocked)
                unblock(blocked)
            }
        }
        .frame(minHeight: Size.sizeTouch)
    }

    private func person(_ blocked: BlockedPerson) -> some View {
        HStack(spacing: Spacing.space3) {
            AvatarView(name: blocked.user.displayName, seed: blocked.user.id.value, size: 36, presence: nil)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: blocked.user.displayName)
                    .font(.headline)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(2)
                Text(SharedWords.blockedOn(blocked.blockedAt.date))
                    .font(.caption)
                    .foregroundStyle(Brand.quietInk(contrast))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func unblock(_ blocked: BlockedPerson) -> some View {
        Button {
            Task { await model.unblock(blocked.user) }
        } label: {
            Text(SharedWords.unblock)
                .lineLimit(1)
        }
        .buttonStyle(.bordered)
        .frame(minHeight: Size.sizeTouch)
        .purlayPointerHover()
        .disabled(model.isChangingBlock(blocked.user.id))
        .accessibilityLabel(Text(SharedWords.unblockPerson(blocked.user.displayName)))
        .accessibilityIdentifier("account.unblock.\(blocked.user.username)")
    }
}
