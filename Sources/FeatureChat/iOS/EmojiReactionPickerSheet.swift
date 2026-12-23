import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct EmojiReactionPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("reactions.recentEmoji") private var storedRecent = ""

    let selected: Set<String>
    let words: ChatStrings
    let onSelect: (String) -> Void

    @State private var query = ""
    @State private var category: EmojiCategory?

    private let columns = [GridItem(.adaptive(minimum: Size.sizeTouch), spacing: Spacing.space1)]

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        let results = ReactionEmojiCatalog.matching(query, category: category)
        NavigationStack {
            VStack(spacing: 0) {
                categoryBar
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Spacing.space4) {
                        if results.isEmpty {
                            ContentUnavailableView {
                                Label {
                                    Text(words.noEmojiFound)
                                } icon: {
                                    Image(systemName: "magnifyingglass")
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 200)
                        } else if isSearching {
                            emojiGrid(results)
                        } else if let category {
                            emojiSection(Text(SharedWords.name(of: category)), emoji: results)
                        } else {
                            let recent = ReactionEmojiCatalog.recent(storedRecent)
                            if !recent.isEmpty {
                                emojiSection(Text(words.recentlyUsed), emoji: recent)
                            }
                            let quick = ReactionEmojiCatalog.quick.compactMap { symbol in
                                ReactionEmojiCatalog.all.first { $0.symbol == symbol }
                            }
                            emojiSection(Text(words.quickReactions), emoji: quick)
                            ForEach(EmojiCategory.allCases) { item in
                                emojiSection(
                                    Text(SharedWords.name(of: item)),
                                    emoji: ReactionEmojiCatalog.matching("", category: item))
                            }
                        }
                    }
                    .padding(Spacing.space4)
                }
            }
            .purlayCanvas()
            .navigationTitle(Text(words.addReaction))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .searchable(text: $query, prompt: Text(words.searchEmoji))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .purlayAnimation(.snappy, value: category)
        .sensoryFeedback(.selection, trigger: category)
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space2) {
                categoryChip(title: Text(words.allEmoji), selected: category == nil) {
                    category = nil
                }
                ForEach(EmojiCategory.allCases) { item in
                    categoryChip(title: Text(SharedWords.name(of: item)), selected: category == item) {
                        category = item
                    }
                }
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space2)
        }
    }

    private func categoryChip(title: Text, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? Brand.onAccent : Brand.ink)
                .padding(.horizontal, Spacing.space3)
                .frame(minHeight: 32)
                .background(selected ? Brand.accent : Brand.surface200, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(
                            selected ? Color.clear : Brand.hairline(contrast),
                            lineWidth: Stroke.strokeHairline)
                }
                .frame(minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func emojiSection(_ title: Text, emoji: [ReactionEmoji]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            title
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.subtleInk(contrast))
                .accessibilityAddTraits(.isHeader)
            emojiGrid(emoji)
        }
    }

    private func emojiGrid(_ emoji: [ReactionEmoji]) -> some View {
        LazyVGrid(columns: columns, spacing: Spacing.space1) {
            ForEach(emoji) { entry in
                let isSelected = selected.contains(entry.symbol)
                Button {
                    storedRecent = ReactionEmojiCatalog.recording(entry.symbol, in: storedRecent)
                    onSelect(entry.symbol)
                    dismiss()
                } label: {
                    Text(verbatim: entry.symbol)
                        .font(.title2)
                        .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                        .background(
                            isSelected ? Brand.accentSubtle : Color.clear,
                            in: .rect(cornerRadius: Radius.radiusMd)
                        )
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous)
                                    .strokeBorder(Brand.accentText, lineWidth: Stroke.strokeHairline)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
                .accessibilityLabel(Text(verbatim: entry.name))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
