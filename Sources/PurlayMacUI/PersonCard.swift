#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Makes what it wraps open the card of a person: who they are, what they do, how they are, and what time it is for them.
struct PersonCardButton<Label: View>: View {
    let model: AppModel
    let user: User
    @ViewBuilder let label: () -> Label
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .bottom) { PersonCard(model: model, user: user) { open = false } }
        .accessibilityHint("Shows this person’s profile")
    }
}

struct PersonCard: View {
    let model: AppModel
    let user: User
    let dismiss: () -> Void

    var body: some View {
        let card = model.memberCard(for: user.id)
        VStack(alignment: .leading, spacing: Spacing.space3) {
            HStack(spacing: Spacing.space3) {
                Avatar(user: user, size: Size.sizeAvatarLg * 1.6)
                VStack(alignment: .leading, spacing: 0) {
                    Text(user.displayName).typeStyle(Typography.title).lineLimit(2)
                    Text("@" + user.username).typeStyle(Typography.caption).foregroundStyle(Brand.inkMuted)
                    if let title = card?.title { Text(title).font(.callout).foregroundStyle(Brand.inkMuted) }
                }
            }
            if let card, card.status != nil || card.statusEmoji != nil {
                Label {
                    Text(card.status ?? "")
                } icon: {
                    Text(card.statusEmoji ?? "")
                }
                .font(.callout)
            }
            if let card, let zone = card.timeZone {
                TimelineView(.everyMinute) { context in
                    Label(localTime(card, zone: zone, at: context.date), systemImage: "clock")
                        .font(.callout).foregroundStyle(Brand.inkMuted)
                }
            }
            if card?.isGuest == true {
                Label("Guest", systemImage: "person.badge.key").font(.callout).foregroundStyle(Brand.inkMuted)
            }
            if model.isBlocked(user.id) {
                Label {
                    Text(SharedWords.blockStands)
                } icon: {
                    Image(systemName: "hand.raised.fill")
                }
                .font(.callout).foregroundStyle(Brand.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                UnblockButton(model: model, user: user)
            } else if user.id != model.me?.user.id {
                Button {
                    dismiss()
                    Task { await model.openConversation(with: [user]) }
                } label: {
                    Label("Message", systemImage: "bubble.left").frame(maxWidth: .infinity)
                }
                .purlayActionButton(.primary)
            }
            moderation
        }
        .padding(Spacing.space4)
        .frame(width: 280, alignment: .leading)
        .task { if card == nil { await model.refreshPeople() } }
    }

    /// Telling those who decide about the person, and blocking them. Each opens over the window, so the card goes first.
    @ViewBuilder private var moderation: some View {
        let blocks = model.canBlock(user) && !model.isBlocked(user.id)
        if model.canReport(user) || blocks {
            VStack(alignment: .leading, spacing: Spacing.space1) {
                if model.canReport(user) {
                    Button {
                        dismiss()
                        model.reportTarget = .person(user)
                    } label: {
                        Label {
                            Text(SharedWords.reportMenu)
                        } icon: {
                            Image(systemName: "flag")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .purlayActionButton(.ghost, compact: true)
                }
                if blocks {
                    Button {
                        dismiss()
                        model.blockTarget = user
                    } label: {
                        Label {
                            Text(SharedWords.blockPerson(user.displayName)).lineLimit(1)
                        } icon: {
                            Image(systemName: "hand.raised")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .purlayActionButton(.destructive, compact: true)
                }
            }
        }
    }

    /// "14:32 · 3 h ahead of you": the person's clock, and how it stands against this Mac's.
    private func localTime(_ card: MemberCard, zone: TimeZone, at date: Date) -> String {
        let time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))
        guard let ahead = card.hoursAhead(of: .current, at: date), ahead != 0 else { return time }
        let hours = abs(ahead).formatted(.number.precision(.fractionLength(0...1)))
        return ahead > 0
            ? String(localized: "\(time) · \(hours) h ahead of you")
            : String(localized: "\(time) · \(hours) h behind you")
    }
}
#endif
