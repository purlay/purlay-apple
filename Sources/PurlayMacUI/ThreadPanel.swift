#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A thread, beside the channel it is in (`UX.md` §4.2): its root and where it stands, its replies, and a box to answer in. One thread at
/// a time. Escape closes it.
struct ThreadPanel: View {
    let model: AppModel
    @State private var marked: Uuid?
    @State private var atBottom = true
    /// A search is taking the reader to what it found: a new reply does not pull them down meanwhile.
    @State private var revealing = false
    /// The most lines the message box grows to, changed only when the height it allows changes, so the feed is not drawn
    /// again at every step of a resize.
    @State private var rowLimit = ComposerRows.most
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let thread = model.thread {
            VStack(spacing: 0) {
                Header(model: model, thread: thread)
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            if let root = model.threadRoot {
                                MessageRow(message: root, model: model, inThread: true)
                                KnowledgeHeader(model: model, root: root) { answer in
                                    withAnimation(
                                        reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationStep)
                                    ) {
                                        proxy.scrollTo(answer, anchor: .center)
                                    }
                                    marked = answer
                                }
                                Status(model: model, root: root, replies: thread.replies.count)
                            }
                            if !thread.isLoaded && model.threadLoadFailed {
                                VStack(spacing: Spacing.space3) {
                                    Label("Could Not Load the Thread", systemImage: "wifi.exclamationmark")
                                        .font(.headline)
                                    Text("Check your connection and try again.")
                                        .font(.callout).foregroundStyle(Brand.inkMuted)
                                    Button {
                                        Task { await model.reloadThread() }
                                    } label: {
                                        Text(EngineWords.tryAgain)
                                    }
                                    .purlayActionButton(.primary)
                                }
                                .frame(maxWidth: .infinity).padding(Spacing.space6)
                            } else if !thread.isLoaded {
                                ProgressView().frame(maxWidth: .infinity).padding(24)
                            } else {
                                ForEach(thread.replies.filter { $0.hiddenForMe != true }, id: \.id) { reply in
                                    MessageRow(
                                        message: reply, model: model, inThread: true, highlighted: marked == reply.id
                                    ).id(reply.id)
                                }
                            }
                            ForEach(model.threadPending) { pending in
                                PendingRow(
                                    pending: pending, failure: model.failure(of: pending), me: model.me?.user,
                                    retry: model.canRetry(pending) ? { model.retry(pending.id) } : nil,
                                    discard: { model.discard(pending.id) }, edit: { model.editUnsent(pending.id) }
                                )
                                .id("pending-" + pending.id.value)
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                    }
                    .defaultScrollAnchor(.top, for: .alignment)
                    .defaultScrollAnchor(.bottom, for: .initialOffset)
                    .defaultScrollAnchor(.bottom, for: .sizeChanges)
                    .onScrollGeometryChange(for: Bool.self) { geometry in
                        let visibleHeight =
                            geometry.visibleRect.height > 0
                            ? geometry.visibleRect.height : geometry.containerSize.height
                        return ScrollBottom.isAtBottom(
                            visibleMaxY: geometry.visibleRect.maxY,
                            contentHeight: geometry.contentSize.height,
                            visibleHeight: visibleHeight
                        )
                    } action: { _, bottom in
                        atBottom = bottom
                    }
                    // A mark lasts a moment, and goes with the panel if it closes first.
                    .task(id: marked) {
                        guard let shown = marked else { return }
                        try? await Task.sleep(for: .seconds(2))
                        if !Task.isCancelled, marked == shown { marked = nil }
                    }
                    .task(id: model.focus) {
                        guard let focus = model.focus, thread.replies.contains(where: { $0.id == focus.message }) else {
                            return
                        }
                        revealing = true
                        defer { revealing = false }
                        try? await Task.sleep(for: .milliseconds(200))
                        guard !Task.isCancelled else { return }
                        proxy.scrollTo(focus.message, anchor: .center)
                        marked = focus.message
                    }
                    .onChange(of: thread.replies.last?.id) { _, _ in
                        if atBottom && !revealing { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .onChange(of: model.threadPending.count) { old, new in
                        if new > old { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .overlay(alignment: .bottom) {
                        if !atBottom {
                            Button {
                                withAnimation(reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationStep))
                                {
                                    proxy.scrollTo("bottom", anchor: .bottom)
                                }
                            } label: {
                                Label {
                                    Text(SharedWords.jumpToLatest)
                                } icon: {
                                    Image(systemName: "arrow.down")
                                }
                            }
                            .purlayActionButton(.secondary, shape: .capsule)
                            .purlayTokenShadow(Shadows.shadowRaised, intensity: 0.3)
                            .padding(.bottom, Spacing.space3)
                        }
                    }
                    .scrollIndicators(.automatic)
                    .scrollEdgeEffectStyle(.soft, for: .bottom)
                    .safeAreaBar(edge: .bottom) {
                        if let blocked = model.blockedPeer(in: thread.channel) {
                            BlockedConversationNote(model: model, user: blocked)
                        } else {
                            ComposerView(
                                model: model, channel: thread.channel, parent: thread.root,
                                placeholder: String(localized: "Reply…"), compact: true
                            )
                            .environment(\.composerRowLimit, rowLimit)
                            .id(thread.root)
                        }
                    }
                }
            }
            .background(Brand.surface100)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { newHeight in
                let limit = ComposerRows.limit(forHeight: newHeight)
                if limit != rowLimit { rowLimit = limit }
            }
            .onExitCommand { model.closeThread() }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(SharedWords.thread))
        }
    }
}

private struct Header: View {
    let model: AppModel
    let thread: ThreadWindow

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(SharedWords.thread).typeStyle(Typography.heading).foregroundStyle(Brand.ink)
                Text(channelName).typeStyle(Typography.caption).foregroundStyle(Brand.inkMuted)
                    .lineLimit(1)
            }
            Spacer()
            if let root = model.threadRoot { KnowledgeActions(model: model, root: root) }
            followButton
            Button {
                model.closeThread()
            } label: {
                Image(systemName: "xmark")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Close  ⎋")
            .accessibilityLabel("Close thread")
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2)
    }

    private var channelName: String {
        model.chat.channels[thread.channel].map(Words.channelLabel) ?? ""
    }

    /// A toggle with one name, pressed while the person is told of new replies. Until the state is read it is there and disabled, so the
    /// header does not move; when it could not be read, pressing it reads it again.
    @ViewBuilder
    private var followButton: some View {
        switch model.threadFollow {
        case .known(let following):
            Button {
                Task { await model.setFollowing(!following) }
            } label: {
                Image(systemName: following ? "bell.fill" : "bell.slash")
                    .foregroundStyle(following ? Brand.accentText : Brand.inkMuted)
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help(following ? "Turn off notifications for replies" : "Get notified about new replies")
            .accessibilityLabel(following ? "Following" : "Not following")
            .accessibilityAddTraits(following ? .isSelected : [])
        case .reading:
            Button {
            } label: {
                Image(systemName: "bell")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .disabled(true)
            .help("Reading…")
            .accessibilityLabel("Reading whether you follow this thread")
        case .failed:
            Button {
                Task { await model.setFollowing(true) }
            } label: {
                Image(systemName: "bell.badge.slash")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Could not read whether you follow this thread. Press to follow it.")
            .accessibilityLabel("Could not read whether you follow this thread")
            .accessibilityHint("Follows the thread")
        }
    }
}

/// Where the thread stands, and the one control that changes it, open to resolved and back.
private struct Status: View {
    let model: AppModel
    let root: Message
    let replies: Int
    @State private var changing = false

    var body: some View {
        let resolved = root.thread?.resolvedAt != nil
        VStack(alignment: .leading, spacing: Spacing.space2) {
            HStack {
                if resolved, let by = root.thread?.resolvedBy {
                    Label("Resolved by \(by.displayName)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Colors.successText.style)
                } else {
                    Label(SharedWords.stateOpen, systemImage: "circle")
                }
                Spacer()
                Button(resolved ? "Reopen" : "Resolve", systemImage: resolved ? "arrow.uturn.backward" : "checkmark") {
                    changing = true
                    Task {
                        _ = resolved ? await model.reopenThread() : await model.resolveThread()
                        changing = false
                    }
                }
                .purlayActionButton(.secondary, compact: true)
                .disabled(changing)
                // ⇧⌘R is the Message menu's: a shortcut kept here would stop working when this row scrolled out of the panel.
                .help(resolved ? "Reopen this thread  ⇧⌘R" : "Mark this thread resolved  ⇧⌘R")
            }
            .font(.callout)
            HStack {
                VStack { Divider() }
                Text(SharedWords.replies(replies))
                    .font(.caption).foregroundStyle(Brand.inkMuted).fixedSize()
                VStack { Divider() }
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2)
    }
}
#endif
