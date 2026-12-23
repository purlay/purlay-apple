import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct InboxView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// The person put the card that offers notices away on this device.
    @AppStorage("notifications.cardDismissed") private var notificationsCardDismissed = false
    let model: AppModel
    let onOpenMessage: (Uuid) -> Void

    private var offersNotifications: Bool {
        PushNotices.offersCard(
            authorization: PushNotices.shared.authorization,
            serverSendsPushes: PushNotices.serverSendsPushes(model),
            dismissed: notificationsCardDismissed)
    }

    private static let regularFilterWidth: CGFloat = 680

    private var isUnreadOnly: Bool { model.inboxFilter == .unread }

    /// What was reported here, for whoever decides on it, above the messages of every category. The rest of what the modules tell
    /// has no place in this app's inbox yet.
    private var reports: [InboxUpdateRow] {
        guard model.inboxCategory == .all else { return [] }
        return model.updateRows.filter { row in
            guard case .contentReported = row.kind else { return false }
            return row.isUnread || !isUnreadOnly
        }
    }

    private var category: Binding<Inbox.Category> {
        Binding(
            get: { model.inboxCategory },
            set: { next in
                Task { await model.setInboxCategory(next) }
            })
    }

    var body: some View {
        Group {
            switch model.inboxStatus {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                ContentUnavailableView {
                    Label {
                        Text(Words.inboxLoadFailed)
                    } icon: {
                        Image(systemName: "tray")
                    }
                } actions: {
                    Button {
                        Task { await model.openInbox() }
                    } label: {
                        Text(EngineWords.tryAgain)
                    }
                    .purlayButton(.primary)
                }
            case .loaded:
                if model.inboxRows.isEmpty && reports.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(Words.allCaughtUp)
                        } icon: {
                            Image(systemName: "checkmark.circle")
                        }
                    } actions: {
                        if isUnreadOnly || model.inboxCategory != .all {
                            Button {
                                Task {
                                    await model.setInboxCategory(.all)
                                    await model.setInboxFilter(.all)
                                }
                            } label: {
                                Text(Words.resetFilters)
                            }
                            .purlayButton(.secondary)
                        }
                    }
                } else {
                    let groups = Inbox.sections(model.inboxRows, calendar: .current, now: Date())
                    List {
                        if !reports.isEmpty { reportsSection }
                        ForEach(groups, id: \.section) { group in
                            Section {
                                ForEach(group.rows) { row in
                                    Button {
                                        Task {
                                            await model.openInboxRow(row)
                                            onOpenMessage(row.channel)
                                        }
                                    } label: {
                                        inboxRowView(row)
                                    }
                                    .buttonStyle(.plain)
                                    .hoverEffect(.highlight)
                                    // The dot says it to the eye; this says it to VoiceOver.
                                    .accessibilityValue(
                                        row.isUnread ? Text(SharedWords.unreadLabel) : Text(verbatim: "")
                                    )
                                    .listRowBackground(Color.clear)
                                    .swipeActions(edge: .trailing) {
                                        if row.isUnread {
                                            Button {
                                                Task { await model.markInboxRead(row) }
                                            } label: {
                                                Label {
                                                    Text(Words.markAsRead)
                                                } icon: {
                                                    Image(systemName: "envelope.open")
                                                }
                                            }
                                            .tint(Brand.accent)
                                        }
                                    }
                                }
                            } header: {
                                Text(group.section == .today ? Words.todayMessages : Words.earlierMessages)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Brand.quietInk(contrast))
                                    .textCase(nil)
                            }
                        }
                        if model.inboxHasMore {
                            Button {
                                Task { await model.loadMoreInbox() }
                            } label: {
                                Text(SharedWords.loadEarlier)
                                    .frame(maxWidth: .infinity, minHeight: Size.sizeTouch)
                            }
                            .listRowBackground(Color.clear)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .contentMargins(.top, Spacing.space1, for: .scrollContent)
                    .refreshable { await model.openInbox() }
                }
            }
        }
        // Under the filters, above what it is about; it goes for good once the person has answered.
        .safeAreaInset(edge: .top, spacing: 0) {
            if offersNotifications {
                NotificationsCard(
                    turnOn: { Task { await PushNotices.shared.turnOn(for: model) } },
                    notNow: { notificationsCardDismissed = true }
                )
                .padding(.horizontal, Spacing.space4)
                .padding(.vertical, Spacing.space2)
                .frame(maxWidth: sizeClass == .regular ? Self.regularFilterWidth : .infinity)
                .frame(maxWidth: .infinity)
                .transition(.opacity)
            }
        }
        .purlayAnimation(.smooth, value: offersNotifications)
        .purlayTopFilterBar { filterHeader }
        .purlayCanvas()
        .purlayAnimation(.snappy, value: model.inboxCategory)
        .purlayAnimation(.snappy, value: model.inboxFilter)
        .sensoryFeedback(.selection, trigger: model.inboxCategory)
        .sensoryFeedback(.selection, trigger: model.inboxFilter)
        .navigationTitle(Text(SharedWords.inbox))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await model.openInbox() }
        .task { await PushNotices.shared.refreshAuthorization() }
    }

    /// Reports are decided on in the browser, so a row opens the workspace's reports there.
    private var reportsSection: some View {
        Section {
            ForEach(reports) { row in
                Button {
                    Task {
                        if let url = await model.openUpdate(row) { openURL(url) }
                    }
                } label: {
                    reportRow(row)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityValue(row.isUnread ? Text(SharedWords.unreadLabel) : Text(verbatim: ""))
                .accessibilityHint(Text(Words.openOnTheWeb))
                .accessibilityIdentifier("inbox.report")
                .listRowBackground(Color.clear)
                .swipeActions(edge: .trailing) {
                    if row.isUnread {
                        Button {
                            Task { await model.markUpdateRead(row.id) }
                        } label: {
                            Label {
                                Text(Words.markAsRead)
                            } icon: {
                                Image(systemName: "envelope.open")
                            }
                        }
                        .tint(Brand.accent)
                    }
                }
            }
        } header: {
            Text(SharedWords.reports)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.quietInk(contrast))
                .textCase(nil)
        }
    }

    private func reportRow(_ row: InboxUpdateRow) -> some View {
        let name = row.actor.flatMap { model.person($0)?.displayName } ?? String(localized: Words.unknownSender)
        let person = row.kind == .contentReported(person: true)
        return HStack(alignment: .top, spacing: Spacing.space3) {
            Circle()
                .fill(row.isUnread ? Brand.accent : Color.clear)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            Image(systemName: "flag")
                .foregroundStyle(Brand.warningText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(SharedWords.reported(person: person, by: name))
                    .font(.body)
                    .fontWeight(row.isUnread ? .semibold : .regular)
                    .foregroundStyle(row.isUnread ? Brand.ink : Brand.quietInk(contrast))
                Text(verbatim: DayAndTime.text(row.at.date))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Brand.subtleInk(contrast))
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.forward")
                .font(.caption)
                .foregroundStyle(Brand.subtleInk(contrast))
                .accessibilityHidden(true)
        }
        .frame(minHeight: Size.sizeTouch, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var filterHeader: some View {
        VStack(alignment: .leading, spacing: Spacing.space1_5) {
            Picker(selection: category) {
                Text(SharedWords.all).tag(Inbox.Category.all)
                Text(SharedWords.mentions).tag(Inbox.Category.mentions)
                Text(SharedWords.dms).tag(Inbox.Category.directMessages)
                Text(SharedWords.threads).tag(Inbox.Category.threads)
            } label: {
                Text(SharedWords.inbox)
            }
            .pickerStyle(.segmented)

            // One row under the categories: the action in words where they fit, else as its symbol (still named for
            // VoiceOver), and the two stacked only when even that does not fit, at the accessibility sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.space3) {
                    unreadOnlyToggle
                    Spacer(minLength: 0)
                    markAllRead
                }
                HStack(spacing: Spacing.space3) {
                    unreadOnlyToggle
                    Spacer(minLength: 0)
                    markAllRead(compact: true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    unreadOnlyToggle
                    markAllRead
                }
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space1_5)
        .frame(maxWidth: sizeClass == .regular ? Self.regularFilterWidth : .infinity)
        .frame(maxWidth: .infinity)
    }

    private var unreadOnlyToggle: some View {
        Button {
            Task { await model.setInboxFilter(isUnreadOnly ? .all : .unread) }
        } label: {
            HStack(spacing: 6) {
                Image(
                    systemName: isUnreadOnly
                        ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
                )
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
                Text(Words.unreadOnly)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isUnreadOnly ? Brand.onAccent : Brand.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(isUnreadOnly ? Brand.accent : Brand.surface200, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(
                        isUnreadOnly ? Color.clear : Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
            }
            .frame(minHeight: Size.sizeTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityAddTraits(isUnreadOnly ? .isSelected : [])
        .accessibilityIdentifier("inbox.filterMenu")
    }

    private var markAllRead: some View { markAllRead(compact: false) }

    @ViewBuilder
    private func markAllRead(compact: Bool) -> some View {
        if model.inboxRows.contains(where: \.isUnread) {
            Button {
                Task { await model.markAllInboxRead() }
            } label: {
                Group {
                    if compact {
                        // The symbol a row's own swipe uses to mark it read.
                        Image(systemName: "envelope.open")
                            .font(.title3)
                            .frame(minWidth: Size.sizeTouch)
                    } else {
                        Text(SharedWords.markAllRead)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(Brand.accentText)
                .frame(minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
            .accessibilityLabel(Text(SharedWords.markAllRead))
        }
    }

    private func inboxRowView(_ row: InboxRow) -> some View {
        let sender = row.senders.first?.displayName ?? String(localized: Words.unknownSender)
        let channel = model.chat.channels[row.channel]
        return HStack(alignment: .top, spacing: Spacing.space3) {
            Circle()
                .fill(row.isUnread ? Brand.accent : Color.clear)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 4) {
                MessageMetaLine(
                    sender: sender, isQuiet: !row.isUnread, channel: channel, date: row.at.date)

                MessagePreview.text(row.message.content)
                    .font(.body)
                    .foregroundStyle(row.isUnread ? Brand.ink : Brand.quietInk(contrast))
                    .lineLimit(2)

                if row.replyCount > 1 {
                    Text(SharedWords.replies(row.replyCount))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.accentText)
                }
            }
        }
        .frame(minHeight: Size.sizeTouch, alignment: .leading)
        .contentShape(Rectangle())
    }
}
