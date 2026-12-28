import Foundation
import PurlayContract
import PurlayKit

/// Reporting a message or a person, and blocking one: said the same by both apps, since it is a promise about who sees what.
extension SharedWords {
    // MARK: Blocking

    /// The menu item, which asks first.
    public static func blockPerson(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Block \(name)…", bundle: .module)
    }

    public static func blockTitle(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Block \(name)?", bundle: .module)
    }

    public static let blockDetail = LocalizedStringResource(
        "You will not see what they write, in any workspace on this server, and neither of you can write to the other in a direct message. They are not told. You can unblock them at any time, and everything comes back.",
        bundle: .module)
    public static let block = LocalizedStringResource("Block", bundle: .module)
    public static let unblock = LocalizedStringResource("Unblock", bundle: .module)

    public static func unblockPerson(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Unblock \(name)", bundle: .module)
    }

    /// On a person's card, while the block stands.
    public static let blockStands = LocalizedStringResource(
        "You blocked this person. You do not see what they write.", bundle: .module)
    /// In the place of a message of somebody the person blocks.
    public static let blockedMessage = LocalizedStringResource(
        "A message from somebody you blocked.", bundle: .module)
    /// Where the message box would be, and what a message to them is refused with.
    public static let blockedConversation = LocalizedStringResource(
        "You blocked this person. Unblock them to write to them.", bundle: .module)

    public static let blockedPeople = LocalizedStringResource("Blocked People", bundle: .module)
    public static let blockedPeopleNone = LocalizedStringResource("You have not blocked anybody.", bundle: .module)
    public static let blockedPeopleHint = LocalizedStringResource(
        "Only you see this list. Block somebody from the menu of a message of theirs, or from their profile.",
        bundle: .module)
    public static let blockedPeopleFailed = LocalizedStringResource(
        "Couldn’t Load Blocked People", bundle: .module)
    public static let blockedPeopleLoading = LocalizedStringResource(
        "Loading the people you blocked…", bundle: .module)

    public static func blockedOn(_ day: Date) -> LocalizedStringResource {
        blockedOn(day.formatted(date: .abbreviated, time: .omitted))
    }

    private static func blockedOn(_ day: String) -> LocalizedStringResource {
        LocalizedStringResource("Blocked on \(day)", bundle: .module)
    }

    // MARK: Reporting

    /// The menu item, which opens the report.
    public static let reportMenu = LocalizedStringResource("Report…", bundle: .module)
    public static let reportMessageTitle = LocalizedStringResource("Report This Message", bundle: .module)

    public static func reportPersonTitle(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("Report \(name)", bundle: .module)
    }

    /// Who will read it, said before it is sent.
    public static let reportMessageReaders = LocalizedStringResource(
        "The workspace’s owners and admins and the server’s administrator get this message, your reason and your name. They are not shown the rest of the conversation. The person is not told.",
        bundle: .module)
    public static let reportPersonReaders = LocalizedStringResource(
        "The workspace’s owners and admins and the server’s administrator get your reason and your name. The person is not told.",
        bundle: .module)
    public static let reportQuestion = LocalizedStringResource("What is wrong?", bundle: .module)

    public static func reportReason(_ reason: ReportReason) -> LocalizedStringResource {
        switch reason {
        case .spam: LocalizedStringResource("Spam or fraud", bundle: .module)
        case .harassment: LocalizedStringResource("Harassment or bullying", bundle: .module)
        case .hate: LocalizedStringResource("Hate speech", bundle: .module)
        case .violence: LocalizedStringResource("Violence or threats", bundle: .module)
        case .sexual: LocalizedStringResource("Sexual content", bundle: .module)
        case .illegal: LocalizedStringResource("Something illegal", bundle: .module)
        case .other, .unknown: LocalizedStringResource("Something else", bundle: .module)
        }
    }

    public static let reportNote = LocalizedStringResource(
        "Anything they should know (optional)", bundle: .module)
    public static let sendReport = LocalizedStringResource("Send Report", bundle: .module)
    public static let reportSent = LocalizedStringResource("Your report was sent.", bundle: .module)

    /// After a report: what is left to do about the person is the reporter's own.
    public static func reportThenBlock(_ name: String) -> LocalizedStringResource {
        LocalizedStringResource("You can also block \(name), so you do not see what they write.", bundle: .module)
    }

    /// Why a report did not go; `nil` for one that did.
    public static func reportProblem(_ outcome: ReportSending) -> LocalizedStringResource? {
        switch outcome {
        case .sent: nil
        case .limit:
            LocalizedStringResource(
                "You have too many reports waiting here. Wait until some are decided on.", bundle: .module)
        case .gone: LocalizedStringResource("This is no longer there to report.", bundle: .module)
        case .failed:
            LocalizedStringResource(
                "The report was not sent. Check your connection and try again.", bundle: .module)
        }
    }

    /// The reports that wait, in the inbox of somebody who decides on them.
    public static let reports = LocalizedStringResource("Reports", bundle: .module)

    /// An update in the inbox of somebody who decides on reports. The name is whoever reported.
    public static func reported(person: Bool, by name: String) -> LocalizedStringResource {
        person
            ? LocalizedStringResource("\(name) reported a person", bundle: .module)
            : LocalizedStringResource("\(name) reported a message", bundle: .module)
    }

    // MARK: What a send is refused with

    /// The refusals that are about the words or the person and not about the connection, for a message that failed, a scheduled one
    /// and a change; `nil` for every other, which each screen says itself.
    public static func sendRefusal(_ failure: SendFailure?) -> LocalizedStringResource? {
        switch failure {
        case .forbiddenWord(let word): forbiddenWord(word)
        case .code(.personBlocked): blockedConversation
        case .code(.conversationUnavailable): conversationUnavailable
        case .network, .timeout, .code, .unknown, nil: nil
        }
    }

    /// Why the server did not send a scheduled message, when a block or a word is the reason. It keeps the code of the refusal
    /// and not the word.
    public static func scheduledRefusal(_ code: String?) -> LocalizedStringResource? {
        switch code.map(ErrorCode.init(rawValue:)) {
        case .personBlocked: blockedConversation
        case .conversationUnavailable: conversationUnavailable
        case .forbiddenWord: scheduledForbiddenWord
        default: nil
        }
    }

    /// What a message, a channel's name or its topic is refused with.
    public static func forbiddenWord(_ word: String) -> LocalizedStringResource {
        LocalizedStringResource("“\(word)” is not allowed in this workspace.", bundle: .module)
    }

    static let scheduledForbiddenWord = LocalizedStringResource(
        "It has a word that is not allowed in this workspace. Edit it to send it.", bundle: .module)

    static let conversationUnavailable = LocalizedStringResource(
        "This person cannot receive messages in this conversation right now.", bundle: .module)

    /// The fixed sentences here, so a test can look at each in every language.
    public static let fixedModeration: [LocalizedStringResource] =
        [
            blockDetail, block, unblock, blockStands, blockedMessage, blockedConversation, blockedPeople,
            blockedPeopleNone, blockedPeopleHint, blockedPeopleFailed, blockedPeopleLoading, reportMenu,
            reportMessageTitle, reportMessageReaders, reportPersonReaders, reportQuestion, reportNote, sendReport,
            reportSent, reports, conversationUnavailable, scheduledForbiddenWord,
        ] + ReportReason.known.map(reportReason)
        + [ReportSending.limit, .gone, .failed].compactMap(reportProblem)
}
