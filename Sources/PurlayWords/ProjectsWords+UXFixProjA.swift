import Foundation

extension ProjectsWords {
    /// A day of the phone's month with an open item past its due day, for VoiceOver (A11Y-11).
    public static let calendarDayHasLate = LocalizedStringResource("Has late work", bundle: .module)

    /// Asked before the Set Dates sheet closes with changes not saved.
    public static let datesDiscardTitle = LocalizedStringResource("Discard Date Changes?", bundle: .module)
    public static let datesDiscardMessage = LocalizedStringResource(
        "The dates you chose will not be saved.", bundle: .module)

    /// Copies the address of an item on the web.
    public static let timelineCopyLink = LocalizedStringResource("Copy Item Link", bundle: .module)

    /// Copy Item Link, said back: "Copied the link to KMY-7".
    public static func timelineLinkCopied(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Copied the link to \(name)", bundle: .module)
    }

    /// Over a guest's Timeline, which they read and cannot change (D-398).
    public static let timelineGuestNote = LocalizedStringResource("Only members change dates.", bundle: .module)
}
