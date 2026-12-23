#if DEBUG && targetEnvironment(simulator)
import Foundation
import PurlayContract
import PurlayKit

/// The demo server's part in reporting and blocking: whom the person blocks, the reports it took, and the one word its workspace
/// does not allow.
struct DemoModeration {
    /// A message with this word in it is refused, so that the refusal can be looked at.
    static let forbiddenWord = "darn"

    private(set) var blocks: [BlockedPerson]

    func isBlocked(_ user: User?) -> Bool {
        user.map { sender in blocks.contains { $0.user.id == sender.id } } ?? false
    }

    /// A message as it is read in a channel or a thread: of one from somebody the person blocks, only that it is there.
    func asRead(_ message: Message) -> Message { isBlocked(message.sender) ? message.fromBlockedPerson() : message }

    /// Why a message is not taken, or nil for one that is.
    func refusal(of content: String, in channel: Channel?) -> AppErrorBody? {
        if let channel, channel.type == .directMessage, channel.peers.count == 1, isBlocked(channel.peers.first) {
            return .other(.init(code: .personBlocked, message: "You blocked this person."))
        }
        let words = content.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        guard words.contains(Self.forbiddenWord) else { return nil }
        return .forbiddenWord(
            .init(details: ForbiddenWordDetails(field: "content", word: Self.forbiddenWord), message: "Not allowed."))
    }

    static func response(_ refusal: AppErrorBody) -> HTTPResponse {
        let status = if case .forbiddenWord = refusal { 400 } else { 403 }
        return json(status, ErrorResponse(error: refusal))
    }

    /// The routes of blocks and reports; nil for any other.
    mutating func answer(_ method: String, _ path: String, people: [User]) -> HTTPResponse? {
        if method == "POST", path.hasSuffix("/report") {
            return Self.json(200, ReportReceipt(createdAt: Timestamp(Date()), id: Uuid(UUID())))
        }
        guard path.hasPrefix("/api/me/blocks") else { return nil }
        if method == "GET" { return Self.json(200, blocks) }
        guard let last = path.split(separator: "/").last, let id = Uuid(String(last)) else {
            return HTTPResponse(status: 404)
        }
        blocks.removeAll { $0.user.id == id }
        if method == "DELETE" { return HTTPResponse(status: 204) }
        guard let user = people.first(where: { $0.id == id }) else { return HTTPResponse(status: 404) }
        let blocked = BlockedPerson(blockedAt: Timestamp(Date()), user: user)
        blocks.insert(blocked, at: 0)
        return Self.json(200, blocked)
    }

    /// What the owner of the demo's workspace finds in the inbox: a message and a person, reported by a colleague.
    static func reportEntries(by reporter: User, now: Date) -> [InboxEntry] {
        [("message", "harassment", 12.0, false), ("person", "spam", 1_500.0, true)].map { about, reason, ago, read in
            let at = Timestamp(now.addingTimeInterval(-ago * 60))
            return InboxEntry(
                actorId: reporter.id, createdAt: at, id: Uuid(UUID()), kind: "content_reported", module: "chat",
                params: ["about": .string(about), "reason": .string(reason)], readAt: read ? at : nil,
                subject: .init(id: Uuid(UUID()), type: "report"))
        }
    }

    private static func json(_ status: Int, _ value: some Encodable) -> HTTPResponse {
        guard let data = try? JSONEncoder().encode(value) else { return HTTPResponse(status: 500) }
        return HTTPResponse(status: status, headers: ["content-type": "application/json"], body: data)
    }
}
#endif
