import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct SavedView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    let model: AppModel
    let onOpenMessage: (Uuid) -> Void

    private static let regularFilterWidth: CGFloat = 680

    /// The message just let go, which Undo saves again as it was, until the banner goes.
    @State private var lastRemoved: SavedItem?

    private var savedState: Binding<SavedState> {
        Binding(
            get: { model.savedFilter },
            set: { next in
                Task { await model.loadSaved(next) }
            })
    }

    var body: some View {
        content
            .purlayTopFilterBar { filterHeader }
            .purlayCanvas()
            .purlayAnimation(.snappy, value: model.savedFilter)
            .sensoryFeedback(.selection, trigger: model.savedFilter)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let lastRemoved {
                    UndoBanner(words: Words.removedFromSaved) { undoRemoval(of: lastRemoved) }
                        .padding(.horizontal, Spacing.space4)
                        .padding(.bottom, Spacing.space2)
                        .frame(maxWidth: sizeClass == .regular ? Self.regularFilterWidth : .infinity)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .purlayAnimation(.smooth, value: lastRemoved?.id)
            .navigationTitle(Text(SharedWords.saved))
            #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
            #endif
            .task { await model.loadSaved(model.savedFilter) }
            // The banner goes by itself after a while; a newer removal starts its own while.
            .task(id: lastRemoved?.id) {
                guard lastRemoved != nil else { return }
                do {
                    try await Task.sleep(for: UndoBanner.duration(voiceOver: voiceOver))
                } catch {
                    return
                }
                lastRemoved = nil
            }
    }

    /// Lets a saved message go; once the server has, the banner offers it back.
    private func remove(_ item: SavedItem) {
        Task {
            if await model.removeSavedWithOutcome(item) == .updated {
                lastRemoved = item
            }
        }
    }

    /// Saves the message again in the state it had, and shows the list as the server now has it.
    private func undoRemoval(of item: SavedItem) {
        lastRemoved = nil
        Task {
            await model.setSaved(true, item.message)
            guard model.isSaved(item.message) else { return }
            if item.state != .inProgress {
                await model.setSavedState(item.state, item.message)
            }
            await model.loadSaved(model.savedFilter)
        }
    }

    private var filterHeader: some View {
        Picker(selection: savedState) {
            Text(Words.active).tag(SavedState.inProgress)
            Text(SharedWords.done).tag(SavedState.completed)
            Text(SharedWords.archived).tag(SavedState.archived)
        } label: {
            Text(SharedWords.saved)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, Spacing.space4)
        .padding(.top, Spacing.space2)
        .padding(.bottom, Spacing.space2)
        .frame(maxWidth: sizeClass == .regular ? Self.regularFilterWidth : .infinity)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch model.savedStatus {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ContentUnavailableView {
                Label {
                    Text(Words.savedLoadFailed)
                } icon: {
                    Image(systemName: "bookmark.slash")
                }
            } actions: {
                Button {
                    Task { await model.loadSaved(model.savedFilter) }
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayButton(.primary)
            }
        case .loaded:
            if model.savedItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.noSavedItems)
                    } icon: {
                        Image(systemName: "bookmark")
                    }
                }
            } else {
                List {
                    ForEach(model.savedItems, id: \.id) { item in
                        savedRow(item)
                            .listRowBackground(Color.clear)
                            .contextMenu {
                                if item.state != .inProgress {
                                    Button {
                                        Task { await model.moveSaved(item, to: .inProgress) }
                                    } label: {
                                        Label {
                                            Text(Words.active)
                                        } icon: {
                                            Image(systemName: "tray.and.arrow.up")
                                        }
                                    }
                                }
                                if item.state != .completed {
                                    Button {
                                        Task { await model.moveSaved(item, to: .completed) }
                                    } label: {
                                        Label {
                                            Text(Words.markSavedDone)
                                        } icon: {
                                            Image(systemName: "checkmark.circle")
                                        }
                                    }
                                }
                                if item.state != .archived {
                                    Button {
                                        Task { await model.moveSaved(item, to: .archived) }
                                    } label: {
                                        Label {
                                            Text(SharedWords.archive)
                                        } icon: {
                                            Image(systemName: "archivebox")
                                        }
                                    }
                                }
                                Button(role: .destructive) {
                                    remove(item)
                                } label: {
                                    Label {
                                        Text(Words.removeSaved)
                                    } icon: {
                                        Image(systemName: "bookmark.slash")
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    remove(item)
                                } label: {
                                    Label {
                                        Text(Words.removeSaved)
                                    } icon: {
                                        Image(systemName: "bookmark.slash")
                                    }
                                }
                                if item.state != .archived {
                                    Button {
                                        Task { await model.moveSaved(item, to: .archived) }
                                    } label: {
                                        Label {
                                            Text(SharedWords.archive)
                                        } icon: {
                                            Image(systemName: "archivebox")
                                        }
                                    }
                                    .tint(Brand.subtleInk(contrast))
                                }
                                if item.state != .completed {
                                    Button {
                                        Task { await model.moveSaved(item, to: .completed) }
                                    } label: {
                                        Label {
                                            Text(Words.markSavedDone)
                                        } icon: {
                                            Image(systemName: "checkmark.circle")
                                        }
                                    }
                                    .tint(Brand.success)
                                }
                            }
                    }
                    if model.savedHasMore {
                        Button {
                            Task { await model.loadMoreSaved() }
                        } label: {
                            Text(SharedWords.loadEarlier)
                                .frame(maxWidth: .infinity, minHeight: Size.sizeTouch)
                        }
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .refreshable { await model.loadSaved(model.savedFilter) }
            }
        }
    }

    private func savedRow(_ item: SavedItem) -> some View {
        let sender = item.message.sender?.displayName ?? String(localized: Words.unknownSender)
        let channel = model.chat.channels[item.message.channelId]
        return Button {
            Task {
                await model.openMessage(item.message)
                onOpenMessage(item.message.channelId)
            }
        } label: {
            VStack(alignment: .leading, spacing: Spacing.space1) {
                MessageMetaLine(sender: sender, channel: channel, date: item.message.createdAt.date)
                MessagePreview.text(item.message.content)
                    .font(.body)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(3)
            }
            .frame(minHeight: Size.sizeTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }
}
