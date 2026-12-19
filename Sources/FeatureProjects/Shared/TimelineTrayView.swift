import PurlayContract
import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// The No dates tray: the work with neither a start nor a due day, which the grid cannot place (D-398). A tap opens the item,
/// where it is given a day.
struct TimelineTrayView: View {
    let items: [WorkItem]
    let itemKey: (WorkItem) -> String?
    let rowHeight: CGFloat
    let maxListHeight: CGFloat
    let onOpen: (WorkItem) -> Void
    let onCopyID: (WorkItem) -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            HStack(spacing: Spacing.space2) {
                Text(ProjectsWords.timelineNoDates)
                    .font(.headline)
                    .foregroundStyle(Brand.ink)
                PurlayBadge(Text(verbatim: "\(items.count)"))
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(ProjectsWords.timelineTrayHint)
                .font(.footnote)
                .foregroundStyle(Brand.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            if items.isEmpty {
                Text(ProjectsWords.timelineTrayEmpty)
                    .font(.callout)
                    .foregroundStyle(Brand.inkMuted)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(items, id: \.id) { item in
                            row(item)
                        }
                    }
                }
                .frame(maxHeight: maxListHeight)
                .fixedSize(horizontal: false, vertical: items.count < 8)
            }
        }
        .padding(Spacing.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusCard))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusCard)
                .strokeBorder(
                    contrast == .increased ? Brand.borderStrong : Brand.workBorder,
                    lineWidth: Stroke.strokeHairline)
        }
    }

    private func row(_ item: WorkItem) -> some View {
        let key = itemKey(item)
        return Button {
            onOpen(item)
        } label: {
            HStack(spacing: Spacing.space2) {
                if let key {
                    Text(verbatim: key)
                        .font(.caption.monospaced())
                        .foregroundStyle(Brand.inkSubtle)
                        .fixedSize()
                }
                Text(item.title)
                    .font(.callout)
                    .foregroundStyle(item.state == .done ? Brand.inkMuted : Brand.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onOpen(item)
            } label: {
                Label {
                    Text(ProjectsWords.timelineOpenItem)
                } icon: {
                    Image(systemName: "arrow.up.forward.square")
                }
            }
            if key != nil {
                Button {
                    onCopyID(item)
                } label: {
                    Label {
                        Text(ProjectsWords.timelineCopyID)
                    } icon: {
                        Image(systemName: "number")
                    }
                }
            }
        }
        .accessibilityLabel(Text(key.map { "\($0) \(item.title)" } ?? item.title))
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
    }
}
