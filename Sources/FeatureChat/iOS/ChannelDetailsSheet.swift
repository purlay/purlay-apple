import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct ChannelDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast
    let scope: ChatScope
    let channelID: Uuid
    let words: ChatStrings

    @State private var members: [User] = []
    @State private var membersLoading = true
    @State private var membersFailed = false
    @State private var membersError: LocalizedStringResource?
    @State private var files: [ChannelFile] = []
    @State private var filesLoading = true
    @State private var filesFailed = false
    @State private var filesError: LocalizedStringResource?
    @State private var showingAddPeople = false
    @State private var showingAddBookmark = false
    @State private var confirmingLeave = false
    @State private var notificationLevel: NotificationLevel = .all

    private var model: AppModel { scope.model }
    private var channel: Channel? { scope.channel(channelID) }

    var body: some View {
        NavigationStack {
            Group {
                if let channel {
                    List {
                        headerSection(channel)
                            .listRowBackground(Brand.surface100)
                        controlsSection(channel)
                            .listRowBackground(Brand.surface100)
                        bookmarksSection(channel)
                            .listRowBackground(Brand.surface100)
                        membersSection(channel)
                            .listRowBackground(Brand.surface100)
                        filesSection
                            .listRowBackground(Brand.surface100)
                        if channel.type != .directMessage && channel.state != nil {
                            leaveSection(channel)
                                .listRowBackground(Brand.surface100)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
                    .sheet(isPresented: $showingAddPeople) {
                        AddPeopleSheet(
                            model: model,
                            channel: channel,
                            existingMemberIDs: Set(members.map(\.id)),
                            words: words
                        ) {
                            Task { await loadMembers() }
                        }
                    }
                    .sheet(isPresented: $showingAddBookmark) {
                        AddBookmarkSheet(model: model, channelID: channel.id, words: words)
                    }
                    .confirmationDialog(
                        Text(words.leaveChannelConfirm),
                        isPresented: $confirmingLeave,
                        titleVisibility: .visible
                    ) {
                        Button(role: .destructive) {
                            Task {
                                if await model.leave(channel) {
                                    dismiss()
                                }
                            }
                        } label: {
                            Text(words.leaveChannel)
                        }
                        Button(role: .cancel) {
                        } label: {
                            Text(words.cancel)
                        }
                    }
                } else {
                    ContentUnavailableView {
                        Label {
                            Text(words.channelUnavailable)
                        } icon: {
                            Image(systemName: "lock")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.channelDetails))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
        .task(id: channelID) {
            notificationLevel = channel?.notificationLevel ?? .all
            await loadDetails()
        }
    }

    private func headerSection(_ channel: Channel) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                HStack(spacing: Spacing.space2) {
                    Image(
                        systemName: channel.type == .directMessage
                            ? "person.fill" : (channel.type == .private ? "lock.fill" : "number")
                    )
                    .foregroundStyle(Brand.accentText)
                    Text(verbatim: channel.title)
                        .font(.headline)
                        .foregroundStyle(Brand.ink)
                }
                if let topic = channel.topic, !topic.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(words.channelTopic)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Brand.subtleInk(contrast))
                        Text(verbatim: topic)
                            .font(.subheadline)
                            .foregroundStyle(Brand.quietInk(contrast))
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func controlsSection(_ channel: Channel) -> some View {
        Section {
            Button {
                Task { await model.setStarred(!channel.starred, channel) }
            } label: {
                Label {
                    Text(channel.starred ? words.unstar : words.star)
                        .foregroundStyle(Brand.ink)
                } icon: {
                    Image(systemName: channel.starred ? "star.fill" : "star")
                        .foregroundStyle(Brand.warning)
                }
            }

            Picker(selection: $notificationLevel) {
                Text(words.notifyAllMessages).tag(NotificationLevel.all)
                Text(words.notifyMentionsOnly).tag(NotificationLevel.mentions)
                Text(words.muteNotifications).tag(NotificationLevel.none)
            } label: {
                Label {
                    Text(words.channelNotifications)
                } icon: {
                    Image(systemName: "bell")
                }
            }
            .onChange(of: notificationLevel) { _, next in
                guard next != (channel.notificationLevel ?? .all) else { return }
                Task {
                    if !(await model.setNotifications(next, in: channel.id)) {
                        notificationLevel = channel.notificationLevel ?? .all
                    }
                }
            }
        }
    }

    private func bookmarksSection(_ channel: Channel) -> some View {
        let bookmarks = model.bookmarks(in: channel.id)
        let canChange = model.canChangeBookmarks(in: channel.id)
        return Section {
            if bookmarks.isEmpty {
                Text(words.noBookmarks)
                    .foregroundStyle(Brand.subtleInk(contrast))
            } else {
                ForEach(bookmarks, id: \.id) { bookmark in
                    Button {
                        if let url = ChannelBookmarksBar.webURL(bookmark) {
                            openURL(url)
                        }
                    } label: {
                        HStack(spacing: Spacing.space2) {
                            Image(systemName: "link")
                                .foregroundStyle(Brand.accentText)
                            Text(verbatim: bookmark.title)
                                .foregroundStyle(Brand.ink)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                                .font(.caption)
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                        .frame(minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                    .swipeActions(edge: .trailing) {
                        if canChange {
                            Button(role: .destructive) {
                                Task { await model.removeBookmark(bookmark) }
                            } label: {
                                Label {
                                    Text(words.removeBookmark)
                                } icon: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                }
            }
            if canChange {
                Button {
                    showingAddBookmark = true
                } label: {
                    Label {
                        Text(words.addBookmark)
                    } icon: {
                        Image(systemName: "plus.circle")
                    }
                }
            }
        } header: {
            Text(words.bookmarksTitle)
        }
    }

    private func membersSection(_ channel: Channel) -> some View {
        Section {
            if membersLoading && members.isEmpty {
                ProgressView()
            } else if membersFailed && members.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.space2) {
                    if let membersError {
                        Text(membersError)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                    Button {
                        Task { await loadMembers() }
                    } label: {
                        Text(words.tryAgain)
                            .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .purlayPointerHover()
                }
            } else if members.isEmpty {
                Text(words.noMembersYet)
                    .foregroundStyle(Brand.subtleInk(contrast))
            } else {
                ForEach(members, id: \.id) { member in
                    HStack(spacing: Spacing.space3) {
                        AvatarView(
                            name: member.displayName,
                            seed: member.id.value,
                            size: 32,
                            presence: model.chat.presence[member.id])
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: member.displayName)
                                .font(.body)
                                .foregroundStyle(Brand.ink)
                            Text(verbatim: "@\(member.username)")
                                .font(.caption)
                                .foregroundStyle(Brand.subtleInk(contrast))
                        }
                    }
                }
            }
            if channel.type != .directMessage && channel.state != nil {
                Button {
                    showingAddPeople = true
                } label: {
                    Label {
                        Text(words.addPeople)
                    } icon: {
                        Image(systemName: "person.badge.plus")
                    }
                }
            }
        } header: {
            Text(words.channelMembers)
        }
    }

    private func leaveSection(_ channel: Channel) -> some View {
        Section {
            Button(role: .destructive) {
                confirmingLeave = true
            } label: {
                Label {
                    Text(words.leaveChannel)
                } icon: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .foregroundStyle(Brand.dangerText)
                }
            }
        }
    }

    private var filesSection: some View {
        Section {
            if filesLoading && files.isEmpty {
                ProgressView()
            } else if filesFailed && files.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.space2) {
                    if let filesError {
                        Text(filesError)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                    Button {
                        Task { await loadFiles() }
                    } label: {
                        Text(words.tryAgain)
                            .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .purlayPointerHover()
                }
            } else if files.isEmpty {
                Text(words.noSharedFiles)
                    .foregroundStyle(Brand.subtleInk(contrast))
            } else {
                ForEach(files, id: \.attachment.id) { item in
                    HStack(spacing: Spacing.space2) {
                        Image(systemName: icon(for: item.attachment.kind))
                            .foregroundStyle(Brand.accentText)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: item.attachment.fileName)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Brand.ink)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(
                                ByteCountFormatter.string(
                                    fromByteCount: Int64(item.attachment.sizeBytes), countStyle: .file)
                            )
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Brand.subtleInk(contrast))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        } header: {
            Text(words.sharedFiles)
        }
    }

    private func loadDetails() async {
        async let loadedMembers: () = loadMembers()
        async let loadedFiles: () = loadFiles()
        _ = await (loadedMembers, loadedFiles)
    }

    private func loadMembers() async {
        membersLoading = true
        membersFailed = false
        membersError = nil
        defer { membersLoading = false }
        do {
            members = try await model.members(in: channelID)
        } catch {
            membersFailed = true
            membersError = EngineWords.notice(.loadFailed)
        }
    }

    private func loadFiles() async {
        filesLoading = true
        filesFailed = false
        filesError = nil
        defer { filesLoading = false }
        do {
            files = try await model.files(in: channelID).data
        } catch {
            filesFailed = true
            filesError = EngineWords.notice(.loadFailed)
        }
    }

    private func icon(for kind: AttachmentKind) -> String {
        switch kind {
        case .image: "photo"
        case .video: "film"
        case .audio: "waveform"
        default: "doc"
        }
    }
}
