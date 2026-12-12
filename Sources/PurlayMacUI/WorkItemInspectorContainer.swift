#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Right-hand inspector container wrapping the injected `FeatureProjects` detail view.
struct WorkItemInspectorContainer<Content: View>: View {
    let model: AppModel
    let item: WorkItem
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    private var itemKey: String? {
        model.workItemKey(for: item)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.space2) {
                if let itemKey {
                    PurlayBadge(Text(itemKey), prominent: false)
                } else {
                    Image(systemName: "ticket")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Brand.accentText)
                }
                Text(item.title)
                    .typeStyle(Typography.label)
                    .foregroundStyle(Brand.ink)
                    .lineLimit(1)
                Spacer(minLength: Spacing.space2)
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                }
                .purlayActionButton(.ghost, compact: true, shape: .circle)
                .help("Close inspector")
                .accessibilityLabel(Text("Close inspector"))
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space2_5)
            .background(Brand.surface100)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Brand.borderSubtle)
                    .frame(height: Stroke.strokeHairline)
            }

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Brand.surface100)
        .onExitCommand { onClose() }
    }
}
#endif
