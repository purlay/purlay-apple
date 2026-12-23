#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A message in a list where it may have only files: its words as a preview, or that it is a message of attachments.
struct MessageSummary: View {
    let content: String

    var body: some View {
        if content.isEmpty { Text("Attachment message") } else { MessagePreview.text(content) }
    }
}

struct SheetHeading: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringKey
    let image: String

    var body: some View {
        HStack(spacing: Spacing.space3) {
            Image(systemName: image)
                .font(.title3.weight(.medium)).foregroundStyle(Brand.accentText)
                .frame(width: Size.sizeRailItem, height: Size.sizeRailItem)
                .background(Brand.accentSoft, in: .rect(cornerRadius: Radius.radiusOverlay))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.space1) {
                Text(title).font(.title2.bold()).foregroundStyle(Brand.ink).accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.callout).foregroundStyle(Brand.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct IsPageKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// The view is shown as a page of the window, not as a sheet over it: there is nothing to dismiss and no fixed size.
    var isPage: Bool {
        get { self[IsPageKey.self] }
        set { self[IsPageKey.self] = newValue }
    }
}

/// A sheet's fixed size, or, as a page, full-width so dividers span the pane cleanly while header/content align to 880pt.
struct ModalFrame: ViewModifier {
    let width: Double
    let height: Double
    @Environment(\.isPage) private var isPage

    @ViewBuilder func body(content: Content) -> some View {
        if isPage {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            content.frame(width: width, height: height)
        }
    }
}

/// Sheets keep their heading at the top, independently of the height of a list, loading state or empty state below it.
///
/// As a page of the window the heading is the window's own title and subtitle, as the Inbox's is, and Refresh is in the toolbar:
/// drawn in the page too, the name would be said twice.
struct SheetHeader: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringKey
    let image: String
    /// What the page belongs to (a channel, for its pins), said in place of the subtitle.
    var place: String?
    var closeTitle: LocalizedStringResource = SharedWords.done
    /// A list that can be read again offers it beside Done.
    var refresh: (() -> Void)?
    var refreshing = false
    let close: () -> Void
    @Environment(\.isPage) private var isPage

    var body: some View {
        if isPage {
            Color.clear
                .frame(height: 0)
                .navigationTitle(Text(title))
                .navigationSubtitle(place.map { Text(verbatim: $0) } ?? Text(subtitle))
                .toolbar {
                    if refresh != nil {
                        ToolbarItem(placement: .primaryAction) { refreshButton }
                    }
                }
        } else {
            heading
        }
    }

    private var heading: some View {
        HStack(spacing: Spacing.space4) {
            SheetHeading(title: title, subtitle: subtitle, image: image)
            if refresh != nil {
                refreshButton
                    .purlayActionButton(.ghost, compact: true, shape: .circle)
                    .fixedSize()
            }
            Button(action: close) { Text(closeTitle) }
                .keyboardShortcut(.cancelAction)
                .purlayActionButton(.secondary, compact: true)
                .fixedSize()
        }
        .padding(Spacing.space5)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var refreshButton: some View {
        Button {
            refresh?()
        } label: {
            Label {
                Text(SharedWords.refresh)
            } icon: {
                Image(systemName: "arrow.clockwise")
            }
        }
        .labelStyle(.iconOnly)
        .help(Text(SharedWords.refresh))
        .disabled(refreshing)
    }
}

extension View {
    /// The menu of a row's actions: three quiet dots, with no arrow beside them, the same on every page.
    func rowActionsMenu() -> some View {
        menuStyle(.borderlessButton).menuIndicator(.hidden).tint(Brand.inkMuted).fixedSize()
    }
}

/// Native empty-state layout with explicit reading colours. Default secondary labels become too faint on a dark inspector.
struct EmptyState: View {
    let title: LocalizedStringKey
    let systemImage: String
    let description: Text?

    init(_ title: LocalizedStringKey, systemImage: String, description: Text? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.description = description
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).foregroundStyle(Brand.ink)
            } icon: {
                Image(systemName: systemImage).foregroundStyle(Brand.inkMuted)
            }
        } description: {
            if let description { description.foregroundStyle(Brand.inkMuted) }
        }
    }

    static func search(text: String) -> EmptyState {
        EmptyState(
            "No Results", systemImage: "magnifyingglass",
            description: Text("No matches for “\(text)”. Try another search."))
    }
}

struct ActionFeedback: View {
    let message: LocalizedStringKey
    let isError: Bool

    var systemImage: String { isError ? "exclamationmark.circle" : "info.circle" }

    var body: some View {
        Label(message, systemImage: systemImage)
            .foregroundStyle(isError ? Brand.dangerText : Brand.inkMuted)
    }
}

// The small parts every screen is built from: a person's face, whether they are here, a count. Each takes its sizes and colours
// from the tokens, so the sidebar, the feed and the thread draw a person the same way.

/// A person's picture, or their initials on a colour of their own when there is no picture (or it does not load). The colour is
/// chosen from the person's id, so the same person is the same colour everywhere and on every launch.
struct Avatar: View {
    let name: String
    let id: String?
    let picture: String?
    var size: Double = Size.sizeAvatarLg
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(user: User?, size: Double = Size.sizeAvatarLg) {
        name = user?.displayName ?? ""
        id = user?.id.value
        picture = user?.avatarUrl
        self.size = size
    }

    init(current: CurrentUser?, size: Double = Size.sizeAvatarLg) {
        name = current?.displayName ?? ""
        id = current?.id.value
        picture = current?.avatarUrl
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle().fill(background.style)
            Text(initials)
                .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                .foregroundStyle(Brand.ink)
                .minimumScaleFactor(0.5)
            if let url = pictureURL {
                AsyncImage(
                    url: url,
                    transaction: Transaction(
                        animation: reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationOverlay))
                ) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                }
                .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Only an absolute web address is fetched: a relative or odd value is the initials, not a request somewhere unexpected.
    private var pictureURL: URL? {
        guard let text = picture, let url = URL(string: text), let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http", url.host != nil
        else { return nil }
        return url
    }

    private var initials: String { Self.initials(name) }

    private var background: TokenColor {
        let colours = [Colors.avatar1, Colors.avatar2, Colors.avatar3, Colors.avatar4, Colors.avatar5, Colors.avatar6]
        guard let id else { return Colors.avatar1 }
        let sum = id.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0x7fff_ffff }
        return colours[sum % colours.count]
    }

    /// Two letters, as the web draws them: the first of the first two words, or the first two of a single word.
    static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "_" || $0 == "." })
        let letters: String
        switch words.count {
        case 0: letters = "?"
        case 1: letters = String(words[0].prefix(2))
        default: letters = String(words[0].prefix(1)) + String(words[1].prefix(1))
        }
        return letters.uppercased(with: Locale.current)
    }
}

/// A person's face with whether they are here, as a dot at its corner. Presence is decoration (`UX.md` §2): it is never the
/// only way something is said, so VoiceOver hears it with the name.
struct PresenceAvatar: View {
    let avatar: Avatar
    let online: Bool

    init(user: User?, online: Bool, size: Double = Size.sizeAvatarSm) {
        avatar = Avatar(user: user, size: size)
        self.online = online
    }

    init(current: CurrentUser?, online: Bool, size: Double = Size.sizeAvatarSm) {
        avatar = Avatar(current: current, size: size)
        self.online = online
    }

    private var size: Double { avatar.size }

    var body: some View {
        let dotSize = size * 0.36
        let cutoutSize = dotSize + Stroke.strokeFocus * 1.5
        ZStack(alignment: .bottomTrailing) {
            avatar
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .frame(width: dotSize, height: dotSize)
                        .background {
                            Circle()
                                .frame(width: cutoutSize, height: cutoutSize)
                        }
                        .offset(x: Stroke.strokeHairline, y: Stroke.strokeHairline)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            Circle()
                .fill(online ? Brand.success : Brand.inkSubtle)
                .frame(width: dotSize, height: dotSize)
                .offset(x: Stroke.strokeHairline, y: Stroke.strokeHairline)
        }
    }
}

/// A count of what needs the person: a capsule in the accent, drawn only when there is something to count.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(Typography.caption.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(Brand.onAccent)
            .padding(.horizontal, Spacing.space1 + Stroke.strokeFocus)
            .frame(minWidth: Size.sizeBadge, minHeight: Size.sizeBadge)
            .background(Brand.accent, in: Capsule())
            .accessibilityLabel(Text("\(count)"))
    }
}

/// A day between messages: "Today", "Yesterday", or the date, with a rule on either side, as the web separates days.
struct DayDivider: View {
    let date: Date

    var body: some View {
        HStack(spacing: Spacing.space3) {
            rule
            Text(label)
                .typeStyle(Typography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(Brand.inkMuted)
                .fixedSize()
            rule
        }
        .padding(.vertical, Spacing.space2)
        .padding(.horizontal, Spacing.space4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var rule: some View {
        Rectangle().fill(Brand.borderSubtle).frame(height: Stroke.strokeHairline)
    }

    private var label: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        let sameYear = calendar.isDate(date, equalTo: .now, toGranularity: .year)
        return date.formatted(sameYear ? .dateTime.weekday(.wide).month(.wide).day() : .dateTime.year().month().day())
    }
}

/// The rule at the first message the person has not read: "New", in the danger colour, as the web marks it (UX §6).
struct NewDivider: View {
    var body: some View {
        HStack(spacing: Spacing.space2) {
            Rectangle().fill(Colors.danger.style).frame(height: Stroke.strokeHairline)
            Text("New")
                .typeStyle(Typography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(Colors.dangerText.style)
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space1)
        .accessibilityLabel(Text("New messages"))
    }
}

/// Lays its children out in rows, wrapping to the next when a row is full: reactions on a narrow window, tags, chips.
struct FlowLayout: Layout {
    var spacing: Double = Spacing.space1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * Double(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: Double = 0
        var height: Double = 0
    }

    private func arrange(_ subviews: Subviews, width: Double) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed =
                rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width && !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}

/// Compact hardware-style keycap badge (`↩`, `⇧↩`, `⎋`) for macOS keyboard hints.
struct KeycapPill: View {
    let symbol: String

    init(_ symbol: String) {
        self.symbol = symbol
    }

    var body: some View {
        Text(verbatim: symbol)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, Spacing.space1_5)
            .padding(.vertical, 1)
            .background(Brand.surfaceRaised2, in: .rect(cornerRadius: Radius.radiusSm))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusSm)
                    .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
            }
            .accessibilityHidden(true)
    }
}
#endif
