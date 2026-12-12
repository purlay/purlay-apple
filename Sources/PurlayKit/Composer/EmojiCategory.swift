import Foundation

/// Categories in `ReactionEmojiCatalog`.
public enum EmojiCategory: String, CaseIterable, Identifiable, Sendable {
    case smileys, hearts, nature, food, activities, objects, symbols
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .smileys: "Faces & People"
        case .hearts: "Hearts"
        case .nature: "Nature"
        case .food: "Food & Drink"
        case .activities: "Activities"
        case .objects: "Travel & Objects"
        case .symbols: "Symbols & Flags"
        }
    }
}
