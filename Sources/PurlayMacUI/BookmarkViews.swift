#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// The row under the window's title (D-218, D-243): the megaphone of an announcement channel, how many topics are open in what
/// is loaded (a press shows them), then the channel's links, each opened in the browser, and a way to add one for a member.
/// Nothing at all where there is nothing to show. The channel's name, topic and controls are the toolbar's alone.
struct ChannelBar: View {
    let model: AppModel
    let channel: Channel

    private var bookmarks: [ChannelBookmark] { model.bookmarks(in: channel.id) }
    private var canChange: Bool { model.canChangeBookmarks(in: channel.id) }
    private var openQuestions: Int {
        model.window?.messages.filter { $0.thread != nil && $0.thread?.resolvedAt == nil }.count ?? 0
    }

    var body: some View {
        let openQuestions = openQuestions
        if channel.onlyAdminsPost || openQuestions > 0 || !bookmarks.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.space2) {
                    if channel.onlyAdminsPost {
                        Label("Announcements", systemImage: "megaphone")
                            .typeStyle(Typography.caption)
                            .foregroundStyle(Brand.inkMuted)
                            .help("Only owners and admins post here")
                            .accessibilityLabel("Announcement channel: only owners and admins post here")
                    }
                    if openQuestions > 0 {
                        Button {
                            Task {
                                await model.setUnresolvedChannel(channel.id)
                                await model.openUnresolved()
                            }
                        } label: {
                            PurlayStatusPill(Text("\(openQuestions) open questions"), tone: .blue)
                        }
                        .buttonStyle(.plain)
                        .help("Show this channel's open questions")
                    }
                    if (channel.onlyAdminsPost || openQuestions > 0) && !bookmarks.isEmpty {
                        Divider().frame(height: Size.sizeIconMd)
                    }
                    ForEach(bookmarks, id: \.id) { bookmark in
                        BookmarkChip(model: model, bookmark: bookmark, canRemove: canChange)
                    }
                    if canChange && !bookmarks.isEmpty {
                        Button("Add Bookmark…", systemImage: "plus") { model.addingBookmark = channel.id }
                            .labelStyle(.iconOnly)
                            .purlayActionButton(.ghost, compact: true, shape: .circle)
                            .help("Add a bookmark to this channel")
                    }
                }
                .padding(.horizontal, Spacing.space4)
                .padding(.vertical, Spacing.space1)
            }
            .scrollIndicators(.never)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.surface050)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Brand.borderSubtle)
                    .frame(height: Stroke.strokeHairline)
            }
        }
    }
}

/// One link: its name, opened in the browser on a click; copied or taken off from its menu.
struct BookmarkChip: View {
    let model: AppModel
    let bookmark: ChannelBookmark
    let canRemove: Bool
    @State private var hovering = false
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            if let url = BookmarkLink.url(bookmark) { openURL(url) }
        } label: {
            Label(bookmark.title, systemImage: "link")
                .typeStyle(Typography.caption)
                .foregroundStyle(hovering ? Brand.ink : Brand.inkMuted)
                .lineLimit(1)
                .padding(.horizontal, Spacing.space2)
                .padding(.vertical, Spacing.space1)
                .background(hovering ? Brand.navHover : Brand.surface200.opacity(0.75), in: .capsule)
                .overlay {
                    Capsule()
                        .strokeBorder(
                            hovering ? Brand.borderDefault : Brand.borderSubtle,
                            lineWidth: Stroke.strokeHairline
                        )
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .help(bookmark.url)
        .contextMenu { BookmarkMenu(model: model, bookmark: bookmark, canRemove: canRemove) }
        .accessibilityHint(Text("Opens \(bookmark.url) in your browser"))
    }
}

struct BookmarkMenu: View {
    let model: AppModel
    let bookmark: ChannelBookmark
    let canRemove: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Open in Browser", systemImage: "safari") {
            if let url = BookmarkLink.url(bookmark) { openURL(url) }
        }
        Button("Copy Link", systemImage: "link") { Clipboard.copy(bookmark.url) }
        if canRemove {
            Divider()
            Button("Remove Bookmark", systemImage: "trash", role: .destructive) {
                Task { await model.removeBookmark(bookmark) }
            }
        }
    }
}

enum BookmarkLink {
    /// Only a web address is opened: the server keeps no other, and the app does not trust that it never will.
    static func url(_ bookmark: ChannelBookmark) -> URL? {
        guard let url = URL(string: bookmark.url), let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else { return nil }
        return url
    }
}

/// Adds a link to a channel: an address, read as `https://` when typed bare, and a name, the site's own when left empty.
struct AddBookmarkSheet: View {
    let model: AppModel
    let channel: Uuid
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var title = ""
    @State private var outcome: AppModel.BookmarkAddOutcome?
    @State private var busy = false

    private var url: String? { BookmarkAddress.url(address) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeading(
                title: "Add Bookmark", subtitle: "A link everyone in this channel keeps at hand.", image: "link"
            )
            .padding(Spacing.space5)
            Divider()
            Form {
                Section {
                    TextField("Address", text: $address, prompt: Text("docs.example.com"))
                        .onSubmit(add)
                        .onChange(of: address) { _, _ in outcome = nil }
                    if !address.isEmpty && url == nil {
                        Text("Use a web address, like https://docs.example.com.")
                            .font(.caption).foregroundStyle(Colors.dangerText.style)
                    }
                    TextField("Name", text: $title, prompt: Text(url.map { BookmarkAddress.title("", for: $0) } ?? ""))
                        .onSubmit(add)
                        .onChange(of: title) { _, _ in outcome = nil }
                    Text("Optional. The site's name is used if left empty.")
                        .font(.caption).foregroundStyle(Brand.inkMuted)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(height: 180)
            .disabled(busy)
            if let feedback = outcome?.feedback {
                feedback.font(.callout)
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
                Button(action: add) {
                    HStack {
                        if busy { ProgressView().controlSize(.small) }
                        Text(busy ? "Adding…" : "Add Bookmark")
                    }
                }
                .keyboardShortcut(.defaultAction)
                .purlayActionButton(.primary)
                .disabled(url == nil || busy)
            }
            .padding(Spacing.space4)
        }
        .frame(width: Size.sizeDialog)
        .background(Brand.surface100)
    }

    private func add() {
        guard url != nil, !busy else { return }
        busy = true
        outcome = nil
        Task {
            let result = await model.addBookmarkWithOutcome(title: title, address: address, in: channel)
            busy = false
            if result == .added { dismiss() } else { outcome = result }
        }
    }
}

extension AppModel.BookmarkAddOutcome {
    @MainActor var feedback: ActionFeedback? {
        switch self {
        case .added: nil
        case .temporarilyUnavailable:
            ActionFeedback(message: "Adding bookmarks is temporarily unavailable. Try again.", isError: false)
        case .invalid:
            ActionFeedback(message: "Check the address and the name, then try again.", isError: true)
        case .full:
            ActionFeedback(
                message: "This channel has as many bookmarks as it can hold. Remove one first.", isError: true)
        case .failed:
            ActionFeedback(message: "Could not add the bookmark. Check your connection and try again.", isError: true)
        }
    }
}

/// The channel's links in its details: each opened, copied or taken off, and one added.
struct BookmarkDetails: View {
    let model: AppModel
    let channel: Channel

    private var bookmarks: [ChannelBookmark] { model.bookmarks(in: channel.id) }
    private var canChange: Bool { model.canChangeBookmarks(in: channel.id) }

    var body: some View {
        if canChange || !bookmarks.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                Text("BOOKMARKS").font(.caption.weight(.semibold)).foregroundStyle(Brand.inkMuted)
                if bookmarks.isEmpty {
                    Text("Links kept at hand appear under the channel's header.")
                        .font(.callout).foregroundStyle(Brand.inkMuted)
                }
                ForEach(bookmarks, id: \.id) { bookmark in
                    HStack(spacing: Spacing.space2) {
                        BookmarkChip(model: model, bookmark: bookmark, canRemove: canChange)
                        Spacer(minLength: 0)
                        if canChange {
                            Button("Remove \(bookmark.title)", systemImage: "xmark.circle") {
                                Task { await model.removeBookmark(bookmark) }
                            }
                            .labelStyle(.iconOnly)
                            .purlayActionButton(.ghost, compact: true, shape: .circle)
                            .help("Remove bookmark")
                        }
                    }
                }
                if canChange {
                    Button("Add Bookmark…", systemImage: "plus") { model.addingBookmark = channel.id }
                        .purlayActionButton(.secondary, compact: true)
                }
            }
        }
    }
}

/// What stands where the box would, in an announcement channel, for somebody who does not post there (D-243).
struct AnnouncementNote: View {
    var body: some View {
        Label(
            "Only owners and admins post in this channel. You can still reply in a thread.",
            systemImage: "megaphone"
        )
        .typeStyle(Typography.label)
        .foregroundStyle(Brand.inkMuted)
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusXl))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusXl)
                .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
        }
        .purlayTokenShadow(Shadows.shadowCard, intensity: 0.22)
        .frame(maxWidth: Size.sizeFeedMax)
        .padding(.horizontal, Spacing.space4)
        .padding(.bottom, Spacing.space3)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// How a channel is posted to, in its details: who starts conversations in it. The rule is changed in the browser, where the
/// channel's settings are.
struct PostingDetails: View {
    let model: AppModel
    let channel: Channel
    @Environment(\.openURL) private var openURL

    private var isAdmin: Bool { model.workspaceRole == .owner || model.workspaceRole == .admin }

    var body: some View {
        if channel.type != .directMessage {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                Text("POSTING").font(.caption.weight(.semibold)).foregroundStyle(Brand.inkMuted)
                Label(
                    channel.onlyAdminsPost ? "Only owners and admins can post" : "Everyone in the channel can post",
                    systemImage: channel.onlyAdminsPost ? "megaphone" : "bubble.left.and.bubble.right"
                )
                if channel.onlyAdminsPost {
                    Text("Everyone in the channel can still reply in threads.")
                        .font(.caption).foregroundStyle(Brand.inkMuted)
                }
                if isAdmin && channel.state != nil {
                    Button("Change in Browser…", systemImage: "safari") {
                        if let url = model.webURL(.channel(channel.id)) { openURL(url) }
                    }
                    .purlayActionButton(.secondary, compact: true)
                    .help("Who can post is changed in the channel's settings in the browser")
                }
            }
        }
    }
}
#endif
