import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Project summary card displayed inside Projects Overview with hover elevation.
struct ProjectOverviewRowCard: View {
    let row: OverviewRow
    let project: Project?
    let lead: User?
    let onOpen: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var healthTone: PurlayTone {
        ProjectToneMapping.tone(for: row.health)
    }

    private var totalItems: Int {
        max(1, row.totalItems)
    }

    private var borderColor: Color {
        if contrast == .increased { return Brand.borderStrong }
        return isHovered ? Brand.controlEdgeHover : Brand.workBorder
    }

    private var progressFraction: Double {
        Double(min(row.doneItems, totalItems)) / Double(totalItems)
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: Spacing.space3) {
                HStack(alignment: .top, spacing: Spacing.space2) {
                    VStack(alignment: .leading, spacing: Spacing.space1) {
                        HStack(spacing: Spacing.space2) {
                            if let key = project?.key {
                                PurlayBadge(Text(key))
                            }

                            Text(row.name)
                                .purlayType(Typography.title)
                                .foregroundStyle(Brand.ink)
                                .lineLimit(1)
                        }

                        if let stage = row.stage, !stage.isEmpty {
                            Text(stage)
                                .font(.system(size: Typography.control.size, weight: .medium))
                                .foregroundStyle(Brand.inkMuted)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)

                    PurlayStatusPill(
                        Text(ProjectToneMapping.title(for: row.health)),
                        tone: healthTone,
                        showDot: true,
                        systemImage: ProjectToneMapping.systemImage(for: row.health)
                    )
                }

                VStack(alignment: .leading, spacing: Spacing.space1_5) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Brand.progressTrack)
                            if row.doneItems > 0 {
                                Capsule()
                                    .fill(healthTone.dot)
                                    .frame(width: max(6, proxy.size.width * progressFraction))
                            }
                        }
                    }
                    .frame(height: 6)

                    HStack(spacing: Spacing.space3) {
                        Text(ProjectsWords.itemsCount(row.openItems))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Brand.inkMuted)

                        if row.overdueItems > 0 {
                            Text(ProjectsWords.overdueItemsCount(row.overdueItems))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Brand.dangerText)
                        }

                        Spacer(minLength: 0)

                        Text("\(row.doneItems)/\(row.totalItems)")
                            .font(.system(size: 12.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Brand.inkMuted)
                    }
                }

                HStack(spacing: Spacing.space2) {
                    if let dueOn = row.dueOn, !dueOn.isEmpty {
                        Label {
                            Text(dueOn)
                        } icon: {
                            Image(systemName: "calendar")
                        }
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Brand.inkMuted)
                    }

                    if let daysOver = row.daysOver, daysOver > 0 {
                        PurlayStatusPill(
                            Text(ProjectsWords.daysOverdue(daysOver)),
                            tone: .red,
                            showDot: false
                        )
                    }

                    Spacer(minLength: 0)

                    if let lead {
                        ProjectAvatarChip(user: lead, diameter: Size.sizeAvatarSm + 4, showName: true)
                    }
                }
            }
            .padding(Spacing.space4)
            .background(
                isHovered ? Brand.workHover : Brand.workSurface,
                in: .rect(cornerRadius: Radius.radiusCard)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusCard)
                    .strokeBorder(borderColor, lineWidth: Stroke.strokeHairline)
            }
            .purlayTokenShadow(
                isHovered ? Shadows.shadowCard : Shadows.shadowWorkCard,
                intensity: isHovered ? 0.3 : 0.18
            )
            .contentShape(.rect(cornerRadius: Radius.radiusCard))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
    }
}
