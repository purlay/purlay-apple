import Foundation
import PurlayKit

extension EngineWords {
    /// Why a message was not scheduled, or a reminder not set, moved or cancelled. Each switch names every case, so a new one does
    /// not compile until it has its sentence. An error of another kind is an answer that never came.
    public static func timing(_ error: any Error) -> LocalizedStringResource {
        if let failure = error as? SchedulingFailure { return scheduling(failure) }
        return reminder(error as? ReminderFailure ?? .failed)
    }

    private static let chooseTime = LocalizedStringResource(
        "Choose a time at least a minute from now and within the next year.", bundle: .module)
    private static let accountChanged = LocalizedStringResource(
        "The account changed. Open this action again in the current account.", bundle: .module)

    private static func scheduling(_ failure: SchedulingFailure) -> LocalizedStringResource {
        switch failure {
        case .unavailable:
            LocalizedStringResource("This server does not support scheduled messages yet.", bundle: .module)
        case .temporarilyUnavailable:
            LocalizedStringResource("Scheduled messages are temporarily unavailable. Try again.", bundle: .module)
        case .files:
            LocalizedStringResource(
                "Wait for every attachment to finish uploading before scheduling.", bundle: .module)
        case .content:
            LocalizedStringResource(
                "Add a message or an attachment, within the message length limit.", bundle: .module)
        case .time: chooseTime
        case .limit:
            LocalizedStringResource("Cancel a scheduled message before adding another.", bundle: .module)
        case .sent:
            LocalizedStringResource(
                "This message has already been sent. Refresh the list to see what is still scheduled.",
                bundle: .module)
        case .access:
            LocalizedStringResource("This conversation or message is no longer available to you.", bundle: .module)
        case .failed:
            LocalizedStringResource(
                "The change could not be confirmed. Check your connection and try again.", bundle: .module)
        case .sessionChanged: accountChanged
        case .personBlocked: SharedWords.blockedConversation
        case .conversationUnavailable: SharedWords.conversationUnavailable
        case .forbiddenWord(let word): SharedWords.forbiddenWord(word)
        }
    }

    private static func reminder(_ failure: ReminderFailure) -> LocalizedStringResource {
        switch failure {
        case .unavailable:
            LocalizedStringResource("This server does not support message reminders yet.", bundle: .module)
        case .temporarilyUnavailable:
            LocalizedStringResource("Message reminders are temporarily unavailable. Try again.", bundle: .module)
        case .time: chooseTime
        case .validation:
            LocalizedStringResource(
                "Check the reminder time. You can keep up to 100 pending reminders per workspace.", bundle: .module)
        case .access:
            LocalizedStringResource("This message is no longer available to you.", bundle: .module)
        case .failed:
            LocalizedStringResource(
                "The reminder change could not be confirmed. Check your connection and try again.", bundle: .module)
        case .sessionChanged: accountChanged
        }
    }
}
