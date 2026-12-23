import Foundation
import PurlayContract

/// What the person tells the workspace's owners and admins and the server's administrator about: one message, or a person.
public enum ReportTarget: Identifiable, Hashable, Sendable {
    case message(Message)
    case person(User)

    public var id: Uuid {
        switch self {
        case .message(let message): message.id
        case .person(let user): user.id
        }
    }

    /// Whom it is about: the author, for a message.
    public var person: User? {
        switch self {
        case .message(let message): message.sender
        case .person(let user): user
        }
    }
}

public enum ReportSending: Equatable, Sendable {
    case sent
    /// As many of the person's reports wait here as may (`REPORTS_LIMIT`).
    case limit
    /// The message was deleted, or the person left, before the report was sent.
    case gone
    case failed
}

extension AppModel {
    /// The longest note a report takes. The bundle carries it as `ReportRequest.note`'s length and not as a constant; a test
    /// reads it there.
    public static let reportNoteMax = 1_000

    /// A note cut where the server's limit falls, on a whole character: it counts as the web does, in UTF-16 units.
    public static func reportNote(_ text: String) -> String {
        var units = 0
        return String(
            text.prefix { character in
                units += character.utf16.count
                return units <= reportNoteMax
            })
    }

    /// Why, in the order the server gives them. The last is "something else".
    public static var reportReasons: [ReportReason] { ReportReason.known }

    public var supportsReports: Bool { serverInfo?.capabilities?.contentReports == true }

    /// Whether a message can be reported: one that is there to read and that somebody else wrote. An integration's words are
    /// nobody's to answer for, and the server refuses them.
    public func canReport(_ message: Message) -> Bool {
        guard supportsReports, let me, let sender = message.sender else { return false }
        return sender.id != me.user.id && message.incomingWebhook == nil && message.githubEvent == nil
            && message.deletedAt == nil && !message.isFromBlockedPerson && message.historyHidden != true
            && !isPersonallyDeleted(message.id)
    }

    public func canReport(_ user: User) -> Bool {
        guard supportsReports, let me else { return false }
        return user.id != me.user.id && workspace != nil
    }

    /// Tells those who decide. What they answer is not told to the person who reports, so all there is to say afterwards is that
    /// it was sent. The same thing reported again while it waits is one report, and is answered the same.
    public func report(_ target: ReportTarget, reason: ReportReason, note: String) async -> ReportSending {
        guard supportsReports, let api, let workspace else { return .failed }
        let words = Self.reportNote(note.trimmingCharacters(in: .whitespacesAndNewlines))
        let request = ReportRequest(note: words.isEmpty ? nil : words, reason: reason)
        do {
            switch target {
            case .message(let message): _ = try await api.reportMessage(messageId: message.id.value, body: request)
            case .person(let user):
                _ = try await api.reportMember(
                    workspaceId: workspace.id.value, userId: user.id.value, body: request)
            }
            return .sent
        } catch let error as APIError {
            switch error.code {
            case .reportsLimit: return .limit
            case .messageNotFound, .userNotFound, .channelNotFound: return .gone
            default: return .failed
            }
        } catch {
            return .failed
        }
    }
}
