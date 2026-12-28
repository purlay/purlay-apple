import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct MessageHistoryRow: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let message: Message
    let model: AppModel
    let words: ChatStrings
    var continuation = false
    var inThread = false
    var onOpenThread: ((Message) -> Void)?
    var onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)?

    @State private var reactionTrigger = false
    @State private var showingEmojiPicker = false
    @State private var showingEditor = false
    @State private var showingVersions = false
    @State private var showingForward = false
    @State private var showingPersonCard = false
    @State private var reminderError: LocalizedStringResource?
    @State private var reporting: ReportTarget?
    @State private var blocking: User?

    private static let quickReactions = ["👍", "🚀", "👀", "🎉", "❤️"]

    /// Whether this message's body can be displayed to the current viewer (`FeatureChatTests` contract).
    static func canShowBody(_ message: Message) -> Bool {
        !message.isFromBlockedPerson && message.deletedAt == nil && message.historyHidden != true
            && message.hiddenForMe != true
    }

    private var visibleBody: Bool { Self.canShowBody(message) }
    private var senderName: String {
        if let webhook = message.webhookName { return webhook }
        if let name = message.sender?.displayName, !name.isEmpty { return name }
        return String(localized: words.unknownSender)
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space3) {
            if continuation {
                Color.clear
                    .frame(width: Size.sizeAvatarLg - 2, height: 1)
                    .accessibilityHidden(true)
            } else if let sender = message.sender {
                let avatarSide = Size.sizeAvatarLg - 2
                let touchExpansion = max(0, (Size.sizeTouch - avatarSide) / 2)
                Button {
                    showingPersonCard = true
                } label: {
                    AvatarView(
                        name: senderName,
                        seed: sender.id.value,
                        size: avatarSide,
                        presence: model.chat.presence[sender.id]
                    )
                    .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
                .padding(-touchExpansion)
                .accessibilityLabel(Text(verbatim: senderName))
            } else {
                AvatarView(
                    name: senderName,
                    seed: message.id.value,
                    size: Size.sizeAvatarLg - 2,
                    presence: nil)
            }

            VStack(alignment: .leading, spacing: Spacing.space1) {
                if !continuation {
                    header
                }

                if visibleBody {
                    if !message.content.isEmpty {
                        MarkdownMessageView(text: message.content, words: words)
                        let refs = WorkItemReferenceParser.references(in: message.content)
                        if !refs.isEmpty {
                            workItemReferencesBar(refs)
                        }
                        if message.content.contains("https://") {
                            LinkPreviewCardView(message: message, model: model, words: words)
                        }
                    }
                    if !message.attachments.isEmpty {
                        attachmentsView
                    }
                    if let event = message.githubEvent {
                        gitHubEventView(event)
                    }
                } else if message.isFromBlockedPerson {
                    blockedNote
                } else {
                    Text(words.messageUnavailable)
                        .font(.body)
                        .italic()
                        .foregroundStyle(Brand.subtleInk(contrast))
                }

                if visibleBody && !message.reactions.isEmpty {
                    reactionsBar
                }

                if !inThread && message.parentId == nil, let summary = message.thread,
                    summary.replyCount > 0 || message.questionState != nil
                {
                    threadPill(summary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, continuation ? 2 : Spacing.space2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.message.\(message.id.value)")
        .contextMenu {
            if visibleBody {
                if !inThread && message.parentId == nil, let onOpenThread {
                    Button {
                        onOpenThread(message)
                    } label: {
                        Label {
                            Text(words.openThread)
                        } icon: {
                            Image(systemName: "bubble.left")
                        }
                    }
                }

                ControlGroup {
                    ForEach(Self.quickReactions, id: \.self) { emoji in
                        Button {
                            reactionTrigger.toggle()
                            Task { await model.toggleReaction(emoji, on: message) }
                        } label: {
                            Text(verbatim: emoji)
                        }
                    }
                }
                .controlGroupStyle(.palette)
                // A palette stays open for a second choice by default; a reaction is one choice, and the menu closes on it.
                .menuActionDismissBehavior(.enabled)

                Button {
                    showingEmojiPicker = true
                } label: {
                    Label {
                        Text(words.moreReactions)
                    } icon: {
                        Image(systemName: "face.smiling")
                    }
                }

                Divider()

                if message.sender?.id == model.me?.user.id {
                    Button {
                        showingEditor = true
                    } label: {
                        Label {
                            Text(words.editMessage)
                        } icon: {
                            Image(systemName: "pencil")
                        }
                    }
                }

                if message.editedAt != nil {
                    Button {
                        showingVersions = true
                    } label: {
                        Label {
                            Text(words.editHistory)
                        } icon: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                    }
                }

                Button {
                    showingForward = true
                } label: {
                    Label {
                        Text(words.forwardMessage)
                    } icon: {
                        Image(systemName: "arrowshape.turn.up.right")
                    }
                }

                if let permalink = model.webURL(.message(message.id, in: message.channelId)) {
                    ShareLink(item: permalink) {
                        Label {
                            Text(words.shareMessage)
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                } else if !message.content.isEmpty {
                    ShareLink(item: message.content) {
                        Label {
                            Text(words.shareMessage)
                        } icon: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }

                if model.supportsReminders {
                    Menu {
                        Button {
                            scheduleReminder(at: Date().addingTimeInterval(15 * 60))
                        } label: {
                            Text(words.remind15Min)
                        }
                        Button {
                            scheduleReminder(at: Date().addingTimeInterval(3_600))
                        } label: {
                            Text(words.remind1Hour)
                        }
                        Button {
                            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
                            let target =
                                Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow)
                                ?? tomorrow
                            scheduleReminder(at: target)
                        } label: {
                            Text(words.remindTomorrow)
                        }
                    } label: {
                        Label {
                            Text(words.remindMe)
                        } icon: {
                            Image(systemName: "bell.badge")
                        }
                    }
                }

                Divider()

                Button {
                    let saved = model.isSaved(message)
                    Task { await model.setSaved(!saved, message) }
                } label: {
                    let saved = model.isSaved(message)
                    Label {
                        Text(saved ? words.unsaveMessage : words.saveMessage)
                    } icon: {
                        Image(systemName: saved ? "bookmark.slash" : "bookmark")
                    }
                }

                Button {
                    let pinned = model.isPinned(message)
                    Task { await model.setPinned(!pinned, message) }
                } label: {
                    let pinned = model.isPinned(message)
                    Label {
                        Text(pinned ? words.unpinMessage : words.pinMessage)
                    } icon: {
                        Image(systemName: pinned ? "pin.slash" : "pin")
                    }
                }

                Button {
                    copyText(message.content)
                } label: {
                    Label {
                        Text(words.copyMessage)
                    } icon: {
                        Image(systemName: "doc.on.doc")
                    }
                }

                if model.canMarkUnread(message) {
                    Button {
                        Task { _ = await model.markUnread(from: message) }
                    } label: {
                        Label {
                            Text(words.markUnread)
                        } icon: {
                            Image(systemName: "envelope.badge")
                        }
                    }
                }

                if model.canDeleteForMe(message) || model.canDeleteForEveryone(message) {
                    Divider()
                }

                if model.canDeleteForMe(message) {
                    Button(role: .destructive) {
                        Task { _ = await model.deleteForMe(message) }
                    } label: {
                        Label {
                            Text(words.hideForMe)
                        } icon: {
                            Image(systemName: "eye.slash")
                        }
                    }
                }

                if model.canDeleteForEveryone(message) {
                    Button(role: .destructive) {
                        Task { await model.delete(message) }
                    } label: {
                        Label {
                            Text(words.deleteMessage)
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }

                moderationItems
            }
        }
        .sheet(item: $reporting) { target in
            ReportSheet(model: model, target: target)
        }
        .blockQuestion(model: model, person: $blocking)
        .sheet(isPresented: $showingEmojiPicker) {
            let mine = Set(
                message.reactions.filter { reaction in
                    model.me.map { reaction.userIds.contains($0.user.id) } ?? false
                }.map(\.emoji)
            )
            EmojiReactionPickerSheet(selected: mine, words: words) { emoji in
                reactionTrigger.toggle()
                Task { await model.toggleReaction(emoji, on: message) }
            }
        }
        .sheet(isPresented: $showingEditor) {
            EditMessageSheet(model: model, message: message, words: words)
        }
        .sheet(isPresented: $showingVersions) {
            MessageVersionsSheet(model: model, message: message, words: words)
        }
        .sheet(isPresented: $showingForward) {
            ForwardMessageSheet(model: model, message: message, words: words)
        }
        .sheet(isPresented: $showingPersonCard) {
            if let sender = message.sender {
                PersonCardSheet(model: model, user: sender, words: words)
            }
        }
        .alert(
            Text(words.remindMe),
            isPresented: Binding(
                get: { reminderError != nil },
                set: { if !$0 { reminderError = nil } }
            )
        ) {
            Button(role: .cancel) {
                reminderError = nil
            } label: {
                Text(words.dismiss)
            }
        } message: {
            if let reminderError {
                Text(reminderError)
            }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .light), trigger: reactionTrigger)
        #else
        .sensoryFeedback(.selection, trigger: reactionTrigger)
        #endif
    }

    /// What somebody else wrote can be told to those who decide, and its author blocked.
    @ViewBuilder
    private var moderationItems: some View {
        let author = model.blockable(message)
        if model.canReport(message) || author != nil {
            Divider()
        }
        if model.canReport(message) {
            Button {
                reporting = .message(message)
            } label: {
                Label {
                    Text(SharedWords.reportMenu)
                } icon: {
                    Image(systemName: "flag")
                }
            }
            .accessibilityIdentifier("chat.message.report")
        }
        if let author {
            Button(role: .destructive) {
                blocking = author
            } label: {
                Label {
                    Text(SharedWords.blockPerson(author.displayName))
                } icon: {
                    Image(systemName: "hand.raised")
                }
            }
            .accessibilityIdentifier("chat.message.block")
        }
    }

    /// In the place of the words of somebody the person blocks, with the way to see them again: the server keeps the words back
    /// while the block stands, so there is nothing here to unfold.
    private var blockedNote: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.space3) {
                blockedWords.lineLimit(1)
                unblockButton
            }
            VStack(alignment: .leading, spacing: 0) {
                blockedWords
                unblockButton
            }
        }
    }

    private var blockedWords: some View {
        Text(SharedWords.blockedMessage)
            .font(.body)
            .italic()
            .foregroundStyle(Brand.subtleInk(contrast))
    }

    @ViewBuilder
    private var unblockButton: some View {
        if let sender = message.sender {
            UnblockButton(model: model, user: sender)
        }
    }

    /// Who and when: on one line while the name fits beside the time, and the name above where it does not (a long name,
    /// the accessibility text sizes), so the name is not cut for the time's sake.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                headerName
                headerMarks
            }
            VStack(alignment: .leading, spacing: 2) {
                headerName
                HStack(alignment: .firstTextBaseline, spacing: Spacing.space2) {
                    headerMarks
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func scheduleReminder(at date: Date) {
        Task {
            do {
                try await model.setReminder(for: message, at: date)
            } catch {
                reminderError = EngineWords.timing(error)
            }
        }
    }

    @ViewBuilder
    private var headerName: some View {
        if message.sender != nil {
            Button {
                showingPersonCard = true
            } label: {
                Text(verbatim: senderName)
                    .font(.headline)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .purlayPointerHover()
        } else {
            Text(verbatim: senderName)
                .font(.headline)
                .foregroundStyle(Brand.ink)
                .lineLimit(1)
        }
    }

    private func workItemReferencesBar(_ refs: [WorkItemReferenceHit]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space2) {
                ForEach(refs, id: \.self) { hit in
                    Button {
                        onOpenWorkItemReference?(hit.target)
                    } label: {
                        HStack(spacing: Spacing.space1) {
                            Image(systemName: "ticket")
                                .font(.caption2.weight(.semibold))
                            Text(verbatim: hit.display)
                                .font(.caption.weight(.semibold).monospaced())
                                .lineLimit(1)
                        }
                        .foregroundStyle(Brand.accentText)
                        .padding(.horizontal, Spacing.space2_5)
                        .padding(.vertical, 5)
                        .background(Brand.accentSubtle, in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(Brand.accentText.opacity(0.28), lineWidth: Stroke.strokeHairline)
                        }
                        .frame(minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                }
            }
        }
        .scrollClipDisabled()
        .padding(.top, 2)
    }

    @ViewBuilder
    private var headerMarks: some View {
        if message.webhookName != nil {
            Text(verbatim: "webhook")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Brand.subtleInk(contrast))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Brand.surface200, in: Capsule())
        }

        Text(message.createdAt.date, format: .dateTime.hour().minute())
            .font(.caption.monospacedDigit())
            .foregroundStyle(Brand.subtleInk(contrast))
            .lineLimit(1)
            .fixedSize()

        if message.editedAt != nil && visibleBody {
            Text(words.edited)
                .font(.caption)
                .foregroundStyle(Brand.subtleInk(contrast))
                .lineLimit(1)
        }

        if model.isPinned(message) {
            Image(systemName: "pin.fill")
                .font(.caption2)
                .foregroundStyle(Brand.warningText)
        }

        if model.isSaved(message) {
            Image(systemName: "bookmark.fill")
                .font(.caption2)
                .foregroundStyle(Brand.accentText)
        }
    }

    private var attachmentsView: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            ForEach(message.attachments, id: \.id) { attachment in
                AttachmentCardView(attachment: attachment, model: model, words: words)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func gitHubEventView(_ event: GitHubEvent) -> some View {
        switch event {
        case .pullRequest(let pr):
            gitHubCard(
                icon: "arrow.triangle.pull",
                subtitle: "\(pr.repository) · @\(pr.actor)",
                title: "#\(pr.number) · \(pr.title)",
                badge: gitHubState(pr.action),
                badgeAccent: true)
        case .issues(let issue):
            gitHubCard(
                icon: "exclamationmark.circle",
                subtitle: "\(issue.repository) · @\(issue.actor)",
                title: "#\(issue.number) · \(issue.title)",
                badge: gitHubState(issue.action),
                badgeAccent: false)
        case .push(let push):
            gitHubCard(
                icon: "arrow.triangle.branch",
                subtitle: "\(push.repository) · @\(push.actor)",
                title: "\(push.ref.name) · \(String(localized: words.gitHub.commits(push.commitCount)))",
                badge: gitHubState(push.change),
                badgeAccent: false)
        case .release(let release):
            gitHubCard(
                icon: "tag",
                subtitle: "\(release.repository) · @\(release.actor)",
                title: release.name.isEmpty ? release.tag : "\(release.tag) · \(release.name)",
                badge: release.prerelease ? String(localized: words.prereleaseBadge) : nil,
                badgeAccent: false)
        case .unknown(let tag, _):
            gitHubCard(
                icon: "chevron.left.forwardslash.chevron.right", subtitle: "GitHub", title: tag, badge: nil,
                badgeAccent: false)
        }
    }

    /// A state this build knows is said in the person's language; one it does not is shown as the server sent it.
    private func gitHubState(_ action: GitHubEvent.PullRequest.Action) -> String {
        switch action {
        case .opened: String(localized: words.gitHub.opened)
        case .closed: String(localized: words.gitHub.closed)
        case .merged: String(localized: words.gitHub.merged)
        case .reopened: String(localized: words.gitHub.reopened)
        case .readyForReview: String(localized: words.gitHub.readyForReview)
        case .unknown(let raw): raw
        }
    }

    private func gitHubState(_ action: GitHubEvent.Issues.Action) -> String {
        switch action {
        case .opened: String(localized: words.gitHub.opened)
        case .closed: String(localized: words.gitHub.closed)
        case .reopened: String(localized: words.gitHub.reopened)
        case .unknown(let raw): raw
        }
    }

    private func gitHubState(_ change: GitHubEvent.Push.Change) -> String {
        switch change {
        case .pushed: String(localized: words.gitHub.pushed)
        case .created: String(localized: words.gitHub.created)
        case .deleted: String(localized: words.gitHub.deleted)
        case .forced: String(localized: words.gitHub.forcePushed)
        case .unknown(let raw): raw
        }
    }

    private func gitHubCard(icon: String, subtitle: String, title: String, badge: String?, badgeAccent: Bool)
        -> some View
    {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Spacing.space2) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Brand.accentText)
                Text(verbatim: subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Brand.subtleInk(contrast))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let badge {
                    Text(verbatim: badge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(badgeAccent ? Brand.accentText : Brand.quietInk(contrast))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(badgeAccent ? Brand.accentSubtle : Brand.surface200, in: Capsule())
                        // A one-word state is never broken over two lines; the repository beside it gives way.
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            Text(verbatim: title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Brand.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
    }

    private var reactionsBar: some View {
        let meID = model.me?.user.id
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space1) {
                ForEach(message.reactions, id: \.emoji) { reaction in
                    let mine = meID.map { reaction.userIds.contains($0) } ?? false
                    Button {
                        reactionTrigger.toggle()
                        Task { await model.toggleReaction(reaction.emoji, on: message) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(verbatim: reaction.emoji)
                            Text(reaction.userIds.count, format: .number)
                                .font(.caption.weight(.medium).monospacedDigit())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .frame(minHeight: 30)
                        .foregroundStyle(mine ? Brand.accentText : Brand.ink)
                        .background(mine ? Brand.accentSubtle : Brand.surface200, in: Capsule())
                        .overlay {
                            if mine {
                                Capsule().strokeBorder(
                                    contrast == .increased ? Brand.borderStrong : Brand.accentText.opacity(0.4),
                                    lineWidth: Stroke.strokeHairline
                                )
                            } else if contrast == .increased {
                                Capsule().strokeBorder(Brand.borderStrong, lineWidth: Stroke.strokeHairline)
                            }
                        }
                        .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                    // The outline says it to the eye; this says it to VoiceOver.
                    .accessibilityAddTraits(mine ? .isSelected : [])
                }

                Button {
                    showingEmojiPicker = true
                } label: {
                    Image(systemName: "face.smiling")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.subtleInk(contrast))
                        .padding(.horizontal, 8)
                        .frame(minHeight: 30)
                        .background(Brand.surface200, in: Capsule())
                        .overlay {
                            if contrast == .increased {
                                Capsule().strokeBorder(Brand.borderStrong, lineWidth: Stroke.strokeHairline)
                            }
                        }
                        .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
                .accessibilityLabel(Text(words.addReaction))
            }
        }
        .scrollClipDisabled()
        .purlayAnimation(.snappy, value: message.reactions)
        .padding(.vertical, -Spacing.space1)
    }

    private func threadPill(_ summary: ThreadSummary) -> some View {
        let isResolved = summary.resolvedAt != nil
        return Button {
            onOpenThread?(message)
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.space2) {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .font(.caption)
                        .foregroundStyle(Brand.accentText)
                    Text(words.replies(summary.replyCount))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Brand.accentText)
                    statusBadge(resolved: isResolved)
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: Spacing.space1) {
                        Image(systemName: "bubble.left.and.text.bubble.right")
                            .font(.caption)
                            .foregroundStyle(Brand.accentText)
                        Text(words.replies(summary.replyCount))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Brand.accentText)
                    }
                    statusBadge(resolved: isResolved)
                }
            }
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, 6)
            .frame(minHeight: 34)
            .background(Brand.accentSubtle, in: RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous))
            .frame(minHeight: Size.sizeTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .padding(.top, -Spacing.space0_5)
    }

    private func statusBadge(resolved: Bool) -> some View {
        Label {
            Text(resolved ? words.resolvedBadge : words.openBadge)
        } icon: {
            Image(systemName: resolved ? "checkmark.circle.fill" : "questionmark.circle.fill")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(resolved ? Brand.successText : Brand.warningText)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(resolved ? Brand.successSubtle : Brand.warningSubtle, in: Capsule())
    }

    private func copyText(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #endif
    }
}
