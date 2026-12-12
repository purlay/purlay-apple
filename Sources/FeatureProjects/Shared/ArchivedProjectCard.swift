import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Compact summary row card for archived projects in `ProjectsOverviewView`.
struct ArchivedProjectCard: View {
    let project: Project
    let onOpen: () -> Void

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Spacing.space2) {
                PurlayBadge(Text(project.key))
                Text(project.name)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(isHovered ? Brand.ink : Brand.inkMuted)
                    .lineLimit(1)
                Spacer(minLength: 0)
                PurlayStatusPill(Text(SharedWords.archived), tone: .neutral, showDot: false)
            }
            .padding(Spacing.space3)
            .background(
                isHovered ? Brand.workHover : Brand.workSurface,
                in: .rect(cornerRadius: Radius.radiusCard)
            )
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusCard)
                    .strokeBorder(
                        contrast == .increased
                            ? Brand.borderStrong
                            : (isHovered ? Brand.controlEdgeHover : Brand.workBorder),
                        lineWidth: Stroke.strokeHairline
                    )
            }
            .contentShape(.rect(cornerRadius: Radius.radiusCard))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isHovered)
    }
}
