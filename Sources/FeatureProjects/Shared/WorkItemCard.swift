import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Crisp board card representing a single work item inside a status column with hover elevation and selection state.
struct WorkItemCard: View {
    let item: WorkItem
    let itemKey: String?
    let assignee: User?
    var assigneeShortName: String?
    let blockedBy: BlockedBy?
    let todayKey: String
    let density: ProjectsViewModel.CardDensity
    let statuses: [ProjectStatus]
    var isSelected: Bool = false
    let onToggleComplete: () -> Void
    let onMoveStatus: (ProjectStatus) -> Void
    let onTap: () -> Void

    @State private var isHovered = false
    @State private var isMenuHovered = false
    @State private var isToggleHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var isDone: Bool {
        item.state == .done
    }

    private var urgency: ProjectDateKey.DueUrgency {
        guard !isDone else { return .none }
        return ProjectDateKey.urgency(dueOn: item.dueOn, today: todayKey)
    }

    private var cardPadding: Double {
        switch density {
        case .compact: Spacing.space2_5
        case .comfortable: Spacing.space3_5
        case .spacious: Spacing.space4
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

    private var hasTagsRow: Bool {
        (item.priority != .none && density != .compact)
            || blockedBy != nil
            || (density == .spacious && item.estimateMinutes != nil)
    }

    private var hasFooterRow: Bool {
        assignee != nil || (item.dueOn?.isEmpty == false) || item.commentCount > 0
    }

    private var cardBorderColor: Color {
        if isSelected { return Brand.accent }
        if contrast == .increased { return Brand.borderStrong }
        return isHovered ? Brand.controlEdgeHover : Brand.workBorder
    }

    private var dueForeground: Color {
        switch urgency {
        case .overdue: return Brand.dangerText
        case .today: return Brand.warningText
        case .upcoming, .none: return Brand.inkMuted
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: density == .compact ? Spacing.space2 : Spacing.space2_5) {
            HStack(spacing: Spacing.space1_5) {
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
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isToggleHovered)
                .accessibilityLabel(isDone ? ProjectsWords.reopenItem : ProjectsWords.markComplete)

                if let itemKey {
                    Text(itemKey)
                        .font(.system(size: Typography.fine.size, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Brand.inkMuted)
                        .padding(.horizontal, Spacing.space2)
                        .padding(.vertical, 2.5)
                        .background(Brand.surface200, in: .rect(cornerRadius: Radius.radiusChip))
                        .overlay {
                            RoundedRectangle(cornerRadius: Radius.radiusChip)
                                .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
                        }
                }

                Spacer(minLength: 0)

                if !statuses.isEmpty {
                    PurlayDropdownMenu(arrowEdge: .bottom, minWidth: 196) { isOpen in
                        Image(systemName: "ellipsis")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isOpen || isMenuHovered ? Brand.ink : Brand.inkMuted)
                            .frame(minWidth: controlTargetSize, minHeight: controlTargetSize)
                            .background(
                                isOpen ? Brand.workSelected : (isMenuHovered ? Brand.workHover : .clear),
                                in: .circle
                            )
                            .contentShape(.circle)
                    } content: { dismiss in
                        ForEach(statuses, id: \.id) { status in
                            PurlayDropdownItem(
                                systemImage: ProjectToneMapping.systemImage(for: status.glyph),
                                iconTint: ProjectToneMapping.tone(for: status.tone).ink,
                                isSelected: status.id == item.statusId
                            ) {
                                onMoveStatus(status)
                                dismiss()
                            } label: {
                                Text(status.name)
                            }
                        }
                    }
                    .onHover { hovering in
                        isMenuHovered = hovering
                    }
                    .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isMenuHovered)
                    .accessibilityLabel(ProjectsWords.statusLabel)
                }
            }

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: density == .compact ? Spacing.space1_5 : Spacing.space2_5) {
                    VStack(alignment: .leading, spacing: Spacing.space1_5) {
                        Text(item.title)
                            .font(.system(size: density == .spacious ? 15.5 : 14.5, weight: .semibold))
                            .foregroundStyle(isDone ? Brand.inkSubtle : Brand.ink)
                            .strikethrough(isDone)
                            .lineLimit(density == .compact ? 1 : 2)
                            .multilineTextAlignment(.leading)

                        if density != .compact && !trimmedDescription.isEmpty {
                            Text(trimmedDescription)
                                .font(.system(size: Typography.control.size))
                                .foregroundStyle(Brand.inkMuted)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }

                    if hasTagsRow {
                        WrappingPillLayout(
                            horizontalSpacing: Spacing.space1_5,
                            verticalSpacing: Spacing.space1_5
                        ) {
                            if item.priority != .none && density != .compact {
                                PurlayStatusPill(
                                    Text(ProjectToneMapping.title(for: item.priority)),
                                    tone: ProjectToneMapping.tone(for: item.priority),
                                    showDot: false,
                                    systemImage: ProjectToneMapping.systemImage(for: item.priority)
                                )
                            }

                            if blockedBy != nil {
                                PurlayStatusPill(
                                    Text(ProjectsWords.blockedWork),
                                    tone: .red,
                                    showDot: false,
                                    systemImage: "hand.raised.fill"
                                )
                            }

                            if density == .spacious, let estimate = item.estimateMinutes {
                                PurlayStatusPill(
                                    Text(ProjectsWords.estimateMinutes(estimate)),
                                    tone: .neutral,
                                    showDot: false,
                                    systemImage: "clock"
                                )
                            }
                        }
                    }

                    if hasFooterRow && (density != .compact || urgency == .overdue || assignee != nil) {
                        if density == .spacious {
                            Rectangle()
                                .fill(Brand.workDivider)
                                .frame(height: Stroke.strokeHairline)
                        }

                        HStack(spacing: Spacing.space2) {
                            if let assignee {
                                ProjectAvatarChip(
                                    user: assignee,
                                    diameter: Size.sizeAvatarSm + 4,
                                    showName: density == .spacious,
                                    displayNameOverride: assigneeShortName
                                )
                            }

                            Spacer(minLength: 0)

                            if item.commentCount > 0 && density != .compact {
                                Label {
                                    Text(item.commentCount, format: .number)
                                } icon: {
                                    Image(systemName: "bubble.left")
                                }
                                .font(.system(size: 12.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Brand.inkMuted)
                            }

                            if let dueOn = item.dueOn, !dueOn.isEmpty {
                                Label {
                                    Text(dueOn)
                                } icon: {
                                    Image(systemName: urgency == .overdue ? "exclamationmark.circle.fill" : "calendar")
                                }
                                .font(.system(size: 12.5, weight: urgency == .overdue ? .semibold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(dueForeground)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(cardPadding)
        .background(
            isSelected ? Brand.workSelected : Brand.workSurface,
            in: .rect(cornerRadius: Radius.radiusCard)
        )
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(cardBorderColor, lineWidth: isSelected ? 1.5 : Stroke.strokeHairline)
        }
        .purlayTokenShadow(
            isHovered ? Shadows.shadowCard : Shadows.shadowWorkCard,
            intensity: isHovered ? 0.25 : 0.12
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isSelected)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isDone)
    }
}
