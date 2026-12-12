import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct BrowseChannelsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast
    let scope: ChatScope
    let words: ChatStrings
    let onJoined: (Uuid) -> Void

    @State private var joiningID: Uuid?

    private var model: AppModel { scope.model }
    private var joinable: [Channel] {
        model.joinableChannels.filter { $0.workspaceId == scope.workspace }
    }

    var body: some View {
        NavigationStack {
            Group {
                if joinable.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(words.noPublicChannels)
                        } icon: {
                            Image(systemName: "checkmark.circle")
                        }
                    }
                } else {
                    List(joinable, id: \.id) { channel in
                        HStack(spacing: Spacing.space3) {
                            Image(systemName: "number")
                                .foregroundStyle(Brand.accentText)
                                .frame(width: 24)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: channel.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Brand.ink)
                                if let topic = channel.topic, !topic.isEmpty {
                                    Text(verbatim: topic)
                                        .font(.caption)
                                        .foregroundStyle(Brand.subtleInk(contrast))
                                        .lineLimit(2)
                                }
                            }

                            Spacer(minLength: Spacing.space2)

                            Button {
                                Task { await join(channel) }
                            } label: {
                                if joiningID == channel.id {
                                    ProgressView()
                                } else {
                                    Text(words.joinChannel)
                                }
                            }
                            .purlayButton(.secondary)
                            .purlayPointerHover()
                            .disabled(joiningID != nil)
                        }
                        .frame(minHeight: Size.sizeTouch)
                        .listRowBackground(Brand.surface100)
                    }
                    .scrollContentBackground(.hidden)
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.browseChannels))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.dismiss)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func join(_ channel: Channel) async {
        joiningID = channel.id
        defer { joiningID = nil }
        if await model.join(channel) {
            dismiss()
            onJoined(channel.id)
        }
    }
}
