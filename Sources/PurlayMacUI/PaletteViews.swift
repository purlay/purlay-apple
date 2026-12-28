#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// `⌘K`: the way to anywhere. Type a name and Return; the arrows move; Escape closes. Whatever was typed, the last row searches messages for
/// it, so a query never ends in nothing (D-157).
struct PaletteSheet: View {
    let model: AppModel

    private func dismiss() { model.paletteOpen = false }
    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool

    private var entries: [PaletteEntry] {
        Palette.entries(
            query: query, channels: Array(model.chat.channels.values), people: model.workspacePeople,
            selfID: model.me?.user.id, projects: model.projectsAvailable ? model.projects : [],
            workItems: model.projectsAvailable ? cachedWorkItems : [])
    }

    /// The items already read (a project's, My Work, No Project): a key typed is named from them without asking the server.
    private var cachedWorkItems: [WorkItem] {
        Array(model.workItemsByProject.values.joined()) + model.noProjectItems + model.myWorkItems
    }

    var body: some View {
        // Ranked once per draw and handed to the keys, which would otherwise rank every channel and person again on each press.
        // Not kept in state: the model's channels and people have no cheap revision, and a kept copy could go stale.
        let rows = entries
        VStack(spacing: 0) {
            HStack(spacing: Spacing.space3) {
                Image(systemName: "magnifyingglass").foregroundStyle(Brand.inkMuted).imageScale(.large)
                TextField(prompt, text: $query)
                    .textFieldStyle(.plain)
                    .font(Typography.title.font.weight(.regular))
                    .focused($focused)
            }
            .padding(Spacing.space4)
            .onSubmit { choose(in: rows) }
            .onKeyPress(.upArrow) { move(-1, in: rows.count) }
            .onKeyPress(.downArrow) { move(1, in: rows.count) }
            .onChange(of: query) { _, _ in selected = 0 }
            Divider()
            if rows.isEmpty {
                EmptyState(
                    "Nothing Here Yet", systemImage: "number",
                    description: Text("Type at least three letters to search messages.")
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    List(
                        Array(rows.enumerated()), id: \.element.id,
                        selection: Binding(
                            get: { rows.indices.contains(selected) ? rows[selected].id : nil },
                            set: { id in if let at = rows.firstIndex(where: { $0.id == id }) { selected = at } })
                    ) { _, row in
                        Button {
                            run(row)
                        } label: {
                            PaletteRow(entry: row)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .onChange(of: selected) { _, at in if rows.indices.contains(at) { proxy.scrollTo(rows[at].id) } }
                }
            }
        }
        .frame(
            maxWidth: Size.sizePalette, minHeight: Size.sizeMembers,
            maxHeight: Size.sizePaletteList + Size.sizeHeader * 1.5
        )
        // Focus is taken once the sheet is on screen: asked for as it appears, it is not given.
        .task {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            focused = true
        }
        .onExitCommand { dismiss() }
    }

    private func move(_ step: Int, in count: Int) -> KeyPress.Result {
        guard count > 0 else { return .handled }
        selected = (selected + step + count) % count
        return .handled
    }

    private func choose(in rows: [PaletteEntry]) {
        if rows.indices.contains(selected) { run(rows[selected]) }
    }

    private func run(_ entry: PaletteEntry) {
        dismiss()
        switch entry.target {
        case .channel(let id):
            Task {
                if let channel = model.chat.channels[id], channel.state == nil {
                    await model.join(channel)
                } else {
                    await model.showChannel(id)
                }
            }
        case .conversation(let id): Task { await model.showChannel(id) }
        case .person(let user): Task { await model.openConversation(with: [user]) }
        case .search(let words): model.openSearch(words)
        case .project(let id): Task { await model.openProjects(section: .project(id)) }
        case .workItem(let key): Task { await model.openWorkItem(key: key) }
        }
    }

    /// Where Projects runs, the field says it finds work too.
    private var prompt: LocalizedStringKey {
        model.projectsAvailable
            ? "Jump to a channel, a person, a project or an item, or search"
            : "Jump to a channel or a person, or search"
    }
}

private struct PaletteRow: View {
    let entry: PaletteEntry
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(Brand.inkMuted).frame(width: 18)
            if case .search = entry.target {
                Text("Search messages for “\(entry.title)”").foregroundStyle(Brand.ink)
            } else {
                Text(name).foregroundStyle(Brand.ink)
                if let subtitle = entry.subtitle, !subtitle.isEmpty {
                    Text(subtitle).foregroundStyle(Brand.inkMuted).lineLimit(1)
                }
            }
            Spacer()
            if !entry.joined { Text("Not joined").font(.caption).foregroundStyle(Brand.inkMuted) }
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, Spacing.space1_5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }

    /// A channel's symbol is the hash, so its name does not carry one a second time.
    private var name: String {
        if case .channel = entry.target, entry.title.hasPrefix("# ") { return String(entry.title.dropFirst(2)) }
        return entry.title
    }

    private var symbol: String {
        switch entry.target {
        case .channel: "number"
        case .conversation: "bubble.left.and.bubble.right"
        case .person: "person"
        case .search: "magnifyingglass"
        case .project: "folder"
        case .workItem: "checklist"
        }
    }
}

/// What was found: the words as typed, newest first, a page at a time; choosing one goes to it, in its channel, with the feed read around it.
struct SearchSheet: View {
    let model: AppModel

    private func dismiss() { model.searchOpen = false }
    @State private var query = ""
    @State private var pending: Task<Void, Never>?
    @FocusState private var focused: Bool
    @State private var filtersShown = false
    @State private var savingName = ""
    @State private var savingID: Uuid?
    @State private var saving = false
    @State private var renaming: SavedSearch?
    @State private var renamingName = ""
    @State private var deleting: SavedSearch?
    /// What the "In" and "From" pickers offer, put in order once and again only when the workspace's people or channels change: not
    /// at every key typed, and in the person's own language's order (Çağlar before Zeynep, not after).
    @State private var scope = SearchScope()
    @State private var savedFailure: SavedSearchFailure?
    /// The model guards against a second page asked twice but does not say it is loading one; this greys the button meanwhile.
    @State private var loadingMore = false
    @State private var savedMenuHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Brand.inkMuted)
                TextField("Search messages", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focused)
                    .onSubmit(run)
                if !query.isEmpty || model.searchHasFilters {
                    Button("Clear Search", systemImage: "xmark.circle.fill") {
                        pending?.cancel()
                        model.clearSearch()
                        query = ""
                    }
                    .labelStyle(.iconOnly)
                    .purlayActionButton(.ghost, compact: true, shape: .circle)
                    .help("Clear search and filters")
                }
            }
            ViewThatFits(in: .horizontal) {
                filterControlsRow
                ScrollView(.horizontal) {
                    filterControlsRow
                }
                .scrollIndicators(.hidden)
            }
            if let savedFailure {
                HStack {
                    Label(Words.savedSearchFailure(savedFailure), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Brand.inkMuted)
                    Spacer()
                    Button {
                        self.savedFailure = nil
                    } label: {
                        Text(EngineWords.dismiss)
                    }.buttonStyle(.link)
                }
                .font(.caption)
            }
            Divider()
            content
        }
        .alert("Save Search", isPresented: $saving) {
            TextField("Name", text: $savingName)
            Button("Save") { save() }
                .disabled(savingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: {
            Text("A saved search keeps its words and filters, not its results.")
        }
        .alert(
            "Rename Saved Search",
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
            presenting: renaming
        ) { saved in
            TextField("Name", text: $renamingName)
            Button("Rename") { rename(saved) }
                .disabled(renamingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        }
        .task(id: SearchScope.Signature(channels: model.chat.channels.count, people: model.workspacePeople.count)) {
            scope = SearchScope(channels: Array(model.chat.channels.values), people: model.workspacePeople)
        }
        .alert(
            "Delete This Saved Search?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { saved in
            Button(role: .destructive) {
                delete(saved)
            } label: {
                Text(SharedWords.delete)
            }
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: { saved in
            Text("“\(saved.name)” will be removed from every device. Its words and filters cannot be brought back.")
        }
        .padding(Spacing.space4)
        .frame(
            maxWidth: Size.sizeDialogLg, minHeight: Size.sizeMembers,
            maxHeight: Size.sizePaletteList + Size.sizeHeader * 2
        )
        .task {
            query = model.searchInput
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            focused = true
        }
        .onChange(of: query) { _, new in
            // What the sheet was opened with is already being searched for.
            if new.trimmingCharacters(in: .whitespacesAndNewlines) == model.searchQuery, model.searchStatus != .idle {
                return
            }
            // Searched for a moment after the last key, not at every one.
            pending?.cancel()
            pending = Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { await model.search(new) }
            }
        }
        .onDisappear {
            pending?.cancel()
            model.rememberSearch()
            model.cancelSearch()
        }
        .onExitCommand { dismiss() }
    }

    private var filterControlsRow: some View {
        HStack {
            Picker(
                "In",
                selection: Binding(
                    get: { model.searchChannelID },
                    set: { channel in
                        pending?.cancel()
                        pending = Task {
                            await model.setSearchFilters(channel: channel, sender: model.searchSenderID)
                        }
                    })
            ) {
                Text("All conversations").tag(nil as Uuid?)
                ForEach(scope.channels, id: \.id) { channel in
                    Text(Words.channelLabel(channel)).tag(Optional(channel.id))
                }
            }
            Picker(
                "From",
                selection: Binding(
                    get: { model.searchSenderID },
                    set: { sender in
                        pending?.cancel()
                        pending = Task {
                            await model.setSearchFilters(channel: model.searchChannelID, sender: sender)
                        }
                    })
            ) {
                Text("Anyone").tag(nil as Uuid?)
                ForEach(scope.people, id: \.id) { person in
                    Text(person.displayName).tag(Optional(person.id))
                }
            }
            filtersButton
            savedMenu
        }
    }

    private func run() {
        pending?.cancel()
        Task { await model.search(query) }
    }

    private var filtersButton: some View {
        let count = model.searchFilters.count
        return Button {
            filtersShown.toggle()
        } label: {
            Label(
                count == 0 ? "Filters" : "Filters (\(count))",
                systemImage: count == 0
                    ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .purlayActionButton(.secondary, compact: true)
        .help("Thread status, content, questions, a repository and dates")
        .popover(isPresented: $filtersShown, arrowEdge: .bottom) {
            SearchFiltersPopover(model: model) { filters in
                pending?.cancel()
                pending = Task { await model.setSearchFilters(filters) }
            }
        }
    }

    private var savedMenu: some View {
        Menu {
            Button("Save Search…") {
                savingName = ""
                if savingID == nil { savingID = model.newSavedSearchID() }
                saving = true
            }
            .disabled(!model.canSaveSearch)
            if !model.savedSearches.isEmpty {
                Section("Saved Searches") {
                    ForEach(model.savedSearches, id: \.id) { saved in
                        Button(saved.name) { runSaved(saved) }
                    }
                }
            }
        } label: {
            Label("Saved Searches", systemImage: "bookmark")
                .font(.callout.weight(.medium))
                .foregroundStyle(Brand.ink)
                .padding(.horizontal, Spacing.space2_5)
                .frame(minHeight: Size.sizeControlS)
                .background(
                    savedMenuHovering ? Brand.navHover : Brand.surfaceRaised2,
                    in: .rect(cornerRadius: Radius.radiusControl)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusControl)
                        .strokeBorder(
                            savedMenuHovering ? Brand.buttonEdgeHover : Brand.buttonEdge,
                            lineWidth: Stroke.strokeHairline
                        )
                }
                .contentShape(.rect(cornerRadius: Radius.radiusControl))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { savedMenuHovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: savedMenuHovering)
        .help("Save this search, or run a saved one")
    }

    private func runSaved(_ saved: SavedSearch) {
        pending?.cancel()
        query = saved.query.q
        pending = Task { await model.runSearch(saved.query) }
    }

    private func save() {
        let id = savingID ?? model.newSavedSearchID()
        savingID = id
        let name = savingName
        Task {
            do throws(SavedSearchFailure) {
                try await model.saveSearch(id: id, name: name)
                // Kept until the save is known: a retry after a lost answer replaces the same one.
                savingID = nil
                savedFailure = nil
            } catch {
                savedFailure = error
            }
        }
    }

    private func rename(_ saved: SavedSearch) {
        let name = renamingName
        Task {
            do throws(SavedSearchFailure) {
                try await model.renameSavedSearch(saved, to: name)
                savedFailure = nil
            } catch {
                savedFailure = error
            }
        }
    }

    private func delete(_ saved: SavedSearch) {
        Task {
            do throws(SavedSearchFailure) {
                try await model.deleteSavedSearch(saved)
                savedFailure = nil
            } catch {
                savedFailure = error
            }
        }
    }

    private func summary(_ parts: [String]) -> some View {
        Text(parts.joined(separator: " · ")).font(.caption).foregroundStyle(Brand.inkMuted).lineLimit(1)
    }

    @ViewBuilder
    private var content: some View {
        switch model.searchStatus {
        case .idle where !model.recentSearches.isEmpty || !model.savedSearches.isEmpty:
            List {
                if !model.savedSearches.isEmpty {
                    Section("Saved Searches") {
                        ForEach(model.savedSearches, id: \.id) { saved in
                            SearchHoverRow {
                                runSaved(saved)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Label(saved.name, systemImage: "bookmark")
                                    let parts =
                                        (saved.query.q.isEmpty ? [] : ["“\(saved.query.q)”"])
                                        + Words.searchSummary(saved.query, model: model)
                                    if !parts.isEmpty { summary(parts) }
                                }
                            }
                            .listRowBackground(Color.clear)
                            .contextMenu {
                                Button("Rename…") {
                                    renamingName = saved.name
                                    renaming = saved
                                }
                                Button(role: .destructive) {
                                    deleting = saved
                                } label: {
                                    Text(SharedWords.delete)
                                }
                            }
                        }
                    }
                }
                if !model.recentSearches.isEmpty {
                    Section {
                        ForEach(model.recentSearches, id: \.self) { entry in
                            SearchHoverRow {
                                pending?.cancel()
                                query = entry.query
                                pending = Task { await model.repeatSearch(entry) }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    if entry.query.isEmpty {
                                        Label("Filters only", systemImage: "clock")
                                    } else {
                                        Label(entry.query, systemImage: "clock")
                                    }
                                    let parts = Words.searchSummary(
                                        channel: entry.channelID, sender: entry.senderID, filters: entry.filters,
                                        model: model)
                                    if !parts.isEmpty { summary(parts) }
                                }
                            }
                            .listRowBackground(Color.clear)
                        }
                    } header: {
                        HStack {
                            Text("Recent Searches")
                            Spacer()
                            Button("Clear History") { model.clearRecentSearches() }
                                .purlayActionButton(.ghost, compact: true)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        case .idle:
            EmptyState(
                "Search Messages", systemImage: "magnifyingglass",
                description: Text(
                    model.searchFilters.rangeIsInverted
                        ? "The end date must come after the start date."
                        : "Type at least three letters, or choose a filter. Results are newest first.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .searching where model.searchResults.isEmpty:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ContentUnavailableView {
                Label("Could Not Search", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Check your connection and try again.")
            } actions: {
                Button(action: run) { Text(EngineWords.tryAgain) }
                    .purlayActionButton(.primary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .refused:
            ContentUnavailableView {
                Label("These Filters Cannot Be Searched", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("Name a repository as owner/name, and make the end date come after the start date.")
            } actions: {
                Button("Show Filters") { filtersShown = true }
                    .purlayActionButton(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .done where model.searchResults.isEmpty && model.searchWorkItems.isEmpty:
            EmptyState.search(text: model.searchQuery).frame(maxWidth: .infinity, maxHeight: .infinity)
        default:
            List {
                if !model.searchWorkItems.isEmpty {
                    Section {
                        ForEach(model.searchWorkItems, id: \.id) { hit in
                            SearchHoverRow {
                                dismiss()
                                Task {
                                    await model.openProjects()
                                    await model.openWorkItem(id: hit.id)
                                }
                            } label: {
                                HStack(spacing: Spacing.space2) {
                                    Image(systemName: "ticket")
                                        .foregroundStyle(Brand.accentText)
                                    if let key = hit.key {
                                        Text(key)
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(Brand.accentText)
                                            .padding(.horizontal, Spacing.space1_5)
                                            .padding(.vertical, Spacing.space0_5)
                                            .background(Brand.accentSoft, in: .capsule)
                                    }
                                    Text(hit.title)
                                        .lineLimit(2)
                                }
                            }
                            .listRowBackground(Color.clear)
                        }
                    } header: {
                        Text(ProjectsWords.projects)
                    }
                }
                ForEach(model.searchResults, id: \.id) { message in
                    SearchHoverRow {
                        dismiss()
                        Task { await model.openMessage(message) }
                    } label: {
                        ResultRow(message: message, model: model)
                    }
                    .listRowBackground(Color.clear)
                }
                if model.searchHasMore {
                    Button("Show more") {
                        loadingMore = true
                        Task {
                            await model.loadMoreResults()
                            loadingMore = false
                        }
                    }
                    .purlayActionButton(.secondary)
                    .disabled(loadingMore || model.searchStatus != .done)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }
}

private struct SearchHoverRow<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            label()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.space2)
                .padding(.vertical, Spacing.space1_5)
                .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}

private struct ResultRow: View {
    let message: Message
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(model.chat.channels[message.channelId].map(Words.channelLabel) ?? "").font(.caption.bold())
                Text(message.sender?.displayName ?? "Purlay").font(.caption).foregroundStyle(Brand.inkMuted)
                Text(DateText.listed(message.createdAt.date)).font(.caption).foregroundStyle(Brand.inkMuted)
                if message.parentId != nil {
                    Text("reply").font(.caption).foregroundStyle(Brand.inkMuted)
                }
            }
            MessagePreview.text(message.content).lineLimit(3)
        }
        .padding(.vertical, 3)
    }
}

/// The channels and people the search filters offer, in the order of the person's language.
struct SearchScope {
    struct Signature: Hashable {
        let channels: Int
        let people: Int
    }

    var channels: [Channel] = []
    var people: [User] = []

    init() {}

    init(channels: [Channel], people: [User]) {
        self.channels = channels.sorted {
            Words.channelLabel($0).localizedStandardCompare(Words.channelLabel($1)) == .orderedAscending
        }
        self.people = people.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }
}
#endif
