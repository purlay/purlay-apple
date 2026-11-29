import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Search across the workspace's messages: it answers as the person types, narrows by where, from whom and when, and marks
/// the words it found in each result.
struct SearchView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.purlayListBesideDetail) private var besideDetail
    /// The person's text size, before the search bar's cap: the page's content keeps it.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The message this list last opened: beside it on iPad, its row is marked as the one shown.
    @State private var opened: Uuid?
    let model: AppModel
    let onOpenMessage: (Uuid) -> Void

    @State private var query = ""

    /// How long typing rests before the server is asked, so a word costs one search and not one per letter.
    private static let typingPause = Duration.milliseconds(300)

    var body: some View {
        content
            .purlayTopFilterBar { filterBar }
            .purlayCanvas()
            // Only the bar is capped (below): what the page shows is read at the size the person chose.
            .environment(\.dynamicTypeSize, dynamicTypeSize)
            .navigationTitle(Text(SharedWords.search))
            #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
            #endif
            // The page's own control: always shown, at every text size (the automatic drawer started folded at the largest).
            .searchable(
                text: $query, placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text(Words.searchMessagesPlaceholder)
            )
            #if os(iOS)
        .textInputAutocapitalization(.never)
        #endif
        .autocorrectionDisabled()
        .onSubmit(of: .search) {
            Task {
                // What is typed may already be found; asking again would throw that answer away.
                if typedWords != model.searchQuery || model.searchStatus != .done { await model.search(query) }
                model.rememberSearch()
            }
        }
        .task(id: query) { await searchAsTyped() }
        .onAppear { model.openSearch() }
        .purlayAnimation(.smooth, value: model.searchStatus)
        // The system's search bar, as the bar's other controls (the account's initials): at the largest sizes its field and
        // Close button grew past a third of the screen's width while the words in the field stayed small.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Asks for what is typed once typing rests. The same words are not asked for twice, so coming back to the tab keeps
    /// what was found.
    private func searchAsTyped() async {
        let typed = typedWords
        guard typed != model.searchQuery else { return }
        if !typed.isEmpty {
            try? await Task.sleep(for: Self.typingPause)
            // Return may have asked for the same words while this rested.
            guard !Task.isCancelled, typed != model.searchQuery else { return }
        }
        await model.search(query)
    }

    private var typedWords: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Something is typed, but fewer letters than the server searches for: the screen says so instead of looking idle.
    private var isTooShort: Bool {
        !typedWords.isEmpty && typedWords.count < ContractConstants.searchQueryMin && !model.searchHasFilters
    }

    /// The filters a past search was made within, so two searches for the same words can be told apart.
    private func filterSummary(_ recent: MessageSearch) -> [String] {
        var parts: [String] = []
        if let channel = recent.channelID.flatMap({ model.chat.channels[$0] }) { parts.append(channel.title) }
        if let sender = recent.senderID.flatMap({ id in model.workspacePeople.first { $0.id == id } }) {
            parts.append(sender.displayName)
        }
        let period = SearchPeriod.showing(since: recent.filters?.since, now: Date())
        if period != .anyTime { parts.append(String(localized: period.words)) }
        return parts
    }

    /// Every filter off and the words kept, in one search.
    private func resetFilters() {
        Task { await model.runSearch(SearchCriteria(q: model.searchQuery)) }
    }

    // MARK: Filters

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space2) {
                channelFilter
                senderFilter
                periodFilter
                if model.searchHasFilters {
                    Button {
                        resetFilters()
                    } label: {
                        Text(Words.resetFilters)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Brand.accentText)
                            .padding(.horizontal, Spacing.space2)
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("search.filter.reset")
                }
            }
            .padding(.horizontal, Spacing.space4)
        }
        .scrollClipDisabled()
        .padding(.bottom, Spacing.space1)
    }

    private var channelFilter: some View {
        let chosen = model.searchChannelID.flatMap { model.chat.channels[$0] }
        return Menu {
            Picker(
                selection: Binding(
                    get: { model.searchChannelID },
                    set: { channel in
                        Task { await model.setSearchFilters(channel: channel, sender: model.searchSenderID) }
                    })
            ) {
                Text(Words.anyChannel).tag(nil as Uuid?)
                ForEach(model.channels.filter { $0.state != nil }, id: \.id) { channel in
                    Text(verbatim: channel.title).tag(Optional(channel.id))
                }
            } label: {
                Text(Words.anyChannel)
            }
        } label: {
            filterChip(
                symbol: "number", title: chosen.map { Text(verbatim: $0.title) } ?? Text(Words.anyChannel),
                isSet: chosen != nil)
        }
        .accessibilityIdentifier("search.filter.channel")
    }

    private var senderFilter: some View {
        let chosen = model.searchSenderID.flatMap { id in model.workspacePeople.first { $0.id == id } }
        return Menu {
            Picker(
                selection: Binding(
                    get: { model.searchSenderID },
                    set: { sender in
                        Task { await model.setSearchFilters(channel: model.searchChannelID, sender: sender) }
                    })
            ) {
                Text(Words.fromAnyone).tag(nil as Uuid?)
                ForEach(model.workspacePeople, id: \.id) { person in
                    Text(verbatim: person.displayName).tag(Optional(person.id))
                }
            } label: {
                Text(Words.fromAnyone)
            }
        } label: {
            filterChip(
                symbol: "person", title: chosen.map { Text(verbatim: $0.displayName) } ?? Text(Words.fromAnyone),
                isSet: chosen != nil)
        }
        .accessibilityIdentifier("search.filter.sender")
    }

    private var periodFilter: some View {
        let shown = SearchPeriod.showing(since: model.searchFilters.since, now: Date())
        return Menu {
            Picker(
                selection: Binding(
                    get: { shown },
                    set: { next in
                        var filters = model.searchFilters
                        filters.since = next.since(from: Date())
                        Task { await model.setSearchFilters(filters) }
                    })
            ) {
                ForEach(SearchPeriod.allCases, id: \.self) { choice in
                    Text(choice.words).tag(choice)
                }
            } label: {
                Text(SearchPeriod.anyTime.words)
            }
        } label: {
            filterChip(symbol: "calendar", title: Text(shown.words), isSet: shown != .anyTime)
        }
        .accessibilityIdentifier("search.filter.period")
    }

    private func filterChip(symbol: String, title: Text, isSet: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
            title
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.bold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(isSet ? Brand.onAccent : Brand.ink)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .background(isSet ? Brand.accent : Brand.surface000, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(isSet ? Color.clear : Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
        .frame(minHeight: Size.sizeTouch)
        .contentShape(Rectangle())
        .accessibilityAddTraits(isSet ? .isSelected : [])
    }

    // MARK: Results

    @ViewBuilder
    private var content: some View {
        switch model.searchStatus {
        case .idle:
            if isTooShort {
                ContentUnavailableView {
                    Label {
                        Text(SharedWords.search)
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                } description: {
                    Text(Words.searchTooShort(ContractConstants.searchQueryMin))
                }
            } else if model.recentSearches.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(SharedWords.search)
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                } description: {
                    Text(Words.searchHint)
                }
            } else {
                recents
            }
        case .searching:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed, .refused:
            ContentUnavailableView {
                Label {
                    Text(Words.searchLoadFailed)
                } icon: {
                    Image(systemName: "exclamationmark.magnifyingglass")
                }
            } actions: {
                Button {
                    Task { await model.search(query) }
                } label: {
                    Text(EngineWords.tryAgain)
                }
                .purlayButton(.primary)
            }
        case .done:
            if model.searchResults.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.noMatchingResults)
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                } actions: {
                    if model.searchHasFilters {
                        Button {
                            resetFilters()
                        } label: {
                            Text(Words.resetFilters)
                        }
                        .purlayButton(.secondary)
                    }
                }
            } else {
                results
            }
        }
    }

    private var recents: some View {
        List {
            Section {
                ForEach(model.recentSearches, id: \.self) { recent in
                    Button {
                        query = recent.query
                        Task { await model.repeatSearch(recent) }
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: recent.query)
                                    .foregroundStyle(Brand.ink)
                                let filters = filterSummary(recent)
                                if !filters.isEmpty {
                                    Text(verbatim: filters.joined(separator: " · "))
                                        .font(.caption)
                                        .foregroundStyle(Brand.subtleInk(contrast))
                                }
                            }
                        } icon: {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                        .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                }
            } header: {
                HStack {
                    Text(Words.recentQueries)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.quietInk(contrast))
                        .textCase(nil)
                    Spacer()
                    Button {
                        model.clearRecentSearches()
                    } label: {
                        Text(Words.clearRecentQueries)
                            .font(.subheadline)
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Brand.accentText)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    private var results: some View {
        List {
            ForEach(model.searchResults, id: \.id) { message in
                Button {
                    model.rememberSearch()
                    opened = message.id
                    Task {
                        await model.openMessage(message)
                        onOpenMessage(message.channelId)
                    }
                } label: {
                    resultRow(message)
                }
                .buttonStyle(.plain)
                .purlaySelectableRow(besideDetail && opened == message.id)
            }
            if model.searchHasMore {
                // The next page is read when the end of this one comes into view.
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: Size.sizeTouch)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .task(id: model.searchCursor) { await model.loadMoreResults() }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
    }

    private func resultRow(_ message: Message) -> some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            MessageMetaLine(
                sender: message.sender?.displayName ?? String(localized: Words.unknownSender),
                channel: model.chat.channels[message.channelId], date: message.createdAt.date)
            Text(SearchHighlight.marked(message.content, query: model.searchQuery))
                .font(.body)
                .foregroundStyle(Brand.ink)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// How far back a search looks.
enum SearchPeriod: CaseIterable, Sendable {
    case anyTime
    case pastDay
    case pastWeek
    case pastMonth

    private static let secondsInDay: TimeInterval = 86_400

    var words: LocalizedStringResource {
        switch self {
        case .anyTime: Words.anyTime
        case .pastDay: Words.pastDay
        case .pastWeek: Words.pastWeek
        case .pastMonth: Words.pastMonth
        }
    }

    private var days: Double? {
        switch self {
        case .anyTime: nil
        case .pastDay: 1
        case .pastWeek: 7
        case .pastMonth: 30
        }
    }

    /// The period a search's start says: the shortest one that reaches back that far, so a search made again from the
    /// recent ones shows the limit it still has. No start is any time.
    static func showing(since: Timestamp?, now: Date) -> SearchPeriod {
        guard let since else { return .anyTime }
        let elapsed = now.timeIntervalSince(since.date) / secondsInDay
        return [SearchPeriod.pastDay, .pastWeek].first { ($0.days ?? 0) >= elapsed.rounded(.down) } ?? .pastMonth
    }

    /// The earliest moment the period keeps, counted back from `now`; none for any time.
    func since(from now: Date) -> Timestamp? {
        return days.map { Timestamp(now.addingTimeInterval(-$0 * Self.secondsInDay)) }
    }
}

/// A result's text with the words that were searched for marked in it.
enum SearchHighlight {
    /// The message as inline text, with each searched word on the match colour wherever it occurs, whatever the case or
    /// the accents. A message that is not valid Markdown is shown as typed.
    static func marked(_ content: String, query: String) -> AttributedString {
        var text =
            (try? AttributedString(
                markdown: content,
                options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(content)
        for range in ranges(of: query, in: text) {
            text[range].backgroundColor = Brand.match
        }
        return text
    }

    static func ranges(of query: String, in text: AttributedString) -> [Range<AttributedString.Index>] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        var found: [Range<AttributedString.Index>] = []
        for word in words {
            var start = text.startIndex
            while start < text.endIndex,
                let range = text[start...].range(of: word, options: [.caseInsensitive, .diacriticInsensitive])
            {
                found.append(range)
                start = range.upperBound
            }
        }
        return found
    }
}
