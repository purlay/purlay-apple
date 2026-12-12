import Foundation

/// A curated Unicode emoji entry shared across iPhone, iPad and Mac reaction and composer pickers.
public struct ReactionEmoji: Identifiable, Hashable, Sendable {
    public let symbol: String
    public let name: String
    public let keywords: String
    public let category: EmojiCategory
    public var id: String { symbol }

    public init(symbol: String, name: String, keywords: String, category: EmojiCategory) {
        self.symbol = symbol
        self.name = name
        self.keywords = keywords
        self.category = category
    }
}
