import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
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

    @State private var reactionTrigger = false

    private static let quickReactions = ["👍", "🚀", "👀", "🎉", "❤️"]

    /// Whether this message's body can be displayed to the current viewer (`FeatureChatTests` contract).
    static func canShowBody(_ message: Message) -> Bool {
        message.deletedAt == nil && message.historyHidden != true && message.hiddenForMe != true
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
            } else {
                AvatarView(
                    name: senderName,
                    seed: message.sender?.id.value ?? message.id.value,
                    size: Size.sizeAvatarLg - 2,
                    presence: message.sender.flatMap { model.chat.presence[$0.id] })
            }

            VStack(alignment: .leading, spacing: Spacing.space1) {
                if !continuation {
                    header
                }

                if visibleBody {
                    if !message.content.isEmpty {
                        MarkdownMessageView(text: message.content, words: words)
                        if message.content.contains("https://") {
                            LinkPreviewCardView(message: message, model: model)
                        }
                    }
                    if !message.attachments.isEmpty {
                        attachmentsView
                    }
                    if let event = message.githubEvent {
                        gitHubEventView(event)
                    }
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

                if model.canDeleteForEveryone(message) {
                    Divider()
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
            }
        }
        .sensoryFeedback(.selection, trigger: reactionTrigger)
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
        .accessibilityElement(children: .combine)
    }

    private var headerName: some View {
        Text(verbatim: senderName)
            .font(.headline)
            .foregroundStyle(Brand.ink)
            .lineLimit(1)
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
        .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusXl))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusXl)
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
                                Capsule().strokeBorder(Brand.accentText.opacity(0.4), lineWidth: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    // The outline says it to the eye; this says it to VoiceOver.
                    .accessibilityAddTraits(mine ? .isSelected : [])
                }
            }
        }
        .padding(.top, 2)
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
            .background(Brand.accentSubtle, in: RoundedRectangle(cornerRadius: Radius.radiusLg))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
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
