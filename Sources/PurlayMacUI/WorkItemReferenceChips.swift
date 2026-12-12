#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// Clickable work item reference chips parsed from a message body (`PRJ-101` or `/projects/i/<uuid>`).
struct WorkItemReferenceChips: View {
    let model: AppModel
    let hits: [WorkItemReferenceHit]

    var body: some View {
        FlowLayout(spacing: Spacing.space1_5) {
            ForEach(hits, id: \.self) { hit in
                WorkItemChipButton(label: label(for: hit)) {
                    open(hit)
                }
            }
        }
        .padding(.top, Spacing.space1)
    }

    private func label(for hit: WorkItemReferenceHit) -> String {
        switch hit.target {
        case .key(let key): key
        case .itemID: hit.display
        }
    }

    private func open(_ hit: WorkItemReferenceHit) {
        Task {
            switch hit.target {
            case .key(let key):
                await model.openWorkItem(key: key)
            case .itemID(let raw):
                if let id = Uuid(raw) {
                    await model.openWorkItem(id: id)
                }
            }
        }
    }
}

private struct WorkItemChipButton: View {
    let label: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.space1) {
                Image(systemName: "ticket")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Brand.accentText)
                Text(label)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Brand.accentText)
                    .lineLimit(1)
            }
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space0_75)
            .background(hovering ? Brand.navSelected : Brand.accentSoft, in: .capsule)
            .overlay {
                Capsule()
                    .strokeBorder(
                        Brand.accent.opacity(hovering ? 0.55 : 0.28),
                        lineWidth: Stroke.strokeHairline
                    )
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .scaleEffect(hovering && !reduceMotion ? 1.02 : 1)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .help("Open work item")
        .accessibilityLabel(Text("Open work item \(label)"))
    }
}
#endif
