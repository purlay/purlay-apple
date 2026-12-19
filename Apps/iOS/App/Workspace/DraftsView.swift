import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct DraftsView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let model: AppModel
    let onOpenChannel: (Uuid) -> Void

    private var draftedChannels: [Channel] {
        _ = model.draftRevision
        return model.channels
            .filter {
                $0.state != nil
                    && !model.draft(for: $0.id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        Group {
            if draftedChannels.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text(Words.noDrafts)
                    } icon: {
                        Image(systemName: "square.and.pencil")
                    }
                } description: {
                    Text(Words.noDraftsDetail)
                }
            } else {
                List {
                    ForEach(draftedChannels, id: \.id) { channel in
                        draftRow(channel)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    model.setDraft("", for: channel.id)
                                } label: {
                                    Label {
                                        Text(Words.discardDraft)
                                    } icon: {
                                        Image(systemName: "trash")
                                    }
                                }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, Spacing.space2, for: .scrollContent)
            }
        }
        .purlayCanvas()
        .navigationTitle(Text(Words.drafts))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
    }

    private func draftRow(_ channel: Channel) -> some View {
        let draftText = model.draft(for: channel.id)
        return Button {
            onOpenChannel(channel.id)
        } label: {
            HStack(alignment: .top, spacing: Spacing.space3) {
                Image(systemName: channelSymbol(channel))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Brand.accentText)
                    .frame(width: 32, height: 32)
                    .background(Brand.accentSubtle, in: .rect(cornerRadius: Radius.radiusMd))

                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: channel.type == .directMessage ? channel.title : "#\(channel.title)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                    Text(verbatim: draftText)
                        .font(.body)
                        .foregroundStyle(Brand.quietInk(contrast))
                        .lineLimit(3)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: Size.sizeTouch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }

    private func channelSymbol(_ channel: Channel) -> String {
        switch channel.type {
        case .private: "lock.fill"
        case .directMessage: "person.fill"
        default: "number"
        }
    }
}
