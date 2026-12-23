#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The open channel's pinned messages, as a page in the channel's place (Saved and Reminders are pages too). Leaving it, by
/// Escape, the sidebar or a pin, goes back to the channel.
struct PinsSheet: View {
    let model: AppModel
    /// The channel's name, which the page says under its title.
    var place: String?
    @Environment(\.isPage) private var isPage
    @State private var loading = true
    @State private var failed = false
    @State private var revision = 0

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(
                title: "Pinned Messages", subtitle: "Important messages, kept with the conversation.", image: "pin",
                place: place
            ) {
                model.pinsOpen = false
            }
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Brand.surface100)
        .modifier(ModalFrame(width: Size.sizePalette, height: Size.sizeDialog - Spacing.space10))
        .task(id: revision) {
            loading = true
            let success = await model.refreshPins()
            guard !Task.isCancelled else { return }
            failed = !success
            loading = false
        }
    }

    @ViewBuilder private var content: some View {
        if loading {
            ProgressView("Loading pinned messages…")
        } else if failed {
            ContentUnavailableView {
                Label("Couldn't Load Pinned Messages", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button {
                    revision &+= 1
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayActionButton(.primary)
            }
        } else if model.pinnedMessages.isEmpty {
            EmptyState(
                "No Pinned Messages", systemImage: "pin",
                description: Text("Pin a message to keep it where the channel can find it."))
        } else {
            List(model.pinnedMessages, id: \.message.id) { pin in
                PinRow(model: model, pin: pin) {
                    model.pinsOpen = false
                    Task { await model.openMessage(pin.message) }
                }
                .frame(maxWidth: isPage ? 880 : .infinity)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            .listStyle(.inset).scrollContentBackground(.hidden)
        }
    }
}

private struct PinRow: View {
    let model: AppModel
    let pin: PinnedMessage
    let open: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            Button(action: open) {
                CollectionMessagePreview(
                    message: pin.message,
                    detail: pin.pinnedBy.map { String(localized: "Pinned by \($0.displayName)") })
            }
            .buttonStyle(.plain)
            Button("Unpin", systemImage: "pin.slash") {
                Task { await model.setPinned(false, pin.message) }
            }
            .labelStyle(.iconOnly)
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Unpin")
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, Spacing.space2)
        .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}

struct SavedSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPage) private var isPage
    @State private var state = SavedState.inProgress
    @State private var revision = 0

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(
                title: "Saved Messages", subtitle: "Your own space to keep track of what matters.", image: "bookmark"
            ) {
                dismiss()
            }
            GlassTabs(tabs: [SavedState.inProgress, .completed, .archived], selection: $state) {
                switch $0 {
                case .inProgress: Text("In Progress")
                case .completed: Text("Completed")
                case .archived: Text(SharedWords.archived)
                case .unknown: Text("Other")
                }
            }
            .frame(maxWidth: isPage ? 880 : .infinity)
            .padding(.horizontal, Spacing.space5)
            .padding(.top, isPage ? Spacing.space3 : 0)
            .padding(.bottom, isPage ? Spacing.space3 : Spacing.space4)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Brand.surface100)
        .modifier(ModalFrame(width: Size.sizePalette, height: Size.sizeDialog - Spacing.space10))
        .task(id: "\(state.rawValue)-\(revision)") { await model.loadSaved(state) }
    }

    @ViewBuilder private var content: some View {
        switch model.savedStatus {
        case .idle, .loading:
            ProgressView("Loading saved messages…")
        case .failed:
            ContentUnavailableView {
                Label("Couldn't Load Saved Messages", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button {
                    revision &+= 1
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayActionButton(.primary)
            }
        case .loaded:
            if model.savedItems.isEmpty {
                EmptyState(
                    emptyTitle,
                    systemImage: state == .completed
                        ? "checkmark.circle" : state == .archived ? "archivebox" : "bookmark",
                    description: Text(emptyDescription))
            } else {
                List {
                    ForEach(model.savedItems, id: \.id) { item in
                        SavedRow(model: model, item: item) { dismiss() }
                            .frame(maxWidth: isPage ? 880 : .infinity)
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                    }
                    if model.savedHasMore {
                        VStack(spacing: Spacing.space2) {
                            if model.savedPaginationFailed {
                                Text("Couldn't load more messages. Try again.")
                                    .font(.caption).foregroundStyle(Colors.dangerText.style)
                            }
                            Button {
                                Task { await model.loadMoreSaved() }
                            } label: {
                                if model.loadingMoreSaved {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text("Load More")
                                }
                            }
                            .purlayActionButton(.secondary)
                            .disabled(model.loadingMoreSaved)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Spacing.space2)
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.inset).scrollContentBackground(.hidden)
            }
        }
    }

    private var emptyTitle: LocalizedStringKey {
        switch state {
        case .completed: "Nothing Completed Yet"
        case .archived: "No Archived Messages"
        default: "No Saved Messages"
        }
    }

    private var emptyDescription: LocalizedStringKey {
        switch state {
        case .completed: "Mark a saved message as completed when you're done with it."
        case .archived: "Archive saved messages to keep them for later."
        default: "Save a message from any conversation to come back to it here."
        }
    }
}

private struct SavedRow: View {
    let model: AppModel
    let item: SavedItem
    let close: () -> Void
    @State private var changing = false
    @State private var outcome: AppModel.SavedWriteOutcome?
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            HStack(alignment: .top, spacing: Spacing.space3) {
                Button {
                    close()
                    Task { await model.openMessage(item.message) }
                } label: {
                    CollectionMessagePreview(
                        message: item.message,
                        detail: model.chat.channels[item.message.channelId].map(Words.channelLabel))
                }
                .buttonStyle(.plain)
                Menu {
                    if item.state != .inProgress {
                        Button("Move to In Progress", systemImage: "circle") { move(.inProgress) }
                    }
                    if item.state != .completed {
                        Button("Mark Completed", systemImage: "checkmark.circle") { move(.completed) }
                    }
                    if item.state != .archived {
                        Button {
                            move(.archived)
                        } label: {
                            Label {
                                Text(SharedWords.archive)
                            } icon: {
                                Image(systemName: "archivebox")
                            }
                        }
                    }
                    Divider()
                    Button("Remove from Saved", systemImage: "bookmark.slash") {
                        change { await model.removeSavedWithOutcome(item) }
                    }
                } label: {
                    Label("Message Actions", systemImage: "ellipsis")
                        .labelStyle(.iconOnly).frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
                }
                .rowActionsMenu().disabled(changing)
                .help("Manage saved message")
            }
            if let feedback = outcome?.feedback { feedback.font(.caption) }
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, Spacing.space2)
        .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }

    private func move(_ state: SavedState) {
        change { await model.moveSavedWithOutcome(item, to: state) }
    }

    private func change(_ action: @escaping @MainActor () async -> AppModel.SavedWriteOutcome) {
        guard !changing else { return }
        changing = true
        outcome = nil
        Task {
            outcome = await action()
            changing = false
        }
    }
}

extension AppModel.SavedWriteOutcome {
    @MainActor var feedback: ActionFeedback? {
        switch self {
        case .updated: nil
        case .temporarilyUnavailable:
            ActionFeedback(message: "Saved message changes are temporarily unavailable. Try again.", isError: false)
        case .failed:
            ActionFeedback(message: "Couldn't update this message. Try again.", isError: true)
        }
    }
}

private struct CollectionMessagePreview: View {
    let message: Message
    var detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            Avatar(user: message.sender, size: Size.sizeAvatar)
            VStack(alignment: .leading, spacing: Spacing.space1) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                    Text(message.sender?.displayName ?? "Purlay").font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: Spacing.space1)
                    Text(DateText.listed(message.createdAt.date)).font(.caption).foregroundStyle(Brand.inkMuted)
                        .fixedSize()
                }
                if let detail, !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(Brand.inkMuted).lineLimit(1)
                }
                if message.isFromBlockedPerson {
                    Text(SharedWords.blockedMessage).font(.callout).foregroundStyle(Brand.inkMuted)
                } else if message.deletedAt != nil {
                    Text("This message was deleted.").font(.callout).foregroundStyle(Brand.inkMuted)
                } else if !message.content.isEmpty {
                    MessagePreview.text(message.content).font(.callout).lineLimit(3)
                } else if let file = message.attachments.first {
                    Label(file.fileName, systemImage: "paperclip").font(.callout).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }
}
#endif
