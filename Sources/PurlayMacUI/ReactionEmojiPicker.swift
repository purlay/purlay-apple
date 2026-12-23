#if os(macOS)
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Reactions use ordinary buttons so keyboard and assistive-technology activation stay native.
struct ReactionEmojiPicker: View {
    let selected: Set<String>
    let choose: (String) -> Void
    @AppStorage("reactions.recentEmoji") private var storedRecent = ""
    @State private var query = ""
    @State private var category: EmojiCategory?
    @FocusState private var searching: Bool
    @Environment(\.dismiss) private var dismiss

    /// Square cells of one size, so what is under the pointer is the same shape for every emoji, whatever its glyph's width.
    static let cell: Double = 34
    private let columns = Array(repeating: GridItem(.fixed(Self.cell), spacing: Spacing.space1), count: 8)
    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        // Matched once per draw, and handed to everything below that needs it.
        let results = ReactionEmojiCatalog.matching(query, category: category)
        VStack(alignment: .leading, spacing: Spacing.space3) {
            HStack {
                Text("Add Reaction").font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Label {
                        Text(SharedWords.close)
                    } icon: {
                        Image(systemName: "xmark")
                    }
                }
                .labelStyle(.iconOnly)
                .purlayActionButton(.ghost, compact: true, shape: .circle)
                .help("Close emoji picker")
            }
            TextField("Search emoji…", text: $query)
                .purlayTextField()
                .accessibilityLabel("Search emoji")
                .focused($searching)
                .onSubmit {
                    if isSearching, let first = results.first { select(first.symbol) }
                }
            Picker("Category", selection: $category) {
                Text("All Emoji").tag(nil as EmojiCategory?)
                ForEach(EmojiCategory.allCases) { category in
                    Text(SharedWords.name(of: category)).tag(Optional(category))
                }
            }
            .pickerStyle(.menu)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.space4) {
                        Color.clear.frame(height: 0).id("top")
                        if results.isEmpty {
                            ContentUnavailableView {
                                Label("No Emoji Found", systemImage: "magnifyingglass")
                            } description: {
                                Text("Try another name or choose All Emoji.")
                            }
                            .frame(maxWidth: .infinity, minHeight: 200)
                        } else if isSearching {
                            grid(results)
                        } else if let category {
                            section(Text(SharedWords.name(of: category)), emoji: results)
                        } else {
                            let recent = ReactionEmojiCatalog.recent(storedRecent)
                            if !recent.isEmpty { section(Text(SharedWords.recentEmoji), emoji: recent) }
                            section(
                                Text(SharedWords.suggestedReactions),
                                emoji: ReactionEmojiCatalog.quick.compactMap { symbol in
                                    ReactionEmojiCatalog.all.first { $0.symbol == symbol }
                                })
                            ForEach(EmojiCategory.allCases) { category in
                                section(
                                    Text(SharedWords.name(of: category)),
                                    emoji: ReactionEmojiCatalog.matching("", category: category))
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.bottom, Spacing.space2)
                }
                .onChange(of: query) { scroll.scrollTo("top", anchor: .top) }
                .onChange(of: category) { scroll.scrollTo("top", anchor: .top) }
            }
            .frame(height: 280)
        }
        .padding(Spacing.space4)
        .frame(width: 344)
        .onAppear { searching = true }
        .onExitCommand { dismiss() }
    }

    private func section(_ title: Text, emoji: [ReactionEmoji]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            title.font(.caption.weight(.semibold)).foregroundStyle(Brand.inkMuted)
                .accessibilityAddTraits(.isHeader)
            grid(emoji)
        }
    }

    private func grid(_ emoji: [ReactionEmoji]) -> some View {
        LazyVGrid(columns: columns, spacing: Spacing.space1) {
            ForEach(emoji) { entry in
                ReactionEmojiButton(entry: entry, selected: selected.contains(entry.symbol)) {
                    select(entry.symbol)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func select(_ symbol: String) {
        storedRecent = ReactionEmojiCatalog.recording(symbol, in: storedRecent)
        choose(symbol)
    }
}

private struct ReactionEmojiButton: View {
    let entry: ReactionEmoji
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Text(entry.symbol)
                .font(.system(size: 22))
                .frame(width: ReactionEmojiPicker.cell, height: ReactionEmojiPicker.cell, alignment: .center)
                .background {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(selected ? Brand.accentSoft : Brand.navHover)
                        .opacity(selected || hovering ? 1 : 0)
                }
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: Radius.radiusMd)
                            .stroke(Colors.accent.style, lineWidth: Stroke.strokeHairline)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .help(entry.name)
        .accessibilityLabel(entry.name)
        .accessibilityValue(selected ? Text("Reacted") : Text("Not reacted"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
#endif
