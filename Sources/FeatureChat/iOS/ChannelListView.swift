import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct ChannelListView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// A count's capsule grows with its digits' text style: a fixed one let a large digit spill out of it.
    @ScaledMetric(relativeTo: .caption2) private var badgeSide = Size.sizeBadge
    let scope: ChatScope
    let words: ChatStrings
    var onOpenChannel: (@MainActor (Uuid) -> Void)?
    var onNewWorkspace: (@MainActor () -> Void)?
    var onOpenWorkItemReference: (@MainActor (WorkItemReferenceHit.Target) -> Void)?

    @State private var filterText = ""
    @State private var filter = ChannelListFilter.all
    @State private var collapsedSections: Set<String> = []
    @State private var showingNewMessage = false
    @State private var showingNewChannel = false
    @State private var showingBrowseChannels = false

    private var model: AppModel { scope.model }
    private var deepWorkActive: Bool { model.deepWorkEnds != nil }
    /// Narrowed by words or by a filter, every section shows what it holds: a collapsed one would hide what was asked for.
    private var isNarrowed: Bool { filter != .all || !filterText.isEmpty }

    /// Under the title on iOS, there at the top of the list and out of the way once the list is scrolled, as the system's
    /// own lists do; the Mac, which compiles this for its tests, has no such drawer.
    private static var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .automatic)
        #else
        .automatic
        #endif
    }

    var body: some View {
        let all = scope.sections
        let sections = ChannelListFilter.narrow(all, to: filter, query: filterText)
        Group {
            if all.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(words.noChannels)
                    } icon: {
                        Image(systemName: "number")
                    }
                } actions: {
                    Button {
                        showingNewChannel = true
                    } label: {
                        Text(words.createChannel)
                    }
                    .purlayButton(.primary)
                }
            } else {
                List {
                    Group {
                        filterStrip(all)
                            .listRowInsets(EdgeInsets())
                        if deepWorkActive {
                            deepWorkBar
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        }
                    }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                    if sections.isEmpty {
                        noMatches
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    } else {
                        ForEach(sections) { section in
                            let isCollapsed = collapsedSections.contains(section.id) && !isNarrowed
                            // A row and not a section's header: it scrolls away with its rows instead of pinning over them.
                            sectionHeader(section, collapsed: isCollapsed)
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 0, trailing: 8))
                            if !isCollapsed {
                                ForEach(section.channels, id: \.id) { channel in
                                    channelLink(channel)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                // Room under the last row, so it can be read clear of the button in the corner.
                .contentMargins(.bottom, ComposeMenu.floatingSide + Spacing.space4, for: .scrollContent)
                .purlayFirmEdges()
                .refreshable { await model.reloadChannels() }
                .purlayAnimation(.snappy, value: collapsedSections)
                .purlayAnimation(.snappy, value: filter)
                .sensoryFeedback(.selection, trigger: filter)
                .sensoryFeedback(.selection, trigger: collapsedSections)
                // Only the search bar is capped (below): the rows are read at the size the person chose.
                .environment(\.dynamicTypeSize, dynamicTypeSize)
                .searchable(
                    text: $filterText, placement: Self.searchPlacement,
                    prompt: Text(words.jumpToPlaceholder)
                )
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                // At the accessibility sizes the system's search field grew but drew neither its glass nor its prompt
                // (the words stayed in the accessibility tree only), as the Search tab's did: capped as that one is.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .purlayCanvas()
        .accessibilityIdentifier("chat.channels")
        .navigationTitle(Text(verbatim: model.workspace?.name ?? ""))
        #if os(iOS)
        // Inline, so the field that finds a channel is always in reach under it: a large title gives that room away.
        .navigationBarTitleDisplayMode(.inline)
        #endif
        // What is made here (a message, a channel) is started from the corner the thumb rests in.
        .overlay(alignment: .bottomTrailing) {
            if scope.allowed {
                ComposeMenu(
                    scope: scope, words: words, look: .floating, onOpenChannel: onOpenChannel,
                    onNewWorkspace: onNewWorkspace
                )
                .padding(.trailing, Spacing.space4)
                .padding(.bottom, Spacing.space3)
            }
        }
        .navigationDestination(for: Uuid.self) { channel in
            ChannelFeedView(
                scope: scope, channelID: channel, words: words,
                onOpenWorkItemReference: onOpenWorkItemReference)
        }
        .sheet(isPresented: $showingNewMessage) {
            NewMessageSheet(scope: scope, words: words) { id in
                onOpenChannel?(id)
            }
        }
        .sheet(isPresented: $showingNewChannel) {
            CreateChannelSheet(scope: scope, words: words) { id in
                onOpenChannel?(id)
            }
        }
        .sheet(isPresented: $showingBrowseChannels) {
            BrowseChannelsSheet(scope: scope, words: words) { id in
                onOpenChannel?(id)
            }
        }
    }

    private func channelLink(_ channel: Channel) -> some View {
        NavigationLink(value: channel.id) {
            row(channel)
        }
        .accessibilityIdentifier("chat.channel.\(channel.id.value)")
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .modifier(StarSwipe(channel: channel, model: model, words: words))
    }

    /// Nothing is left by the words or the filter: said in place, with the way back to everything when a filter is why.
    private var noMatches: some View {
        ContentUnavailableView {
            Label {
                Text(words.noMatchingChannels)
            } icon: {
                Image(systemName: "line.3.horizontal.decrease.circle")
            }
        } actions: {
            if filter != .all {
                Button {
                    filter = .all
                } label: {
                    Text(words.filterAll)
                }
                .purlayButton(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.space6)
    }

    /// What the list is narrowed to. The tab bar already goes to the inbox, the topics and what is saved, so these choose
    /// among the channels and never leave the list.
    private func filterStrip(_ sections: [ChatScope.Section]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space1_5) {
                ForEach(ChannelListFilter.allCases, id: \.self) { choice in
                    filterChip(choice, count: choice.count(in: sections))
                }
            }
            .padding(.horizontal, Spacing.space4)
        }
        .scrollClipDisabled()
        // The chips keep their full touch height and the strip gives the list back what they do not draw.
        .padding(.vertical, -Spacing.space1)
    }

    private func filterChip(_ choice: ChannelListFilter, count: Int?) -> some View {
        let isSelected = filter == choice
        return Button {
            filter = choice
        } label: {
            HStack(spacing: 6) {
                Text(filterLabel(choice))
                    .font(.subheadline.weight(.semibold))
                if let count, count > 0 {
                    Text(count, format: .number)
                        .font(.caption.weight(.bold).monospacedDigit())
                        .opacity(isSelected ? 0.9 : 1)
                        .foregroundStyle(isSelected ? Brand.onAccent : Brand.accentText)
                }
            }
            .foregroundStyle(isSelected ? Brand.onAccent : Brand.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(isSelected ? Brand.accent : Brand.surface200, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(
                        isSelected ? Color.clear : Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
            }
            .frame(minHeight: Size.sizeTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("chat.filter.\(choice.rawValue)")
    }

    private func filterLabel(_ choice: ChannelListFilter) -> LocalizedStringResource {
        switch choice {
        case .all: words.filterAll
        case .unread: words.filterUnread
        case .mentions: words.filterMentions
        case .direct: words.filterDirect
        case .channels: words.channels
        }
    }

    private var deepWorkBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space2) {
                deepWorkLabel
                Spacer(minLength: 0)
                deepWorkTurnOffButton
            }
            VStack(alignment: .leading, spacing: Spacing.space1) {
                deepWorkLabel
                deepWorkTurnOffButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, Spacing.space3)
        .padding(.trailing, Spacing.space1)
        .padding(.vertical, Spacing.space0_5)
        .background(Brand.warningSubtle, in: RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous)
                .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
    }

    private var deepWorkLabel: some View {
        HStack(spacing: Spacing.space2) {
            Image(systemName: "moon.fill")
                .foregroundStyle(Brand.warningText)
                .accessibilityHidden(true)
            Text(words.deepWorkBanner(model.deepWorkMinutesLeft))
                .font(.footnote.weight(.medium))
                .foregroundStyle(Brand.warningText)
        }
    }

    private var deepWorkTurnOffButton: some View {
        Button {
            Task { await model.endDeepWork() }
        } label: {
            Text(words.turnOff)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Brand.warningText)
                .padding(.horizontal, Spacing.space2_5)
                .padding(.vertical, Spacing.space1)
                .background(Brand.surface100, in: Capsule())
                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
    }

    private func sectionHeader(_ section: ChatScope.Section, collapsed: Bool) -> some View {
        HStack(spacing: Spacing.space2) {
            Button {
                // Narrowed, every section is open: a tap then must not fold it for later.
                guard !isNarrowed else { return }
                if collapsedSections.contains(section.id) {
                    collapsedSections.remove(section.id)
                } else {
                    collapsedSections.insert(section.id)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Brand.subtleInk(contrast))
                        .rotationEffect(.degrees(collapsed ? 0 : 90))
                        .frame(minWidth: 12)
                        .accessibilityHidden(true)
                    sectionLabel(section.kind)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.quietInk(contrast))
                }
                // The whole of the header's width folds the section, not the letters alone.
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .purlayPointerHover()
            .accessibilityValue(Text(collapsed ? words.collapsed : words.expanded))
            .accessibilityAddTraits(.isHeader)

            if section.kind == .channels {
                Button {
                    showingNewChannel = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Brand.subtleInk(contrast))
                        .frame(minWidth: 36, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
                .accessibilityLabel(Text(words.newChannel))
            } else if section.kind == .conversations {
                Button {
                    showingNewMessage = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Brand.subtleInk(contrast))
                        .frame(minWidth: 36, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
                .accessibilityLabel(Text(words.newMessage))
            }
        }
        .textCase(nil)
    }

    private func sectionLabel(_ kind: SidebarSection.Kind) -> Text {
        switch kind {
        case .starred: Text(words.starred)
        case .channels: Text(words.channels)
        case .conversations: Text(words.conversations)
        case .custom(_, let name): Text(verbatim: name)
        }
    }

    private func row(_ channel: Channel) -> some View {
        let unread = channel.state?.unreadCount ?? 0
        return HStack(spacing: Spacing.space3) {
            rowIcon(channel)
            if dynamicTypeSize.isAccessibilitySize {
                // At the largest sizes the name needs the row's width, so the time and the counts go under it.
                VStack(alignment: .leading, spacing: Spacing.space1) {
                    rowTitle(channel, lines: 2)
                    // The time and the counts on one line while they fit; else the counts under the time, never cut.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.space2) {
                            rowTime(channel)
                            rowBadges(channel, unread: unread)
                        }
                        VStack(alignment: .leading, spacing: Spacing.space1) {
                            rowTime(channel)
                            rowBadges(channel, unread: unread)
                        }
                    }
                }
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    rowTitle(channel, lines: 1)
                    if let topic = channel.topic, !topic.isEmpty {
                        Text(verbatim: topic)
                            .font(.caption)
                            .foregroundStyle(Brand.subtleInk(contrast))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: Spacing.space2)
                // The time on the first line of every row and the counts under it, so a row read does not move its time.
                VStack(alignment: .trailing, spacing: 3) {
                    rowTime(channel)
                    rowBadges(channel, unread: unread)
                        .frame(minHeight: Size.sizeBadge)
                }
            }
        }
        .frame(minHeight: Size.sizeTouch)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: rowCounts(channel, unread: unread)))
    }

    /// What the row's badge and counts say, read out: the unread messages and, when the badge shows them, the mentions.
    private func rowCounts(_ channel: Channel, unread: Int) -> String {
        var counts: [String] = []
        if unread > 0 { counts.append(String(localized: words.unread(unread))) }
        if let mentions = channel.mentionBadge(deepWork: deepWorkActive) {
            counts.append(String(localized: words.mentionCount(mentions)))
        }
        return counts.formatted(.list(type: .and, width: .narrow))
    }

    @ViewBuilder
    private func rowIcon(_ channel: Channel) -> some View {
        if channel.type == .directMessage {
            AvatarView(
                name: channel.title,
                seed: channel.peer?.id.value ?? channel.id.value,
                size: 32,
                presence: channel.peer.flatMap { model.chat.presence[$0.id] })
        } else {
            RoundedRectangle(cornerRadius: Radius.radiusMd, style: .continuous)
                .fill(channelTileFill(channel))
                .frame(width: 32, height: 32)
                .overlay {
                    Image(systemName: channel.type == .private ? "lock.fill" : "number")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(channelTileInk(channel))
                        .accessibilityHidden(true)
                }
        }
    }

    private func rowTitle(_ channel: Channel, lines: Int) -> some View {
        HStack(spacing: Spacing.space1) {
            Text(verbatim: channel.title)
                .font(.body)
                .fontWeight(channel.isUnread ? .semibold : .regular)
                .foregroundStyle(channel.isUnread ? Brand.ink : Brand.quietInk(contrast))
                .lineLimit(lines)

            if channel.isMuted {
                Image(systemName: "bell.slash")
                    .font(.caption)
                    .foregroundStyle(Brand.subtleInk(contrast))
                    .accessibilityLabel(Text(words.muted))
            }
        }
    }

    @ViewBuilder
    private func rowTime(_ channel: Channel) -> some View {
        if let lastAt = channel.lastMessageAt {
            // A time alone means today; an older message says its day, so 06:54 is never yesterday's.
            Text(
                lastAt.date,
                format: Calendar.current.isDateInToday(lastAt.date)
                    ? .dateTime.hour().minute() : .dateTime.day().month(.abbreviated)
            )
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Brand.subtleInk(contrast))
        }
    }

    private func rowBadges(_ channel: Channel, unread: Int) -> some View {
        HStack(spacing: Spacing.space1) {
            if let incident = channel.incident {
                Text(verbatim: "SEV\(incident.severity.rawValue)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(Brand.dangerText)
                    .padding(.horizontal, 6)
                    .frame(minHeight: badgeSide)
                    .background(Brand.dangerSubtle, in: Capsule())
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityLabel(Text(words.activeIncident))
                    .accessibilityValue(Text(verbatim: "SEV\(incident.severity.rawValue)"))
            }

            if let mentions = channel.mentionBadge(deepWork: deepWorkActive) {
                Text(mentions, format: .number)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(Brand.onAccent)
                    .padding(.horizontal, mentions >= 10 ? 6 : 0)
                    .frame(minWidth: badgeSide, minHeight: badgeSide)
                    .background(Brand.accent, in: Capsule())
                    .accessibilityHidden(true)
            } else if unread > 0 {
                Text(unread, format: .number)
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Brand.quietInk(contrast))
                    .padding(.horizontal, unread >= 10 ? 6 : 0)
                    .frame(minWidth: badgeSide, minHeight: badgeSide)
                    .background(Brand.surface200, in: Capsule())
                    .accessibilityHidden(true)
            }
        }
    }

    private func channelTileFill(_ channel: Channel) -> Color {
        if channel.incident != nil { return Brand.dangerSubtle }
        if channel.isUnread { return Brand.accentSubtle }
        return Brand.surface200
    }

    private func channelTileInk(_ channel: Channel) -> Color {
        if channel.incident != nil { return Brand.dangerText }
        if channel.isUnread { return Brand.accentText }
        return Brand.subtleInk(contrast)
    }
}

/// A row's place in the list and the swipe that stars it, the same whether the row pushes a feed or chooses one.
private struct StarSwipe: ViewModifier {
    let channel: Channel
    let model: AppModel
    let words: ChatStrings

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if channel.type != .directMessage {
                    Button {
                        Task { await model.setStarred(!channel.starred, channel) }
                    } label: {
                        Label {
                            Text(channel.starred ? words.unstar : words.star)
                        } icon: {
                            Image(systemName: channel.starred ? "star.slash" : "star.fill")
                        }
                    }
                    .tint(Brand.warning)
                }
            }
    }
}
