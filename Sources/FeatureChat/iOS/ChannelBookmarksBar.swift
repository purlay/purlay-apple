import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct ChannelBookmarksBar: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast

    let model: AppModel
    let channel: Channel
    let words: ChatStrings

    @State private var showingAddBookmark = false

    private var bookmarks: [ChannelBookmark] { model.bookmarks(in: channel.id) }
    private var canChange: Bool { model.canChangeBookmarks(in: channel.id) }

    var body: some View {
        Group {
            if !bookmarks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.space2) {
                        ForEach(bookmarks, id: \.id) { bookmark in
                            bookmarkChip(bookmark)
                        }

                        if canChange {
                            Button {
                                showingAddBookmark = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Brand.accentText)
                                    .frame(width: 32, height: 32)
                                    .background(Brand.accentSubtle, in: Circle())
                                    .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .purlayPointerHover()
                            .accessibilityLabel(Text(words.addBookmark))
                        }
                    }
                    .padding(.horizontal, Spacing.space4)
                }
                .scrollClipDisabled()
                .background(.bar)
                .overlay(alignment: .bottom) {
                    Divider().overlay(Brand.hairline(contrast))
                }
                .sheet(isPresented: $showingAddBookmark) {
                    AddBookmarkSheet(model: model, channelID: channel.id, words: words)
                }
            }
        }
        .purlayAnimation(.snappy, value: bookmarks.map(\.id))
    }

    private func bookmarkChip(_ bookmark: ChannelBookmark) -> some View {
        Button {
            if let url = Self.webURL(bookmark) {
                openURL(url)
            }
        } label: {
            Label {
                Text(verbatim: bookmark.title)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "link")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Brand.ink)
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, 6)
            .background(Brand.surface200, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
            }
            .frame(minHeight: Size.sizeTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .contextMenu {
            if let url = Self.webURL(bookmark) {
                Button {
                    openURL(url)
                } label: {
                    Label {
                        Text(words.openInBrowser)
                    } icon: {
                        Image(systemName: "safari")
                    }
                }
            }
            Button {
                copyLink(bookmark.url)
            } label: {
                Label {
                    Text(words.copyLink)
                } icon: {
                    Image(systemName: "doc.on.doc")
                }
            }
            if canChange {
                Divider()
                Button(role: .destructive) {
                    Task { await model.removeBookmark(bookmark) }
                } label: {
                    Label {
                        Text(words.removeBookmark)
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
    }

    static func webURL(_ bookmark: ChannelBookmark) -> URL? {
        guard let url = URL(string: bookmark.url),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https"
        else { return nil }
        return url
    }

    private func copyLink(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #endif
    }
}

struct AddBookmarkSheet: View {
    @Environment(\.dismiss) private var dismiss

    let model: AppModel
    let channelID: Uuid
    let words: ChatStrings

    @State private var address = ""
    @State private var title = ""
    @State private var outcome: AppModel.BookmarkAddOutcome?
    @State private var busy = false

    private var normalizedURL: String? {
        BookmarkAddress.url(address)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $address) {
                        Text(words.bookmarkAddress)
                    }
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .onChange(of: address) { _, _ in outcome = nil }

                    if !address.isEmpty && normalizedURL == nil {
                        Text(words.bookmarkAddressInvalid)
                            .font(.caption)
                            .foregroundStyle(Brand.dangerText)
                    }

                    TextField(text: $title) {
                        Text(words.bookmarkName)
                    }
                    .onChange(of: title) { _, _ in outcome = nil }
                }
                .listRowBackground(Brand.surface100)

                if let outcome, outcome != .added {
                    Section {
                        Text(words.bookmarkAddressInvalid)
                            .font(.footnote)
                            .foregroundStyle(Brand.dangerText)
                    }
                    .listRowBackground(Brand.surface100)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Brand.surface000.ignoresSafeArea())
            .navigationTitle(Text(words.addBookmark))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.close)) { dismiss() }
                        .disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await add() }
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(SharedWords.add)
                        }
                    }
                    .disabled(normalizedURL == nil || busy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Brand.surface000)
    }

    private func add() async {
        guard normalizedURL != nil, !busy else { return }
        busy = true
        outcome = nil
        defer { busy = false }
        let result = await model.addBookmarkWithOutcome(title: title, address: address, in: channelID)
        if result == .added {
            dismiss()
        } else {
            outcome = result
        }
    }
}
