#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Elevated glass/tonal channel header bar pinned at the top of the conversation feed.
struct ChannelHeaderBanner: View {
    let model: AppModel
    let channel: Channel
    let openMembers: () -> Void
    let openDetails: () -> Void

    private var unresolvedCount: Int {
        model.window?.messages.filter { $0.thread != nil && $0.thread?.resolvedAt == nil }.count ?? 0
    }

    var body: some View {
        HStack(spacing: Spacing.space3) {
            ChannelEmblem(channel: channel, size: Size.sizeAvatar)
            VStack(alignment: .leading, spacing: Spacing.space0_5) {
                HStack(spacing: Spacing.space1_5) {
                    Text(Words.channelLabel(channel))
                        .purlayType(Typography.title)
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                    if channel.starred {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(Brand.warning)
                            .accessibilityHidden(true)
                    }
                    if let incident = channel.incident {
                        PurlayStatusPill(
                            Text("\(incident.severityName) · \(incident.statusName)"),
                            tone: incident.severity == .v1 || incident.severity == .v2 ? .red : .amber
                        )
                    } else if unresolvedCount > 0 {
                        PurlayStatusPill(
                            Text("\(unresolvedCount) open topics"),
                            tone: .blue
                        )
                    }
                }
                if let topic = channel.topic, !topic.isEmpty {
                    Text(topic)
                        .purlayType(Typography.label)
                        .foregroundStyle(Brand.inkMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Spacing.space2)
            HStack(spacing: Spacing.space1_5) {
                HeaderMembersPill(count: channel.memberCount, action: openMembers)
                HeaderIconButton(
                    systemImage: "pin",
                    helpText: "Pinned messages",
                    accessibilityText: "Pinned messages"
                ) {
                    model.pinsOpen = true
                }
                HeaderIconButton(
                    systemImage: "magnifyingglass",
                    helpText: "Search this conversation",
                    accessibilityText: "Search this conversation"
                ) {
                    model.openChannelSearch(channel.id)
                }
                HeaderIconButton(
                    systemImage: "info.circle",
                    helpText: "Channel details, members and files",
                    accessibilityText: "Channel Details",
                    action: openDetails
                )
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2_5)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusXl))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusXl)
                .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
        }
        .purlayTokenShadow(Shadows.shadowCard, intensity: 0.22)
        .padding(.horizontal, Spacing.space4)
        .padding(.top, Spacing.space2)
        .padding(.bottom, Spacing.space1)
    }
}

private struct HeaderMembersPill: View {
    let count: Int
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space1) {
                Image(systemName: "person.2")
                    .font(.system(size: 12.5, weight: .medium))
                Text(count, format: .number)
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(hovered ? Brand.ink : Brand.inkMuted)
            .padding(.horizontal, Spacing.space3)
            .frame(minHeight: 30)
            .background((hovered ? Brand.navHover : Brand.surface200.opacity(0.75)), in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(hovered ? Brand.borderDefault : Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovered)
        .help("Channel members")
        .accessibilityLabel("Channel members, \(count)")
    }
}

private struct HeaderIconButton: View {
    let systemImage: String
    let helpText: LocalizedStringKey
    let accessibilityText: LocalizedStringKey
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.caption.weight(.medium))
                .foregroundStyle(hovered ? Brand.ink : Brand.inkMuted)
                .frame(width: 30, height: 30)
                .background((hovered ? Brand.navHover : Brand.surface200.opacity(0.75)), in: .circle)
                .overlay {
                    Circle()
                        .strokeBorder(
                            hovered ? Brand.borderDefault : Brand.borderSubtle,
                            lineWidth: Stroke.strokeHairline
                        )
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovered)
        .help(helpText)
        .accessibilityLabel(accessibilityText)
    }
}
#endif
