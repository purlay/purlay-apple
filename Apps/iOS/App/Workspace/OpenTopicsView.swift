import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct OpenTopicsView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.purlayListBesideDetail) private var besideDetail
    /// The message this list last opened: beside it on iPad, its row is marked as the one shown.
    @State private var opened: Uuid?
    let model: AppModel
    let onOpenThread: (Uuid) -> Void

    var body: some View {
        Group {
            if model.unresolvedLoading && model.unresolvedItems.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.unresolvedFailed && model.unresolvedItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.topicsLoadFailed)
                    } icon: {
                        Image(systemName: "text.bubble")
                    }
                } actions: {
                    Button {
                        Task { await model.openUnresolved() }
                    } label: {
                        Text(EngineWords.tryAgain)
                    }
                    .purlayButton(.primary)
                }
            } else if model.unresolvedItems.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.noUnresolvedTopics)
                    } icon: {
                        Image(systemName: "checkmark.seal")
                    }
                }
            } else {
                List {
                    ForEach(model.unresolvedItems, id: \.id) { message in
                        topicRow(message)
                            .purlaySelectableRow(besideDetail && opened == message.id)
                            .contextMenu {
                                Button {
                                    Task { await model.resolveUnresolved(message) }
                                } label: {
                                    Label {
                                        Text(Words.markThreadResolved)
                                    } icon: {
                                        Image(systemName: "checkmark.circle")
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button {
                                    Task { await model.resolveUnresolved(message) }
                                } label: {
                                    Label {
                                        Text(Words.markThreadResolved)
                                    } icon: {
                                        Image(systemName: "checkmark.circle")
                                    }
                                }
                                .tint(Brand.success)
                            }
                    }

                    if model.unresolvedHasMore {
                        Button {
                            Task { await model.loadMoreUnresolved() }
                        } label: {
                            Text(SharedWords.loadEarlier)
                                .frame(maxWidth: .infinity, minHeight: Size.sizeTouch)
                        }
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, Spacing.space2, for: .scrollContent)
                .refreshable { await model.openUnresolved() }
            }
        }
        .purlayCanvas()
        .navigationTitle(Text(Words.topics))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .task { await model.openUnresolved() }
    }

    private func topicRow(_ message: Message) -> some View {
        let sender = message.sender?.displayName ?? String(localized: Words.unknownSender)
        let channel = model.chat.channels[message.channelId]
        let replies = message.thread?.replyCount ?? 0
        return Button {
            opened = message.id
            Task {
                await model.openUnresolvedThread(message)
                onOpenThread(message.channelId)
            }
        } label: {
            VStack(alignment: .leading, spacing: Spacing.space1) {
                MessageMetaLine(sender: sender, channel: channel, date: message.createdAt.date)
                MessagePreview.text(message.content)
                    .font(.body)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(3)
                HStack(spacing: Spacing.space2) {
                    Text(SharedWords.replies(replies))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.accentText)
                    Text(Words.openQuestionBadge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Brand.warningText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Brand.warningSubtle, in: Capsule())
                }
            }
            .frame(minHeight: Size.sizeTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
