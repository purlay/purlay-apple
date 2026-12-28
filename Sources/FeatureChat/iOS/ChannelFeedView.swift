import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct ChannelFeedView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @State private var visible = false
    @State private var endVisible = false
    @State private var opening = false
    @State private var earlierFailed = false
    @State private var showOwnSend = false
    @State private var jumpPulse = false
    @State private var scrollRequest: ScrollRequest?
    @State private var showingPins = false
    @State private var showingDetails = false
    @State private var newAfterAnchor: Uuid?

    let scope: ChatScope
    let channelID: Uuid
    let words: ChatStrings
    /// Opened on a message gone to (a search result, a saved one): the messages around it are kept as they were read.
    /// Opened from the channel list, a feed that stops short of the present is read again at its newest.
    var opensAtFound = false
    var onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)?

    /// A place in the feed to show: a row's id, and where in the screen it should come to rest. Asking twice for the same
    /// place is two requests.
    private struct ScrollRequest: Equatable {
        /// The row's identity in its `ForEach` (a message's id as text, a waiting one's too), which a lazy stack can find
        /// before the row is on screen.
        let id: String
        let anchor: UnitPoint
        let sequence: Int
    }

    private func scroll(to id: String, anchor: UnitPoint) {
        scrollRequest = ScrollRequest(id: id, anchor: anchor, sequence: (scrollRequest?.sequence ?? 0) + 1)
    }

    /// How long the feed is given to lay its rows out before a found message is shown a second time: the first pass lands
    /// by the rows' estimated heights, the second by their real ones.
    private static let settlePause = Duration.milliseconds(120)

    private var model: AppModel { scope.model }
    private var channel: Channel? { scope.channel(channelID) }
    private var window: ChannelWindow? { model.chat.windows[channelID] }
    private var canPost: Bool { scope.canPost(in: channelID) }
    private var pending: [PendingMessage] {
        let current = window
        return model.selectedPending.filter { $0.channelID == channelID && current?.message($0.id) == nil }
    }

    var body: some View {
        ZStack {
            if channel == nil {
                ContentUnavailableView {
                    Label {
                        Text(words.channelUnavailable)
                    } icon: {
                        Image(systemName: "lock")
                    }
                }
            } else if let window {
                history(window, pending: pending)
            } else if model.channelLoadFailed.contains(channelID), !opening {
                ScrollView {
                    VStack(spacing: Spacing.space4) {
                        ContentUnavailableView {
                            Label {
                                Text(words.messagesFailed)
                            } icon: {
                                Image(systemName: "exclamationmark.bubble")
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Button {
                            Task { await open(force: true) }
                        } label: {
                            Text(words.tryAgain)
                                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                                .contentShape(Rectangle())
                        }
                        .purlayButton(.primary)
                        .accessibilityIdentifier("chat.retry")
                        pendingRows(pending)
                    }
                    .padding()
                    .frame(maxWidth: ChatLayout.readableWidth)
                    .frame(maxWidth: .infinity)
                }
                .defaultScrollAnchor(.center, for: .alignment)
            } else {
                ProgressView { Text(words.loadingMessages) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.surface100.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if let incident = channel?.incident {
                    incidentBanner(incident)
                        .padding(.horizontal, Spacing.space4)
                        .padding(.vertical, Spacing.space2)
                        .background(.bar)
                        .overlay(alignment: .bottom) {
                            Divider().overlay(Brand.hairline(contrast))
                        }
                }
                if let channel {
                    ChannelBookmarksBar(model: model, channel: channel, words: words)
                }
            }
        }
        .purlayBottomBar {
            if channel != nil, window != nil, model.selectedChannel == channelID {
                VStack(spacing: Spacing.space1) {
                    let typists = model.typingNames(in: channelID)
                    if !typists.isEmpty {
                        Text(typists.count == 1 ? words.typingSingle(typists[0]) : words.typingMultiple)
                            .font(.caption)
                            .foregroundStyle(Brand.subtleInk(contrast))
                            .frame(maxWidth: ChatLayout.readableWidth, alignment: .leading)
                            .padding(.horizontal, Spacing.space4)
                    }
                    ChannelComposer(scope: scope, channelID: channelID, words: words) {
                        showOwnSend = true
                        // Sent while reading older messages around a found one: the feed comes back to the present.
                        if window?.reachesNewest == false {
                            Task { await model.showChannel(channelID) }
                        }
                    }
                }
            }
        }
        .onChange(of: pending.last?.id) { _, id in
            if showOwnSend, let id {
                showOwnSend = false
                scroll(to: PendingHistoryRow.rowID(id), anchor: .bottom)
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // The bar at the bottom of a phone gives its room to the message box; on iPad the tabs sit on top, out of its way.
        .purlayToolbarVisibility(sizeClass == .regular ? .automatic : .hidden, for: .tabBar)
        #endif
        .toolbar {
            if let channel {
                ToolbarItem(placement: .principal) {
                    Button {
                        showingDetails = true
                    } label: {
                        VStack(spacing: 1) {
                            HStack(spacing: 4) {
                                Image(
                                    systemName: channel.type == .private
                                        ? "lock.fill" : (channel.type == .directMessage ? "person.fill" : "number")
                                )
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Brand.quietInk(contrast))
                                .accessibilityHidden(true)
                                Text(verbatim: channel.title)
                                    .font(.headline)
                                    .foregroundStyle(Brand.ink)
                                    .lineLimit(1)
                            }
                            if let topic = channel.topic, !topic.isEmpty, !dynamicTypeSize.isAccessibilitySize {
                                Text(verbatim: topic)
                                    .font(.caption2)
                                    .foregroundStyle(Brand.quietInk(contrast))
                                    .lineLimit(1)
                            }
                        }
                        .frame(minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                }
            }

            ToolbarItemGroup(placement: toolbarPlacement) {
                Button {
                    showingPins = true
                    Task { _ = await model.refreshPins() }
                } label: {
                    Label {
                        Text(words.pinsTitle)
                    } icon: {
                        Image(systemName: "pin")
                    }
                }
                .disabled(channel == nil)

                Button {
                    showingDetails = true
                } label: {
                    Label {
                        Text(words.channelDetails)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                }
                .disabled(channel == nil)
            }
        }
        .sheet(isPresented: $showingPins) {
            PinnedMessagesSheet(model: model, words: words) { message in
                showingPins = false
                Task { await model.openMessage(message) }
            }
        }
        .sheet(isPresented: $showingDetails) {
            ChannelDetailsSheet(scope: scope, channelID: channelID, words: words)
        }
        #if os(iOS)
        .sheet(isPresented: compactThreadBinding) {
            ThreadSheetView(
                scope: scope, channelID: channelID, words: words,
                onOpenWorkItemReference: onOpenWorkItemReference)
        }
        .modifier(
            ThreadInspector(isPresented: regularThreadBinding) {
                ThreadSheetView(
                    scope: scope, channelID: channelID, words: words, isInspector: true,
                    onOpenWorkItemReference: onOpenWorkItemReference
                )
                .inspectorColumnWidth(min: 340, ideal: 400, max: 460)
            })
        #else
        .sheet(isPresented: threadBinding) {
            ThreadSheetView(
                scope: scope, channelID: channelID, words: words,
                onOpenWorkItemReference: onOpenWorkItemReference)
        }
        #endif
        .task { await open() }
        .onChange(of: scenePhase) { _, _ in updateReadVisibility() }
        .onChange(of: channel != nil) { _, _ in updateReadVisibility() }
        .onAppear {
            visible = true
            // Come back to from another tab's channel: the model shows one channel at a time, so this one is opened again.
            if model.selectedChannel != channelID {
                Task { await open() }
            }
            updateReadVisibility()
        }
        .onDisappear {
            visible = false
            updateReadVisibility()
        }
    }

    private var threadBinding: Binding<Bool> {
        Binding(
            get: { model.thread?.channel == channelID },
            set: { if !$0 { model.closeThread() } }
        )
    }

    #if os(iOS)
    private var compactThreadBinding: Binding<Bool> {
        Binding(
            get: { sizeClass != .regular && model.thread?.channel == channelID },
            set: { if !$0 { model.closeThread() } }
        )
    }

    private var regularThreadBinding: Binding<Bool> {
        Binding(
            get: { sizeClass == .regular && model.thread?.channel == channelID && model.selectedWorkItem == nil },
            set: { if !$0 { model.closeThread() } }
        )
    }
    #endif

    private var toolbarPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }

    @ViewBuilder
    private func history(_ window: ChannelWindow, pending: [PendingMessage]) -> some View {
        let items = FeedLayout.items(window.messages, newAfter: newAfterAnchor, me: model.me?.user.id)
        if window.isEmpty && window.reachesOldest && pending.isEmpty {
            ContentUnavailableView {
                Label {
                    Text(words.noMessages)
                } icon: {
                    Image(systemName: "bubble.left")
                }
            }
            .onAppear { updateEndVisibility(true) }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !window.reachesOldest {
                            earlierControl
                        } else if let channel {
                            channelIntroHeader(channel)
                        }
                        ForEach(items) { item in
                            switch item {
                            case .day(let date):
                                dayDivider(date)
                            case .new:
                                newDivider
                            case .message(let message, let continuation):
                                MessageHistoryRow(
                                    message: message,
                                    model: model,
                                    words: words,
                                    continuation: continuation,
                                    onOpenThread: { root in
                                        Task { await model.openThread(root) }
                                    },
                                    onOpenWorkItemReference: onOpenWorkItemReference
                                )
                            }
                        }
                        pendingRows(pending)
                        if model.channelLoadFailed.contains(channelID) {
                            newerFailedControl
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("feed-end")
                            .onAppear { updateEndVisibility(true) }
                            .onDisappear { updateEndVisibility(false) }
                    }
                    .padding(.horizontal, Spacing.space4)
                    .padding(.vertical, Spacing.space2)
                    .frame(maxWidth: ChatLayout.readableWidth)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.top, for: .alignment)
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .defaultScrollAnchor(.bottom, for: .sizeChanges)
                .overlay(alignment: .bottom) {
                    // Over the messages and clear of the composer's bar, where it does not make the bar taller.
                    if model.selectedChannel == channelID, !endVisible || !window.reachesNewest, !window.isEmpty {
                        jumpToLatestButton(window)
                            .padding(.bottom, Spacing.space3)
                            .transition(
                                reduceMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                    }
                }
                .purlayAnimation(.snappy, value: !endVisible || !window.reachesNewest)
                .onChange(of: scrollRequest) { _, request in
                    if let request { proxy.scrollTo(request.id, anchor: request.anchor) }
                }
                // A message gone to (a search result, a saved one, a pin): shown once the feed is on screen, and again once its
                // rows have their sizes.
                .task(id: model.focus) {
                    guard let focus = model.focus, window.message(focus.message) != nil else { return }
                    let row = focus.message.value
                    proxy.scrollTo(row, anchor: .center)
                    try? await Task.sleep(for: Self.settlePause)
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(row, anchor: .center)
                }
            }
        }
    }

    private func channelIntroHeader(_ channel: Channel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            HStack(spacing: Spacing.space2) {
                Image(
                    systemName: channel.type == .private
                        ? "lock.fill" : (channel.type == .directMessage ? "person.fill" : "number")
                )
                .font(.title3.weight(.bold))
                .foregroundStyle(channel.incident != nil ? Brand.dangerText : Brand.accentText)
                .frame(width: 36, height: 36)
                .background(
                    channel.incident != nil ? Brand.dangerSubtle : Brand.accentSubtle,
                    in: RoundedRectangle(cornerRadius: Radius.radiusMd))

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: channel.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Brand.ink)
                    if let repo = channel.codeRepository {
                        Text(verbatim: repo)
                            .font(.caption.monospaced())
                            .foregroundStyle(Brand.subtleInk(contrast))
                    }
                }
            }

            if let topic = channel.topic, !topic.isEmpty {
                Text(verbatim: topic)
                    .font(.subheadline)
                    .foregroundStyle(Brand.quietInk(contrast))
            }
        }
        .padding(Spacing.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
        .padding(.top, Spacing.space2)
        .padding(.bottom, Spacing.space3)
    }

    /// "SEV2 · İnceleniyor": the severity as the channel names it and where the incident stands, in the person's language. A
    /// state this build does not know is left out rather than shown in the server's English.
    static func incidentTitle(_ incident: ChannelIncident, words: ChatStrings) -> String {
        let severity = "SEV\(incident.severity.rawValue)"
        let status: LocalizedStringResource? =
            switch incident.status {
            case .investigating: words.incidentInvestigating
            case .mitigating: words.incidentMitigating
            case .unknown: nil
            }
        return status.map { "\(severity) · \(String(localized: $0))" } ?? severity
    }

    private func incidentBanner(_ incident: ChannelIncident) -> some View {
        Button {
            showingDetails = true
        } label: {
            HStack(spacing: Spacing.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Brand.onAccent)
                Text(Self.incidentTitle(incident, words: words))
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Brand.onAccent)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Brand.onAccent.opacity(0.85))
            }
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, Spacing.space2)
            .frame(minHeight: Size.sizeTouch)
            .background(Brand.dangerFill, in: RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous))
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        // A status line over the feed: at the largest sizes it broke "İnceleniyor" mid-word and took a fifth of the
        // screen; capped as the Jump to Latest pill is, it stays one line and the details stay a tap away.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func dayDivider(_ date: Date) -> some View {
        let label: Text =
            if Calendar.current.isDateInToday(date) {
                Text(words.today)
            } else if Calendar.current.isDateInYesterday(date) {
                Text(words.yesterday)
            } else {
                Text(date, format: .dateTime.day().month(.wide).year())
            }
        return HStack(spacing: Spacing.space3) {
            VStack { Divider().overlay(Brand.hairline(contrast)) }
            label
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.subtleInk(contrast))
                .multilineTextAlignment(.center)
                // Its own width while that fits the row; at the largest text sizes it wraps instead of running off the edge.
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
                .layoutPriority(1)
            VStack { Divider().overlay(Brand.hairline(contrast)) }
        }
        .padding(.vertical, Spacing.space3)
    }

    private var newDivider: some View {
        HStack(spacing: Spacing.space2) {
            VStack { Divider().overlay(Brand.danger) }
            Text(words.newMessages)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Brand.dangerText)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Brand.dangerSubtle, in: Capsule())
            VStack { Divider().overlay(Brand.danger) }
        }
        .padding(.vertical, Spacing.space2)
    }

    private func pendingRows(_ messages: [PendingMessage]) -> some View {
        ForEach(messages, id: \.rowID) { message in
            PendingHistoryRow(
                message: message,
                failure: model.failure(of: message),
                words: words,
                retry: canPost && model.canRetry(message) ? { retry(message.id) } : nil,
                edit: { model.editUnsent(message.id) },
                discard: { model.discard(message.id) }
            )
        }
    }

    private func retry(_ id: Uuid) {
        guard canPost, pending.contains(where: { $0.id == id && $0.delivery == .failed }) else { return }
        model.retry(id)
    }

    private var newerFailedControl: some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            Text(words.newerFailed)
                .foregroundStyle(Brand.quietInk(contrast))
            Button {
                Task { await open(force: true) }
            } label: {
                Text(words.tryAgain)
                    .frame(minHeight: Size.sizeTouch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("chat.retryNewer")
        }
        .padding(.vertical, Spacing.space2)
    }

    private var earlierControl: some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            if earlierFailed {
                Text(words.earlierFailed)
                    .foregroundStyle(Brand.quietInk(contrast))
            }
            if model.loadingOlder {
                ProgressView { Text(words.loadingEarlier) }
            } else {
                Button {
                    Task { await loadEarlier() }
                } label: {
                    Text(earlierFailed ? words.tryAgain : words.loadEarlier)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Brand.accentText)
                        .frame(minHeight: Size.sizeTouch, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("chat.loadEarlier")
            }
        }
    }

    private func jumpToLatestButton(_ window: ChannelWindow) -> some View {
        Button {
            jumpPulse.toggle()
            jumpToLatest(window)
        } label: {
            Label {
                Text(words.jumpToLatest)
            } icon: {
                Image(systemName: "arrow.down")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Brand.ink)
            // A control floating over the messages: it grows with the text, but not until it hides them.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space2)
            .purlayInteractiveSurface(.floatingControl, in: Capsule())
            .frame(minHeight: Size.sizeTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .sensoryFeedback(.selection, trigger: jumpPulse)
    }

    /// To the newest message. A feed read around an older message stops short of it, and is first read again at its newest.
    private func jumpToLatest(_ window: ChannelWindow) {
        guard window.reachesNewest else {
            Task {
                await model.showChannel(channelID)
                scrollToEnd()
            }
            return
        }
        scrollToEnd()
    }

    private func scrollToEnd() {
        if let lastPending = pending.last?.id {
            scroll(to: PendingHistoryRow.rowID(lastPending), anchor: .bottom)
        } else if let lastMessage = window?.messages.last?.id {
            scroll(to: lastMessage.value, anchor: .bottom)
        }
    }

    private func open(force: Bool = false) async {
        guard !Task.isCancelled, channel != nil, !opening else { return }
        if newAfterAnchor == nil {
            newAfterAnchor = channel?.state?.lastReadMessageId
        }
        let alreadyOpen =
            model.selectedChannel == channelID && window.map { opensAtFound || $0.reachesNewest } == true
        if !force && alreadyOpen {
            updateReadVisibility()
            return
        }
        opening = true
        defer { opening = false }
        model.setAtBottom(false)
        await model.showChannel(channelID)
        updateReadVisibility()
    }

    private func loadEarlier() async {
        guard visible, channel != nil, model.selectedChannel == channelID, !model.loadingOlder,
            let window, !window.reachesOldest, let first = window.messages.first?.id
        else { return }
        earlierFailed = false
        await model.loadOlder()
        guard visible, channel != nil, model.selectedChannel == channelID, let updated = self.window else { return }
        earlierFailed = !updated.reachesOldest && updated.messages.first?.id == first
        if updated.messages.first?.id != first {
            scroll(to: first.value, anchor: .top)
        }
    }

    private func updateEndVisibility(_ atEnd: Bool) {
        endVisible = atEnd
        updateReadVisibility()
    }

    private func updateReadVisibility() {
        guard model.selectedChannel == channelID else { return }
        let inFront = visible && channel != nil && scenePhase == .active
        model.setAtBottom(inFront && endVisible)
        model.setActive(inFront)
    }
}

private struct ThreadSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let scope: ChatScope
    let channelID: Uuid
    let words: ChatStrings
    var isInspector = false
    var onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)?

    private var model: AppModel { scope.model }

    /// "#engineering · 29 Kas": the channel the thread is in and the day it was started, which the root's own line, a time,
    /// does not say.
    static func place(of channel: Channel, root: Message?) -> String {
        let name = channel.type == .directMessage ? channel.title : "#\(channel.title)"
        guard let root else { return name }
        return "\(name) · \(root.createdAt.date.formatted(.dateTime.day().month()))"
    }

    /// The panel's own bar. On iPad the system lifts an inspector's toolbar items into the page's bar, where Close stood at the
    /// far side of the channel and the thread had no name.
    private var inspectorHeader: some View {
        HStack(spacing: Spacing.space2) {
            if let channel = scope.channel(channelID) { heading(of: channel) }
            Spacer(minLength: 0)
            Button {
                model.closeThread()
            } label: {
                Image(systemName: "xmark")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Brand.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .purlayPointerHover()
            .accessibilityLabel(Text(words.close))
        }
        .padding(.leading)
        .padding(.trailing, Spacing.space1)
        .background(Brand.surface100)
    }

    private func heading(of channel: Channel) -> some View {
        VStack(alignment: isInspector ? .leading : .center, spacing: 1) {
            Text(words.threadTitle)
                .font(.headline)
                .foregroundStyle(Brand.ink)
            if !dynamicTypeSize.isAccessibilitySize {
                Text(verbatim: Self.place(of: channel, root: model.threadRoot))
                    .font(.caption2)
                    .foregroundStyle(Brand.quietInk(contrast))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let root = model.threadRoot {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: Spacing.space2) {
                            MessageHistoryRow(
                                message: root, model: model, words: words, inThread: true,
                                onOpenWorkItemReference: onOpenWorkItemReference)
                            // Said in words under the question it settles: an icon in the bar read as "done" and was
                            // tapped to close the sheet.
                            let resolved = root.thread?.resolvedAt != nil
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: Spacing.space3) {
                                    resolveButton(resolved: resolved)
                                    followButton
                                    Spacer(minLength: 0)
                                }
                                VStack(alignment: .leading, spacing: Spacing.space1) {
                                    resolveButton(resolved: resolved)
                                    followButton
                                }
                            }
                            Divider().overlay(Brand.hairline(contrast)).padding(.vertical, Spacing.space1)

                            if model.threadLoadFailed {
                                ContentUnavailableView {
                                    Label {
                                        Text(words.threadFailed)
                                    } icon: {
                                        Image(systemName: "exclamationmark.bubble")
                                    }
                                } actions: {
                                    Button {
                                        Task { await model.reloadThread() }
                                    } label: {
                                        Text(words.tryAgain)
                                    }
                                    .purlayButton(.primary)
                                }
                            } else if let thread = model.thread, !thread.isLoaded {
                                ProgressView { Text(words.loadingThread) }
                                    .frame(maxWidth: .infinity)
                                    .padding()
                            } else if let thread = model.thread, thread.replies.isEmpty && model.threadPending.isEmpty {
                                Text(words.noRepliesYet)
                                    .font(.subheadline)
                                    .foregroundStyle(Brand.subtleInk(contrast))
                                    .padding(.vertical, Spacing.space2)
                            } else if let thread = model.thread {
                                ForEach(thread.replies, id: \.id.value) { reply in
                                    MessageHistoryRow(
                                        message: reply, model: model, words: words, inThread: true,
                                        onOpenWorkItemReference: onOpenWorkItemReference)
                                }
                            }

                            ForEach(model.threadPending, id: \.rowID) { pending in
                                PendingHistoryRow(
                                    message: pending, failure: model.failure(of: pending), words: words,
                                    retry: model.canRetry(pending) ? { model.retry(pending.id) } : nil,
                                    edit: { model.editUnsent(pending.id) },
                                    discard: { model.discard(pending.id) })
                            }
                        }
                        .padding()
                        .frame(maxWidth: ChatLayout.readableWidth)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .purlayBottomBar {
                        ChannelComposer(scope: scope, channelID: channelID, parentID: root.id, words: words) {}
                    }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface100.ignoresSafeArea())
            // What it is, and where: "Thread" over the channel it is in, as the feed names its channel over its topic.
            .navigationTitle(Text(words.threadTitle))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if !isInspector {
                    ToolbarItem(placement: .cancellationAction) {
                        PurlayCloseButton(Text(words.close)) { dismiss() }
                    }
                    if let channel = scope.channel(channelID) {
                        ToolbarItem(placement: .principal) { heading(of: channel) }
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if isInspector { inspectorHeader }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Brand.surface100)
    }

    private func resolveButton(resolved: Bool) -> some View {
        Button {
            Task {
                if resolved {
                    _ = await model.reopenThread()
                } else {
                    _ = await model.resolveThread()
                }
            }
        } label: {
            Label {
                Text(resolved ? words.reopenThread : words.markResolved)
            } icon: {
                Image(systemName: resolved ? "arrow.uturn.backward.circle" : "checkmark.circle")
            }
            .font(.subheadline.weight(.medium))
            .frame(minHeight: Size.sizeTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .foregroundStyle(Brand.accentText)
    }

    @ViewBuilder
    private var followButton: some View {
        if !model.threadFollowUnavailable {
            switch model.threadFollow {
            case .reading:
                ProgressView()
                    .controlSize(.small)
                    .frame(minHeight: Size.sizeTouch)
            case .known(let following):
                Button {
                    Task { await model.setFollowing(!following) }
                } label: {
                    Label {
                        Text(following ? words.followingThread : words.followThread)
                    } icon: {
                        Image(systemName: following ? "bell.fill" : "bell")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(following ? Brand.accentText : Brand.quietInk(contrast))
                    .frame(minHeight: Size.sizeTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
            case .failed:
                Button {
                    Task { await model.refreshThreadFollow() }
                } label: {
                    Label {
                        Text(words.followThread)
                    } icon: {
                        Image(systemName: "bell")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Brand.quietInk(contrast))
                    .frame(minHeight: Size.sizeTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
            }
        }
    }
}

private struct PinnedMessagesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let model: AppModel
    let words: ChatStrings
    let onSelect: (Message) -> Void

    var body: some View {
        NavigationStack {
            Group {
                let items = model.pinnedMessages
                if items.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(words.noPins)
                        } icon: {
                            Image(systemName: "pin.slash")
                        }
                    }
                } else {
                    List(items, id: \.message.id) { item in
                        Button {
                            onSelect(item.message)
                        } label: {
                            VStack(alignment: .leading, spacing: Spacing.space1) {
                                HStack {
                                    Text(
                                        verbatim: item.message.sender?.displayName
                                            ?? String(localized: words.unknownSender)
                                    )
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Brand.ink)
                                    Spacer()
                                    // When it was said, as the feed and the saved list date it: the same message reads as one.
                                    Text(item.message.createdAt.date, format: .dateTime.day().month().hour().minute())
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(Brand.subtleInk(contrast))
                                }
                                Text(verbatim: item.message.content)
                                    .font(.body)
                                    .foregroundStyle(Brand.quietInk(contrast))
                                    .lineLimit(3)
                            }
                            .frame(minHeight: Size.sizeTouch, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .purlayPointerHover()
                        .listRowBackground(Brand.surface100)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.pinsTitle))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }
}

#if os(iOS)
/// A thread beside the feed on a wide screen. On a phone the thread is a sheet, and the inspector is not attached at all:
/// even closed, an `.inspector` on a view pushed onto a `NavigationStack` that is bound to a typed path makes iOS 27 compare
/// that path with its own and stop with `AnyNavigationPath.Error.comparisonTypeMismatch` as the push settles.
private struct ThreadInspector<Panel: View>: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var isPresented: Bool
    @ViewBuilder let panel: () -> Panel

    func body(content: Content) -> some View {
        if sizeClass == .regular {
            content.inspector(isPresented: $isPresented, content: panel)
        } else {
            content
        }
    }
}
#endif
