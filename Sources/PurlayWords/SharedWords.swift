import Foundation

/// The sentences both apps' screens say that are not about something the engine reports: a control, a place in the workspace, a
/// message's state. Like `EngineWords`, each is translated once, in this module's catalogue, and names this module's bundle, so
/// the two apps cannot drift apart ("İptal" on the Mac, "Vazgeç" on iOS). What only one app says stays in that app.
public enum SharedWords {
    public static let cancel = LocalizedStringResource("Cancel", bundle: .module)
    public static let refresh = LocalizedStringResource("Refresh", bundle: .module)
    public static let workspace = LocalizedStringResource("Workspace", bundle: .module)
    public static let starred = LocalizedStringResource("Starred", bundle: .module)
    public static let channels = LocalizedStringResource("Channels", bundle: .module)
    public static let jumpToLatest = LocalizedStringResource("Jump to Latest", bundle: .module)
    public static let loadEarlier = LocalizedStringResource("Load Earlier Messages", bundle: .module)
    public static let sending = LocalizedStringResource("Sending…", bundle: .module)
    public static let sent = LocalizedStringResource("Sent", bundle: .module)
    /// A message that did not go: a send that failed in a feed, a shortcut that could not send.
    public static let messageNotSent = LocalizedStringResource("Couldn’t send message.", bundle: .module)
    public static let signOutEverywhere = LocalizedStringResource("Sign Out Everywhere", bundle: .module)
    /// The menu item that asks before it signs out everywhere.
    public static let signOutEverywhereMenu = LocalizedStringResource("Sign Out Everywhere…", bundle: .module)
    /// The account is held back until it turns two-step verification on. The web's name for it, in both languages.
    public static let twoStepVerificationRequired = LocalizedStringResource(
        "Two-Step Verification Required", bundle: .module)

    public static let markAllRead = LocalizedStringResource("Mark All as Read", bundle: .module)
    public static let star = LocalizedStringResource("Star", bundle: .module)
    /// A channel that tells the person nothing.
    public static let muted = LocalizedStringResource("Muted", bundle: .module)
    /// A person who is here now.
    public static let online = LocalizedStringResource("Online", bundle: .module)
    /// The mark beside a message that was changed after it was sent.
    public static let edited = LocalizedStringResource("edited", bundle: .module)
    public static let severalTyping = LocalizedStringResource("Several people are typing…", bundle: .module)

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
        cancel, refresh, workspace, starred, channels, jumpToLatest, loadEarlier, sending, sent, messageNotSent,
        signOutEverywhere, signOutEverywhereMenu, twoStepVerificationRequired, markAllRead, star, muted, online, edited,
        severalTyping,
    ]
}
