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
    /// Over Sign In, where the server publishes its terms. `terms:` stands for their address (`LegalLine`).
    static let acceptsTerms = LocalizedStringResource("By signing in, you accept the [Terms of Service](terms:).")
    /// Beside it, where the server publishes a privacy policy; `privacy:` stands for its address.
    static let readsPrivacy = LocalizedStringResource("See the [Privacy Policy](privacy:).")
    /// Under a notice too long to show whole at a large text size; it opens the whole sentence. Not "Show More": the Mac says
    /// that, and a sentence lives in one catalogue.
    static let readMore = LocalizedStringResource("Read More")
    static let account = LocalizedStringResource("Account")
    static let signingOut = LocalizedStringResource("Signing out…")
    static let signOutThisDevice = LocalizedStringResource("Sign Out on This Device")
    static let signOutEverywhereDetail = LocalizedStringResource("This will end your Purlay sessions on all devices.")
    static let chat = SharedWords.chat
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
        mentionCount: mentionCount,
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
        filterDirect: SharedWords.dms, collapsed: sectionCollapsed, expanded: sectionExpanded,
        editMessage: editMessage, saveChanges: saveMessageChanges, editHistory: editHistory,
        noEarlierVersions: noEarlierVersions, noEarlierVersionsDetail: noEarlierVersionsDetail,
        versionsFailed: versionsFailed, loadEarlierVersions: loadEarlierVersions, replacedAt: replacedAt,
        forwardMessage: forwardMessage, forward: forwardNow, searchConversations: searchConversations,
        optionalNote: optionalNote, shareMessage: shareMessage, remindMe: remindMe,
        remind15Min: remind15Min, remind1Hour: remind1Hour, remindTomorrow: remindTomorrow,
        markUnread: markUnread, hideForMe: hideForMe,
        addReaction: addReaction, moreReactions: moreReactions, searchEmoji: searchEmoji,
        allEmoji: allEmoji, noEmojiFound: noEmojiFound, recentlyUsed: recentlyUsed,
        quickReactions: quickReactions, personGuest: personGuest,
        roleOwner: workspaceOwner, roleAdmin: workspaceAdmin, personOnline: SharedWords.online,
        personAway: personAway, personOffline: personOffline, startDM: startDM,
        bookmarksTitle: bookmarksTitle, noBookmarks: noBookmarks, addBookmark: addBookmark,
        bookmarkAddress: bookmarkAddress, bookmarkName: bookmarkName,
        bookmarkAddressInvalid: bookmarkAddressInvalid, openInBrowser: openInBrowser,
        copyLink: copyLink, removeBookmark: removeBookmark, addPeople: addPeople,
        add: addSelected, everybodyIsHere: everybodyIsHere, addPeopleFailed: addPeopleFailed,
        leaveChannel: leaveChannel, leaveChannelConfirm: leaveChannelConfirm,
        followThread: followThread, followingThread: followingThread,
        attachFile: attachFile, sendLater: sendLater, scheduleMessage: scheduleMessage,
        schedule: scheduleNow, scheduleWhen: scheduleWhen, scheduleHint: scheduleHint,
        inOneHour: remind1Hour, tomorrowMorning: remindTomorrow, attachmentMessage: attachmentMessage,
        slashMeDesc: slashMeDesc, slashShrugDesc: slashShrugDesc, slashMuteDesc: slashMuteDesc,
        slashUnmuteDesc: slashUnmuteDesc, slashStarDesc: slashStarDesc, slashUnstarDesc: slashUnstarDesc,
        slashInviteDesc: slashInviteDesc, slashLeaveDesc: slashLeaveDesc,
        slashDeepWorkDesc: slashDeepWorkDesc, slashSearchDesc: slashSearchDesc,
        slashUnknown: slashUnknown, slashFailed: slashFailed,
        openInApp: SharedWords.openInApp, close: SharedWords.close)

    // Shell tabs & screens
    /// The drawer's page of threads still waiting for an answer, as the web names it; the inbox's Threads is another place.
    static let openQuestions = SharedWords.openQuestions
    static let jumpToPlaceholder = LocalizedStringResource("Jump to channel or person…")
    static let noMatchingChannels = LocalizedStringResource("No Matching Channels")
    /// What VoiceOver says of a section of the channel list, after its name.
    static let sectionCollapsed = SharedWords.collapsed
    static let sectionExpanded = SharedWords.expanded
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
    static let openQuestionsLoadFailed = LocalizedStringResource("Couldn’t Load Open Questions")
    static let noOpenQuestions = LocalizedStringResource("Every Thread Is Resolved")
    static let noSavedItems = LocalizedStringResource("No Saved Items")
    static let savedLoadFailed = LocalizedStringResource("Couldn’t Load Saved Items")
    static let searchMessagesPlaceholder = LocalizedStringResource("Search messages and threads…")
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
    /// What the person is in the workspace, under its name in the account sheet.
    static let youAreOwner = LocalizedStringResource("You’re the owner")
    static let youAreAdmin = LocalizedStringResource("You’re an admin")
    static let youAreMember = LocalizedStringResource("You’re a member")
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
    /// Under the field that confirms an erasure: what goes and what stays, as the privacy policy says it.
    static let eraseConsequences = LocalizedStringResource(
        "This cannot be undone. Your profile, email address, sign-ins, devices and saved items are removed. Messages you wrote stay in their conversations, shown as written by a deleted user."
    )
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

    // Chat message actions, reactions, people, bookmarks, composer
    static let editMessage = LocalizedStringResource("Edit Message")
    static let saveMessageChanges = LocalizedStringResource("Save Message Changes")
    static let editHistory = LocalizedStringResource("Message Edit History")
    static let noEarlierVersions = LocalizedStringResource("No Earlier Edits")
    static let noEarlierVersionsDetail = LocalizedStringResource("This message has no previous versions.")
    static let versionsFailed = LocalizedStringResource("Couldn’t Load Edit History")
    static let loadEarlierVersions = LocalizedStringResource("Load Earlier Edits")
    static func replacedAt(_ when: String) -> LocalizedStringResource {
        LocalizedStringResource("Edited \(when)")
    }
    static let forwardMessage = LocalizedStringResource("Forward Message…")
    static let forwardNow = LocalizedStringResource("Forward Now")
    static let searchConversations = LocalizedStringResource("Search conversations…")
    static let optionalNote = LocalizedStringResource("Add an optional note…")
    static let shareMessage = LocalizedStringResource("Share Message")
    static let remindMe = LocalizedStringResource("Remind Me About This")
    static let remind15Min = LocalizedStringResource("In 15 Minutes")
    static let remind1Hour = LocalizedStringResource("In One Hour")
    static let remindTomorrow = LocalizedStringResource("Tomorrow Morning")
    static let markUnread = LocalizedStringResource("Mark Unread From Here")
    static let hideForMe = LocalizedStringResource("Hide for Me")
    static let addReaction = LocalizedStringResource("Add Emoji Reaction")
    static let moreReactions = LocalizedStringResource("Browse All Emoji…")
    static let searchEmoji = LocalizedStringResource("Search emoji by name…")
    static let allEmoji = LocalizedStringResource("All Categories")
    static let noEmojiFound = LocalizedStringResource("No Matching Emoji")
    static let recentlyUsed = LocalizedStringResource("Recent Emoji")
    static let quickReactions = LocalizedStringResource("Suggested Reactions")
    static let personGuest = LocalizedStringResource("Guest Member")
    static let personAway = LocalizedStringResource("Away")
    static let personOffline = LocalizedStringResource("Currently Offline")
    static let startDM = LocalizedStringResource("Send Direct Message")
    static let bookmarksTitle = LocalizedStringResource("Channel Bookmarks")
    static let noBookmarks = LocalizedStringResource("No Channel Bookmarks")
    static let addBookmark = LocalizedStringResource("Add Channel Bookmark")
    static let bookmarkAddress = LocalizedStringResource("Link address")
    static let bookmarkName = LocalizedStringResource("Bookmark name (optional)")
    static let bookmarkAddressInvalid = LocalizedStringResource("Enter a valid web link starting with https://.")
    static let openInBrowser = LocalizedStringResource("Open Link in Browser")
    static let copyLink = LocalizedStringResource("Copy Bookmark Link")
    static let removeBookmark = LocalizedStringResource("Remove Channel Bookmark")
    static let addPeople = LocalizedStringResource("Add People to Channel")
    static let addSelected = LocalizedStringResource("Add Selected")
    static let everybodyIsHere = LocalizedStringResource("Everyone Is Already Here")
    static let addPeopleFailed = LocalizedStringResource("Couldn’t add selected people.")
    static let leaveChannel = LocalizedStringResource("Leave This Channel")
    static let leaveChannelConfirm = LocalizedStringResource(
        "Leave this channel? You can rejoin public channels anytime.")
    static let followThread = LocalizedStringResource("Follow Thread Replies")
    static let followingThread = LocalizedStringResource("Following Thread")
    static let attachFile = LocalizedStringResource("Attach File")
    static let sendLater = LocalizedStringResource("Send Later…")
    static let scheduleMessage = LocalizedStringResource("Schedule Send")
    static let scheduleNow = LocalizedStringResource("Schedule Now")
    static let scheduleWhen = LocalizedStringResource("Send At")
    static let scheduleHint = LocalizedStringResource("Messages send automatically at the chosen time.")
    static let attachmentMessage = LocalizedStringResource("Attachment")
    static let slashMeDesc = LocalizedStringResource("Send as an italic action")
    static let slashShrugDesc = LocalizedStringResource("Append a shrug emoticon")
    static let slashMuteDesc = LocalizedStringResource("Mute channel notifications")
    static let slashUnmuteDesc = LocalizedStringResource("Restore channel notifications")
    static let slashStarDesc = LocalizedStringResource("Pin channel to Starred")
    static let slashUnstarDesc = LocalizedStringResource("Remove channel star")
    static let slashInviteDesc = LocalizedStringResource("Invite a member by @username")
    static let slashLeaveDesc = LocalizedStringResource("Leave the current channel")
    static let slashDeepWorkDesc = LocalizedStringResource("Toggle Deep Work focus")
    static let slashSearchDesc = LocalizedStringResource("Search workspace messages")
    static let slashUnknown = LocalizedStringResource("Unknown command. Start with // to send as plain text.")
    static let slashFailed = LocalizedStringResource("Couldn’t run that command here.")

    // Connection status, workspace utility views, account settings
    static let reconnectingStatus = LocalizedStringResource("Reconnecting to Purlay…")
    static let offlineStatus = LocalizedStringResource("Connection Lost")
    static let degradedStatus = LocalizedStringResource("Live updates interrupted")
    static let rateLimitedStatus = LocalizedStringResource("Too many requests. Waiting…")
    static let reminders = LocalizedStringResource("Message Reminders")
    static let noReminders = LocalizedStringResource("No Reminders Set")
    static let noRemindersDetail = LocalizedStringResource("Use Remind Me on any message to revisit it later.")
    static let remindersLoadFailed = LocalizedStringResource("Couldn’t Load Reminders")
    static let removeReminder = LocalizedStringResource("Remove Reminder")
    static let changeReminderTime = LocalizedStringResource("Reschedule Reminder")
    static let scheduledMessages = LocalizedStringResource("Scheduled Sends")
    static let noScheduledMessages = LocalizedStringResource("Nothing Scheduled")
    static let noScheduledMessagesDetail = LocalizedStringResource(
        "Long-press Send in any conversation to schedule a message.")
    static let scheduledLoadFailed = LocalizedStringResource("Couldn’t Load Scheduled Messages")
    static let sendNow = SharedWords.sendNow
    static let cancelScheduled = LocalizedStringResource("Cancel Send")
    static let drafts = LocalizedStringResource("Message Drafts")
    static let noDrafts = LocalizedStringResource("No Unsent Drafts")
    static let noDraftsDetail = LocalizedStringResource("Unfinished messages appear here so you can pick up anytime.")
    static let discardDraft = LocalizedStringResource("Discard Draft")
    static let quietHoursSection = SharedWords.quietHours
    static let quietHoursToggle = LocalizedStringResource("Enable Quiet Hours")
    static let quietHoursStart = LocalizedStringResource("Quiet Starts")
    static let quietHoursEnd = LocalizedStringResource("Quiet Ends")
    static let quietHoursHint = SharedWords.quietHoursHint
    static let workspaceTimeZone = LocalizedStringResource("Workspace Time Zone")
    static let selectTimeZone = LocalizedStringResource("Choose Time Zone")
    static let searchTimeZones = LocalizedStringResource("Search time zones…")
    static let workspaceTools = LocalizedStringResource("Workspace Tools")
    static let quickChannels = LocalizedStringResource("Recent Channels")

    /// A saved message's actions in the Saved list, said as verbs: the filter names say where each one goes.
    static let markSavedDone = ProjectsWords.markDone
    static let removeSaved = SharedWords.remove
    static let removedFromSaved = LocalizedStringResource("Removed from Saved")
    static let undo = SharedWords.undo
    /// The card that asks, once and in context, before the system asks to send notifications.
    static let notificationsTitle = LocalizedStringResource("Never Miss a Mention")
    static let notificationsDetail = LocalizedStringResource(
        "Get a notification when someone mentions you or sends you a direct message, and reply right from it.")
    static let turnOnNotifications = LocalizedStringResource("Turn On Notifications")
    static let notNow = LocalizedStringResource("Not Now")

    /// How many of a channel's messages mention the person: what its badge says, for VoiceOver.
    static func mentionCount(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) mentions")
    }

    static func backToWorkspace(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Back to \(name)")
    }

    /// The fixed sentences of the screens, so a test can look at each in every language.
    static let fixed: [LocalizedStringResource] = [
        tagline, signInButton, continuesInBrowserNoHost, newAccount, acceptsTerms, readsPrivacy, readMore,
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
        openQuestions, jumpToPlaceholder, noMatchingChannels, sectionCollapsed, sectionExpanded, quickActions,
        openProfile,
        filter, active, createNew, newMessage, newWorkspace, createWorkspace,
        workspaceName, workspaceSlug, channelName, privateChannel, privateChannelHint,
        channelNameTaken, channelNameInvalid, channelCreateFailed, searchPeople, startChat,
        noPublicChannels, create, turnOff, unreadOnly, allCaughtUp, inboxLoadFailed, openQuestionsLoadFailed,
        noOpenQuestions, noSavedItems, savedLoadFailed, searchMessagesPlaceholder, recentQueries,
        clearRecentQueries, noMatchingResults, searchLoadFailed, searchHint, anyChannel, fromAnyone, anyTime,
        pastDay, pastWeek, pastMonth, resetFilters, markAsRead,
        deepWorkFocus, focusOff, focus30Min, focus1Hour, focus2Hours, focusUntilTomorrow, turnOffDeepWork,
        themeAppearance, matchSystem, lightAppearance, darkAppearance, yourProfile, displayName,
        jobTitle, statusMessage, saveProfile, savingChanges, signedInDevices, thisDevice, signOutDevice,
        youAreOwner, youAreAdmin, youAreMember, manageOnWeb, deleteYourAccount, workspaceOwner,
        workspaceAdmin, workspaceMember, devicePreferences, accountAndSecurity, aboutThisApp,
        connectedServer, appVersion, deleteAccountMenu, typeUsernameToConfirm, eraseConsequences,
        eraseAccountButton,
        signOutOfPurlay, openDeviceSettings, appLanguage, noActiveDevices, devicesLoadFailed,
        viewSourceCode, privacyPolicy, termsOfService, getSupport, manageByGitHubNote, reauthenticateToErase,
        channelInfo, channelTopic, channelNotifications, everyMessage, mentionsOnly, muteNotifications,
        channelMembers, noMembersYet, recentChannelFiles, noFilesSharedYet, attachPhoto,
        removeAttachment, retryUpload, prereleaseBadge, earlierMessages,
        editMessage, saveMessageChanges, editHistory, noEarlierVersions, noEarlierVersionsDetail,
        versionsFailed, loadEarlierVersions, forwardMessage, forwardNow, searchConversations,
        optionalNote, shareMessage, remindMe, remind15Min, remind1Hour, remindTomorrow,
        markUnread, hideForMe, addReaction, moreReactions, searchEmoji, allEmoji, noEmojiFound,
        recentlyUsed, quickReactions, personGuest, personAway, personOffline, startDM,
        bookmarksTitle, noBookmarks, addBookmark, bookmarkAddress, bookmarkName,
        bookmarkAddressInvalid, openInBrowser, copyLink, removeBookmark, addPeople, addSelected,
        everybodyIsHere, addPeopleFailed, leaveChannel, leaveChannelConfirm, followThread,
        followingThread, attachFile, sendLater, scheduleMessage, scheduleNow, scheduleWhen,
        scheduleHint, attachmentMessage, slashMeDesc, slashShrugDesc, slashMuteDesc,
        slashUnmuteDesc, slashStarDesc, slashUnstarDesc, slashInviteDesc, slashLeaveDesc,
        slashDeepWorkDesc, slashSearchDesc, slashUnknown, slashFailed,
        reconnectingStatus, offlineStatus, degradedStatus, rateLimitedStatus, reminders,
        noReminders, noRemindersDetail, remindersLoadFailed, removeReminder, changeReminderTime,
        scheduledMessages, noScheduledMessages, noScheduledMessagesDetail, scheduledLoadFailed,
        sendNow, cancelScheduled, drafts, noDrafts, noDraftsDetail, discardDraft,
        quietHoursSection, quietHoursToggle, quietHoursStart, quietHoursEnd, quietHoursHint,
        workspaceTimeZone, selectTimeZone, searchTimeZones, workspaceTools, quickChannels,
        removedFromSaved, undo, notificationsTitle, notificationsDetail, turnOnNotifications, notNow,
    ]

    /// Where the sign-in goes on: the person's browser, on the server's host.
    static func continuesInBrowser(_ host: String) -> LocalizedStringResource {
        LocalizedStringResource("You'll continue in your browser on \(host).")
    }
}
