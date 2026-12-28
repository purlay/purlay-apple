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
    private let onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)?

    public init(
        model: AppModel, workspace: Uuid, title: LocalizedStringResource, words: ChatStrings,
        onOpenChannel: (@MainActor (Uuid) -> Void)? = nil,
        onNewWorkspace: (@MainActor () -> Void)? = nil,
        onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)? = nil
    ) {
        self.scope = ChatScope(model: model, workspace: workspace)
        self.title = title
        self.words = words
        self.onOpenChannel = onOpenChannel
        self.onNewWorkspace = onNewWorkspace
        self.onOpenWorkItemReference = onOpenWorkItemReference
    }

    public static func isAvailable(model: AppModel, workspace: Uuid) -> Bool {
        ChatScope(model: model, workspace: workspace).allowed
    }

    public func makeRoot() -> AnyView {
        AnyView(
            ChannelListView(
                scope: scope, words: words, onOpenChannel: onOpenChannel,
                onNewWorkspace: onNewWorkspace, onOpenWorkItemReference: onOpenWorkItemReference))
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
    public func makeComposeMenu(
        newProjectTitle: LocalizedStringResource? = nil,
        onCreateProject: (@MainActor () -> Void)? = nil
    ) -> AnyView {
        AnyView(
            ComposeMenu(
                scope: scope, words: words, look: .toolbar, onOpenChannel: onOpenChannel,
                onNewWorkspace: onNewWorkspace, newProjectTitle: newProjectTitle,
                onCreateProject: onCreateProject
            ))
    }

    /// The sheet that starts a direct message or a group, for a shortcut outside the channel list; what it opens is opened
    /// where any other conversation is.
    public func makeNewMessageSheet() -> AnyView {
        AnyView(NewMessageSheet(scope: scope, words: words) { id in onOpenChannel?(id) })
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
            ChannelFeedView(
                scope: scope, channelID: channel, words: words, opensAtFound: opensAtFound,
                onOpenWorkItemReference: onOpenWorkItemReference
            )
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
            && model.blockedPeer(in: id) == nil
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
    /// How many of a place's messages mention the person, as its badge shows them.
    let mentionCount: @Sendable (Int) -> LocalizedStringResource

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

    // Message actions & history
    let editMessage: LocalizedStringResource
    let saveChanges: LocalizedStringResource
    let editHistory: LocalizedStringResource
    let noEarlierVersions: LocalizedStringResource
    let noEarlierVersionsDetail: LocalizedStringResource
    let versionsFailed: LocalizedStringResource
    let loadEarlierVersions: LocalizedStringResource
    let replacedAt: @Sendable (String) -> LocalizedStringResource
    let forwardMessage: LocalizedStringResource
    let forward: LocalizedStringResource
    let searchConversations: LocalizedStringResource
    let optionalNote: LocalizedStringResource
    let shareMessage: LocalizedStringResource
    let remindMe: LocalizedStringResource
    let remind15Min: LocalizedStringResource
    let remind1Hour: LocalizedStringResource
    let remindTomorrow: LocalizedStringResource
    let markUnread: LocalizedStringResource
    let hideForMe: LocalizedStringResource

    // Emoji picker & person card
    let addReaction: LocalizedStringResource
    let moreReactions: LocalizedStringResource
    let searchEmoji: LocalizedStringResource
    let allEmoji: LocalizedStringResource
    let noEmojiFound: LocalizedStringResource
    let recentlyUsed: LocalizedStringResource
    let quickReactions: LocalizedStringResource
    let personGuest: LocalizedStringResource
    let roleOwner: LocalizedStringResource
    let roleAdmin: LocalizedStringResource
    let personOnline: LocalizedStringResource
    let personAway: LocalizedStringResource
    let personOffline: LocalizedStringResource
    let startDM: LocalizedStringResource

    // Channel bookmarks, members, leave, threads
    let bookmarksTitle: LocalizedStringResource
    let noBookmarks: LocalizedStringResource
    let addBookmark: LocalizedStringResource
    let bookmarkAddress: LocalizedStringResource
    let bookmarkName: LocalizedStringResource
    let bookmarkAddressInvalid: LocalizedStringResource
    let openInBrowser: LocalizedStringResource
    let copyLink: LocalizedStringResource
    let removeBookmark: LocalizedStringResource
    let addPeople: LocalizedStringResource
    let add: LocalizedStringResource
    let everybodyIsHere: LocalizedStringResource
    let addPeopleFailed: LocalizedStringResource
    let leaveChannel: LocalizedStringResource
    let leaveChannelConfirm: LocalizedStringResource
    let followThread: LocalizedStringResource
    let followingThread: LocalizedStringResource

    // Composer attachments, schedule, slash commands
    let attachFile: LocalizedStringResource
    let sendLater: LocalizedStringResource
    let scheduleMessage: LocalizedStringResource
    let schedule: LocalizedStringResource
    let scheduleWhen: LocalizedStringResource
    let scheduleHint: LocalizedStringResource
    let inOneHour: LocalizedStringResource
    let tomorrowMorning: LocalizedStringResource
    let attachmentMessage: LocalizedStringResource
    let slashMeDesc: LocalizedStringResource
    let slashShrugDesc: LocalizedStringResource
    let slashMuteDesc: LocalizedStringResource
    let slashUnmuteDesc: LocalizedStringResource
    let slashStarDesc: LocalizedStringResource
    let slashUnstarDesc: LocalizedStringResource
    let slashInviteDesc: LocalizedStringResource
    let slashLeaveDesc: LocalizedStringResource
    let slashDeepWorkDesc: LocalizedStringResource
    let slashSearchDesc: LocalizedStringResource
    let slashUnknown: LocalizedStringResource
    let slashFailed: LocalizedStringResource
    let openInApp: LocalizedStringResource
    let close: LocalizedStringResource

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
        mentionCount: @escaping @Sendable (Int) -> LocalizedStringResource,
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
        expanded: LocalizedStringResource,
        editMessage: LocalizedStringResource,
        saveChanges: LocalizedStringResource,
        editHistory: LocalizedStringResource,
        noEarlierVersions: LocalizedStringResource,
        noEarlierVersionsDetail: LocalizedStringResource,
        versionsFailed: LocalizedStringResource,
        loadEarlierVersions: LocalizedStringResource,
        replacedAt: @escaping @Sendable (String) -> LocalizedStringResource,
        forwardMessage: LocalizedStringResource,
        forward: LocalizedStringResource,
        searchConversations: LocalizedStringResource,
        optionalNote: LocalizedStringResource,
        shareMessage: LocalizedStringResource,
        remindMe: LocalizedStringResource,
        remind15Min: LocalizedStringResource,
        remind1Hour: LocalizedStringResource,
        remindTomorrow: LocalizedStringResource,
        markUnread: LocalizedStringResource,
        hideForMe: LocalizedStringResource,
        addReaction: LocalizedStringResource,
        moreReactions: LocalizedStringResource,
        searchEmoji: LocalizedStringResource,
        allEmoji: LocalizedStringResource,
        noEmojiFound: LocalizedStringResource,
        recentlyUsed: LocalizedStringResource,
        quickReactions: LocalizedStringResource,
        personGuest: LocalizedStringResource,
        roleOwner: LocalizedStringResource,
        roleAdmin: LocalizedStringResource,
        personOnline: LocalizedStringResource,
        personAway: LocalizedStringResource,
        personOffline: LocalizedStringResource,
        startDM: LocalizedStringResource,
        bookmarksTitle: LocalizedStringResource,
        noBookmarks: LocalizedStringResource,
        addBookmark: LocalizedStringResource,
        bookmarkAddress: LocalizedStringResource,
        bookmarkName: LocalizedStringResource,
        bookmarkAddressInvalid: LocalizedStringResource,
        openInBrowser: LocalizedStringResource,
        copyLink: LocalizedStringResource,
        removeBookmark: LocalizedStringResource,
        addPeople: LocalizedStringResource,
        add: LocalizedStringResource,
        everybodyIsHere: LocalizedStringResource,
        addPeopleFailed: LocalizedStringResource,
        leaveChannel: LocalizedStringResource,
        leaveChannelConfirm: LocalizedStringResource,
        followThread: LocalizedStringResource,
        followingThread: LocalizedStringResource,
        attachFile: LocalizedStringResource,
        sendLater: LocalizedStringResource,
        scheduleMessage: LocalizedStringResource,
        schedule: LocalizedStringResource,
        scheduleWhen: LocalizedStringResource,
        scheduleHint: LocalizedStringResource,
        inOneHour: LocalizedStringResource,
        tomorrowMorning: LocalizedStringResource,
        attachmentMessage: LocalizedStringResource,
        slashMeDesc: LocalizedStringResource,
        slashShrugDesc: LocalizedStringResource,
        slashMuteDesc: LocalizedStringResource,
        slashUnmuteDesc: LocalizedStringResource,
        slashStarDesc: LocalizedStringResource,
        slashUnstarDesc: LocalizedStringResource,
        slashInviteDesc: LocalizedStringResource,
        slashLeaveDesc: LocalizedStringResource,
        slashDeepWorkDesc: LocalizedStringResource,
        slashSearchDesc: LocalizedStringResource,
        slashUnknown: LocalizedStringResource,
        slashFailed: LocalizedStringResource,
        openInApp: LocalizedStringResource,
        close: LocalizedStringResource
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
        self.mentionCount = mentionCount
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
        self.editMessage = editMessage
        self.saveChanges = saveChanges
        self.editHistory = editHistory
        self.noEarlierVersions = noEarlierVersions
        self.noEarlierVersionsDetail = noEarlierVersionsDetail
        self.versionsFailed = versionsFailed
        self.loadEarlierVersions = loadEarlierVersions
        self.replacedAt = replacedAt
        self.forwardMessage = forwardMessage
        self.forward = forward
        self.searchConversations = searchConversations
        self.optionalNote = optionalNote
        self.shareMessage = shareMessage
        self.remindMe = remindMe
        self.remind15Min = remind15Min
        self.remind1Hour = remind1Hour
        self.remindTomorrow = remindTomorrow
        self.markUnread = markUnread
        self.hideForMe = hideForMe
        self.addReaction = addReaction
        self.moreReactions = moreReactions
        self.searchEmoji = searchEmoji
        self.allEmoji = allEmoji
        self.noEmojiFound = noEmojiFound
        self.recentlyUsed = recentlyUsed
        self.quickReactions = quickReactions
        self.personGuest = personGuest
        self.roleOwner = roleOwner
        self.roleAdmin = roleAdmin
        self.personOnline = personOnline
        self.personAway = personAway
        self.personOffline = personOffline
        self.startDM = startDM
        self.bookmarksTitle = bookmarksTitle
        self.noBookmarks = noBookmarks
        self.addBookmark = addBookmark
        self.bookmarkAddress = bookmarkAddress
        self.bookmarkName = bookmarkName
        self.bookmarkAddressInvalid = bookmarkAddressInvalid
        self.openInBrowser = openInBrowser
        self.copyLink = copyLink
        self.removeBookmark = removeBookmark
        self.addPeople = addPeople
        self.add = add
        self.everybodyIsHere = everybodyIsHere
        self.addPeopleFailed = addPeopleFailed
        self.leaveChannel = leaveChannel
        self.leaveChannelConfirm = leaveChannelConfirm
        self.followThread = followThread
        self.followingThread = followingThread
        self.attachFile = attachFile
        self.sendLater = sendLater
        self.scheduleMessage = scheduleMessage
        self.schedule = schedule
        self.scheduleWhen = scheduleWhen
        self.scheduleHint = scheduleHint
        self.inOneHour = inOneHour
        self.tomorrowMorning = tomorrowMorning
        self.attachmentMessage = attachmentMessage
        self.slashMeDesc = slashMeDesc
        self.slashShrugDesc = slashShrugDesc
        self.slashMuteDesc = slashMuteDesc
        self.slashUnmuteDesc = slashUnmuteDesc
        self.slashStarDesc = slashStarDesc
        self.slashUnstarDesc = slashUnstarDesc
        self.slashInviteDesc = slashInviteDesc
        self.slashLeaveDesc = slashLeaveDesc
        self.slashDeepWorkDesc = slashDeepWorkDesc
        self.slashSearchDesc = slashSearchDesc
        self.slashUnknown = slashUnknown
        self.slashFailed = slashFailed
        self.openInApp = openInApp
        self.close = close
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
