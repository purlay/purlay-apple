import PurlayContract
import PurlayKit
import PurlayModuleAPI
import SwiftUI

/// The workspace's joined channels and their native message feeds.
@MainActor
public struct ChatFeature: FeatureModule {
    public let id: ModuleID = .chat
    public let title: LocalizedStringResource
    public let systemImage = "bubble.left.and.bubble.right"

    private let scope: ChatScope
    private let words: ChatStrings
    private let onOpenChannel: (@MainActor (Uuid) -> Void)?
    private let onNewWorkspace: (@MainActor () -> Void)?

    public init(
        model: AppModel, workspace: Uuid, title: LocalizedStringResource, words: ChatStrings,
        onOpenChannel: (@MainActor (Uuid) -> Void)? = nil,
        onNewWorkspace: (@MainActor () -> Void)? = nil
    ) {
        self.scope = ChatScope(model: model, workspace: workspace)
        self.title = title
        self.words = words
        self.onOpenChannel = onOpenChannel
        self.onNewWorkspace = onNewWorkspace
    }

    public static func isAvailable(model: AppModel, workspace: Uuid) -> Bool {
        ChatScope(model: model, workspace: workspace).allowed
    }

    public func makeRoot() -> AnyView {
        AnyView(
            ChannelListView(
                scope: scope, words: words, onOpenChannel: onOpenChannel,
                onNewWorkspace: onNewWorkspace))
    }

    /// The workspace's channels as the sidebar groups them (starred, channels, conversations and the person's own groups),
    /// for an iPad's sidebar, which lists them beside Inbox and the other pages.
    public var channelSections: [ChannelSection] {
        scope.sections.map { section in
            ChannelSection(
                id: section.id, title: Self.title(of: section.kind, words: words), channels: section.channels)
        }
    }

    /// The count a channel's row carries: its mentions, else what is unread, and nothing in Deep Work but mentions.
    public func badge(for channel: Channel) -> Int {
        channel.mentionBadge(deepWork: scope.model.deepWorkEnds != nil) ?? (channel.state?.unreadCount ?? 0)
    }

    /// Message, channel, joining one and a workspace, as a button for a bar.
    public func makeComposeMenu() -> AnyView {
        AnyView(
            ComposeMenu(
                scope: scope, words: words, look: .toolbar, onOpenChannel: onOpenChannel, onNewWorkspace: onNewWorkspace
            ))
    }

    /// A section's name as the person reads it: the app's words for its own groups, a group's name as it was given.
    private static func title(of kind: SidebarSection.Kind, words: ChatStrings) -> String {
        switch kind {
        case .starred: String(localized: words.starred)
        case .channels: String(localized: words.channels)
        case .conversations: String(localized: words.conversations)
        case .custom(_, let name): name
        }
    }

    /// One channel's feed, for a navigation container outside the channel list: a message opened from the inbox, a search,
    /// the open topics or the saved ones is shown where it was opened from. In the detail column beside the list it opens
    /// at the newest, as a channel chosen from the list does.
    public func makeChannel(_ channel: Uuid, opensAtFound: Bool = true) -> AnyView {
        AnyView(
            ChannelFeedView(scope: scope, channelID: channel, words: words, opensAtFound: opensAtFound)
                .id(channel))
    }
}

/// A group of the sidebar's channels, under its name.
public struct ChannelSection: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let channels: [Channel]
}

/// All the routes in this feature take the workspace scope from the shell. A cached channel never supplies authority.
@MainActor
struct ChatScope {
    let model: AppModel
    let workspace: Uuid

    var allowed: Bool {
        guard model.phase == .ready, model.workspace?.id == workspace, let me = model.me,
            !me.mustEnrolTwoFactor, me.memberships.contains(where: { $0.workspace.id == workspace })
        else { return false }
        return model.chatAvailable
    }

    struct Section: Identifiable {
        let id: String
        let kind: SidebarSection.Kind
        let channels: [Channel]
    }

    var sections: [Section] {
        guard allowed else { return [] }
        return model.sidebar.compactMap { section in
            let channels = section.channels.filter { $0.workspaceId == workspace && $0.state != nil }
            return channels.isEmpty ? nil : Section(id: section.id, kind: section.kind, channels: channels)
        }
    }

    func canPost(in id: Uuid) -> Bool {
        channel(id) != nil && model.selectedChannel == id && model.canPostRoot(in: id)
    }

    func channel(_ id: Uuid) -> Channel? {
        guard allowed, let channel = model.chat.channels[id], channel.workspaceId == workspace,
            channel.state != nil
        else { return nil }
        return channel
    }
}

public struct ChatStrings: Sendable {
    let starred: LocalizedStringResource
    let channels: LocalizedStringResource
    let conversations: LocalizedStringResource
    let noChannels: LocalizedStringResource
    let channelUnavailable: LocalizedStringResource
    let noMessages: LocalizedStringResource
    let loadingMessages: LocalizedStringResource
    let messagesFailed: LocalizedStringResource
    let loadEarlier: LocalizedStringResource
    let loadingEarlier: LocalizedStringResource
    let earlierFailed: LocalizedStringResource
    let newerFailed: LocalizedStringResource
    let jumpToLatest: LocalizedStringResource
    let tryAgain: LocalizedStringResource
    let unknownSender: LocalizedStringResource
    let messageUnavailable: LocalizedStringResource
    let writeMessage: LocalizedStringResource
    let sendMessage: LocalizedStringResource
    let messageTooLong: LocalizedStringResource
    let channelReadOnly: LocalizedStringResource
    let sendingMessage: LocalizedStringResource
    let sentMessage: LocalizedStringResource
    let messageSendFailed: LocalizedStringResource
    let retryMessage: LocalizedStringResource
    let unread: @Sendable (Int) -> LocalizedStringResource

    // Rich UI labels
    let edited: LocalizedStringResource
    let replies: @Sendable (Int) -> LocalizedStringResource
    let muted: LocalizedStringResource
    let star: LocalizedStringResource
    let unstar: LocalizedStringResource
    let openThread: LocalizedStringResource
    let threadTitle: LocalizedStringResource
    let markResolved: LocalizedStringResource
    let reopenThread: LocalizedStringResource
    let resolvedBadge: LocalizedStringResource
    let openBadge: LocalizedStringResource
    let copyCode: LocalizedStringResource
    let copiedCode: LocalizedStringResource
    let showFullCode: LocalizedStringResource
    let collapseCode: LocalizedStringResource
    let saveMessage: LocalizedStringResource
    let unsaveMessage: LocalizedStringResource
    let pinMessage: LocalizedStringResource
    let unpinMessage: LocalizedStringResource
    let copyMessage: LocalizedStringResource
    let deleteMessage: LocalizedStringResource
    let pinsTitle: LocalizedStringResource
    let noPins: LocalizedStringResource
    let newMessages: LocalizedStringResource
    let today: LocalizedStringResource
    let yesterday: LocalizedStringResource
    let deepWorkBanner: @Sendable (Int) -> LocalizedStringResource
    let writeReply: LocalizedStringResource
    let sendReply: LocalizedStringResource
    let loadingThread: LocalizedStringResource
    let threadFailed: LocalizedStringResource
    let noRepliesYet: LocalizedStringResource
    let activeIncident: LocalizedStringResource
    let incidentInvestigating: LocalizedStringResource
    let incidentMitigating: LocalizedStringResource
    let dismiss: LocalizedStringResource
    let typingSingle: @Sendable (String) -> LocalizedStringResource
    let typingMultiple: LocalizedStringResource
    let channelDetails: LocalizedStringResource
    let channelTopic: LocalizedStringResource
    let channelNotifications: LocalizedStringResource
    let notifyAllMessages: LocalizedStringResource
    let notifyMentionsOnly: LocalizedStringResource
    let muteNotifications: LocalizedStringResource
    let channelMembers: LocalizedStringResource
    let noMembersYet: LocalizedStringResource
    let sharedFiles: LocalizedStringResource
    let noSharedFiles: LocalizedStringResource
    let attachPhoto: LocalizedStringResource
    let removeAttachment: LocalizedStringResource
    let retryUpload: LocalizedStringResource
    let prereleaseBadge: LocalizedStringResource
    let gitHub: GitHubWords

    // Create & discovery flows
    let createNew: LocalizedStringResource
    let newMessage: LocalizedStringResource
    let newChannel: LocalizedStringResource
    let createChannel: LocalizedStringResource
    let browseChannels: LocalizedStringResource
    let newWorkspace: LocalizedStringResource
    let channelName: LocalizedStringResource
    let privateChannel: LocalizedStringResource
    let privateChannelHint: LocalizedStringResource
    let channelNameTaken: LocalizedStringResource
    let channelNameLookalike: @Sendable (String) -> LocalizedStringResource
    let channelNameInvalid: LocalizedStringResource
    let channelCreateFailed: LocalizedStringResource
    let searchPeople: LocalizedStringResource
    let startChat: LocalizedStringResource
    let noPublicChannels: LocalizedStringResource
    let joinChannel: LocalizedStringResource
    let create: LocalizedStringResource
    let turnOff: LocalizedStringResource
    let cancel: LocalizedStringResource
    let jumpToPlaceholder: LocalizedStringResource
    let noMatchingChannels: LocalizedStringResource
    let filterAll: LocalizedStringResource
    let filterUnread: LocalizedStringResource
    let filterMentions: LocalizedStringResource
    let filterDirect: LocalizedStringResource
    let collapsed: LocalizedStringResource
    let expanded: LocalizedStringResource

    public init(
        starred: LocalizedStringResource, channels: LocalizedStringResource, conversations: LocalizedStringResource,
        noChannels: LocalizedStringResource, channelUnavailable: LocalizedStringResource,
        noMessages: LocalizedStringResource, loadingMessages: LocalizedStringResource,
        messagesFailed: LocalizedStringResource,
        loadEarlier: LocalizedStringResource, loadingEarlier: LocalizedStringResource,
        earlierFailed: LocalizedStringResource, newerFailed: LocalizedStringResource,
        jumpToLatest: LocalizedStringResource, tryAgain: LocalizedStringResource,
        unknownSender: LocalizedStringResource,
        messageUnavailable: LocalizedStringResource,
        writeMessage: LocalizedStringResource, sendMessage: LocalizedStringResource,
        messageTooLong: LocalizedStringResource, channelReadOnly: LocalizedStringResource,
        sendingMessage: LocalizedStringResource, sentMessage: LocalizedStringResource,
        messageSendFailed: LocalizedStringResource, retryMessage: LocalizedStringResource,
        unread: @escaping @Sendable (Int) -> LocalizedStringResource,
        edited: LocalizedStringResource,
        replies: @escaping @Sendable (Int) -> LocalizedStringResource,
        muted: LocalizedStringResource,
        star: LocalizedStringResource,
        unstar: LocalizedStringResource,
        openThread: LocalizedStringResource,
        threadTitle: LocalizedStringResource,
        markResolved: LocalizedStringResource,
        reopenThread: LocalizedStringResource,
        resolvedBadge: LocalizedStringResource,
        openBadge: LocalizedStringResource,
        copyCode: LocalizedStringResource,
        copiedCode: LocalizedStringResource,
        showFullCode: LocalizedStringResource,
        collapseCode: LocalizedStringResource,
        saveMessage: LocalizedStringResource,
        unsaveMessage: LocalizedStringResource,
        pinMessage: LocalizedStringResource,
        unpinMessage: LocalizedStringResource,
        copyMessage: LocalizedStringResource,
        deleteMessage: LocalizedStringResource,
        pinsTitle: LocalizedStringResource,
        noPins: LocalizedStringResource,
        newMessages: LocalizedStringResource,
        today: LocalizedStringResource,
        yesterday: LocalizedStringResource,
        deepWorkBanner: @escaping @Sendable (Int) -> LocalizedStringResource,
        writeReply: LocalizedStringResource,
        sendReply: LocalizedStringResource,
        loadingThread: LocalizedStringResource,
        threadFailed: LocalizedStringResource,
        noRepliesYet: LocalizedStringResource,
        activeIncident: LocalizedStringResource,
        incidentInvestigating: LocalizedStringResource,
        incidentMitigating: LocalizedStringResource,
        dismiss: LocalizedStringResource,
        typingSingle: @escaping @Sendable (String) -> LocalizedStringResource,
        typingMultiple: LocalizedStringResource,
        channelDetails: LocalizedStringResource,
        channelTopic: LocalizedStringResource,
        channelNotifications: LocalizedStringResource,
        notifyAllMessages: LocalizedStringResource,
        notifyMentionsOnly: LocalizedStringResource,
        muteNotifications: LocalizedStringResource,
        channelMembers: LocalizedStringResource,
        noMembersYet: LocalizedStringResource,
        sharedFiles: LocalizedStringResource,
        noSharedFiles: LocalizedStringResource,
        attachPhoto: LocalizedStringResource,
        removeAttachment: LocalizedStringResource,
        retryUpload: LocalizedStringResource,
        prereleaseBadge: LocalizedStringResource,
        gitHub: GitHubWords,
        createNew: LocalizedStringResource,
        newMessage: LocalizedStringResource,
        newChannel: LocalizedStringResource,
        createChannel: LocalizedStringResource,
        browseChannels: LocalizedStringResource,
        newWorkspace: LocalizedStringResource,
        channelName: LocalizedStringResource,
        privateChannel: LocalizedStringResource,
        privateChannelHint: LocalizedStringResource,
        channelNameTaken: LocalizedStringResource,
        channelNameLookalike: @escaping @Sendable (String) -> LocalizedStringResource,
        channelNameInvalid: LocalizedStringResource,
        channelCreateFailed: LocalizedStringResource,
        searchPeople: LocalizedStringResource,
        startChat: LocalizedStringResource,
        noPublicChannels: LocalizedStringResource,
        joinChannel: LocalizedStringResource,
        create: LocalizedStringResource,
        turnOff: LocalizedStringResource,
        cancel: LocalizedStringResource,
        jumpToPlaceholder: LocalizedStringResource,
        noMatchingChannels: LocalizedStringResource,
        filterAll: LocalizedStringResource,
        filterUnread: LocalizedStringResource,
        filterMentions: LocalizedStringResource,
        filterDirect: LocalizedStringResource,
        collapsed: LocalizedStringResource,
        expanded: LocalizedStringResource
    ) {
        self.starred = starred
        self.channels = channels
        self.conversations = conversations
        self.noChannels = noChannels
        self.channelUnavailable = channelUnavailable
        self.noMessages = noMessages
        self.loadingMessages = loadingMessages
        self.messagesFailed = messagesFailed
        self.loadEarlier = loadEarlier
        self.loadingEarlier = loadingEarlier
        self.earlierFailed = earlierFailed
        self.newerFailed = newerFailed
        self.jumpToLatest = jumpToLatest
        self.tryAgain = tryAgain
        self.unknownSender = unknownSender
        self.messageUnavailable = messageUnavailable
        self.writeMessage = writeMessage
        self.sendMessage = sendMessage
        self.messageTooLong = messageTooLong
        self.channelReadOnly = channelReadOnly
        self.sendingMessage = sendingMessage
        self.sentMessage = sentMessage
        self.messageSendFailed = messageSendFailed
        self.retryMessage = retryMessage
        self.unread = unread
        self.edited = edited
        self.replies = replies
        self.muted = muted
        self.star = star
        self.unstar = unstar
        self.openThread = openThread
        self.threadTitle = threadTitle
        self.markResolved = markResolved
        self.reopenThread = reopenThread
        self.resolvedBadge = resolvedBadge
        self.openBadge = openBadge
        self.copyCode = copyCode
        self.copiedCode = copiedCode
        self.showFullCode = showFullCode
        self.collapseCode = collapseCode
        self.saveMessage = saveMessage
        self.unsaveMessage = unsaveMessage
        self.pinMessage = pinMessage
        self.unpinMessage = unpinMessage
        self.copyMessage = copyMessage
        self.deleteMessage = deleteMessage
        self.pinsTitle = pinsTitle
        self.noPins = noPins
        self.newMessages = newMessages
        self.today = today
        self.yesterday = yesterday
        self.deepWorkBanner = deepWorkBanner
        self.writeReply = writeReply
        self.sendReply = sendReply
        self.loadingThread = loadingThread
        self.threadFailed = threadFailed
        self.noRepliesYet = noRepliesYet
        self.activeIncident = activeIncident
        self.incidentInvestigating = incidentInvestigating
        self.incidentMitigating = incidentMitigating
        self.dismiss = dismiss
        self.typingSingle = typingSingle
        self.typingMultiple = typingMultiple
        self.channelDetails = channelDetails
        self.channelTopic = channelTopic
        self.channelNotifications = channelNotifications
        self.notifyAllMessages = notifyAllMessages
        self.notifyMentionsOnly = notifyMentionsOnly
        self.muteNotifications = muteNotifications
        self.channelMembers = channelMembers
        self.noMembersYet = noMembersYet
        self.sharedFiles = sharedFiles
        self.noSharedFiles = noSharedFiles
        self.attachPhoto = attachPhoto
        self.removeAttachment = removeAttachment
        self.retryUpload = retryUpload
        self.prereleaseBadge = prereleaseBadge
        self.gitHub = gitHub
        self.createNew = createNew
        self.newMessage = newMessage
        self.newChannel = newChannel
        self.createChannel = createChannel
        self.browseChannels = browseChannels
        self.newWorkspace = newWorkspace
        self.channelName = channelName
        self.privateChannel = privateChannel
        self.privateChannelHint = privateChannelHint
        self.channelNameTaken = channelNameTaken
        self.channelNameLookalike = channelNameLookalike
        self.channelNameInvalid = channelNameInvalid
        self.channelCreateFailed = channelCreateFailed
        self.searchPeople = searchPeople
        self.startChat = startChat
        self.noPublicChannels = noPublicChannels
        self.joinChannel = joinChannel
        self.create = create
        self.turnOff = turnOff
        self.cancel = cancel
        self.jumpToPlaceholder = jumpToPlaceholder
        self.noMatchingChannels = noMatchingChannels
        self.filterAll = filterAll
        self.filterUnread = filterUnread
        self.filterMentions = filterMentions
        self.filterDirect = filterDirect
        self.collapsed = collapsed
        self.expanded = expanded
    }
}

/// What a GitHub card says happened, in the person's language: the state of a pull request or an issue, a push's change, and
/// how many commits it brought.
public struct GitHubWords: Sendable {
    let opened: LocalizedStringResource
    let closed: LocalizedStringResource
    let merged: LocalizedStringResource
    let reopened: LocalizedStringResource
    let readyForReview: LocalizedStringResource
    let pushed: LocalizedStringResource
    let created: LocalizedStringResource
    let deleted: LocalizedStringResource
    let forcePushed: LocalizedStringResource
    let commits: @Sendable (Int) -> LocalizedStringResource

    public init(
        opened: LocalizedStringResource, closed: LocalizedStringResource, merged: LocalizedStringResource,
        reopened: LocalizedStringResource, readyForReview: LocalizedStringResource, pushed: LocalizedStringResource,
        created: LocalizedStringResource, deleted: LocalizedStringResource, forcePushed: LocalizedStringResource,
        commits: @escaping @Sendable (Int) -> LocalizedStringResource
    ) {
        self.opened = opened
        self.closed = closed
        self.merged = merged
        self.reopened = reopened
        self.readyForReview = readyForReview
        self.pushed = pushed
        self.created = created
        self.deleted = deleted
        self.forcePushed = forcePushed
        self.commits = commits
    }
}
