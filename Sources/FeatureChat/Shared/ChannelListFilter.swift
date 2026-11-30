import Foundation
import PurlayContract
import PurlayKit

/// What the channel list is narrowed to. The choices are among the joined channels and conversations, read from what each
/// row already holds, so choosing one asks the server nothing.
enum ChannelListFilter: String, CaseIterable, Sendable {
    case all
    case unread
    case mentions
    case direct
    case channels

    func admits(_ channel: Channel) -> Bool {
        switch self {
        case .all: true
        case .unread: channel.isUnread
        // Asked for by name, the mentions show even while Deep Work keeps their counts off the rows.
        case .mentions: (channel.state?.unreadMentionCount ?? 0) > 0
        case .direct: channel.type == .directMessage
        case .channels: channel.type != .directMessage
        }
    }

    /// How many rows the choice would keep, for the choices that count what waits. The others say none.
    func count(in sections: [ChatScope.Section]) -> Int? {
        switch self {
        case .unread, .mentions: Set(sections.flatMap(\.channels).filter(admits).map(\.id)).count
        case .all, .direct, .channels: nil
        }
    }

    /// Whether the words typed name the channel: in its title or its topic, whatever the case or the accents, so "urun"
    /// finds "ürün-geliştirme".
    static func matches(_ channel: Channel, query: String) -> Bool {
        let words = folded(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !words.isEmpty else { return true }
        return folded(channel.title).contains(words) || (channel.topic.map(folded)?.contains(words) == true)
    }

    /// Text without its case or its accents, the same in every language the phone may be set to: a Turkish phone folds
    /// "İ" and "I" its own way, which would keep "izmir" from finding "İzmir", so both i's are made the plain one first.
    static func folded(_ text: String) -> String {
        text.replacingOccurrences(of: "İ", with: "i").replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    /// The sections with only the rows the choice and the words keep, and without the sections left empty.
    static func narrow(_ sections: [ChatScope.Section], to filter: ChannelListFilter, query: String) -> [ChatScope
        .Section]
    {
        sections.compactMap { section in
            let kept = section.channels.filter { filter.admits($0) && matches($0, query: query) }
            return kept.isEmpty ? nil : ChatScope.Section(id: section.id, kind: section.kind, channels: kept)
        }
    }
}
