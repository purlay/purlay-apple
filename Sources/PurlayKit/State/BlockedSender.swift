import PurlayContract

extension Message {
    /// Whether somebody the person blocks wrote it: who and when are known, and nothing of what (D-478). Asked before
    /// `deletedAt`, which the server also fills there for apps that do not know this field.
    public var isFromBlockedPerson: Bool { blockedSender == true }

    /// The message as the server draws it for somebody who blocks its author, for what is already held: the row, its author and
    /// its thread stay; its words, its files and what others did to it go.
    public func fromBlockedPerson() -> Message {
        guard blockedSender != true else { return self }
        var message = self
        message.blockedSender = true
        message.content = ""
        message.deletedAt = deletedAt ?? createdAt
        message.editedAt = nil
        message.githubEvent = nil
        message.attachments = []
        message.mentions = []
        message.reactions = []
        return message
    }
}
