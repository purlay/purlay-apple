import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct ChannelDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let scope: ChatScope
    let channelID: Uuid
    let words: ChatStrings

    @State private var members: [User] = []
    @State private var membersLoading = true
    @State private var membersFailed = false
    @State private var files: [ChannelFile] = []
    @State private var filesLoading = true
    @State private var filesFailed = false

    private var model: AppModel { scope.model }
    private var channel: Channel? { scope.channel(channelID) }

    var body: some View {
        NavigationStack {
            Group {
                if let channel {
                    List {
                        headerSection(channel)
                        controlsSection(channel)
                        membersSection
                        filesSection
                    }
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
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
            .navigationTitle(Text(words.channelDetails))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.dismiss)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task(id: channelID) {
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
        let levelBinding = Binding<NotificationLevel>(
            get: { channel.notificationLevel ?? .all },
            set: { next in
                Task { _ = await model.setNotifications(next, in: channel.id) }
            })
        return Section {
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

            Picker(selection: levelBinding) {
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
        }
    }

    private var membersSection: some View {
        Section {
            if membersLoading && members.isEmpty {
                ProgressView()
            } else if membersFailed && members.isEmpty {
                Button {
                    Task { await loadMembers() }
                } label: {
                    Text(words.tryAgain)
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
        } header: {
            Text(words.channelMembers)
        }
    }

    private var filesSection: some View {
        Section {
            if filesLoading && files.isEmpty {
                ProgressView()
            } else if filesFailed && files.isEmpty {
                Button {
                    Task { await loadFiles() }
                } label: {
                    Text(words.tryAgain)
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
        defer { membersLoading = false }
        do {
            members = try await model.members(in: channelID)
        } catch {
            membersFailed = true
        }
    }

    private func loadFiles() async {
        filesLoading = true
        filesFailed = false
        defer { filesLoading = false }
        do {
            files = try await model.files(in: channelID).data
        } catch {
            filesFailed = true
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
