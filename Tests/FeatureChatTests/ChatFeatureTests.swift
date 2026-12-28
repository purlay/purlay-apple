import Foundation
import PurlayContract
import PurlayKit
import Testing

@testable import FeatureChat

@MainActor
@Test("restricted, deleted, personally hidden or blocked message bodies are redacted")
func restrictedContent() throws {
    let id = try #require(Uuid("00000000-0000-4000-8000-000000000001"))
    let date = Timestamp(Date(timeIntervalSince1970: 1_800_000_000))
    var message = Message(
        attachments: [], channelId: id, content: "A real message", createdAt: date,
        deletedAt: nil, editedAt: nil, githubEvent: nil, id: id, mentions: [], parentId: nil,
        reactions: [], sender: nil, thread: nil)
    #expect(MessageHistoryRow.canShowBody(message))
    message.historyHidden = true
    #expect(!MessageHistoryRow.canShowBody(message))
    message.historyHidden = false
    message.hiddenForMe = true
    #expect(!MessageHistoryRow.canShowBody(message))
    message.hiddenForMe = false
    message.deletedAt = date
    #expect(!MessageHistoryRow.canShowBody(message))
    message.deletedAt = nil
    message.blockedSender = true
    #expect(!MessageHistoryRow.canShowBody(message))
}

private func listed(
    _ number: Int, name: String, topic: String? = nil, type: ChannelType = .public, unread: Int = 0, mentions: Int = 0
) throws -> Channel {
    let id = try #require(Uuid(String(format: "00000000-0000-4000-8000-%012d", number)))
    return Channel(
        codeRepository: nil, id: id, incident: nil, lastMessageAt: nil, memberCount: 2, name: name,
        notificationLevel: nil, onlyAdminsPost: false, peer: nil, peers: [], sidebarGroupId: nil, starred: false,
        state: ChannelState(lastReadMessageId: nil, unreadCount: unread, unreadMentionCount: mentions), topic: topic,
        type: type, workspaceId: id)
}

@MainActor
@Test("the channel list's filters keep the rows they name and drop the sections left empty")
func channelListFilters() throws {
    let quiet = try listed(1, name: "releases")
    let unread = try listed(2, name: "engineering", unread: 3)
    let mentioned = try listed(3, name: "incidents", unread: 2, mentions: 1)
    let direct = try listed(4, name: "Selin Kaya", type: .directMessage, unread: 1)
    let sections = [
        ChatScope.Section(id: "channels", kind: .channels, channels: [quiet, unread, mentioned]),
        ChatScope.Section(id: "conversations", kind: .conversations, channels: [direct]),
    ]
    func ids(_ filter: ChannelListFilter, _ query: String = "") -> [Uuid] {
        ChannelListFilter.narrow(sections, to: filter, query: query).flatMap(\.channels).map(\.id)
    }

    #expect(ids(.all) == [quiet.id, unread.id, mentioned.id, direct.id])
    #expect(ids(.unread) == [unread.id, mentioned.id, direct.id])
    #expect(ids(.mentions) == [mentioned.id])
    #expect(ids(.direct) == [direct.id])
    #expect(ids(.channels) == [quiet.id, unread.id, mentioned.id])
    #expect(ChannelListFilter.narrow(sections, to: .mentions, query: "").map(\.id) == ["channels"])
    #expect(ids(.unread, "selin") == [direct.id])
    #expect(ids(.direct, "engineering").isEmpty)
    #expect(ChannelListFilter.unread.count(in: sections) == 3)
    #expect(ChannelListFilter.mentions.count(in: sections) == 1)
    #expect(ChannelListFilter.all.count(in: sections) == nil)
}

@Test("the words typed find a channel by title or topic, whatever the case or the accents")
func channelListWords() throws {
    let turkish = try listed(5, name: "ürün-geliştirme", topic: "Yol haritası ve ÖNCELİKLER")
    #expect(ChannelListFilter.matches(turkish, query: "urun"))
    #expect(ChannelListFilter.matches(turkish, query: "  GELİŞ "))
    #expect(ChannelListFilter.matches(turkish, query: "yol har"))
    #expect(ChannelListFilter.matches(turkish, query: ""))
    #expect(!ChannelListFilter.matches(turkish, query: "satış"))
    // The fold does not follow the phone's language: on a Turkish phone "izmir" must still find "İzmir".
    let city = try listed(6, name: "İzmir Işık")
    #expect(ChannelListFilter.matches(city, query: "izmir"))
    #expect(ChannelListFilter.matches(city, query: "IZMIR"))
    #expect(ChannelListFilter.matches(city, query: "isik"))
    #expect(ChannelListFilter.matches(try listed(7, name: "Çağrı Öztürk"), query: "CAGRI"))
    #expect(ChannelListFilter.folded("İIıi ÇĞÖŞÜ") == "iiii cgosu")
}

@MainActor
@Test("a sent message and the row that waited for it are not one row: the waiting row goes when its message arrives")
func waitingRowIsNamedApart() throws {
    let id = try #require(Uuid("00000000-0000-4000-8000-000000000042"))
    let channel = try #require(Uuid("00000000-0000-4000-8000-000000000011"))
    let date = Timestamp(Date(timeIntervalSince1970: 1_800_000_000))
    let waiting = PendingMessage(
        id: id, channelID: channel, parentID: nil, content: "Hello", createdAt: date, delivery: .sent, attachments: [])
    let arrived = Message(
        attachments: [], channelId: channel, content: "Hello", createdAt: date, deletedAt: nil, editedAt: nil,
        githubEvent: nil, id: id, mentions: [], parentId: nil, reactions: [], sender: nil, thread: nil)
    // The feed's row and a thread's reply row are named by the message's id; the waiting row must be named otherwise.
    #expect(waiting.rowID != FeedLayout.Item.message(arrived, continuation: false).id)
    #expect(waiting.rowID != arrived.id.value)
    #expect(waiting.rowID == PendingHistoryRow.rowID(id))
}
