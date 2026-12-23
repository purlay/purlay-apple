import Foundation

/// Categories in `ReactionEmojiCatalog`. Their names are `SharedWords.name(of:)`.
public enum EmojiCategory: String, CaseIterable, Identifiable, Sendable {
    case smileys, hearts, nature, food, activities, objects, symbols
    public var id: String { rawValue }
}
