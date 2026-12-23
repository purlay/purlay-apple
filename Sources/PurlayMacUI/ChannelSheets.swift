#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

enum ChannelSheet: String, Identifiable {
    case newChannel, browse, conversation
    var id: String { rawValue }
}

/// What the person can do to a channel, the same from its row, the toolbar and the menu bar: how it tells them, where it lives,
/// and leaving it.
struct ChannelMenu: View {
    let model: AppModel
    let channel: Channel
    @Binding var leaving: Channel?
    /// Opens the channel's details on a tab, where the window can show them.
    var showDetails: ((ChannelDetailTab) -> Void)?
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            Task { await model.setStarred(!channel.starred, channel) }
        } label: {
            Label {
                channel.starred ? Text("Unstar") : Text(SharedWords.star)
            } icon: {
                Image(systemName: channel.starred ? "star.slash" : "star")
            }
        }
        Picker(selection: notificationLevel) {
            Text("All Messages").tag(NotificationLevel.all)
            Text("Mentions and Replies").tag(NotificationLevel.mentions)
            Text(SharedWords.muted).tag(NotificationLevel.none)
        } label: {
            Label("Notifications", systemImage: channel.isMuted ? "bell.slash" : "bell")
        }
        .pickerStyle(.menu)
        if channel.state != nil {
            Menu("Move to Group", systemImage: "folder") {
                Button {
                    Task { await model.moveToSidebarGroup(nil, channel: channel.id) }
                } label: {
                    Label(
                        "Default Section",
                        systemImage: model.sidebarLayout.group(for: channel) == nil ? "checkmark" : "sidebar.left")
                }
                ForEach(model.sidebarLayout.groups) { group in
                    Button {
                        Task { await model.moveToSidebarGroup(group.id, channel: channel.id) }
                    } label: {
                        Label(
                            group.name,
                            systemImage: model.sidebarLayout.group(for: channel) == group.id ? "checkmark" : "folder"
                        )
                    }
                }
            }
            Button("Move Up", systemImage: "arrow.up") { model.moveSidebarChannel(channel.id, by: -1) }
                .disabled(position == 0)
            Button("Move Down", systemImage: "arrow.down") { model.moveSidebarChannel(channel.id, by: 1) }
                .disabled(position >= sectionCount - 1)
            Button("Add Bookmark…", systemImage: "link.badge.plus") { model.addingBookmark = channel.id }
        }
        if let showDetails {
            Divider()
            Button("Channel Details", systemImage: "info.circle") { showDetails(.about) }
            Button("Members", systemImage: "person.2") { showDetails(.members) }
            Button("Files", systemImage: "doc.on.doc") { showDetails(.files) }
        }
        Divider()
        Button("Open in New Window", systemImage: "macwindow.on.rectangle") {
            if let request = model.conversationWindowRequest(for: channel.id) {
                openWindow(id: "conversation", value: request)
            }
        }
        Button("Copy Link", systemImage: "link") {
            if let url = model.webURL(.channel(channel.id)) { Clipboard.copy(url.absoluteString) }
        }
        .disabled(model.webURL(.channel(channel.id)) == nil)
        Button("Copy App Link", systemImage: "macwindow") {
            if let url = model.appURL(.channel(channel.id)) { Clipboard.copy(url.absoluteString) }
        }
        .disabled(model.appURL(.channel(channel.id)) == nil)
        Button("Open in Browser", systemImage: "safari") {
            if let url = model.webURL(.channel(channel.id)) { openURL(url) }
        }
        .disabled(model.webURL(.channel(channel.id)) == nil)
        if channel.type != .directMessage {
            Divider()
            Button("Leave Channel…", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                leaving = channel
            }
        }
    }

    private var sectionChannels: [Channel] {
        model.sidebar.first { $0.channels.contains { $0.id == channel.id } }?.channels ?? []
    }
    private var position: Int { sectionChannels.firstIndex { $0.id == channel.id } ?? 0 }
    private var sectionCount: Int { sectionChannels.count }

    /// The level as the menu shows it; choosing one asks the server, and a refusal is heard rather than shown as chosen.
    private var notificationLevel: Binding<NotificationLevel> {
        Binding(
            get: { channel.notificationLevel ?? .mentions },
            set: { level in
                Task { if !(await model.setNotifications(level, in: channel.id)) { NSSound.beep() } }
            })
    }
}

/// Make a channel: a name, an optional topic, and whether it is private. The name is shown as it will be made ("Genel Sohbet" is
/// `genel-sohbet`), and what the server refuses comes back into the same field; the form is left as it was on a failure.
struct NewChannelSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var topic = ""
    @State private var isPrivate = false
    @State private var problem: Text?
    @State private var busy = false

    private var made: String? { ChannelName.finished(name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeading(
                title: SharedWords.newChannel, subtitle: "Give your next conversation a home.", image: "number"
            )
            .padding(Spacing.space5)
            Divider()
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("e.g. design-review"))
                        .onSubmit(create)
                        .onChange(of: name) { _, _ in problem = nil }
                    if let made {
                        Label("#\(made)", systemImage: "checkmark.circle")
                            .font(.caption).foregroundStyle(Brand.inkMuted)
                    } else if !name.isEmpty {
                        Text("Use letters or numbers.").font(.caption).foregroundStyle(Colors.dangerText.style)
                    }
                    TextField("Topic", text: $topic, prompt: Text("What is this channel for?"))
                }
                Section {
                    Toggle("Private channel", isOn: $isPrivate)
                    Label(
                        isPrivate
                            ? "Only invited members can see this channel."
                            : "Anyone in your workspace can find and join this channel.",
                        systemImage: isPrivate ? "lock" : "globe"
                    )
                    .font(.caption).foregroundStyle(Brand.inkMuted)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(height: 240)
            .disabled(busy)
            if let problem {
                Label {
                    problem
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
                .font(.callout).foregroundStyle(Colors.dangerText.style)
                .padding(.horizontal, Spacing.space5).padding(.bottom, Spacing.space3)
            }
            Divider()
            HStack(spacing: Spacing.space2) {
                Spacer()
                Button(role: .cancel) {
                    dismiss()
                } label: {
                    Text(SharedWords.cancel)
                }
                .keyboardShortcut(.cancelAction)
                .purlayActionButton(.secondary)
                .disabled(busy)
                Button(action: create) {
                    HStack {
                        if busy { ProgressView().controlSize(.small) }
                        if busy {
                            Text("Creating…")
                        } else {
                            Text(SharedWords.createChannel)
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .purlayActionButton(.primary)
                .disabled(made == nil || busy)
            }
            .padding(Spacing.space4)
        }
        .frame(width: Size.sizeDialog)
        .background(Brand.surface100)
    }

    private func create() {
        guard made != nil, !busy else { return }
        busy = true
        Task {
            switch await model.createChannel(name: name, topic: topic, isPrivate: isPrivate) {
            case .created: dismiss()
            case .invalidName: problem = Text("Use letters or numbers.")
            case .nameTaken: problem = Text("That name is taken. Choose another.")
            case .forbiddenWord(let word): problem = Text(SharedWords.forbiddenWord(word))
            case .failed: problem = Text("Could not create the channel. Check your connection and try again.")
            }
            busy = false
        }
    }
}

/// Public channels the person is not in, each one click from joined, each saying what it is before it is joined: its name, its topic on
/// one line, and how many people are in it.
struct BrowseChannelsSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var joining: Uuid?

    private var channels: [Channel] {
        let found = model.joinableChannels
        guard !query.isEmpty else { return found }
        let folded = MentionSuggest.fold(query)
        return found.filter {
            MentionSuggest.fold($0.title).contains(folded) || MentionSuggest.fold($0.topic ?? "").contains(folded)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: SharedWords.browseChannels, subtitle: "Find the conversations that matter to you.",
                image: "rectangle.stack"
            ) {
                dismiss()
            }
            Divider()
            TextField("Search channels", text: $query).purlayTextField().controlSize(.large)
                .padding(Spacing.space4)
            Group {
                if model.joinableChannels.isEmpty {
                    EmptyState(
                        "All Channels Joined", systemImage: "checkmark.circle",
                        description: Text("You are in every public channel."))
                } else if channels.isEmpty {
                    EmptyState.search(text: query)
                } else {
                    List(channels, id: \.id) { channel in
                        BrowseChannelRow(
                            channel: channel,
                            joining: joining == channel.id,
                            disabled: joining != nil,
                            join: { join(channel) }
                        )
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.inset).scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: Size.sizePalette, height: Size.sizeDialog - Spacing.space10)
        .background(Brand.surface100)
    }

    private func join(_ channel: Channel) {
        joining = channel.id
        Task {
            if await model.join(channel) { dismiss() }
            joining = nil
        }
    }
}

/// Start a conversation with one to nine people, or with oneself for notes. The server gives back the conversation that already exists
/// for that set of people, and that is the one that opens.
struct NewConversationSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var chosen: [User] = []
    @State private var busy = false
    @State private var failed = false
    @State private var loadingPeople = true
    @State private var peopleFailed = false
    @State private var refreshRevision = 0

    private var matchingPeople: [User] {
        let folded = MentionSuggest.fold(query)
        return model.workspacePeople.filter {
            folded.isEmpty || MentionSuggest.fold($0.displayName).contains(folded)
                || MentionSuggest.fold($0.username).contains(folded)
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var full: Bool { chosen.count >= ContractConstants.conversationPeopleMax - 1 }

    var body: some View {
        // Folded, filtered and sorted once per draw; the list and the empty state below both use it.
        let people = matchingPeople
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                title: "New Conversation", subtitle: "One person, a few people, or a note to yourself.",
                image: "bubble.left.and.bubble.right", closeTitle: SharedWords.cancel
            ) {
                dismiss()
            }
            .disabled(busy)
            Divider()
            TextField("Search people", text: $query).purlayTextField().controlSize(.large)
                .padding(Spacing.space4).disabled(busy)
            if !chosen.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.space1_5) {
                        ForEach(chosen, id: \.id) { person in
                            Button {
                                toggle(person)
                            } label: {
                                HStack(spacing: Spacing.space1) {
                                    Text(person.displayName).lineLimit(1)
                                    Image(systemName: "xmark").font(.caption2)
                                }
                            }
                            .purlayActionButton(.secondary, compact: true, shape: .capsule)
                            .accessibilityLabel("Remove \(person.displayName)")
                        }
                    }
                    .padding(.vertical, Spacing.space1)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, Spacing.space4).disabled(busy)
            }
            List(people, id: \.id) { person in
                let isChosen = chosen.contains { $0.id == person.id }
                NewConversationPersonRow(
                    person: person,
                    online: model.isOnline(person.id),
                    isSelf: person.id == model.me?.user.id,
                    isChosen: isChosen,
                    disabled: !isChosen && full
                ) {
                    toggle(person)
                }
                .listRowBackground(Color.clear)
            }
            .listStyle(.inset).scrollContentBackground(.hidden).disabled(busy)
            .overlay {
                if loadingPeople && model.workspacePeople.isEmpty {
                    ProgressView("Loading people…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if peopleFailed {
                    ContentUnavailableView {
                        Label("Couldn't Load People", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text("Check your connection and try again.")
                    } actions: {
                        Button {
                            refreshRevision &+= 1
                        } label: {
                            Text(EngineWords.tryAgain)
                        }
                        .purlayActionButton(.secondary)
                    }
                } else if people.isEmpty {
                    EmptyState.search(text: query)
                }
            }
            if failed {
                Text("Could not start the conversation. Check your connection and try again.").foregroundStyle(
                    Colors.dangerText.style
                )
                .font(.callout)
                .padding(.horizontal, Spacing.space4).padding(.bottom, Spacing.space3)
            }
            Divider()
            HStack {
                if full {
                    Text("That is as many people as a conversation holds.").font(.caption).foregroundStyle(
                        Brand.inkMuted)
                }
                Spacer()
                Button(busy ? "Opening…" : "Start Conversation", action: start)
                    .keyboardShortcut(.defaultAction)
                    .purlayActionButton(.primary)
                    .disabled(chosen.isEmpty || busy)
            }
            .padding(Spacing.space4)
        }
        .frame(width: Size.sizePalette, height: Size.sizeDialog)
        .background(Brand.surface100)
        .task(id: refreshRevision) {
            loadingPeople = true
            let success = await model.refreshPeople()
            guard !Task.isCancelled else { return }
            peopleFailed = !success && model.workspacePeople.isEmpty
            loadingPeople = false
        }
    }

    private func toggle(_ person: User) {
        failed = false
        if let at = chosen.firstIndex(where: { $0.id == person.id }) {
            chosen.remove(at: at)
        } else if !full {
            chosen.append(person)
        }
    }

    private func start() {
        guard !busy, !chosen.isEmpty else { return }
        busy = true
        failed = false
        Task {
            if await model.openConversation(with: chosen) { dismiss() } else { failed = true }
            busy = false
        }
    }
}

private struct BrowseChannelRow: View {
    let channel: Channel
    let joining: Bool
    let disabled: Bool
    let join: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.space3) {
            ChannelEmblem(channel: channel)
            VStack(alignment: .leading, spacing: Spacing.space1) {
                Text(Words.channelLabel(channel)).font(.headline).foregroundStyle(Brand.ink).lineLimit(1)
                if let topic = channel.topic, !topic.isEmpty {
                    Text(topic).font(.callout).foregroundStyle(Brand.inkMuted).lineLimit(1)
                }
                Text("\(channel.memberCount) people").font(.caption).foregroundStyle(Brand.inkMuted)
            }
            Spacer()
            Button(action: join) {
                if joining {
                    Text("Joining…")
                } else {
                    Text(SharedWords.join)
                }
            }
            .purlayActionButton(.secondary, compact: true)
            .disabled(disabled)
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, Spacing.space2)
        .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}

private struct NewConversationPersonRow: View {
    let person: User
    let online: Bool
    let isSelf: Bool
    let isChosen: Bool
    let disabled: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isChosen ? Brand.accent : Brand.inkMuted)
                PresenceAvatar(user: person, online: online, size: Size.sizeAvatar)
                VStack(alignment: .leading, spacing: Spacing.space1) {
                    Text(person.displayName).fontWeight(.medium).foregroundStyle(Brand.ink).lineLimit(1)
                    Text("@\(person.username)").font(.caption).foregroundStyle(Brand.inkMuted).lineLimit(1)
                }
                if isSelf { Text("You").font(.caption).foregroundStyle(Brand.inkMuted) }
                Spacer()
            }
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space2)
            .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
#endif
