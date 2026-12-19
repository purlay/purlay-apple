import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// A Board card: white on its column's well, in the view's density (D-394), with every priority but none, Blocked, its
/// estimate and its due day as badges (D-418), its open ring in the inspector (D-419), its choice's tint, line and tick
/// (D-416), and the item's one menu from its ⋯ and from a right click or a long press (D-417).
struct WorkItemCard<MenuItems: View>: View {
    let item: WorkItem
    let itemKey: String?
    let assignee: User?
    var assigneeShortName: String?
    let facts: WorkItemCardFacts
    let density: ProjectsViewModel.CardDensity
    /// Open in the inspector: its blue ring.
    var isOpen: Bool = false
    /// Chosen for a bulk change or a carried drag.
    var isChosen: Bool = false
    /// Any card is chosen: every card shows its box in place of its done circle.
    var isChoosing: Bool = false
    let onToggleComplete: () -> Void
    let onToggleChoice: () -> Void
    let onTap: () -> Void
    @ViewBuilder let menuItems: () -> MenuItems

    @State private var isHovered = false
    @State private var isToggleHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isDone: Bool { item.state == .done }

    /// The card's own height in each density, its gap under it left out (`size-card-row*`, D-394); Dynamic Type grows it.
    private var minimumHeight: Double {
        switch density {
        case .compact: Size.sizeCardRowCompact - Spacing.space1
        case .comfortable: Size.sizeCardRow - Spacing.space2
        case .spacious: Size.sizeCardRowSpacious - Spacing.space2
        }
    }

    private var cardPadding: EdgeInsets {
        switch density {
        case .compact:
            EdgeInsets(top: Spacing.space2, leading: Spacing.space3, bottom: Spacing.space2, trailing: Spacing.space3)
        case .comfortable:
            EdgeInsets(top: Spacing.space3, leading: Spacing.space3, bottom: Spacing.space3, trailing: Spacing.space3)
        case .spacious:
            EdgeInsets(top: Spacing.space4, leading: Spacing.space4, bottom: Spacing.space4, trailing: Spacing.space4)
        }
    }

    private var controlTargetSize: Double {
        #if os(macOS)
        return Size.sizeSmall
        #else
        return Size.sizeControlTouch
        #endif
    }

    private var trimmedDescription: String {
        item.body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var edgeColor: Color {
        if isChosen { return Brand.checkFill }
        if isOpen { return Brand.accent }
        if contrast == .increased { return Brand.borderStrong }
        return isHovered ? Brand.buttonEdgeHover : Brand.workBorder
    }

    private var edgeWidth: Double {
        isChosen || isOpen ? Stroke.strokeFocus : Stroke.strokeHairline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density == .compact ? Spacing.space1 : Spacing.space2) {
            keyLine
            Button(action: onTap) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(item.title))
            .accessibilityValue(accessibilityFacts)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
            .accessibilityHint(Text(ProjectsWords.openItem))
            .accessibilityAction(named: Text(isChosen ? ProjectsWords.deselectCard : ProjectsWords.selectCard)) {
                onToggleChoice()
            }
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, minHeight: minimumHeight, alignment: .topLeading)
        .background(isChosen ? Brand.workSelected : Brand.workSurface, in: .rect(cornerRadius: Radius.radius2))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radius2)
                .strokeBorder(edgeColor, lineWidth: edgeWidth)
                .allowsHitTesting(false)
        }
        .purlayTokenShadow(
            isHovered ? Shadows.shadowCard : Shadows.shadowWorkCard,
            intensity: isHovered ? 0.25 : 0.12
        )
        .contextMenu { menuItems() }
        .purlayCardHoverEffect()
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isOpen)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isChosen)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isDone)
    }

    // MARK: - Key line

    private var keyLine: some View {
        HStack(spacing: Spacing.space1_5) {
            if isChoosing {
                Button(action: onToggleChoice) {
                    Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(isChosen ? Brand.checkFill : Brand.inkSubtle)
                        .frame(minWidth: controlTargetSize, minHeight: controlTargetSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(isChosen ? ProjectsWords.deselectCard : ProjectsWords.selectCard))
                .help(Text(isChosen ? ProjectsWords.deselectCard : ProjectsWords.selectCard))
            } else {
                Button(action: onToggleComplete) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(
                            isToggleHovered ? Brand.accentText : (isDone ? Brand.successText : Brand.inkSubtle)
                        )
                        .frame(minWidth: controlTargetSize, minHeight: controlTargetSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    isToggleHovered = hovering
                }
                .accessibilityLabel(Text(isDone ? ProjectsWords.reopenItem : ProjectsWords.markDone))
                .help(Text(isDone ? ProjectsWords.reopenItem : ProjectsWords.markDone))
            }

            if let itemKey {
                Text(verbatim: itemKey)
                    .purlayFont(Typography.fine, weight: .semibold, design: .monospaced)
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(1)
            }

            if isChosen {
                Text(ProjectsWords.cardSelected)
                    .purlayFont(Typography.fine, weight: .semibold)
                    .foregroundStyle(Brand.accentText)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 0)

            Menu {
                menuItems()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isHovered ? Brand.ink : Brand.inkMuted)
                    .frame(minWidth: controlTargetSize, minHeight: controlTargetSize)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(Text(ProjectsWords.moreActions))
            .help(Text(ProjectsWords.moreActions))
        }
    }

    // MARK: - Body

    private var content: some View {
        VStack(alignment: .leading, spacing: density == .compact ? Spacing.space1 : Spacing.space2) {
            Text(item.title)
                .purlayFont(density == .spacious ? Typography.heading : Typography.body, weight: .semibold)
                .foregroundStyle(isDone ? Brand.inkSubtle : Brand.ink)
                .strikethrough(isDone)
                .lineLimit(density == .compact ? 1 : 2)
                .multilineTextAlignment(.leading)

            if density == .spacious && !trimmedDescription.isEmpty {
                MessagePreview.text(trimmedDescription)
                    .purlayFont(Typography.control, weight: .regular)
                    .foregroundStyle(Brand.inkMuted)
                    .lineLimit(1)
                    .multilineTextAlignment(.leading)
            }

            if density != .compact && (facts.showsPriority || facts.isBlocked) {
                WrappingPillLayout(horizontalSpacing: Spacing.space1_5, verticalSpacing: Spacing.space1_5) {
                    if facts.showsPriority {
                        priorityBadge
                    }
                    if facts.isBlocked {
                        blockedBadge
                    }
                }
            }

            Spacer(minLength: 0)

            foot
        }
    }

    private var priorityBadge: some View {
        PurlayStatusPill(
            Text(ProjectToneMapping.title(for: item.priority)),
            tone: ProjectToneMapping.tone(for: item.priority),
            showDot: false,
            systemImage: ProjectToneMapping.systemImage(for: item.priority)
        )
    }

    private var blockedBadge: some View {
        PurlayStatusPill(
            Text(ProjectsWords.blockedWork),
            tone: .red,
            showDot: false,
            systemImage: "lock.fill"
        )
    }

    /// At the accessibility text sizes the foot's facts stack, so a card never grows past its column.
    private var footLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.space1))
            : AnyLayout(HStackLayout(spacing: Spacing.space2))
    }

    private var foot: some View {
        footLayout {
            if let assignee {
                ProjectAvatarChip(
                    user: assignee,
                    diameter: Size.sizeAvatarSm + Spacing.space1,
                    showName: density == .spacious,
                    displayNameOverride: assigneeShortName
                )
            }

            if density == .compact {
                // Compact folds the badges into its foot as marks, each with its words for VoiceOver (D-394).
                if facts.showsPriority {
                    Image(systemName: ProjectToneMapping.systemImage(for: item.priority))
                        .purlayFont(Typography.fine, weight: .semibold)
                        .foregroundStyle(ProjectToneMapping.tone(for: item.priority).ink)
                        .help(Text(ProjectToneMapping.title(for: item.priority)))
                }
                if facts.isBlocked {
                    Image(systemName: "lock.fill")
                        .purlayFont(Typography.fine, weight: .semibold)
                        .foregroundStyle(PurlayTone.red.ink)
                        .help(Text(ProjectsWords.blockedWork))
                }
            }

            Spacer(minLength: 0)

            if item.commentCount > 0 && density != .compact {
                Label {
                    Text(item.commentCount, format: .number)
                } icon: {
                    Image(systemName: "bubble.left")
                }
                .purlayFont(Typography.fine, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
            }

            if let minutes = facts.estimateMinutes {
                Label {
                    Text(WorkItemCardFormat.estimate(minutes))
                } icon: {
                    Image(systemName: "clock")
                }
                .purlayFont(Typography.fine, weight: .medium)
                .monospacedDigit()
                .foregroundStyle(Brand.inkMuted)
                .lineLimit(1)
                .help(Text(ProjectsWords.estimatedAt(WorkItemCardFormat.estimate(minutes))))
            }

            if let due = facts.due, let dueOn = item.dueOn {
                PurlayStatusPill(
                    Text(verbatim: WorkItemCardFormat.day(dueOn)),
                    tone: due.tone,
                    showDot: false,
                    systemImage: Self.glyph(for: due)
                )
                .fixedSize()
                .help(Text(Self.dueWords(due, dueOn: dueOn)))
            }
        }
        .frame(minHeight: Spacing.space5)
    }

    // MARK: - Words for VoiceOver

    /// The card's facts after its title: chosen, done, priority, blocked, due, estimate, assignee and its key.
    private var accessibilityFacts: Text {
        var parts: [String] = []
        if isChosen { parts.append(String(localized: ProjectsWords.cardSelected)) }
        if let itemKey { parts.append(itemKey) }
        if isDone { parts.append(String(localized: ProjectsWords.completedWork)) }
        if facts.showsPriority { parts.append(String(localized: ProjectToneMapping.title(for: item.priority))) }
        if facts.isBlocked { parts.append(String(localized: ProjectsWords.blockedWork)) }
        if let due = facts.due, let dueOn = item.dueOn {
            parts.append(String(localized: Self.dueWords(due, dueOn: dueOn)))
        }
        if let minutes = facts.estimateMinutes {
            parts.append(String(localized: ProjectsWords.estimatedAt(WorkItemCardFormat.estimate(minutes))))
        }
        if let assignee { parts.append(assignee.displayName) }
        return Text(verbatim: parts.joined(separator: ", "))
    }

    // MARK: - Pure formatting

    static func glyph(for due: WorkItemCardFacts.DueLook) -> String {
        switch due {
        case .late: "exclamationmark.circle.fill"
        case .today: "clock.fill"
        case .plain: "calendar"
        }
    }

    static func dueWords(_ due: WorkItemCardFacts.DueLook, dueOn: String) -> LocalizedStringResource {
        due.words(dueOn: dueOn)
    }
}
