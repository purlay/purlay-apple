import Foundation
import PurlayKit

extension SharedWords {
    public static let recentEmoji = LocalizedStringResource("Recent Emoji", bundle: .module)
    public static let suggestedReactions = LocalizedStringResource("Suggested Reactions", bundle: .module)

    /// The name of a group of emoji in the reaction picker.
    public static func name(of category: EmojiCategory) -> LocalizedStringResource {
        switch category {
        case .smileys: LocalizedStringResource("Faces & People", bundle: .module)
        case .hearts: LocalizedStringResource("Hearts", bundle: .module)
        case .nature: LocalizedStringResource("Nature", bundle: .module)
        case .food: LocalizedStringResource("Food & Drink", bundle: .module)
        case .activities: LocalizedStringResource("Activities", bundle: .module)
        case .objects: LocalizedStringResource("Travel & Objects", bundle: .module)
        case .symbols: LocalizedStringResource("Symbols & Flags", bundle: .module)
        }
    }
}
