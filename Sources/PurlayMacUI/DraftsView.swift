#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct DraftsSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.isPage) private var isPage

    private var channels: [Channel] {
        model.channels.filter {
            $0.state != nil && !model.draft(for: $0.id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Drafts", subtitle: "Pick up where you left off.", image: "square.and.pencil") {
                dismiss()
            }
            Divider()
            if channels.isEmpty {
                EmptyState(
                    "No Unfinished Messages", systemImage: "square.and.pencil",
                    description: Text("Channel drafts are saved automatically on this Mac.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(channels, id: \.id) { channel in
                    DraftRow(channel: channel, draft: model.draft(for: channel.id)) {
                        // The sheet goes at once; the channel opens behind it.
                        dismiss()
                        Task { await model.showChannel(channel.id) }
                    }
                    .frame(maxWidth: isPage ? 880 : .infinity)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .background(Brand.surface100)
        .modifier(ModalFrame(width: Size.sizePalette, height: Size.sizePaletteList + Size.sizeHeader))
    }
}

private struct DraftRow: View {
    let channel: Channel
    let draft: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Spacing.space3) {
                ChannelEmblem(channel: channel)
                VStack(alignment: .leading, spacing: Spacing.space2) {
                    Text(Words.channelLabel(channel)).font(.headline).foregroundStyle(Brand.ink)
                    Text(draft).font(.callout).foregroundStyle(Brand.inkMuted).lineLimit(3)
                }
                Spacer()
                Image(systemName: "arrow.up.right").foregroundStyle(Brand.inkSubtle)
            }
            .padding(.horizontal, Spacing.space2)
            .padding(.vertical, Spacing.space3)
            .background(hovering ? Brand.navHover : .clear, in: .rect(cornerRadius: Radius.radiusMd))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
    }
}
#endif
