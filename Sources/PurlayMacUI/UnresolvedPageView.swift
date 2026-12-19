#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct UnresolvedPageView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.space3) {
                    channelPicker
                    statusTabs
                    Spacer()
                    refreshButton
                }
                VStack(alignment: .leading, spacing: Spacing.space2) {
                    HStack(spacing: Spacing.space2) {
                        channelPicker
                        Spacer()
                        refreshButton
                    }
                    ScrollView(.horizontal) {
                        statusTabs
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space3)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Brand.surface100)
        .navigationTitle(Text(SharedWords.openQuestions))
        .navigationSubtitle("Conversations waiting to be resolved")
    }

    private var channelPicker: some View {
        Picker(
            "Channel",
            selection: Binding(
                get: { model.unresolvedChannelID },
                set: { channel in Task { await model.setUnresolvedChannel(channel) } })
        ) {
            Text("All conversations").tag(nil as Uuid?)
            ForEach(model.channels, id: \.id) { channel in
                Text(Words.channelLabel(channel)).tag(Optional(channel.id))
            }
        }
        .frame(maxWidth: 300, alignment: .leading)
    }

    private var statusTabs: some View {
        GlassTabs(
            tabs: [UnresolvedFilter.all, .unanswered, .assignedToMe],
            selection: Binding(
                get: { model.unresolvedFilter },
                set: { filter in Task { await model.setUnresolvedFilter(filter) } })
        ) {
            switch $0 {
            case .all: Text(SharedWords.all)
            case .unanswered: Text("Unanswered")
            case .assignedToMe: Text("Assigned to Me")
            }
        }
        .fixedSize()
    }

    private var refreshButton: some View {
        Button {
            Task { await model.loadUnresolved() }
        } label: {
            Label {
                Text(SharedWords.refresh)
            } icon: {
                Image(systemName: "arrow.clockwise")
            }
        }
        .purlayActionButton(.secondary, compact: true)
        .disabled(model.unresolvedLoading)
    }

    @ViewBuilder private var content: some View {
        if model.unresolvedLoading && model.unresolvedItems.isEmpty {
            ProgressView("Loading open questions…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.unresolvedFailed && model.unresolvedItems.isEmpty {
            ContentUnavailableView {
                Label("Could Not Load Open Questions", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button {
                    Task { await model.loadUnresolved() }
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayActionButton(.primary)
            }
        } else if model.unresolvedItems.isEmpty {
            ContentUnavailableView(
                "No Open Questions", systemImage: "checkmark.bubble",
                description: Text("Unresolved conversations will appear here."))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.unresolvedItems, id: \.id) { message in
                        UnresolvedRow(model: model, message: message)
                    }
                    if model.unresolvedHasMore {
                        Button(model.unresolvedFailed ? "Try Loading More Again" : "Load More") {
                            Task { await model.loadMoreUnresolved() }
                        }
                        .purlayActionButton(.secondary)
                        .disabled(model.unresolvedLoading)
                        .padding(Spacing.space4)
                        .frame(maxWidth: .infinity)
                    }
                    if model.unresolvedLoading {
                        ProgressView().padding(Spacing.space4).frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: Size.sizeFeedMax)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.automatic)
        }
    }
}

private struct UnresolvedRow: View {
    let model: AppModel
    let message: Message
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space4) {
            Button {
                Task { await model.openUnresolvedThread(message) }
            } label: {
                VStack(alignment: .leading, spacing: Spacing.space1_5) {
                    HStack(spacing: Spacing.space2) {
                        Text(model.chat.channels[message.channelId].map(Words.channelLabel) ?? "Conversation")
                            .font(.caption.bold())
                            .foregroundStyle(Brand.ink)
                        Text(message.webhookName ?? message.sender?.displayName ?? "Purlay")
                            .font(.caption)
                            .foregroundStyle(Brand.inkMuted)
                        Spacer()
                        Text(DateText.listed(message.createdAt.date))
                            .font(.caption)
                            .foregroundStyle(Brand.inkSubtle)
                    }
                    MessagePreview.text(message.content)
                        .typeStyle(Typography.body)
                        .foregroundStyle(Brand.ink)
                        .lineLimit(4)
                    HStack(spacing: Spacing.space1_5) {
                        if let question = message.questionState { QuestionMarker(state: question) }
                        Text(SharedWords.replies(message.thread?.replyCount ?? 0))
                            .font(.caption)
                            .foregroundStyle(Brand.inkMuted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button("Resolve", systemImage: "checkmark.circle") {
                Task { await model.resolveUnresolved(message) }
            }
            .purlayActionButton(.secondary, compact: true)
            // A question nobody has replied to has nothing to resolve yet (D-204).
            .disabled(model.unresolvedUpdating.contains(message.id) || (message.thread?.replyCount ?? 0) == 0)
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space3)
        .background(hovering ? Brand.surface050 : Brand.surface100)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Brand.borderSubtle).frame(height: Stroke.strokeHairline)
                .padding(.horizontal, Spacing.space4)
        }
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}
#endif
