import Foundation

/// The sentences both apps' screens say that are not about something the engine reports: a control, a place in the workspace, a
/// message's state. Like `EngineWords`, each is translated once, in this module's catalogue, and names this module's bundle, so
/// the two apps cannot drift apart ("İptal" on the Mac, "Vazgeç" on iOS). What only one app says stays in that app.
public enum SharedWords {
    public static let cancel = LocalizedStringResource("Cancel", bundle: .module)
    public static let refresh = LocalizedStringResource("Refresh", bundle: .module)
    public static let workspace = LocalizedStringResource("Workspace", bundle: .module)
    public static let workspaces = LocalizedStringResource("Workspaces", bundle: .module)
    /// Product term shared verbatim in both English and Turkish per the server glossary.
    public static let deepWork = LocalizedStringResource("Deep Work", bundle: .module)
    public static let starred = LocalizedStringResource("Starred", bundle: .module)
    public static let chat = LocalizedStringResource("Chat", bundle: .module)
    /// The page of conversations still waiting for an answer, as the web names it; the inbox's Threads is another place.
    public static let openQuestions = LocalizedStringResource("Open Questions", bundle: .module)
    public static let channels = LocalizedStringResource("Channels", bundle: .module)
    public static let jumpToLatest = LocalizedStringResource("Jump to Latest", bundle: .module)
    public static let loadEarlier = LocalizedStringResource("Load Earlier Messages", bundle: .module)
    public static let sending = LocalizedStringResource("Sending…", bundle: .module)
    public static let sent = LocalizedStringResource("Sent", bundle: .module)
    /// A message that did not go: a send that failed in a feed, a shortcut that could not send.
    public static let messageNotSent = LocalizedStringResource("Couldn’t send message.", bundle: .module)
    /// A message that did not go is deleted for good, so it is asked first.
    public static let delete = LocalizedStringResource("Delete", bundle: .module)
    public static let deleteUnsent = LocalizedStringResource("Delete this unsent message?", bundle: .module)
    public static let deleteUnsentDetail = LocalizedStringResource(
        "It was not sent, and its words cannot be brought back.", bundle: .module)
    public static let signOutEverywhere = LocalizedStringResource("Sign Out Everywhere", bundle: .module)
    /// The menu item that asks before it signs out everywhere.
    public static let signOutEverywhereMenu = LocalizedStringResource("Sign Out Everywhere…", bundle: .module)
    /// The account is held back until it turns two-step verification on. The web's name for it, in both languages.
    public static let twoStepVerificationRequired = LocalizedStringResource(
        "Two-Step Verification Required", bundle: .module)

    public static let quietHours = LocalizedStringResource("Quiet Hours", bundle: .module)
    public static let quietHoursHint = LocalizedStringResource(
        "Notifications wait during these hours on every device, by your profile’s time zone.", bundle: .module)
    public static let markAllRead = LocalizedStringResource("Mark All as Read", bundle: .module)
    public static let star = LocalizedStringResource("Star", bundle: .module)
    /// A channel that tells the person nothing.
    public static let muted = LocalizedStringResource("Muted", bundle: .module)
    /// A person who is here now.
    public static let online = LocalizedStringResource("Online", bundle: .module)
    /// The mark beside a message that was changed after it was sent.
    public static let edited = LocalizedStringResource("edited", bundle: .module)
    public static let severalTyping = LocalizedStringResource("Several people are typing…", bundle: .module)
    /// Where a channel is shown beside the list while none is open yet.
    public static let noChannelOpen = LocalizedStringResource("Room for Your Next Idea", bundle: .module)
    public static let noChannelOpenDetail = LocalizedStringResource(
        "Open a channel, or start a conversation with your team.", bundle: .module)
    /// Where an open incident stands, after its severity.
    public static let incidentInvestigating = LocalizedStringResource("Investigating", bundle: .module)
    public static let incidentMitigating = LocalizedStringResource("Mitigating", bundle: .module)
    /// How a question or an incident stands, not a button: Turkish says "Açık" for the state and "Aç" for the act.
    public static let stateOpen = LocalizedStringResource("state.open", defaultValue: "Open", bundle: .module)
    /// One message's replies, named as a page's or a panel's title.
    public static let thread = LocalizedStringResource("Thread", bundle: .module)
    /// What happened on GitHub, as a card's small state: a pull request's or an issue's, then a push's.
    public static let gitHubOpened = LocalizedStringResource("opened", bundle: .module)
    public static let gitHubClosed = LocalizedStringResource("closed", bundle: .module)
    public static let gitHubMerged = LocalizedStringResource("merged", bundle: .module)
    public static let gitHubReopened = LocalizedStringResource("reopened", bundle: .module)
    public static let gitHubReadyForReview = LocalizedStringResource("ready for review", bundle: .module)
    public static let gitHubPushed = LocalizedStringResource("pushed", bundle: .module)
    public static let gitHubCreated = LocalizedStringResource("created", bundle: .module)
    public static let gitHubDeleted = LocalizedStringResource("deleted", bundle: .module)
    public static let gitHubForcePushed = LocalizedStringResource("force-pushed", bundle: .module)

    public static func gitHubCommits(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) commits", bundle: .module)
    }

    /// Answering a message where it was said: a notice's action, a menu's item.
    public static let reply = LocalizedStringResource("Reply", bundle: .module)
    public static let send = LocalizedStringResource("Send", bundle: .module)
    public static let inbox = LocalizedStringResource("Inbox", bundle: .module)
    public static let search = LocalizedStringResource("Search", bundle: .module)
    public static let saved = LocalizedStringResource("Saved", bundle: .module)
    public static let all = LocalizedStringResource("All", bundle: .module)
    /// What has something unread: a filter's name, and what VoiceOver says of an unread row.
    public static let unreadLabel = LocalizedStringResource("Unread", bundle: .module)
    public static let mentions = LocalizedStringResource("Mentions", bundle: .module)
    public static let dms = LocalizedStringResource("DMs", bundle: .module)
    public static let threads = LocalizedStringResource("Threads", bundle: .module)
    public static let done = LocalizedStringResource("Done", bundle: .module)
    public static let archived = LocalizedStringResource("Archived", bundle: .module)
    public static let newChannel = LocalizedStringResource("New Channel", bundle: .module)
    public static let createChannel = LocalizedStringResource("Create Channel", bundle: .module)
    public static let browseChannels = LocalizedStringResource("Browse Channels", bundle: .module)
    /// The button of a form that adds the one thing it describes.
    public static let add = LocalizedStringResource("Add", bundle: .module)
    public static let join = LocalizedStringResource("Join", bundle: .module)
    public static let openInApp = LocalizedStringResource("Open in App", bundle: .module)

    /// Who is writing in a channel now.
    public static func typing(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("\(name) is typing…", bundle: .module)
    }

    /// How many replies a thread has.
    public static func replies(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) replies", bundle: .module)
    }

    /// How many messages of a place are unread.
    public static func unread(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource("\(count) unread", bundle: .module)
    }

    /// The fixed sentences, so a test can look at each in every language.
    public static let fixed: [LocalizedStringResource] = [
        cancel, refresh, workspace, workspaces, starred, chat, channels, jumpToLatest, loadEarlier, sending, sent,
        messageNotSent, delete, deleteUnsent, deleteUnsentDetail,
        signOutEverywhere, signOutEverywhereMenu, twoStepVerificationRequired, markAllRead, star, muted, online, edited,
        severalTyping, inbox, search, saved, all, unreadLabel, mentions, dms, threads, done, archived, newChannel,
        createChannel,
        browseChannels, add, join, openInApp,
    ]
}
