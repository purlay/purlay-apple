import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct PersonCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let user: User
    let words: ChatStrings

    @State private var reporting: ReportTarget?
    @State private var blocking: User?

    private var card: MemberCard? { model.memberCard(for: user.id) }
    private var presence: ChatState.Presence? { model.chat.presence[user.id] }

    private var presenceState: (text: LocalizedStringResource, tone: PurlayTone) {
        if user.id == model.me?.user.id {
            if model.connection == .open && !model.isAway {
                return (words.personOnline, .green)
            } else if model.isAway {
                return (words.personAway, .amber)
            }
            return (words.personOffline, .neutral)
        }
        guard let presence, presence.online else {
            return (words.personOffline, .neutral)
        }
        return presence.away ? (words.personAway, .amber) : (words.personOnline, .green)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.space4) {
                    HStack(spacing: Spacing.space3) {
                        AvatarView(
                            name: user.displayName,
                            seed: user.id.value,
                            size: 56,
                            presence: presence)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: user.displayName)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Brand.ink)
                                .lineLimit(2)

                            Text(verbatim: "@\(user.username)")
                                .font(.subheadline)
                                .foregroundStyle(Brand.subtleInk(contrast))

                            if let title = card?.title, !title.isEmpty {
                                Text(verbatim: title)
                                    .font(.subheadline)
                                    .foregroundStyle(Brand.quietInk(contrast))
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.space2) {
                            statusPills
                        }
                        VStack(alignment: .leading, spacing: Spacing.space2) {
                            statusPills
                        }
                    }

                    if let card, card.status != nil || card.statusEmoji != nil {
                        HStack(spacing: Spacing.space2) {
                            if let emoji = card.statusEmoji, !emoji.isEmpty {
                                Text(verbatim: emoji)
                            }
                            if let status = card.status, !status.isEmpty {
                                Text(verbatim: status)
                                    .font(.body)
                                    .foregroundStyle(Brand.ink)
                            }
                        }
                        .padding(Spacing.space3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .purlayCard(cornerRadius: Radius.radiusMd)
                    }

                    if let zone = card?.timeZone {
                        TimelineView(.everyMinute) { context in
                            Label {
                                Text(
                                    context.date,
                                    format: Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)
                                )
                                .monospacedDigit()
                            } icon: {
                                Image(systemName: "clock")
                            }
                            .font(.subheadline)
                            .foregroundStyle(Brand.quietInk(contrast))
                        }
                    }

                    if user.id != model.me?.user.id && !model.isBlocked(user.id) {
                        Button {
                            dismiss()
                            Task { await model.openConversation(with: [user]) }
                        } label: {
                            Label {
                                Text(words.startDM)
                            } icon: {
                                Image(systemName: "bubble.left")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .purlayButton(.primary)
                    }

                    moderation
                }
                .padding(Spacing.space4)
            }
            .sheet(item: $reporting) { target in
                ReportSheet(model: model, target: target)
            }
            .blockQuestion(model: model, person: $blocking)
            .purlayCanvas()
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                }
            }
            .task {
                if card == nil {
                    _ = await model.refreshPeople()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Telling those who decide about the person, and blocking them; while a block stands, that it does and the way out of it.
    @ViewBuilder
    private var moderation: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            if model.isBlocked(user.id) {
                Label {
                    Text(SharedWords.blockStands)
                } icon: {
                    Image(systemName: "hand.raised.fill")
                }
                .font(.subheadline)
                .foregroundStyle(Brand.quietInk(contrast))
                Button {
                    Task { await model.unblock(user) }
                } label: {
                    Text(SharedWords.unblock)
                        .frame(maxWidth: .infinity)
                }
                .purlayButton(.primary)
                .disabled(model.isChangingBlock(user.id))
                .accessibilityIdentifier("person.unblock")
            }

            if model.canReport(user) {
                quietAction(SharedWords.reportMenu, systemImage: "flag", tint: Brand.accentText) {
                    reporting = .person(user)
                }
                .accessibilityIdentifier("person.report")
            }
            if model.canBlock(user) && !model.isBlocked(user.id) {
                quietAction(
                    SharedWords.blockPerson(user.displayName), systemImage: "hand.raised", tint: Brand.dangerText
                ) {
                    blocking = user
                }
                .disabled(model.isChangingBlock(user.id))
                .accessibilityIdentifier("person.block")
            }

            NoticeLine(model: model) { $0 == .blockFailed || $0 == .unblockFailed }
        }
    }

    private func quietAction(
        _ title: LocalizedStringResource, systemImage: String, tint: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
            }
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
    }

    @ViewBuilder
    private var statusPills: some View {
        PurlayStatusPill(Text(presenceState.text), tone: presenceState.tone, showDot: true)

        if let card {
            if card.isGuest {
                PurlayStatusPill(
                    Text(words.personGuest), tone: .amber, showDot: false,
                    systemImage: "person.badge.key")
            } else if card.role == .owner || card.role == .admin {
                PurlayStatusPill(
                    Text(card.role == .owner ? words.roleOwner : words.roleAdmin),
                    tone: .blue,
                    showDot: false)
            }
        }
    }
}
