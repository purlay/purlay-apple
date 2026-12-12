import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct MessageVersionsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let message: Message
    let words: ChatStrings

    @State private var versions: [MessageVersion] = []
    @State private var nextCursor: Uuid?
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Group {
                if loading && versions.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if failed && versions.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(words.versionsFailed)
                        } icon: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                    } actions: {
                        Button {
                            Task { await load() }
                        } label: {
                            Text(words.tryAgain)
                        }
                        .purlayButton(.primary)
                    }
                } else if versions.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text(words.noEarlierVersions)
                        } icon: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                    } description: {
                        Text(words.noEarlierVersionsDetail)
                    }
                } else {
                    List {
                        ForEach(versions, id: \.id) { version in
                            VStack(alignment: .leading, spacing: Spacing.space1) {
                                let formattedDate = version.replacedAt.date.formatted(
                                    date: .abbreviated, time: .shortened)
                                Text(words.replacedAt(formattedDate))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(Brand.subtleInk(contrast))
                                MarkdownMessageView(text: version.content, words: words)
                            }
                            .padding(.vertical, Spacing.space1)
                            .accessibilityElement(children: .combine)
                            .listRowBackground(Brand.surface100)
                        }
                        if nextCursor != nil {
                            Button {
                                Task { await load() }
                            } label: {
                                Text(words.loadEarlierVersions)
                                    .frame(maxWidth: .infinity, minHeight: Size.sizeTouch)
                            }
                            .disabled(loading)
                            .purlayPointerHover()
                            .listRowBackground(Brand.surface100)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.editHistory))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.dismiss)) { dismiss() }
                }
            }
            .task(id: message.id) {
                await load(reset: true)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func load(reset: Bool = false) async {
        if reset {
            versions = []
            nextCursor = nil
        }
        loading = true
        failed = false
        defer { loading = false }
        do {
            let page = try await model.versions(of: message.id, before: versions.last?.id)
            versions += page.data
            nextCursor = page.nextCursor
        } catch is CancellationError {
            return
        } catch {
            failed = true
        }
    }
}
