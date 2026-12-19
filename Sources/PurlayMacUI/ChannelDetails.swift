#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

enum ChannelDetailTab: String, CaseIterable, Identifiable {
    case about, members, files
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .about: "About"
        case .members: "Members"
        case .files: "Files"
        }
    }
}

struct ChannelDetails: View {
    private struct FileRequest: Equatable {
        let id = UUID()
        let cursor: Uuid
    }

    let model: AppModel
    let channel: Channel
    @Binding var tab: ChannelDetailTab
    let close: () -> Void
    @State private var members: [User] = []
    @State private var files: [ChannelFile] = []
    @State private var membersLoaded = false
    @State private var filesLoaded = false
    @State private var cursor: Uuid?
    @State private var loading = true
    @State private var fileRequest: FileRequest?
    @State private var paginationFailed = false
    @State private var failed = false
    @State private var query = ""
    @State private var changingNotifications = false
    @State private var notificationFailed = false
    @State private var forward = true
    @State private var refreshRevision = 0
    @State private var addingPeople = false
    @State private var notificationHover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Channel Details").font(.headline)
                Spacer()
                if tab != .about {
                    Button(action: refresh) {
                        Label {
                            Text(SharedWords.refresh)
                        } icon: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .labelStyle(.iconOnly)
                    .purlayActionButton(.ghost, compact: true, shape: .circle)
                    .disabled(loading)
                    .help("Refresh channel details")
                }
                Button("Close Details", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .purlayActionButton(.ghost, compact: true, shape: .circle)
                    .help("Close channel details")
            }
            .padding(Spacing.space4)
            GlassTabs(tabs: ChannelDetailTab.allCases, selection: tabSelection, title: { Text($0.title) })
                .padding(.horizontal, Spacing.space4)
                .padding(.bottom, Spacing.space3)
            Divider()
            ZStack {
                Group {
                    if tab == .about { about } else { index }
                }
                .id(tab)
                .modifier(PaneTransition(forward: forward))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .background(Brand.surface100)
        .onExitCommand(perform: close)
        .task(id: "\(tab.rawValue)-\(refreshRevision)") {
            query = ""
            if tab == .about || (tab == .members && membersLoaded) || (tab == .files && filesLoaded) {
                loading = false
                failed = false
            } else {
                await load()
            }
        }
        .task(id: fileRequest) {
            if let fileRequest { await moreFiles(fileRequest) }
        }
        .onChange(of: tab) { fileRequest = nil }
        .onDisappear { fileRequest = nil }
    }

    private func refresh() {
        fileRequest = nil
        paginationFailed = false
        if tab == .members { membersLoaded = false }
        if tab == .files { filesLoaded = false }
        loading = true
        refreshRevision &+= 1
    }

    private var tabSelection: Binding<ChannelDetailTab> {
        Binding(get: { tab }, set: select)
    }

    private func select(_ next: ChannelDetailTab) {
        let tabs = ChannelDetailTab.allCases
        forward = (tabs.firstIndex(of: next) ?? 0) >= (tabs.firstIndex(of: tab) ?? 0)
        withAnimation(NavigationMotion.animation(reduceMotion: reduceMotion)) { tab = next }
    }

    private var about: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.space6) {
                HStack(alignment: .center, spacing: Spacing.space3) {
                    ChannelEmblem(channel: channel, size: Size.sizeAvatarLg)
                    VStack(alignment: .leading, spacing: Spacing.space0_5) {
                        Text(Words.channelLabel(channel)).font(.title2.bold()).textSelection(.enabled)
                        Label(
                            channel.type == .private
                                ? "Private channel"
                                : channel.type == .directMessage ? "Conversation" : "Public channel",
                            systemImage: channel.type == .private
                                ? "lock" : channel.type == .directMessage ? "person.2" : "globe"
                        )
                        .font(.callout).foregroundStyle(Brand.inkMuted)
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.space2) {
                    Text("TOPIC").font(.caption.weight(.semibold)).foregroundStyle(Brand.inkMuted)
                    Text(
                        channel.topic.flatMap { $0.isEmpty ? nil : $0 }
                            ?? String(localized: "No topic has been added yet.")
                    )
                    .typeStyle(Typography.body).textSelection(.enabled)
                }
                VStack(spacing: 0) {
                    detailAction("Members", image: "person.2", value: "\(channel.memberCount)") { select(.members) }
                    Divider().padding(.leading, Spacing.space10)
                    detailAction("Shared Files", image: "folder", value: nil) { select(.files) }
                    Divider().padding(.leading, Spacing.space10)
                    detailAction(
                        channel.starred ? "Remove from Starred" : "Add to Starred",
                        image: channel.starred ? "star.fill" : "star", value: nil, opensPage: false
                    ) {
                        Task { await model.setStarred(!channel.starred, channel) }
                    }
                }
                .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusOverlay))
                .clipShape(.rect(cornerRadius: Radius.radiusOverlay))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusOverlay)
                        .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
                }
                BookmarkDetails(model: model, channel: channel)
                PostingDetails(model: model, channel: channel)
                VStack(alignment: .leading, spacing: Spacing.space2) {
                    Text("NOTIFICATIONS").font(.caption.weight(.semibold)).foregroundStyle(Brand.inkMuted)
                    PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 230, isDisabled: changingNotifications) { isOpen in
                        HStack(spacing: Spacing.space2) {
                            Image(systemName: channel.isMuted ? "bell.slash" : "bell")
                                .foregroundStyle(isOpen ? Brand.accentText : Brand.inkMuted)
                            Text(notificationTitle)
                                .font(.callout)
                                .foregroundStyle(Brand.ink)
                            Spacer(minLength: Spacing.space2)
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Brand.inkMuted)
                                .rotationEffect(.degrees(isOpen ? 180 : 0))
                                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isOpen)
                        }
                        .padding(.horizontal, Spacing.space3)
                        .frame(maxWidth: .infinity, minHeight: Size.sizeControl)
                        .background(
                            isOpen || notificationHover ? Brand.navHover : Brand.surfaceRaised2,
                            in: .rect(cornerRadius: Radius.radiusControl)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.radiusControl)
                                .strokeBorder(
                                    isOpen || notificationHover ? Brand.buttonEdgeHover : Brand.borderSubtle,
                                    lineWidth: Stroke.strokeHairline
                                )
                        }
                        .contentShape(.rect(cornerRadius: Radius.radiusControl))
                    } content: { dismiss in
                        notificationDropdownOption("All Messages", systemImage: "bell", level: .all, dismiss: dismiss)
                        notificationDropdownOption(
                            "Mentions and Replies",
                            systemImage: "at",
                            level: .mentions,
                            dismiss: dismiss
                        )
                        notificationDropdownOption(
                            "Mute Channel",
                            systemImage: "bell.slash",
                            level: .none,
                            dismiss: dismiss
                        )
                    }
                    .onHover { notificationHover = $0 }
                    .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: notificationHover)
                    if notificationFailed {
                        Text("Couldn't change notifications. Try again.")
                            .font(.caption).foregroundStyle(Colors.dangerText.style)
                    }
                }
                Button("Open in Browser", systemImage: "safari") {
                    if let url = model.webURL(.channel(channel.id)) { openURL(url) }
                }
                .purlayActionButton(.secondary, compact: true)
            }
            .padding(Spacing.space5)
        }
    }

    private var notificationTitle: LocalizedStringResource {
        switch channel.notificationLevel {
        case .all: "All messages"
        case .some(.none): SharedWords.muted
        default: "Mentions and replies"
        }
    }

    private func notificationDropdownOption(
        _ title: LocalizedStringKey,
        systemImage: String,
        level: NotificationLevel,
        dismiss: @escaping () -> Void
    ) -> some View {
        PurlayDropdownItem(systemImage: systemImage, isSelected: channel.notificationLevel == level) {
            dismiss()
            changingNotifications = true
            notificationFailed = false
            Task {
                notificationFailed = !(await model.setNotifications(level, in: channel.id))
                changingNotifications = false
            }
        } label: {
            Text(title)
        }
    }

    private func detailAction(
        _ title: LocalizedStringKey, image: String, value: String?, opensPage: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        DetailActionRow(title: title, image: image, value: value, opensPage: opensPage, action: action)
    }

    private var index: some View {
        VStack(spacing: 0) {
            if !loading && !failed && (tab == .members || !files.isEmpty || cursor != nil) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Brand.inkMuted)
                    TextField(tab == .members ? "Filter members" : "Filter these files", text: $query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button("Clear Filter", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly)
                            .purlayActionButton(.ghost, compact: true, shape: .circle)
                    }
                }
                .padding(Spacing.space3)
                .background(Brand.surface050, in: .rect(cornerRadius: Radius.radiusMd))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusMd)
                        .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                }
                .padding(Spacing.space3)
            }
            if loading {
                Spacer()
                ProgressView(tab == .members ? "Loading members…" : "Loading files…")
                Spacer()
            } else if failed {
                ContentUnavailableView {
                    Label("Couldn't Load Details", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Check your connection and try again.")
                } actions: {
                    Button(action: refresh) { Text(EngineWords.tryAgain) }
                        .purlayActionButton(.primary)
                }
            } else if tab == .members {
                memberList
            } else {
                fileList
            }
        }
    }

    private var filteredMembers: [User] {
        members.filter {
            query.isEmpty || $0.displayName.localizedStandardContains(query)
                || $0.username.localizedStandardContains(query)
        }
        .sorted {
            let a = model.isOnline($0.id)
            let b = model.isOnline($1.id)
            return a != b ? a : $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }

    /// A direct conversation's people are who it is between: a new person makes it another conversation, not this one.
    private var canAddPeople: Bool { channel.type == .public || channel.type == .private }

    private var memberList: some View {
        List {
            if canAddPeople && query.isEmpty {
                Button {
                    addingPeople = true
                } label: {
                    Label("Add People…", systemImage: "person.badge.plus")
                }
                .purlayActionButton(.secondary, compact: true)
                .padding(.vertical, Spacing.space1)
            }
            ForEach(filteredMembers, id: \.id) { person in
                let isSelf = person.id == model.me?.user.id
                ChannelMemberRow(
                    person: person,
                    online: model.isOnline(person.id),
                    isSelf: isSelf
                ) {
                    guard !isSelf else { return }
                    Task { if await model.openConversation(with: [person]) { close() } }
                }
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .overlay {
            if filteredMembers.isEmpty && !query.isEmpty { EmptyState.search(text: query) }
        }
        .sheet(isPresented: $addingPeople) {
            AddPeopleSheet(model: model, channel: channel, members: Set(members.map(\.id))) { refresh() }
        }
    }

    private var filteredFiles: [ChannelFile] {
        files.filter { query.isEmpty || $0.attachment.fileName.localizedStandardContains(query) }
    }

    private var fileList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.space4) {
                ForEach(filteredFiles, id: \.attachment.id) { file in
                    VStack(alignment: .leading, spacing: Spacing.space2) {
                        AttachmentList(model: model, attachments: [file.attachment])
                        Text(
                            "\(file.sender.displayName) · \(file.sentAt.date.formatted(date: .abbreviated, time: .omitted))"
                        )
                        .font(.caption).foregroundStyle(Brand.inkMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if file.attachment.id != filteredFiles.last?.attachment.id {
                        Divider()
                    }
                }
                if cursor != nil {
                    if paginationFailed {
                        Text("Couldn't load more files. Try again.")
                            .font(.caption).foregroundStyle(Colors.dangerText.style)
                    }
                    Button {
                        if let cursor {
                            paginationFailed = false
                            fileRequest = FileRequest(cursor: cursor)
                        }
                    } label: {
                        if fileRequest != nil { ProgressView().controlSize(.small) } else { Text("Load More Files") }
                    }
                    .purlayActionButton(.secondary)
                    .disabled(fileRequest != nil)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(Spacing.space4)
        }
        .overlay {
            if filteredFiles.isEmpty && cursor == nil {
                EmptyState(
                    query.isEmpty ? "No Shared Files" : "No Matching Files", systemImage: "folder",
                    description: Text(
                        query.isEmpty ? "Files shared in this conversation appear here." : "Try another filename."))
            }
        }
    }

    private func load() async {
        loading = true
        failed = false
        let requested = tab
        do {
            if requested == .members {
                let result = try await model.members(in: channel.id)
                try Task.checkCancellation()
                members = result
                membersLoaded = true
            } else {
                let page = try await model.files(in: channel.id)
                try Task.checkCancellation()
                files = page.data
                cursor = page.nextCursor
                filesLoaded = true
            }
            loading = false
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled {
                loading = false
                failed = true
            }
        }
    }

    private func moreFiles(_ request: FileRequest) async {
        defer {
            if fileRequest == request { fileRequest = nil }
        }
        do {
            let page = try await model.files(in: channel.id, before: request.cursor)
            try Task.checkCancellation()
            guard fileRequest == request, tab == .files else { return }
            let ids = Set(files.map(\.attachment.id))
            files += page.data.filter { !ids.contains($0.attachment.id) }
            self.cursor = page.nextCursor
        } catch {
            if !Task.isCancelled, fileRequest == request, tab == .files { paginationFailed = true }
        }
    }
}

struct ChannelEmblem: View {
    let channel: Channel
    var size: Double = Size.sizeAvatarLg

    var body: some View {
        Group {
            if channel.type == .directMessage, let peer = channel.peer ?? channel.peers.first {
                Avatar(user: peer, size: size)
            } else {
                Image(systemName: channel.type == .private ? "lock.fill" : "number")
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(Brand.accentText)
                    .frame(width: size, height: size)
                    .background(Brand.accentSoft, in: .rect(cornerRadius: size * 0.28))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ChannelMemberRow: View {
    let person: User
    let online: Bool
    let isSelf: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space3) {
                PresenceAvatar(user: person, online: online, size: Size.sizeAvatarLg)
                VStack(alignment: .leading, spacing: Spacing.space1) {
                    Text(person.displayName).fontWeight(.medium).foregroundStyle(Brand.ink)
                    (online ? Text(SharedWords.online) : Text("Offline"))
                        .font(.caption)
                        .foregroundStyle(Brand.inkMuted)
                }
                Spacer()
                if isSelf {
                    Text("You").font(.caption).foregroundStyle(Brand.inkMuted)
                }
            }
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space1)
            .background(hovering && !isSelf ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isSelf)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .help(isSelf ? person.displayName : String(localized: "Message \(person.displayName)"))
    }
}

private struct DetailActionRow: View {
    let title: LocalizedStringKey
    let image: String
    let value: String?
    /// A row that goes to a page shows the chevron; one that acts at once (starring) does not promise a page.
    var opensPage = true
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space3) {
                Image(systemName: image).foregroundStyle(Brand.accentText).frame(width: Size.sizeIconLg)
                Text(title).foregroundStyle(Brand.ink)
                Spacer()
                if let value { Text(value).foregroundStyle(Brand.inkMuted).monospacedDigit() }
                if opensPage {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Brand.inkSubtle)
                }
            }
            .padding(Spacing.space3)
            .background(hovering ? Brand.workHover : .clear)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}
#endif
