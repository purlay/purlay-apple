#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

extension AppModel {
    /// The Inbox place: the inbox as last filtered, except on Mentions, which is a place of its own (D-438) and leaves for All.
    /// The sidebar, Go ▸ Inbox (⇧⌘I) and the toolbar all open it so.
    func openInboxPlace() async {
        if inboxCategory == .mentions {
            await openInbox(on: .all)
        } else {
            await openInbox()
        }
    }

    /// Leaves Projects for chat: the channel last open, else the sidebar's first, else the inbox. The Chat door and Go ▸ Chat.
    func returnToChat() async {
        if let channel = selectedChannel ?? sidebar.flatMap(\.channels).first?.id {
            await showChannel(channel)
        } else {
            await openInbox()
        }
    }
}

/// What the sidebar has chosen in Chat mode: Inbox, Open Topics, or a channel/DM.
enum SidebarSelection: Hashable {
    case inbox
    case unresolved
    case channel(Uuid)
}

struct SidebarView: View {
    let model: AppModel
    @Binding var selection: SidebarSelection?
    @Binding var sheet: ChannelSheet?
    @Binding var leaving: Channel?
    @SceneStorage("sidebar.folded") private var foldedStorage = ""
    @State private var archivedProjectsExpanded = false

    @State private var query = ""
    @State private var unreadOnly = false
    @State private var filtering = false
    @State private var searchHovering = false
    @State private var filterHovering = false
    @State private var organizing = false
    @FocusState private var filterFocused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var activeRowNamespace

    private var quiet: Bool { model.deepWorkEnds != nil }

    private func visible(_ channels: [Channel]) -> [Channel] {
        channels.filter {
            (!unreadOnly || $0.isUnread) && (query.isEmpty || $0.title.localizedStandardContains(query))
        }
    }

    private func returnToChat() {
        Task { await model.returnToChat() }
    }

    var body: some View {
        let sections = model.sidebar.map { (section: $0, rows: visible($0.channels)) }
        let nothingShown = sections.allSatisfy(\.rows.isEmpty)
        List {
            if model.projectsOpen {
                ProjectsSidebarSection(model: model, archivedExpanded: $archivedProjectsExpanded)
            } else {
                chatDestinations
                browseRow
                chatChannelSections(sections: sections, nothingShown: nothingShown)
            }
        }
        .listStyle(.sidebar)
        .scrollIndicators(.automatic)
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        .contentMargins(.bottom, Spacing.space4, for: .scrollContent)
        .accessibilityLabel("Workspace navigation")
        .environment(\.defaultMinListRowHeight, Size.sizeRow + Spacing.space1)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: selection)
        .animation(Motion.smooth.animation(reduceMotion: reduceMotion), value: model.projectsOpen)
        .safeAreaBar(edge: .top, spacing: 0) {
            topRailHeader
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            AccountFooter(model: model)
        }
        .modifier(SidebarSurface())
        .sheet(isPresented: $organizing) { SidebarOrganizer(model: model) }
    }

    private var topRailHeader: some View {
        VStack(spacing: Spacing.space2) {
            WorkspaceHeader(model: model, sheet: $sheet)
            if model.projectsAvailable && model.chatAvailable {
                ProductModeBar(model: model, returnToChat: returnToChat)
            }
            quickJumpBar
            if !model.projectsOpen && filtering {
                filterField
            }
            if !model.projectsOpen && unreadOnly {
                unreadOnlyBar
            }
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.top, Spacing.space2)
        .padding(.bottom, Spacing.space2)
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { PurlayFocus.clear() }
        }
    }

    private var quickJumpBar: some View {
        HStack(spacing: 0) {
            Button {
                model.paletteOpen = true
            } label: {
                HStack(spacing: Spacing.space2) {
                    Image(systemName: "magnifyingglass")
                    Text("Jump to…")
                    Spacer(minLength: Spacing.space1)
                    Text("⌘K")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(searchHovering ? Brand.ink : Brand.inkMuted)
                        .padding(.horizontal, Spacing.space1_5)
                        .padding(.vertical, Spacing.space0_5)
                        .background(Brand.surface200, in: .rect(cornerRadius: Radius.radiusSm))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.radiusSm)
                                .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                        }
                }
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(searchHovering ? Brand.ink : Brand.inkMuted)
                .padding(.leading, Spacing.space3)
                .padding(.trailing, model.projectsOpen ? Spacing.space3 : 0)
                .frame(maxWidth: .infinity, minHeight: Size.sizeControl + Spacing.space1)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Search messages, channels and people  ⌘K")
            .accessibilityLabel("Jump to…")

            if !model.projectsOpen {
                Rectangle()
                    .fill(Brand.borderSubtle)
                    .frame(width: Stroke.strokeHairline, height: Size.sizeIconMd)
                    .padding(.horizontal, Spacing.space1_5)
                PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 224) { isOpen in
                    Image(
                        systemName: unreadOnly
                            ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
                    )
                    .foregroundStyle(
                        unreadOnly ? Brand.accentText : (isOpen || filterHovering ? Brand.ink : Brand.inkMuted)
                    )
                    .frame(width: Size.sizeSmall, height: Size.sizeSmall)
                    .background(
                        isOpen || filterHovering ? Brand.navSelected : .clear,
                        in: .rect(cornerRadius: Radius.radiusChip)
                    )
                    .contentShape(.rect(cornerRadius: Radius.radiusChip))
                } content: { dismiss in
                    PurlayDropdownItem(
                        systemImage: "line.3.horizontal.decrease.circle",
                        isSelected: unreadOnly
                    ) {
                        unreadOnly.toggle()
                        dismiss()
                    } label: {
                        Text("Unread Channels Only")
                    }
                    PurlayDropdownItem(systemImage: "line.3.horizontal.decrease") {
                        filtering = true
                        filterFocused = true
                        dismiss()
                    } label: {
                        Text("Filter by Name…")
                    }
                    if unreadOnly || !query.isEmpty {
                        PurlayDropdownItem(systemImage: "arrow.uturn.backward") {
                            unreadOnly = false
                            query = ""
                            filtering = false
                            dismiss()
                        } label: {
                            Text("Show All Channels")
                        }
                    }
                    PurlayDropdownDivider()
                    PurlayDropdownItem(systemImage: "folder") {
                        organizing = true
                        dismiss()
                    } label: {
                        Text("Organize Sidebar…")
                    }
                }
                .fixedSize()
                .onHover { filterHovering = $0 }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: filterHovering)
                .padding(.trailing, Spacing.space1_5)
                .help("Filter and organize channels")
                .accessibilityLabel("Filter and organize channels")
            }
        }
        .background(
            searchHovering ? Brand.navHover : Brand.surfaceRaised2.opacity(0.92),
            in: .rect(cornerRadius: Radius.radiusMd)
        )
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusMd)
                .strokeBorder(
                    searchHovering ? Brand.borderDefault : Brand.navBorder,
                    lineWidth: Stroke.strokeHairline
                )
                .allowsHitTesting(false)
        }
        .onHover { searchHovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: searchHovering)
    }

    private var filterField: some View {
        HStack(spacing: Spacing.space2) {
            Image(systemName: "magnifyingglass").foregroundStyle(Brand.inkMuted)
            TextField("Channel or person", text: $query).textFieldStyle(.plain)
                .focused($filterFocused)
                .onExitCommand {
                    filtering = false
                    query = ""
                }
            Button {
                query = ""
                filtering = false
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel("Close Filter")
        }
        .font(.callout)
        .padding(.leading, Spacing.space2_5)
        .padding(.trailing, Spacing.space1)
        .padding(.vertical, Spacing.space1)
        .background(Brand.surfaceRaised2.opacity(0.92), in: .rect(cornerRadius: Radius.radiusMd))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusMd)
                .strokeBorder(Brand.navBorder, lineWidth: Stroke.strokeHairline)
        }
        .contentShape(.rect(cornerRadius: Radius.radiusMd))
        .onTapGesture { filterFocused = true }
    }

    private var unreadOnlyBar: some View {
        HStack {
            Label("Unread only", systemImage: "line.3.horizontal.decrease.circle")
            Spacer()
            Button {
                unreadOnly = false
            } label: {
                Image(systemName: "xmark")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .accessibilityLabel("Show All")
        }
        .font(.caption)
        .foregroundStyle(Brand.inkMuted)
        .padding(.horizontal, Spacing.space1)
        .padding(.bottom, Spacing.space1)
    }

    /// Chat's places as the web draws them (D-438): Inbox, Search, Mentions and Saved, then the Mac's other pages. A place counts
    /// only what waits for a moment (the inbox, reminders), never what is kept (saved messages, drafts).
    @ViewBuilder
    private var chatDestinations: some View {
        let otherPageOpen = model.savedOpen || model.draftsOpen
        Section {
            VStack(spacing: Spacing.space0_5) {
                DestinationRow(
                    title: SharedWords.inbox,
                    systemImage: model.attentionCount > 0 ? "tray.full.fill" : "tray",
                    selected: model.inboxOpen && model.inboxCategory != .mentions && !otherPageOpen,
                    count: model.attentionCount,
                    shortcut: "⇧⌘I",
                    activeNamespace: activeRowNamespace
                ) {
                    Task { await model.openInboxPlace() }
                }
                DestinationRow(
                    title: SharedWords.search,
                    systemImage: "magnifyingglass",
                    shortcut: "⇧⌘F",
                    activeNamespace: activeRowNamespace
                ) { model.openSearch() }
                DestinationRow(
                    title: SharedWords.mentions,
                    systemImage: "at",
                    selected: model.inboxOpen && model.inboxCategory == .mentions && !otherPageOpen,
                    activeNamespace: activeRowNamespace
                ) { Task { await model.openInbox(on: .mentions) } }
                DestinationRow(
                    title: "Saved Messages",
                    systemImage: "bookmark",
                    selected: model.savedOpen,
                    activeNamespace: activeRowNamespace
                ) { model.savedOpen = true }
                DestinationRow(
                    title: "Open Topics",
                    systemImage: "bubble.left.and.text.bubble.right",
                    selected: model.unresolvedOpen,
                    shortcut: "⌥⌘U",
                    activeNamespace: activeRowNamespace
                ) { selection = .unresolved }
                DestinationRow(
                    title: "Drafts",
                    systemImage: "square.and.pencil",
                    selected: model.draftsOpen,
                    shortcut: "⌥⇧⌘D",
                    activeNamespace: activeRowNamespace
                ) {
                    model.draftsOpen = true
                }
                if model.supportsReminders {
                    DestinationRow(
                        title: "Reminders",
                        systemImage: "bell.badge",
                        selected: model.remindersOpen,
                        count: model.reminderItems.count,
                        activeNamespace: activeRowNamespace
                    ) { model.remindersOpen = true }
                }
                if model.supportsScheduling {
                    DestinationRow(
                        title: "Scheduled",
                        systemImage: "clock",
                        selected: model.scheduledOpen,
                        activeNamespace: activeRowNamespace
                    ) {
                        model.scheduledOpen = true
                    }
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: -Spacing.space1, bottom: 2, trailing: -Spacing.space1))
        .listRowBackground(Color.clear)
    }

    private var browseRow: some View {
        Section {
            BrowseChannelsRow { sheet = .browse }
        }
        .listRowInsets(EdgeInsets(top: 2, leading: -Spacing.space1, bottom: 2, trailing: -Spacing.space1))
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private func chatChannelSections(sections: [(section: SidebarSection, rows: [Channel])], nothingShown: Bool)
        -> some View
    {
        ForEach(sections, id: \.section.id) { section, rows in
            if !rows.isEmpty || (section.channels.isEmpty && query.isEmpty && !unreadOnly) {
                ChatSidebarSectionView(
                    model: model,
                    section: section,
                    rows: rows,
                    quiet: quiet,
                    moveDisabled: unreadOnly || !query.isEmpty,
                    selection: $selection,
                    activeNamespace: activeRowNamespace,
                    foldedStorage: $foldedStorage,
                    sheet: $sheet,
                    leaving: $leaving,
                    organize: { organizing = true }
                )
            }
        }
        if nothingShown && query.isEmpty && !unreadOnly {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                Label("No channels yet", systemImage: "number")
                    .font(.callout.weight(.medium))
                Text("Browse the workspace's channels, or start a conversation.")
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
                HStack(spacing: Spacing.space2) {
                    Button("Browse Channels…") { sheet = .browse }
                        .purlayActionButton(.secondary, compact: true)
                    Button("New Conversation") { sheet = .conversation }
                        .purlayActionButton(.secondary, compact: true)
                }
            }
            .padding(.vertical, Spacing.space3)
            .listRowSeparator(.hidden)
        } else if nothingShown {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                Label(
                    unreadOnly ? "You're all caught up" : "No matching channels",
                    systemImage: unreadOnly ? "checkmark.circle" : "magnifyingglass"
                )
                .font(.callout.weight(.medium))
                Text(unreadOnly ? "New messages will appear here." : "Try another channel or person's name.")
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
                Button("Show All Channels") {
                    query = ""
                    unreadOnly = false
                }
                .purlayActionButton(.secondary, compact: true)
            }
            .padding(.vertical, Spacing.space3)
            .listRowSeparator(.hidden)
        }
    }
}

/// Manages section folding without constructing manual `Binding(get:set:)` closures inside `SidebarView.body`.
private struct ChatSidebarSectionView: View {
    let model: AppModel
    let section: SidebarSection
    let rows: [Channel]
    let quiet: Bool
    let moveDisabled: Bool
    @Binding var selection: SidebarSelection?
    let activeNamespace: Namespace.ID
    @Binding var foldedStorage: String
    @Binding var sheet: ChannelSheet?
    @Binding var leaving: Channel?
    let organize: () -> Void
    @State private var isExpanded = true

    private var serverCollapsed: Bool? {
        guard case .custom(let id, _) = section.kind else { return nil }
        return model.sidebarLayout.groups.first { $0.id == id }?.collapsed
    }

    private var foldedSet: Set<String> {
        Set(foldedStorage.split(separator: ",").map(String.init))
    }

    var body: some View {
        Section(isExpanded: $isExpanded) {
            ForEach(rows, id: \.id) { channel in
                SidebarChannelRow(
                    model: model,
                    channel: channel,
                    quiet: quiet,
                    selected: selection == .channel(channel.id),
                    activeNamespace: activeNamespace
                ) {
                    selection = .channel(channel.id)
                }
                .listRowInsets(EdgeInsets(top: 1.5, leading: -Spacing.space1, bottom: 1.5, trailing: -Spacing.space1))
                .listRowBackground(Color.clear)
                .contextMenu { ChannelMenu(model: model, channel: channel, leaving: $leaving) }
            }
            .onMove { from, to in model.reorderSidebarChannels(in: section.id, from: from, to: to) }
            .moveDisabled(moveDisabled)
            if section.channels.isEmpty {
                Text("Move conversations here using their menu.")
                    .font(.caption)
                    .foregroundStyle(Brand.inkMuted)
            }
        } header: {
            SectionHeader(kind: section.kind, sheet: $sheet, organize: organize)
                .contextMenu {
                    Button("Organize Sidebar…") { organize() }
                    Button("Reset Conversation Order") { model.resetSidebarChannelOrder(in: section.id) }
                }
        }
        .onAppear {
            if let serverCollapsed {
                isExpanded = !serverCollapsed
            } else {
                isExpanded = !foldedSet.contains(section.id)
            }
        }
        .onChange(of: serverCollapsed) { _, collapsed in
            if let collapsed, isExpanded == collapsed {
                isExpanded = !collapsed
            }
        }
        .onChange(of: isExpanded) { _, open in
            if case .custom(let id, _) = section.kind {
                let currentCollapsed = model.sidebarLayout.groups.first { $0.id == id }?.collapsed ?? false
                if currentCollapsed == open {
                    Task { await model.setSidebarGroupCollapsed(id, !open) }
                }
            } else {
                var set = foldedSet
                if open { set.remove(section.id) } else { set.insert(section.id) }
                let updated = set.sorted().joined(separator: ",")
                if updated != foldedStorage { foldedStorage = updated }
            }
        }
    }
}

private struct BrowseChannelsRow: View {
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space2 + Stroke.strokeFocus) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 14, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
                    .foregroundStyle(hovering ? Brand.ink : Brand.inkMuted)
                Text(SharedWords.browseChannels)
                Spacer(minLength: Spacing.space1)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(hovering ? Brand.inkMuted : Brand.inkSubtle)
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, Spacing.space2)
            .frame(minHeight: Size.sizeRow)
            .contentShape(.rect)
            .background(
                hovering ? Brand.navHover : .clear,
                in: .rect(cornerRadius: Radius.radiusMd)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .help("Discover public channels  ⇧⌘O")
    }
}

private struct DestinationRow: View {
    let title: LocalizedStringResource
    let systemImage: String
    var selected = false
    var count = 0
    var shortcut: String?
    var activeNamespace: Namespace.ID?
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let rowHeight: Double = Size.sizeRow

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space2 + Stroke.strokeFocus) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .symbolVariant(selected ? .fill : .none)
                    .foregroundStyle(selected ? Brand.accentText : (hovering ? Brand.ink : Brand.inkMuted))
                    .frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 14, weight: selected ? .semibold : .regular))
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)
                Spacer(minLength: Spacing.space2)
                if count > 0 {
                    PurlayBadge(Text(count > 99 ? "99+" : count.formatted()), prominent: selected)
                }
            }
            .padding(.horizontal, Spacing.space2)
            .frame(minHeight: Self.rowHeight)
            .contentShape(.rect)
            .background {
                if selected {
                    if let activeNamespace {
                        RoundedRectangle(cornerRadius: Radius.radiusMd)
                            .fill(Brand.navSelected)
                            .matchedGeometryEffect(id: "sidebar.chat.active", in: activeNamespace)
                    } else {
                        RoundedRectangle(cornerRadius: Radius.radiusMd)
                            .fill(Brand.navSelected)
                    }
                } else if hovering {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navHover)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: selected)
        .help(Text("\(Text(title))\(shortcut.map { "  \($0)" } ?? "")"))
        // The button stays the element, so VoiceOver says it is one and can press it; the label and the count are set on it.
        .accessibilityLabel(title)
        .accessibilityValue(count > 0 ? Text("\(count) waiting") : Text(""))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct SectionHeader: View {
    let kind: SidebarSection.Kind
    @Binding var sheet: ChannelSheet?
    let organize: () -> Void
    @State private var actionHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack {
            Text(Words.header(kind))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Brand.inkMuted)
            Spacer()
            switch kind {
            case .channels:
                PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 196) { isOpen in
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isOpen || actionHovering ? Brand.ink : Brand.inkMuted)
                        .frame(width: Size.sizeSmall, height: Size.sizeSmall)
                        .background(
                            isOpen ? Brand.navSelected : (actionHovering ? Brand.navHover : .clear),
                            in: .rect(cornerRadius: Radius.radiusChip)
                        )
                        .contentShape(.rect(cornerRadius: Radius.radiusChip))
                } content: { dismiss in
                    PurlayDropdownItem(systemImage: "plus") {
                        sheet = .newChannel
                        dismiss()
                    } label: {
                        Text("New Channel…")
                    }
                    PurlayDropdownItem(systemImage: "list.bullet") {
                        sheet = .browse
                        dismiss()
                    } label: {
                        Text("Browse Channels…")
                    }
                }
                .fixedSize()
                .onHover { actionHovering = $0 }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: actionHovering)
                .help("New channel or browse channels")
                .accessibilityLabel("Add a channel")
            case .conversations:
                Button {
                    sheet = .conversation
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(actionHovering ? Brand.ink : Brand.inkMuted)
                        .frame(width: Size.sizeSmall, height: Size.sizeSmall)
                        .background(
                            actionHovering ? Brand.navHover : .clear,
                            in: .rect(cornerRadius: Radius.radiusChip)
                        )
                        .contentShape(.rect(cornerRadius: Radius.radiusChip))
                }
                .buttonStyle(.plain)
                .onHover { actionHovering = $0 }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: actionHovering)
                .help("New conversation")
                .accessibilityLabel("New conversation")
            case .starred:
                EmptyView()
            case .custom:
                Button {
                    organize()
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(actionHovering ? Brand.ink : Brand.inkMuted)
                        .frame(width: Size.sizeSmall, height: Size.sizeSmall)
                        .background(
                            actionHovering ? Brand.navHover : .clear,
                            in: .rect(cornerRadius: Radius.radiusChip)
                        )
                        .contentShape(.rect(cornerRadius: Radius.radiusChip))
                }
                .buttonStyle(.plain)
                .onHover { actionHovering = $0 }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: actionHovering)
                .help("Organize Sidebar")
                .accessibilityLabel("Organize Group")
            }
        }
        .padding(.top, Spacing.space2)
    }
}

/// One channel or conversation row in the sidebar with persistent Purlay blue active selection and fluid hover states.
struct SidebarChannelRow: View {
    let model: AppModel
    let channel: Channel
    var quiet = false
    var selected = false
    var activeNamespace: Namespace.ID?
    var onSelect: (() -> Void)?

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var badgeCount: Int {
        channel.mentionBadge(deepWork: quiet) ?? 0
    }

    var body: some View {
        Group {
            if let onSelect {
                Button(action: onSelect) {
                    rowContent
                }
                .buttonStyle(.plain)
            } else {
                rowContent
            }
        }
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: selected)
        .accessibilityValue(channel.isUnread ? Text(SharedWords.unreadLabel) : Text(""))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var rowContent: some View {
        HStack(spacing: Spacing.space2) {
            mark
                .frame(width: Size.sizeIconLg, height: Size.sizeIconLg)
            Text(name)
                .font(.system(size: 14))
                .lineLimit(1)
                .fontWeight(selected || (channel.isUnread && !channel.isMuted) ? .semibold : .regular)
                .foregroundStyle(selected ? Brand.ink : (channel.isMuted ? Brand.inkMuted : Brand.ink))
            if hasDraft {
                Image(systemName: "pencil")
                    .imageScale(.small)
                    .foregroundStyle(Brand.inkMuted)
                    .accessibilityLabel("Draft")
                    .help("You have an unsent draft here")
            }
            if let incident = channel.incident {
                Image(systemName: "exclamationmark.triangle.fill")
                    .imageScale(.small)
                    .foregroundStyle(incident.tint)
                    .accessibilityLabel("Incident \(incident.severityName)")
                    .help("An incident is open here")
            }
            if channel.isMuted {
                Image(systemName: "bell.slash")
                    .imageScale(.small)
                    .foregroundStyle(Brand.inkMuted)
                    .accessibilityLabel(Text(SharedWords.muted))
            }
            Spacer(minLength: Spacing.space1)
            if badgeCount > 0 {
                PurlayBadge(Text(badgeCount > 99 ? "99+" : badgeCount.formatted()), prominent: true)
            } else if channel.isUnread && !channel.isMuted {
                Circle()
                    .fill(selected ? Brand.accentText : Brand.accent)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Spacing.space2)
        .frame(minHeight: Size.sizeRow)
        .contentShape(.rect)
        .background {
            if selected {
                if let activeNamespace {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navSelected)
                        .matchedGeometryEffect(id: "sidebar.chat.active", in: activeNamespace)
                } else {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .fill(Brand.navSelected)
                }
            } else if hovering {
                RoundedRectangle(cornerRadius: Radius.radiusMd)
                    .fill(Brand.navHover)
            }
        }
    }

    private var hasDraft: Bool {
        channel.id != model.selectedChannel && model.draftedChannels.contains(channel.id)
    }

    private var name: String {
        switch channel.type {
        case .directMessage: channel.title
        case .public, .private, .unknown: channel.name ?? channel.title
        }
    }

    @ViewBuilder private var mark: some View {
        switch channel.type {
        case .directMessage:
            if channel.peers.count > 1 {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? Brand.accentText : Brand.inkMuted)
            } else {
                let peer = channel.peer ?? channel.peers.first
                PresenceAvatar(user: peer, online: peer.map { model.isOnline($0.id) } ?? false)
            }
        case .private:
            Image(systemName: "lock")
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Brand.accentText : Brand.inkMuted)
        case .public, .unknown:
            Image(systemName: "number")
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Brand.accentText : Brand.inkMuted)
        }
    }
}

/// Workspace header card with monogram tile, status pill, and switcher menu.
private struct WorkspaceHeader: View {
    @Environment(\.desktopSessions) private var sessions
    let model: AppModel
    @Binding var sheet: ChannelSheet?
    @Environment(\.openSettings) private var openSettings

    private var statusBadge: (text: Text, tone: PurlayTone) {
        if model.deepWorkEnds != nil {
            return (Text(SharedWords.deepWork), .violet)
        }
        switch model.connection {
        case .open:
            return (Text(SharedWords.online), .green)
        case .waiting, .connecting:
            return (Text("Reconnecting"), .amber)
        case .idle, .ended:
            return (Text("Offline"), .neutral)
        }
    }

    var body: some View {
        PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 252) { isOpen in
            HStack(spacing: Spacing.space2) {
                if let workspace = model.workspace {
                    WorkspaceTile(workspace: workspace, size: 32)
                }
                VStack(alignment: .leading, spacing: Spacing.space0_5) {
                    Text(model.workspace?.name ?? "Purlay")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                    HStack(spacing: Spacing.space1_5) {
                        PurlayStatusPill(statusBadge.text, tone: statusBadge.tone)
                        Text(model.workspaceRoleTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Brand.accentText.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Brand.accentText)
            }
            .padding(.horizontal, Spacing.space2_5)
            .padding(.vertical, Spacing.space1_5)
            .switcherSurface(tone: .brand, active: isOpen)
        } content: { dismiss in
            if let sessions, let memberships = model.me?.memberships, memberships.count > 1 {
                PurlayDropdownSectionHeader { Text(SharedWords.workspaces) }
                ForEach(memberships, id: \.workspace.id) { membership in
                    let waiting =
                        sessions.sessions.first { $0.model.workspace?.id == membership.workspace.id }?.model
                        .attentionCount ?? 0
                    let title = waiting > 0 ? "\(membership.workspace.name) (\(waiting))" : membership.workspace.name
                    PurlayDropdownItem(
                        systemImage: "building.2",
                        isSelected: membership.workspace.id == model.workspace?.id
                    ) {
                        let id = membership.workspace.id
                        if id != model.workspace?.id {
                            Task { await sessions.selectWorkspace(id, from: model) }
                        }
                        dismiss()
                    } label: {
                        Text(verbatim: title)
                    }
                }
                PurlayDropdownDivider()
            }
            if model.chatAvailable {
                PurlayDropdownItem(systemImage: "number") {
                    sheet = .newChannel
                    dismiss()
                } label: {
                    Text("New Channel…")
                }
                PurlayDropdownItem(systemImage: "list.bullet") {
                    sheet = .browse
                    dismiss()
                } label: {
                    Text("Browse Channels…")
                }
                PurlayDropdownItem(systemImage: "person.2") {
                    sheet = .conversation
                    dismiss()
                } label: {
                    Text("New Conversation…")
                }
                PurlayDropdownDivider()
                PurlayDropdownItem(systemImage: "checkmark.circle", isDisabled: !model.hasUnread) {
                    MarkAllReadButton.markAllRead(model)
                    dismiss()
                } label: {
                    Text(SharedWords.markAllRead)
                }
            }
            if model.availableSettingsPages.contains(.workspace) {
                PurlayDropdownDivider()
                PurlayDropdownSectionHeader { Text("Administration") }
                ForEach(model.availableSettingsPages.filter { $0.group == .workspace }) { page in
                    PurlayDropdownItem(systemImage: page.image) {
                        model.selectSettingsPage(page)
                        sessions?.prepareSettings(for: model)
                        openSettings()
                        dismiss()
                    } label: {
                        Text(page.title)
                    }
                }
            }
        }
        .help("Switch workspace")
        .accessibilityLabel(Text("Workspace \(model.workspace?.name ?? "")"))
    }
}

/// Floating sidebar footer card with avatar, quick focus/away menu, and Settings button.
private struct AccountFooter: View {
    @Environment(\.desktopSessions) private var sessions
    let model: AppModel
    @State private var confirmingEverywhere = false
    @State private var confirmingSignOut = false
    @State private var gearHovering = false
    @State private var menuOpen = false
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.space2) {
            PurlayDropdownMenu(arrowEdge: .top, minWidth: 248) { isOpen in
                HStack(spacing: Spacing.space2) {
                    PresenceAvatar(
                        current: model.me?.user,
                        online: model.connection == .open && !model.isAway,
                        size: 30
                    )
                    VStack(alignment: .leading, spacing: Spacing.space0_5) {
                        Text(model.me?.user.displayName ?? "")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Brand.ink)
                            .lineLimit(1)
                        Text(status)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(model.deepWorkEnds != nil ? Brand.accentText : Brand.inkMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isOpen ? Brand.accentText : Brand.accentText.opacity(0.75))
                }
                .contentShape(.rect)
                .background {
                    Color.clear.onChange(of: isOpen, initial: true) { _, open in
                        if menuOpen != open { menuOpen = open }
                    }
                }
            } content: { dismiss in
                PurlayDropdownItem(systemImage: "person.crop.circle") {
                    settings(.profile)
                    dismiss()
                } label: {
                    Text("Profile…")
                }
                PurlayDropdownItem(systemImage: "key") {
                    settings(.account)
                    dismiss()
                } label: {
                    Text("Account and Sessions…")
                }
                PurlayDropdownDivider()
                PurlayDropdownItem(
                    systemImage: model.isAway ? "person.crop.circle.badge.checkmark" : "moon"
                ) {
                    Task { await model.setAway(!model.isAway) }
                    dismiss()
                } label: {
                    Text(model.isAway ? "I'm Back" : "Set Yourself Away")
                }
                PurlayDropdownDivider()
                if model.deepWorkEnds != nil {
                    PurlayDropdownItem(systemImage: "moon.zzz") {
                        Task { await model.endDeepWork() }
                        dismiss()
                    } label: {
                        Text("End Deep Work (\(model.deepWorkMinutesLeft) min left)")
                    }
                } else {
                    PurlayDropdownItem(systemImage: "moon") {
                        Task { await model.startDeepWork(.halfHour) }
                        dismiss()
                    } label: {
                        Text("Deep Work for 30 Minutes")
                    }
                    PurlayDropdownItem(systemImage: "moon") {
                        Task { await model.startDeepWork(.hour) }
                        dismiss()
                    } label: {
                        Text("Deep Work for an Hour")
                    }
                    PurlayDropdownItem(systemImage: "moon") {
                        Task { await model.startDeepWork(.twoHours) }
                        dismiss()
                    } label: {
                        Text("Deep Work for 2 Hours")
                    }
                    PurlayDropdownItem(systemImage: "moon") {
                        Task { await model.startDeepWork(.untilTomorrow) }
                        dismiss()
                    } label: {
                        Text("Deep Work Until Tomorrow")
                    }
                }
                PurlayDropdownDivider()
                PurlayDropdownItem(systemImage: "gearshape") {
                    settings(.general)
                    dismiss()
                } label: {
                    Text("Settings…")
                }
                PurlayDropdownItem(systemImage: "keyboard") {
                    model.shortcutsOpen = true
                    dismiss()
                } label: {
                    Text("Keyboard Shortcuts")
                }
                PurlayDropdownDivider()
                PurlayDropdownItem(systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    confirmingSignOut = true
                    dismiss()
                } label: {
                    Text("Sign Out…")
                }
                PurlayDropdownItem(systemImage: "rectangle.portrait.and.arrow.right.fill", role: .destructive) {
                    confirmingEverywhere = true
                    dismiss()
                } label: {
                    Text(SharedWords.signOutEverywhereMenu)
                }
            }
            .accessibilityLabel(Text("Account, \(model.me?.user.displayName ?? ""), \(status)"))

            Button {
                settings(.general)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(gearHovering ? Brand.onAccent : Brand.inkMuted)
                    .frame(minWidth: Size.sizeControlS, minHeight: Size.sizeControlS)
                    .background(
                        gearHovering ? Brand.accent : Brand.surface200.opacity(0.75),
                        in: .circle
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(
                                gearHovering ? Brand.accent : Brand.borderSubtle,
                                lineWidth: Stroke.strokeHairline
                            )
                    }
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .onHover { gearHovering = $0 }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: gearHovering)
            .help("Settings  ⌘,")
            .accessibilityLabel("Settings…")
        }
        .padding(.horizontal, Spacing.space2_5)
        .padding(.vertical, Spacing.space2)
        .switcherSurface(tone: .profile, active: menuOpen)
        .padding(.horizontal, Spacing.space3)
        .padding(.bottom, Spacing.space3)
        .padding(.top, Spacing.space1)
        .modifier(SignOutConfirmation(model: model, isPresented: $confirmingSignOut))
        .confirmationDialog("Sign out on every device?", isPresented: $confirmingEverywhere) {
            Button(role: .destructive) {
                Task { await model.signOut(.everywhere) }
            } label: {
                Text(SharedWords.signOutEverywhere)
            }
        } message: {
            Text("Every Mac, phone and browser signed in to this account will need to sign in again.")
        }
    }

    private var status: String {
        if let ends = model.deepWorkEnds {
            return String(localized: "Deep Work until \(ends.formatted(date: .omitted, time: .shortened))")
        }
        return model.me.map { "@\($0.user.username)" } ?? ""
    }

    private func settings(_ page: SettingsPage) {
        model.selectSettingsPage(page)
        sessions?.prepareSettings(for: model)
        openSettings()
    }
}

private enum SwitcherTone {
    case brand
    case profile
}

private struct SwitcherSurface: ViewModifier {
    var tone: SwitcherTone = .brand
    var active: Bool = false
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var gradientOverlay: LinearGradient {
        let isDark = colorScheme == .dark
        switch tone {
        case .brand:
            if isDark {
                return LinearGradient(
                    colors: [
                        Brand.accent.opacity(active ? 0.18 : (hovering ? 0.14 : 0.10)),
                        Brand.accent.opacity(active ? 0.10 : 0.05),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                return LinearGradient(
                    colors: [
                        Brand.accent.opacity(active ? 0.14 : (hovering ? 0.10 : 0.06)),
                        Brand.accentSoft.opacity(active ? 0.85 : (hovering ? 0.72 : 0.55)),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        case .profile:
            if isDark {
                return LinearGradient(
                    colors: [
                        Brand.accent.opacity(active ? 0.16 : (hovering ? 0.12 : 0.08)),
                        Brand.workSurface,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            } else {
                return LinearGradient(
                    colors: [
                        Brand.accentSoft.opacity(active ? 0.75 : (hovering ? 0.62 : 0.45)),
                        Brand.workSurface,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
    }

    private var borderColor: Color {
        active || hovering ? Brand.accent.opacity(0.32) : Brand.borderDefault
    }

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Brand.workSurface
                    gradientOverlay
                }
                .clipShape(.rect(cornerRadius: Radius.radiusXl))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusXl)
                    .strokeBorder(borderColor, lineWidth: Stroke.strokeHairline)
            }
            .purlayTokenShadow(Shadows.shadowCard, intensity: hovering || active ? 0.30 : 0.20)
            .contentShape(.rect)
            .onHover { hovering = $0 }
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
            .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: active)
    }
}

extension View {
    fileprivate func switcherSurface(tone: SwitcherTone = .brand, active: Bool = false) -> some View {
        modifier(SwitcherSurface(tone: tone, active: active))
    }
}

/// Signing this Mac out asks first, from the menu bar and from the account menu alike: it is undone only in the browser.
struct SignOutConfirmation: ViewModifier {
    let model: AppModel
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.confirmationDialog("Sign out of Purlay on this Mac?", isPresented: $isPresented) {
            Button("Sign Out", role: .destructive) { Task { await model.signOut(.thisDevice) } }
        } message: {
            Text("You will sign in again in your browser. Other devices stay signed in.")
        }
    }
}
#endif
