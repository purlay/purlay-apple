#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// One message in the feed: who (their face and name, left out when it continues a run of theirs), when, what, the reactions it
/// has, and what the person can do to it (hover, or the context menu).
struct MessageRow: View {
    let message: Message
    let model: AppModel
    /// Drawn in the thread panel: a reply has no thread of its own, and the root's affordance is the panel's heading.
    var inThread = false
    /// The one above is the same person's, moments ago: no face or name again, the time only on hover.
    var continuation = false
    /// The message a search went to: marked for a moment, so the eye finds it.
    var highlighted = false
    /// The row the keyboard is on (↑ ↓): a bar at its edge, quiet enough not to be mistaken for a search hit.
    var keyboard = false
    @State private var hovering = false
    @State private var picking = false
    @State private var forwarding = false
    @State private var showingHistory = false
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    @AppStorage("messages.compact") private var compact = false
    @AppStorage("messages.timestamps") private var timestamps = false
    @AppStorage("reactions.recentEmoji") private var recentEmoji = ""

    /// A root open in the thread panel is also in the feed: it is edited in the feed only, so there is one box and one Return.
    private var editing: Bool { model.editing == message.id && !(inThread && message.parentId == nil) }
    /// The space before a message that starts a run; none inside one.
    private var runGap: Double { continuation ? 0 : compact ? Spacing.space1 : Spacing.space2 }
    /// The mark's room round the message: twice as wide as it is tall, 12 by 6, or 12 by 4 in the compact feed.
    private var markHeight: Double { compact ? Spacing.space1 : Spacing.space1_5 }
    /// The mark's inset from the row. With the row's own padding it leaves the 12 at each side.
    private static let markInset: Double = Spacing.space1
    private var deleted: Bool { message.deletedAt != nil }
    private var mine: Bool { message.sender?.id == model.me?.user.id }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            gutter
            VStack(alignment: .leading, spacing: Spacing.space1) {
                if !continuation { header }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spacing.space4)
        // The mark hugs the message with the same room above and below; the gap that sets a new run apart is outside it.
        .padding(.vertical, markHeight)
        .background(background)
        .padding(.top, runGap)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.smooth.animation(reduceMotion: reduceMotion), value: highlighted)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: picking)
        .overlay(alignment: .leading) {
            if keyboard { Rectangle().fill(Brand.focusRing).frame(width: Stroke.strokeMarker * 1.5) }
        }
        .overlay(alignment: .topTrailing) {
            // Under the pointer, or on the row the keyboard chose (↑ ↓): what can be done is shown either way.
            if (hovering || picking || keyboard) && !deleted && !editing {
                ActionBar(
                    message: message, model: model, mine: mine, canReply: !inThread && message.parentId == nil,
                    picking: $picking,
                    edit: { model.beginEdit(message.id) },
                    delete: { model.deletionTarget = message }
                ) {
                    menu
                }
                .padding(.trailing, Self.markInset + Spacing.space1_5)
                .padding(.top, runGap > 0 ? max(0, runGap - Spacing.space2) : 0)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .topTrailing)))
            }
        }
        // Continuous hover ends when the row scrolls out from under a still pointer, which plain hover does not see.
        .onContinuousHover { phase in
            if case .active = phase { hovering = true } else { hovering = false }
        }
        .onChange(of: picking) { _, open in if !open { hovering = false } }
        .onChange(of: model.reactionPickerTarget) { _, target in
            guard target == message.id, !deleted, !editing else { return }
            picking = true
            model.reactionPickerTarget = nil
        }
        .onChange(of: activeState) { _, state in if state != .key { hovering = false } }
        .contextMenu { menu }
        .sheet(isPresented: $forwarding) { ForwardSheet(model: model, message: message) }
        // The row holds things that are pressed (a reaction, a thread, a file, the box an edit is written in): each stays an element
        // of its own. Only who and when are read as one.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(keyboard ? .isSelected : [])
        .accessibilityActions { accessibilityActions }
    }

    /// The face, at the start of a run; on a continuation, the time while hovering, in the same column.
    @ViewBuilder private var gutter: some View {
        if continuation {
            Text(message.createdAt.date, format: .dateTime.hour().minute())
                .typeStyle(Typography.caption)
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .opacity(hovering || timestamps ? 1 : 0)
                .frame(width: Size.sizeAvatarLg, alignment: .trailing)
                .padding(.top, Stroke.strokeFocus)
                // Shown only under the pointer, but always said: a run of messages is still somebody's, at some time.
                .accessibilityLabel(
                    Text(
                        "\(message.webhookName ?? message.sender?.displayName ?? String(localized: "Purlay")), \(message.createdAt.date.formatted(date: .omitted, time: .shortened))"
                    ))
        } else if message.webhookName != nil {
            AppAvatar(size: Size.sizeAvatarLg)
        } else if let sender = message.sender {
            PersonCardButton(model: model, user: sender) { Avatar(user: sender, size: Size.sizeAvatarLg) }
                .accessibilityLabel(sender.displayName)
        } else {
            Avatar(user: message.sender, size: Size.sizeAvatarLg)
        }
    }

    private var header: some View {
        headerContent.accessibilityElement(children: .combine)
    }

    @ViewBuilder private var senderName: some View {
        let name = Text(message.webhookName ?? message.sender?.displayName ?? String(localized: "Purlay"))
            .typeStyle(Typography.heading)
            .foregroundStyle(Brand.ink)
            .lineLimit(1)
        if message.webhookName == nil, let sender = message.sender {
            PersonCardButton(model: model, user: sender) { name }
        } else {
            name
        }
    }

    private var headerContent: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
            senderName
                .layoutPriority(-1)
            if message.webhookName != nil { WebhookBadge() }
            Text(message.createdAt.date, format: .dateTime.hour().minute())
                .typeStyle(Typography.caption)
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .help(message.createdAt.date.formatted(date: .complete, time: .standard))
            if message.editedAt != nil && !deleted {
                Button {
                    showingHistory = true
                } label: {
                    Text(SharedWords.edited).typeStyle(Typography.caption).foregroundStyle(Brand.inkSubtle)
                }
                .buttonStyle(.plain)
                .help("Show Edit History")
                .accessibilityLabel("Edited. Show Edit History")
                .popover(isPresented: $showingHistory, arrowEdge: .bottom) {
                    EditHistoryView(model: model, message: message)
                }
            }
            if model.isPinned(message) {
                Label("Pinned", systemImage: "pin.fill")
                    .labelStyle(.iconOnly)
                    .imageScale(.small)
                    .foregroundStyle(Brand.warning)
            }
            if model.isSaved(message) {
                Label {
                    Text(SharedWords.saved)
                } icon: {
                    Image(systemName: "bookmark.fill")
                }
                .labelStyle(.iconOnly)
                .imageScale(.small)
                .foregroundStyle(Colors.accentText.style)
            }
            if inThread && !deleted && model.isAcceptedAnswer(message) {
                Label("Accepted Answer", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Colors.successText.style)
            }
        }
    }

    @ViewBuilder private var content: some View {
        // Asked first: the server fills `deletedAt` there too, for apps that do not know what a block is.
        if message.isFromBlockedPerson {
            BlockedMessageNote(model: model, sender: message.sender)
        } else if deleted {
            Text(message.hiddenForMe == true ? "You deleted this message." : "This message was deleted.")
                .typeStyle(Typography.body)
                .italic()
                .foregroundStyle(Brand.inkSubtle)
        } else if editing {
            EditBox(message: message, model: model) { model.endEdit() }
        } else {
            if !message.content.isEmpty {
                MessageBody(text: message.content)
                if model.projectsAvailable {
                    let refs = WorkItemReferenceParser.references(in: message.content)
                    if !refs.isEmpty {
                        WorkItemReferenceChips(model: model, hits: refs)
                    }
                }
            }
            AttachmentList(model: model, attachments: message.attachments)
            LinkPreviewView(model: model, message: message)
        }
        if !deleted && !message.reactions.isEmpty { ReactionRow(message: message, model: model) }
        // A question is shown as one before anybody has answered it (D-204).
        if !inThread && message.parentId == nil, let summary = message.thread,
            summary.replyCount > 0 || message.questionState != nil
        {
            ThreadAffordance(message: message, summary: summary, model: model)
            if !deleted, let work = summary.githubWork, !work.isEmpty { GitHubWorkChips(links: work).padding(.top, 2) }
        }
    }

    /// A soft, inset rounded mark rather than a full-width band: light grey under the pointer, the accent's tint for a search
    /// hit, nothing at rest, so the canvas shows through.
    private var background: some View {
        RoundedRectangle(cornerRadius: Radius.radiusXl)
            .fill(highlighted ? Brand.accentSubtle : Brand.surface050)
            .overlay {
                if hovering && !editing && !highlighted {
                    RoundedRectangle(cornerRadius: Radius.radiusXl)
                        .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                }
            }
            .opacity(highlighted || (hovering && !editing) ? 1 : 0)
            .padding(.horizontal, Self.markInset)
    }

    @ViewBuilder private var menu: some View {
        if !deleted {
            if model.supportsReminders {
                Button(
                    model.reminder(for: message) == nil ? "Remind Me…" : "Change Reminder…", systemImage: "bell.badge"
                ) { model.reminderTarget = message }
            }
            Button("Copy Text", systemImage: "doc.on.doc") { Clipboard.copy(message.content) }
            Button("Copy Link", systemImage: "link") {
                if let url = model.webURL(.message(message.id, in: message.channelId)) {
                    Clipboard.copy(url.absoluteString)
                }
            }
            Button("Copy App Link", systemImage: "macwindow") {
                if let url = model.appURL(.message(message.id, in: message.channelId)) {
                    Clipboard.copy(url.absoluteString)
                }
            }
            Button("Open in Browser", systemImage: "safari") {
                if let url = model.webURL(.message(message.id, in: message.channelId)) { openURL(url) }
            }
            if let url = model.webURL(.message(message.id, in: message.channelId)) {
                ShareLink("Share…", item: url)
            }
            Button("Forward…", systemImage: "arrowshape.turn.up.right") { forwarding = true }
            if message.editedAt != nil {
                Button("Show Edit History", systemImage: "clock.arrow.circlepath") { showingHistory = true }
            }
            Divider()
            Menu("Add Reaction", systemImage: "face.smiling") {
                ForEach(quickReactions, id: \.self) { emoji in
                    Button(emoji) {
                        recentEmoji = ReactionEmojiCatalog.recording(emoji, in: recentEmoji)
                        Task { await model.toggleReaction(emoji, on: message) }
                    }
                }
                Divider()
                Button("More…") { picking = true }
            }
            if !inThread && message.parentId == nil {
                Button("Reply in Thread", systemImage: "bubble.left") { Task { await model.openThread(message) } }
            }
            KnowledgeMenuItems(message: message, model: model, inThread: inThread)
            Button(
                model.isSaved(message) ? "Remove from Saved" : "Save",
                systemImage: model.isSaved(message) ? "bookmark.slash" : "bookmark"
            ) {
                Task { await model.setSaved(!model.isSaved(message), message) }
            }
            Button(
                model.isPinned(message) ? "Unpin from Channel" : "Pin to Channel",
                systemImage: model.isPinned(message) ? "pin.slash" : "pin"
            ) {
                Task { await model.setPinned(!model.isPinned(message), message) }
            }
            if !inThread && model.canMarkUnread(message) {
                Button("Mark Unread", systemImage: "envelope.badge") { Task { await model.markUnread(from: message) } }
            }
            if mine {
                Divider()
                Button("Edit", systemImage: "pencil") { model.beginEdit(message.id) }
            }
            if model.canDeleteForMe(message) || model.canDeleteForEveryone(message) {
                Button("Delete…", systemImage: "trash", role: .destructive) { model.deletionTarget = message }
            }
            ModerationMenuItems(message: message, model: model)
        }
    }

    /// The person's recent reactions first, filled out with the common few, six in all.
    private var quickReactions: [String] {
        let recent = ReactionEmojiCatalog.recent(recentEmoji).map(\.symbol)
        let common = ["👍", "❤️", "😂", "🎉", "👀", "✅"]
        return Array((recent + common.filter { !recent.contains($0) }).prefix(6))
    }

    /// What a pointer does on hover, offered to VoiceOver as actions on the one element the row is.
    @ViewBuilder private var accessibilityActions: some View {
        if !deleted {
            if !inThread && message.parentId == nil {
                Button("Reply in Thread") { Task { await model.openThread(message) } }
            }
            Button(model.isSaved(message) ? "Remove from Saved" : "Save") {
                Task { await model.setSaved(!model.isSaved(message), message) }
            }
            Button(model.isPinned(message) ? "Unpin from Channel" : "Pin to Channel") {
                Task { await model.setPinned(!model.isPinned(message), message) }
            }
            if !inThread && model.canMarkUnread(message) {
                Button("Mark Unread") { Task { await model.markUnread(from: message) } }
            }
            Button("Add Reaction") { picking = true }
            Button("Forward") { forwarding = true }
            if message.editedAt != nil {
                Button("Show Edit History") { showingHistory = true }
            }
            if mine {
                Button("Edit") { model.beginEdit(message.id) }
            }
            if model.canDeleteForMe(message) || model.canDeleteForEveryone(message) {
                Button {
                    model.deletionTarget = message
                } label: {
                    Text(SharedWords.delete)
                }
            }
            ModerationMenuItems(message: message, model: model)
        }
    }
}

/// The words of a message being changed, in the same kind of box it was written in. Enter saves, Escape gives up.
private struct EditBox: View {
    let message: Message
    let model: AppModel
    let done: () -> Void
    @State private var state: ComposerState
    @State private var saving = false

    init(message: Message, model: AppModel, done: @escaping () -> Void) {
        self.message = message
        self.model = model
        self.done = done
        let state = ComposerState()
        state.text = message.content
        _state = State(initialValue: state)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            ComposerTextView(
                state: state, placeholder: "", candidates: { model.mentionCandidates }, onSend: save,
                onPeopleMissing: { Task { await model.refreshPeople() } }, onCancel: done, takesFocus: true
            )
            .padding(Spacing.space2)
            .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusMd))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusMd)
                    .strokeBorder(Brand.focusRing, lineWidth: Stroke.strokeHairline)
            }
            HStack(spacing: Spacing.space2) {
                HStack(spacing: Spacing.space1) {
                    KeycapPill("⎋")
                    Text(SharedWords.cancel)
                }
                HStack(spacing: Spacing.space1) {
                    KeycapPill("↩")
                    Text("Save")
                }
                Spacer()
                // The box answers Return and Escape itself; window-wide shortcuts here would fire from the palette too.
                Button(action: done) { Text(SharedWords.cancel) }
                    .purlayActionButton(.secondary, compact: true)
                Button("Save", action: save)
                    .purlayActionButton(.primary, compact: true)
                    .disabled(saving)
            }
            .font(.caption)
            .foregroundStyle(Brand.inkMuted)
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        Task {
            if await model.edit(message, to: state.text) { done() } else { saving = false }
        }
    }
}

private struct ActionBarButton: View {
    let systemImage: String
    var active = false
    var destructive = false
    var helpText: LocalizedStringResource
    var accessibilityText: LocalizedStringResource
    let action: () -> Void

    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(foreground)
                .frame(
                    width: Size.sizeIconLg + Spacing.space1,
                    height: Size.sizeIconLg + Spacing.space1
                )
                .background(
                    hovered ? (destructive ? Brand.dangerSubtle : Brand.navHover) : .clear,
                    in: .rect(cornerRadius: Radius.radiusMd)
                )
                .scaleEffect(hovered ? 1.07 : 1)
                .contentShape(.rect(cornerRadius: Radius.radiusMd))
        }
        .buttonStyle(.borderless)
        .onHover { hovered = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovered)
        .help(Text(helpText))
        .accessibilityLabel(Text(accessibilityText))
    }

    private var foreground: Color {
        if destructive && hovered { return Brand.dangerText }
        if active { return Brand.accentText }
        return Brand.ink
    }
}

private struct ActionBar<More: View>: View {
    let message: Message
    let model: AppModel
    let mine: Bool
    let canReply: Bool
    @Binding var picking: Bool
    let edit: () -> Void
    let delete: () -> Void
    /// Everything else the message offers: the same items as its context menu.
    @ViewBuilder let more: () -> More

    var body: some View {
        GlassEffectContainer(spacing: Spacing.space2) {
            HStack(spacing: Spacing.space3) {
                HStack(spacing: 2) {
                    ActionBarButton(
                        systemImage: "face.smiling",
                        helpText: "Add reaction",
                        accessibilityText: "Add reaction"
                    ) {
                        picking.toggle()
                    }
                    .popover(isPresented: $picking, arrowEdge: .bottom) {
                        ReactionEmojiPicker(
                            selected: Set(
                                message.reactions.filter { reaction in
                                    reaction.userIds.contains { $0 == model.me?.user.id }
                                }.map(\.emoji))
                        ) { emoji in
                            picking = false
                            Task { await model.toggleReaction(emoji, on: message) }
                        }
                    }
                    if canReply {
                        ActionBarButton(
                            systemImage: "bubble.left",
                            helpText: "Reply in thread",
                            accessibilityText: "Reply in thread"
                        ) {
                            Task { await model.openThread(message) }
                        }
                    }
                }
                .padding(Spacing.space1)
                .modifier(ControlSurface(radius: Radius.radiusXl, interactive: true))
                HStack(spacing: 2) {
                    ActionBarButton(
                        systemImage: model.isSaved(message) ? "bookmark.fill" : "bookmark",
                        active: model.isSaved(message),
                        helpText: model.isSaved(message) ? "Remove from Saved" : "Save",
                        accessibilityText: model.isSaved(message) ? "Remove from Saved" : "Save"
                    ) {
                        Task { await model.setSaved(!model.isSaved(message), message) }
                    }
                    ActionBarButton(
                        systemImage: model.isPinned(message) ? "pin.fill" : "pin",
                        active: model.isPinned(message),
                        helpText: model.isPinned(message) ? "Unpin from Channel" : "Pin to Channel",
                        accessibilityText: model.isPinned(message) ? "Unpin" : "Pin"
                    ) {
                        Task { await model.setPinned(!model.isPinned(message), message) }
                    }
                    if mine {
                        ActionBarButton(
                            systemImage: "pencil",
                            helpText: "Edit",
                            accessibilityText: "Edit",
                            action: edit
                        )
                    }
                    if model.canDeleteForMe(message) || model.canDeleteForEveryone(message) {
                        ActionBarButton(
                            systemImage: "trash",
                            destructive: true,
                            helpText: SharedWords.delete,
                            accessibilityText: SharedWords.delete,
                            action: delete
                        )
                    }
                    Menu(content: more) {
                        Image(systemName: "ellipsis")
                            .frame(width: Size.sizeIconLg + Spacing.space1, height: Size.sizeIconLg + Spacing.space1)
                            .contentShape(.rect(cornerRadius: Radius.radiusMd))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("More actions")
                    .accessibilityLabel("More actions")
                }
                .padding(Spacing.space1)
                .modifier(ControlSurface(radius: Radius.radiusXl, interactive: true))
            }
        }
        .buttonStyle(.borderless)
        .controlSize(.small)
        .foregroundStyle(Brand.ink)
    }
}

/// The reactions a message has: one chip for each emoji, with how many, lit when one of them is the person's own.
private struct ReactionRow: View {
    let message: Message
    let model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FlowLayout(spacing: Spacing.space1 + Stroke.strokeFocus) {
            ForEach(message.reactions, id: \.emoji) { reaction in
                let mine = reaction.userIds.contains { $0 == model.me?.user.id }
                ReactionPillButton(
                    emoji: reaction.emoji,
                    count: reaction.userIds.count,
                    mine: mine,
                    helpText: reactors(reaction.userIds)
                ) {
                    Task { await model.toggleReaction(reaction.emoji, on: message) }
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .padding(.top, Stroke.strokeFocus)
        .animation(
            reduceMotion ? nil : .spring(duration: Motion.durationOverlay.seconds * 2, bounce: 0.3),
            value: message.reactions)
    }

    /// Who reacted, by name where the app knows them.
    private func reactors(_ ids: [Uuid]) -> String {
        let names = ids.compactMap { id in model.workspacePeople.first { $0.id == id }?.displayName }
        guard !names.isEmpty else { return String(localized: "\(ids.count) people reacted") }
        let shown = names.prefix(8).formatted(.list(type: .and))
        return names.count > 8 ? String(localized: "\(shown) and \(names.count - 8) more") : shown
    }
}

private struct ReactionPillButton: View {
    let emoji: String
    let count: Int
    let mine: Bool
    let helpText: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space1) {
                Text(emoji)
                Text(count, format: .number)
                    .font(Typography.caption.font.monospacedDigit())
                    .contentTransition(.numericText(value: Double(count)))
                    .foregroundStyle(mine ? Brand.accentText : (hovering ? Brand.ink : Brand.inkMuted))
            }
            .padding(.horizontal, Spacing.space2_5)
            .padding(.vertical, Spacing.space0_75)
            .background(
                mine
                    ? (hovering ? Brand.navSelected : Brand.accentSoft)
                    : (hovering ? Brand.navHover : Brand.surface200.opacity(0.85)),
                in: Capsule()
            )
            .overlay {
                Capsule().strokeBorder(
                    mine
                        ? Brand.accent.opacity(hovering ? 0.7 : 0.45)
                        : (hovering ? Brand.borderDefault : Brand.borderSubtle),
                    lineWidth: Stroke.strokeHairline
                )
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .help(helpText)
        .accessibilityLabel(Text("\(emoji), \(count)"))
        .accessibilityAddTraits(mine ? .isSelected : [])
    }
}

/// Under a root that has replies: where its thread stands, and the way into it.
private struct ThreadAffordance: View {
    let message: Message
    let summary: ThreadSummary
    let model: AppModel
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var open: Bool { model.thread?.root == message.id }

    var body: some View {
        Button {
            Task { await model.openThread(message) }
        } label: {
            HStack(spacing: Spacing.space1 + Stroke.strokeFocus) {
                if let question = message.questionState { QuestionMarker(state: question) }
                if let resolvedBy = summary.resolvedBy, summary.resolvedAt != nil {
                    Label("Resolved by \(resolvedBy.displayName)", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Colors.successText.style)
                } else {
                    Label(SharedWords.stateOpen, systemImage: "circle")
                }
                Text("·")
                Text(SharedWords.replies(summary.replyCount))
                if let last = summary.lastReplyAt {
                    Text("·")
                    // "5 minutes ago", said again each minute: a clock ticking every second in every thread row is noise.
                    TimelineView(.everyMinute) { _ in
                        Text(last.date, format: .relative(presentation: .named))
                    }
                }
                Text(open ? "Thread open" : "Show thread")
                    .foregroundStyle(Brand.accentText)
                    .fontWeight(open ? .semibold : .medium)
            }
            .font(.callout)
            .foregroundStyle(hovering ? Brand.ink : Brand.inkMuted)
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space0_75)
            .background(
                open ? Brand.navSelected : (hovering ? Brand.navHover : .clear),
                in: Capsule()
            )
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .padding(.top, 2)
    }
}

private struct LinkKey: Hashable {
    let id: Uuid
    let content: String
}

private struct LinkBrowserTarget: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
}

/// The card under a message for its first link: shows server metadata when available (or clean host/URL metadata),
/// and lets the user open the page inside the app or in the external browser.
private struct LinkPreviewView: View {
    let model: AppModel
    let message: Message
    @State private var card: LinkPreviewCard?
    @State private var hovering = false
    @State private var inAppTarget: LinkBrowserTarget?
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let card {
                VStack(alignment: .leading, spacing: Spacing.space2_5) {
                    HStack(alignment: .top, spacing: Spacing.space3) {
                        VStack(alignment: .leading, spacing: Stroke.strokeFocus) {
                            Text(verbatim: card.host)
                                .typeStyle(Typography.caption)
                                .foregroundStyle(Brand.inkMuted)
                            Text(verbatim: card.title)
                                .typeStyle(Typography.body)
                                .fontWeight(.semibold)
                                .foregroundStyle(Brand.accentText)
                                .lineLimit(2)
                            if let summary = card.summary {
                                Text(verbatim: summary)
                                    .typeStyle(Typography.caption)
                                    .foregroundStyle(Brand.inkMuted)
                                    .lineLimit(3)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let image = card.imageURL {
                            AsyncImage(url: image) { phase in
                                if let picture = phase.image {
                                    picture.resizable().scaledToFill()
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .accessibilityHidden(true)
                        }
                    }
                    .contentShape(.rect)
                    .onTapGesture {
                        inAppTarget = LinkBrowserTarget(url: card.url, title: card.title)
                    }
                    .accessibilityAddTraits(.isButton)

                    HStack(spacing: Spacing.space2) {
                        Button {
                            inAppTarget = LinkBrowserTarget(url: card.url, title: card.title)
                        } label: {
                            Label {
                                Text(SharedWords.openInApp)
                            } icon: {
                                Image(systemName: "macwindow")
                            }
                        }
                        .purlayActionButton(.secondary, compact: true, shape: .capsule)

                        Button {
                            openURL(card.url)
                        } label: {
                            Label("Open in Browser", systemImage: "safari")
                        }
                        .purlayActionButton(.ghost, compact: true, shape: .capsule)
                    }
                }
                .padding(Spacing.space3)
                .frame(maxWidth: 460, alignment: .leading)
                .background(
                    hovering ? Brand.navHover : Brand.surface050,
                    in: RoundedRectangle(cornerRadius: Radius.radiusMd)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .strokeBorder(
                            hovering ? Brand.borderDefault : Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                }
                .onHover { hovering = $0 }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
                .help(card.url.absoluteString)
                .accessibilityLabel("Link preview: \(card.title), \(card.host)")
            }
        }
        .sheet(item: $inAppTarget) { target in
            PurlayInAppBrowserSheet(
                url: target.url,
                title: target.title,
                openInBrowserLabel: Text("Open in Browser"),
                closeLabel: Text(SharedWords.close),
                onOpenInBrowser: { openURL(target.url) },
                onClose: { inAppTarget = nil }
            )
        }
        .task(id: LinkKey(id: message.id, content: message.content)) {
            if let serverCard = await model.linkPreview(for: message) {
                card = serverCard
            } else if let url = LinkCandidates.urls(in: message.content).first {
                let host = url.host(percentEncoded: false) ?? url.absoluteString
                card = LinkPreviewCard(url: url, title: host, summary: url.absoluteString, imageURL: nil)
            } else {
                card = nil
            }
        }
    }
}
#endif
