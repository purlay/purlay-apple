import FeatureChat
import Foundation
import PurlayWords

/// The sentences only this app says, as values its catalogue translates (`Localizable.xcstrings`). What both apps say about what
/// the engine reports (a phase, a server problem, a sign-in, a notice) is PurlayWords' `EngineWords`, and what both apps' screens
/// say otherwise (Cancel, a place in the workspace, a message's state) is its `SharedWords`, each translated once for both.
enum Words {
    static let tagline = LocalizedStringResource("Your team's conversations, in your pocket.")
    static let signInButton = LocalizedStringResource("Sign In")
    /// Said under Sign In when the server's host is not known.
    static let continuesInBrowserNoHost = LocalizedStringResource("You'll continue in your browser.")
    static let newAccount = LocalizedStringResource("New to Purlay? Create an account when you sign in.")
    /// Under a notice too long to show whole at a large text size; it opens the whole sentence. Not "Show More": the Mac says
    /// that, and a sentence lives in one catalogue.
    static let readMore = LocalizedStringResource("Read More")
    static let account = LocalizedStringResource("Account")
    static let signingOut = LocalizedStringResource("Signing out…")
    static let signOutThisDevice = LocalizedStringResource("Sign Out on This Device")
    static let signOutEverywhereDetail = LocalizedStringResource("This will end your Purlay sessions on all devices.")
    static let chat = LocalizedStringResource("Chat")
    static let conversations = LocalizedStringResource("Direct Messages")
    static let noChannels = LocalizedStringResource("No Joined Channels")
    static let channelUnavailable = LocalizedStringResource("Channel Unavailable")
    static let noMessages = LocalizedStringResource("No Messages Yet")
    static let loadingMessages = LocalizedStringResource("Loading messages…")
    static let messagesFailed = LocalizedStringResource("Couldn’t Load Messages")
    static let loadingEarlier = LocalizedStringResource("Loading earlier messages…")
    static let earlierFailed = LocalizedStringResource("Couldn’t load earlier messages.")
    static let newerFailed = LocalizedStringResource("Couldn’t load newer messages.")
    static let unknownSender = LocalizedStringResource("Unknown Sender")
    static let messageUnavailable = LocalizedStringResource("Message unavailable")
    static let writeMessage = LocalizedStringResource("Write a message")
    static let sendMessage = LocalizedStringResource("Send Message")
    static let messageTooLong = LocalizedStringResource("Message is too long.")
    static let channelReadOnly = LocalizedStringResource("Only workspace owners and admins can post here.")
    static let messageSendFailed = SharedWords.messageNotSent
    static let retryMessage = LocalizedStringResource("Retry Message")

    // Chat rich UI strings
    static let unstarChannel = LocalizedStringResource("Remove Star")
    static let openThread = LocalizedStringResource("Open Thread")
    static let markThreadResolved = LocalizedStringResource("Mark Thread Resolved")
    static let reopenThisThread = LocalizedStringResource("Reopen This Thread")
    static let resolvedThreadBadge = LocalizedStringResource("Resolved Thread")
    static let openQuestionBadge = LocalizedStringResource("Open Question")
    static let copyCode = LocalizedStringResource("Copy Code")
    static let copiedCode = LocalizedStringResource("Copied Code")
    static let showFullCode = LocalizedStringResource("Show Full Code")
    static let collapseCode = LocalizedStringResource("Collapse Code")
    static let saveMessage = LocalizedStringResource("Save Message")
    static let unsaveMessage = LocalizedStringResource("Remove Saved Message")
    static let pinMessage = LocalizedStringResource("Pin Message")
    static let unpinMessage = LocalizedStringResource("Unpin Message")
    static let copyMessage = LocalizedStringResource("Copy Message")
    static let deleteMessage = LocalizedStringResource("Delete Message")
    static let channelPins = LocalizedStringResource("Channel Pins")
    static let noPinsYet = LocalizedStringResource("No Pins Yet")
    static let newMessagesDivider = LocalizedStringResource("New Messages")
    static let todayMessages = LocalizedStringResource("Today’s Messages")
    static let yesterdayMessages = LocalizedStringResource("Yesterday’s Messages")
    static let writeThreadReply = LocalizedStringResource("Write a thread reply")
    static let sendThreadReply = LocalizedStringResource("Send Thread Reply")
    static let loadingThreadReplies = LocalizedStringResource("Loading thread replies…")
    static let threadLoadFailed = LocalizedStringResource("Couldn’t Load Thread")
    static let noThreadRepliesYet = LocalizedStringResource("No Thread Replies Yet")
    static let activeIncident = LocalizedStringResource("Active Incident")
    static let channelInfo = LocalizedStringResource("Channel Info")
    static let channelTopic = LocalizedStringResource("Channel Topic")
    static let channelNotifications = LocalizedStringResource("Channel Notifications")
    static let everyMessage = LocalizedStringResource("Every Message")
    static let mentionsOnly = LocalizedStringResource("Mentions Only")
    static let muteNotifications = LocalizedStringResource("Mute Notifications")
    static let channelMembers = LocalizedStringResource("Channel Members")
    static let noMembersYet = LocalizedStringResource("No Members Yet")
    static let recentChannelFiles = LocalizedStringResource("Recent Channel Files")
    static let noFilesSharedYet = LocalizedStringResource("No Files Shared Yet")
    static let attachPhoto = LocalizedStringResource("Attach Photo")
    static let removeAttachment = LocalizedStringResource("Remove Attachment")
    static let retryUpload = LocalizedStringResource("Retry Upload")
    static let prereleaseBadge = LocalizedStringResource("Prerelease")
    static let earlierMessages = LocalizedStringResource("Earlier Messages")

    static func deepWorkMinutesActive(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("Deep Work active · \(count) minutes left")
    }

    static let chatStrings = ChatStrings(
        starred: SharedWords.starred, channels: SharedWords.channels, conversations: conversations,
        noChannels: noChannels, channelUnavailable: channelUnavailable,
        noMessages: noMessages, loadingMessages: loadingMessages, messagesFailed: messagesFailed,
        loadEarlier: SharedWords.loadEarlier, loadingEarlier: loadingEarlier, earlierFailed: earlierFailed,
        newerFailed: newerFailed,
        jumpToLatest: SharedWords.jumpToLatest, tryAgain: EngineWords.tryAgain, unknownSender: unknownSender,
        messageUnavailable: messageUnavailable,
        writeMessage: writeMessage, sendMessage: sendMessage, messageTooLong: messageTooLong,
        channelReadOnly: channelReadOnly, sendingMessage: SharedWords.sending, sentMessage: SharedWords.sent,
        messageSendFailed: messageSendFailed, retryMessage: retryMessage, unread: SharedWords.unread,
        edited: SharedWords.edited, replies: SharedWords.replies, muted: SharedWords.muted,
        star: SharedWords.star, unstar: unstarChannel, openThread: openThread, threadTitle: SharedWords.thread,
        markResolved: markThreadResolved, reopenThread: reopenThisThread,
        resolvedBadge: resolvedThreadBadge, openBadge: openQuestionBadge,
        copyCode: copyCode, copiedCode: copiedCode, showFullCode: showFullCode, collapseCode: collapseCode,
        saveMessage: saveMessage, unsaveMessage: unsaveMessage, pinMessage: pinMessage, unpinMessage: unpinMessage,
        copyMessage: copyMessage, deleteMessage: deleteMessage, pinsTitle: channelPins, noPins: noPinsYet,
        newMessages: newMessagesDivider, today: todayMessages, yesterday: yesterdayMessages,
        deepWorkBanner: deepWorkMinutesActive, writeReply: writeThreadReply, sendReply: sendThreadReply,
        loadingThread: loadingThreadReplies, threadFailed: threadLoadFailed,
        noRepliesYet: noThreadRepliesYet, activeIncident: activeIncident,
        incidentInvestigating: SharedWords.incidentInvestigating, incidentMitigating: SharedWords.incidentMitigating,
        dismiss: EngineWords.dismiss,
        typingSingle: SharedWords.typing, typingMultiple: SharedWords.severalTyping,
        channelDetails: channelInfo, channelTopic: channelTopic, channelNotifications: channelNotifications,
        notifyAllMessages: everyMessage, notifyMentionsOnly: mentionsOnly, muteNotifications: muteNotifications,
        channelMembers: channelMembers, noMembersYet: noMembersYet, sharedFiles: recentChannelFiles,
        noSharedFiles: noFilesSharedYet, attachPhoto: attachPhoto, removeAttachment: removeAttachment,
        retryUpload: retryUpload, prereleaseBadge: prereleaseBadge,
        gitHub: GitHubWords(
            opened: SharedWords.gitHubOpened, closed: SharedWords.gitHubClosed, merged: SharedWords.gitHubMerged,
            reopened: SharedWords.gitHubReopened, readyForReview: SharedWords.gitHubReadyForReview,
            pushed: SharedWords.gitHubPushed, created: SharedWords.gitHubCreated, deleted: SharedWords.gitHubDeleted,
            forcePushed: SharedWords.gitHubForcePushed, commits: SharedWords.gitHubCommits),
        createNew: createNew, newMessage: newMessage, newChannel: SharedWords.newChannel,
        createChannel: SharedWords.createChannel, browseChannels: SharedWords.browseChannels,
        newWorkspace: newWorkspace, channelName: channelName, privateChannel: privateChannel,
        privateChannelHint: privateChannelHint, channelNameTaken: channelNameTaken,
        channelNameLookalike: channelNameLookalike,
        channelNameInvalid: channelNameInvalid, channelCreateFailed: channelCreateFailed,
        searchPeople: searchPeople, startChat: startChat, noPublicChannels: noPublicChannels,
        joinChannel: SharedWords.join, create: create, turnOff: turnOff, cancel: SharedWords.cancel,
        jumpToPlaceholder: jumpToPlaceholder, noMatchingChannels: noMatchingChannels,
        filterAll: SharedWords.all, filterUnread: SharedWords.unreadLabel, filterMentions: SharedWords.mentions,
        filterDirect: SharedWords.dms, collapsed: sectionCollapsed, expanded: sectionExpanded)

    // Shell tabs & screens
    static let topics = LocalizedStringResource("Topics")
    /// Beside the inbox, the topics, what is saved or a search on iPad, before a message is chosen.
    static let noMessageOpen = LocalizedStringResource("Choose a Message")
    static let noMessageOpenDetail = LocalizedStringResource("The message you choose opens here, in its channel.")
    static let jumpToPlaceholder = LocalizedStringResource("Jump to channel or person…")
    static let noMatchingChannels = LocalizedStringResource("No Matching Channels")
    /// What VoiceOver says of a section of the channel list, after its name.
    static let sectionCollapsed = LocalizedStringResource("Collapsed")
    static let sectionExpanded = LocalizedStringResource("Expanded")
    static let quickActions = LocalizedStringResource("Quick Actions")
    static let openProfile = LocalizedStringResource("Profile & Settings")
    static let filter = LocalizedStringResource("Filter")
    static let active = LocalizedStringResource("Active")
    static let createNew = LocalizedStringResource("Create New")
    static let newMessage = LocalizedStringResource("New Message")
    static let newWorkspace = LocalizedStringResource("New Workspace…")
    static let createWorkspace = LocalizedStringResource("Create Workspace")
    static let workspaceName = LocalizedStringResource("Workspace Name")
    static let workspaceSlug = LocalizedStringResource("Workspace Address")
    static let channelName = LocalizedStringResource("Channel Name")
    static let privateChannel = LocalizedStringResource("Private Channel")
    static let privateChannelHint = LocalizedStringResource("Only invited members can view and join.")
    static let channelNameTaken = LocalizedStringResource("That channel name is already taken.")
    static let channelNameInvalid = LocalizedStringResource("Enter a valid channel name.")
    static let channelCreateFailed = LocalizedStringResource("Couldn’t create channel.")
    static let searchPeople = LocalizedStringResource("Search people…")
    static let startChat = LocalizedStringResource("Start Chat")
    static let noPublicChannels = LocalizedStringResource("No Other Public Channels")
    static let create = LocalizedStringResource("Create")
    static let turnOff = LocalizedStringResource("Turn Off")
    static let unreadOnly = LocalizedStringResource("Unread Only")
    static let allCaughtUp = LocalizedStringResource("You’re All Caught Up")
    static let inboxLoadFailed = LocalizedStringResource("Couldn’t Load Inbox")
    static let topicsLoadFailed = LocalizedStringResource("Couldn’t Load Open Topics")
    static let noUnresolvedTopics = LocalizedStringResource("No Unresolved Topics")
    static let noSavedItems = LocalizedStringResource("No Saved Items")
    static let savedLoadFailed = LocalizedStringResource("Couldn’t Load Saved Items")
    static let searchMessagesPlaceholder = LocalizedStringResource("Search messages and topics…")
    static let recentQueries = LocalizedStringResource("Recent Queries")
    static let clearRecentQueries = LocalizedStringResource("Clear Recent Queries")
    static let noMatchingResults = LocalizedStringResource("No Matching Results")
    static let searchLoadFailed = LocalizedStringResource("Couldn’t Search Messages")
    static let searchHint = LocalizedStringResource("Find messages by word, channel or person.")
    static let anyChannel = LocalizedStringResource("Any Channel")
    static let fromAnyone = LocalizedStringResource("From Anyone")
    static let anyTime = LocalizedStringResource("Any Time")
    static let pastDay = LocalizedStringResource("Past Day")
    static let pastWeek = LocalizedStringResource("Past Week")
    static let pastMonth = LocalizedStringResource("Past Month")
    static let resetFilters = LocalizedStringResource("Reset Filters")
    static let markAsRead = LocalizedStringResource("Mark as Read")

    // Entry & Workspace empty states
    static let noWorkspaceModules = LocalizedStringResource("No Modules Available")
    static let noWorkspaces = LocalizedStringResource("No Workspaces Yet")
    static let setUpTwoStepVerification = LocalizedStringResource("Set Up Two-Step Verification")
    static let openOnTheWeb = LocalizedStringResource("Open on the Web")
    static let updatePurlay = LocalizedStringResource("Update Purlay")

    // Account sheet
    static let deepWorkFocus = LocalizedStringResource("Deep Work Focus")
    static let focusOff = LocalizedStringResource("Focus Off")
    static let focus30Min = LocalizedStringResource("Focus 30 min")
    static let focus1Hour = LocalizedStringResource("Focus 1 hour")
    static let focus2Hours = LocalizedStringResource("Focus 2 hours")
    static let focusUntilTomorrow = LocalizedStringResource("Focus Until Tomorrow")
    static let turnOffDeepWork = LocalizedStringResource("Turn Off Deep Work")
    static let themeAppearance = LocalizedStringResource("Theme Appearance")
    static let matchSystem = LocalizedStringResource("Match System")
    static let lightAppearance = LocalizedStringResource("Light Appearance")
    static let darkAppearance = LocalizedStringResource("Dark Appearance")
    static let yourProfile = LocalizedStringResource("Your Profile")
    static let displayName = LocalizedStringResource("Display Name")
    static let jobTitle = LocalizedStringResource("Job Title")
    static let statusMessage = LocalizedStringResource("Status Message")
    static let saveProfile = LocalizedStringResource("Save Profile")
    static let savingChanges = LocalizedStringResource("Saving Changes…")
    static let signedInDevices = LocalizedStringResource("Signed-In Devices")
    static let thisDevice = LocalizedStringResource("This Device")
    static let signOutDevice = LocalizedStringResource("Sign Out Device")
    static let workspaceAndAdmin = LocalizedStringResource("Workspace & Admin")
    static let workspaceRole = LocalizedStringResource("Workspace Role")
    static let manageOnWeb = LocalizedStringResource("Manage on Web")
    static let deleteYourAccount = LocalizedStringResource("Delete Your Account")
    static let workspaceOwner = LocalizedStringResource("Workspace Owner")
    static let workspaceAdmin = LocalizedStringResource("Workspace Admin")
    static let workspaceMember = LocalizedStringResource("Workspace Member")
    static let devicePreferences = LocalizedStringResource("Device Preferences")
    static let accountAndSecurity = LocalizedStringResource("Account & Security")
    static let aboutThisApp = LocalizedStringResource("About This App")
    static let connectedServer = LocalizedStringResource("Connected Server")
    static let appVersion = LocalizedStringResource("App Version")
    static let deleteAccountMenu = LocalizedStringResource("Delete Account…")
    static let typeUsernameToConfirm = LocalizedStringResource("Type your username to confirm")
    static let eraseAccountButton = LocalizedStringResource("Erase Account")
    static let signOutOfPurlay = LocalizedStringResource("Sign Out of Purlay")
    static let openDeviceSettings = LocalizedStringResource("Open Device Settings")
    static let appLanguage = LocalizedStringResource("App Language")
    static let noActiveDevices = LocalizedStringResource("No Active Devices")
    static let devicesLoadFailed = LocalizedStringResource("Couldn’t Load Devices")
    static let viewSourceCode = LocalizedStringResource("View Source Code")
    static let privacyPolicy = LocalizedStringResource("Privacy Policy")
    static let termsOfService = LocalizedStringResource("Terms of Service")
    static let getSupport = LocalizedStringResource("Get Support")
    static let manageByGitHubNote = LocalizedStringResource("Managed by GitHub")
    static let reauthenticateToErase = LocalizedStringResource("Verify Identity First")

    static func switchWorkspace(_ current: String) -> LocalizedStringResource {
        LocalizedStringResource("Switch Workspace, \(current)")
    }

    /// A workspace named by its name and, in brackets, its address: for two of the person's workspaces with one name.
    static func workspaceWithAddress(_ name: String, _ slug: String) -> LocalizedStringResource {
        LocalizedStringResource("\(name) (\(slug))")
    }

    /// Asked before a sign-out that deletes what is unsent.
    static func unsentWillBeDeleted(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) unsent messages will be deleted.")
    }

    static func searchTooShort(_ letters: Int) -> LocalizedStringResource {
        LocalizedStringResource("Type at least \(letters) letters to search.")
    }

    /// Said under a new channel's name when an existing one differs from it only by its Turkish letters or accents.
    static func channelNameLookalike(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("A channel with a similar name exists: #\(name)")
    }

    static func backToWorkspace(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Back to \(name)")
    }

    /// The fixed sentences of the screens, so a test can look at each in every language.
    static let fixed: [LocalizedStringResource] = [
        tagline, signInButton, continuesInBrowserNoHost, newAccount, readMore,
        account, signingOut, signOutThisDevice, signOutEverywhereDetail,
        chat, noWorkspaceModules, noWorkspaces, setUpTwoStepVerification, openOnTheWeb, updatePurlay,
        conversations, noChannels, channelUnavailable, noMessages, loadingMessages,
        messagesFailed, loadingEarlier, earlierFailed, newerFailed, unknownSender, messageUnavailable,
        writeMessage, sendMessage, messageTooLong, channelReadOnly, messageSendFailed, retryMessage,
        unstarChannel, openThread, markThreadResolved, reopenThisThread, resolvedThreadBadge, openQuestionBadge,
        copyCode, copiedCode, showFullCode, collapseCode, saveMessage, unsaveMessage,
        pinMessage, unpinMessage, copyMessage, deleteMessage, channelPins, noPinsYet,
        newMessagesDivider, todayMessages, yesterdayMessages, writeThreadReply, sendThreadReply,
        loadingThreadReplies, threadLoadFailed, noThreadRepliesYet, activeIncident,
        topics, jumpToPlaceholder, noMatchingChannels, sectionCollapsed, sectionExpanded, quickActions, openProfile,
        filter, active, createNew, newMessage, newWorkspace, createWorkspace,
        workspaceName, workspaceSlug, channelName, privateChannel, privateChannelHint,
        channelNameTaken, channelNameInvalid, channelCreateFailed, searchPeople, startChat,
        noPublicChannels, create, turnOff, unreadOnly, allCaughtUp, inboxLoadFailed, topicsLoadFailed,
        noUnresolvedTopics, noSavedItems, savedLoadFailed, searchMessagesPlaceholder, recentQueries,
        clearRecentQueries, noMatchingResults, searchLoadFailed, searchHint, anyChannel, fromAnyone, anyTime,
        pastDay, pastWeek, pastMonth, resetFilters, markAsRead,
        deepWorkFocus, focusOff, focus30Min, focus1Hour, focus2Hours, focusUntilTomorrow, turnOffDeepWork,
        themeAppearance, matchSystem, lightAppearance, darkAppearance, yourProfile, displayName,
        jobTitle, statusMessage, saveProfile, savingChanges, signedInDevices, thisDevice, signOutDevice,
        workspaceAndAdmin, workspaceRole, manageOnWeb, deleteYourAccount, workspaceOwner,
        workspaceAdmin, workspaceMember, devicePreferences, accountAndSecurity, aboutThisApp,
        connectedServer, appVersion, deleteAccountMenu, typeUsernameToConfirm, eraseAccountButton,
        signOutOfPurlay, openDeviceSettings, appLanguage, noActiveDevices, devicesLoadFailed,
        viewSourceCode, privacyPolicy, termsOfService, getSupport, manageByGitHubNote, reauthenticateToErase,
        channelInfo, channelTopic, channelNotifications, everyMessage, mentionsOnly, muteNotifications,
        channelMembers, noMembersYet, recentChannelFiles, noFilesSharedYet, attachPhoto,
        removeAttachment, retryUpload, prereleaseBadge, earlierMessages,
    ]

    /// Where the sign-in goes on: the person's browser, on the server's host.
    static func continuesInBrowser(_ host: String) -> LocalizedStringResource {
        LocalizedStringResource("You'll continue in your browser on \(host).")
    }
}
