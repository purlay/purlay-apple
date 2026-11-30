import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

#if os(iOS) && canImport(PhotosUI)
import PhotosUI
import UniformTypeIdentifiers
#endif

struct ChannelComposer: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let scope: ChatScope
    let channelID: Uuid
    var parentID: Uuid?
    let words: ChatStrings
    let sent: () -> Void

    @State private var sendPulse = false
    #if os(iOS) && canImport(PhotosUI)
    @State private var showingPhotoPicker = false
    @State private var pickedItems: [PhotosPickerItem] = []
    #endif

    private var model: AppModel { scope.model }
    private var uploads: [Upload] { model.uploads(channel: channelID, parent: parentID) }
    private var canPost: Bool {
        if parentID != nil {
            return scope.channel(channelID) != nil
        }
        return scope.canPost(in: channelID)
    }

    private var draft: Binding<String> {
        Binding(
            get: { model.draft(for: channelID, parent: parentID) },
            set: { model.setDraft($0, for: channelID, parent: parentID) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space1) {
            if canPost {
                if !uploads.isEmpty {
                    uploadStrip
                }

                PurlayGlassGroup(spacing: Spacing.space2) {
                    HStack(alignment: .bottom, spacing: Spacing.space2) {
                        #if os(iOS) && canImport(PhotosUI)
                        Button {
                            showingPhotoPicker = true
                        } label: {
                            Label {
                                Text(words.attachPhoto)
                            } icon: {
                                Image(systemName: "plus")
                                    .font(.body.weight(.semibold))
                            }
                            .labelStyle(.iconOnly)
                            .frame(width: Size.sizeTouch, height: Size.sizeTouch)
                            .foregroundStyle(Brand.ink)
                            .purlayInteractiveSurface(.floatingControl, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .photosPicker(
                            isPresented: $showingPhotoPicker,
                            selection: $pickedItems,
                            maxSelectionCount: ContractConstants.attachmentsPerMessageMax,
                            matching: .images
                        )
                        .onChange(of: pickedItems) { _, items in
                            guard !items.isEmpty else { return }
                            let chosen = items
                            pickedItems = []
                            Task { await attachPhotos(chosen) }
                        }
                        #endif

                        TextField(text: draft, axis: .vertical) {
                            Text(parentID == nil ? words.writeMessage : words.writeReply)
                        }
                        .lineLimit(1...5)
                        .padding(.horizontal, Spacing.space4)
                        .padding(.vertical, Spacing.space2)
                        .frame(minHeight: Size.sizeTouch)
                        .purlaySurface(.floatingControl, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            if contrast == .increased {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(Brand.borderStrong, lineWidth: Stroke.strokeHairline)
                            }
                        }
                        .accessibilityIdentifier(parentID == nil ? "chat.composer" : "chat.thread.composer")

                        Button(action: send) {
                            Label {
                                Text(parentID == nil ? words.sendMessage : words.sendReply)
                            } icon: {
                                Image(systemName: "arrow.up")
                                    .font(.body.weight(.semibold))
                            }
                            .labelStyle(.iconOnly)
                            .frame(width: Size.sizeTouch, height: Size.sizeTouch)
                            .foregroundStyle(canSend ? Brand.onAccent : Brand.subtleInk(contrast))
                            .background(canSend ? Brand.accent : Color.clear, in: Circle())
                            .purlaySurface(.floatingControl, in: Circle())
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!canSend)
                        .accessibilityIdentifier(parentID == nil ? "chat.send" : "chat.thread.send")
                        .sensoryFeedback(.selection, trigger: sendPulse)
                    }
                }

                if tooLong {
                    Text(words.messageTooLong)
                        .font(.footnote)
                        .foregroundStyle(Brand.dangerText)
                        .padding(.horizontal, Spacing.space2)
                }
            } else {
                Text(words.channelReadOnly)
                    .font(.footnote)
                    .foregroundStyle(Brand.ink)
                    .padding(.horizontal, Spacing.space4)
                    .padding(.vertical, Spacing.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .purlaySurface(.floatingControl, in: Capsule())
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: ChatLayout.readableWidth)
        .frame(maxWidth: .infinity)
    }

    private var uploadStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space2) {
                ForEach(uploads) { upload in
                    uploadChip(upload)
                }
            }
        }
        .padding(.bottom, 2)
    }

    private func uploadChip(_ upload: Upload) -> some View {
        HStack(spacing: Spacing.space2) {
            switch upload.state {
            case .uploading:
                ProgressView()
                    .controlSize(.small)
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Brand.successText)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Brand.dangerText)
            }

            Text(verbatim: upload.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)
                .frame(maxWidth: 140)

            if case .failed(let failure) = upload.state, failure.canRetry {
                Button {
                    Task { await model.retryUpload(upload.id, channel: channelID, parent: parentID) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Brand.accentText)
                        .frame(minWidth: 32, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(words.retryUpload))
            }

            Button {
                Task { await model.removeUpload(upload.id, channel: channelID, parent: parentID) }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Brand.subtleInk(contrast))
                    .frame(minWidth: 32, minHeight: 32)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(words.removeAttachment))
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, 6)
        .background(
            upload.hasFailed ? Brand.dangerSubtle : Brand.surface050,
            in: Capsule()
        )
        .overlay {
            Capsule().strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
    }

    #if os(iOS) && canImport(PhotosUI)
    private func attachPhotos(_ items: [PhotosPickerItem]) async {
        var files: [PickedFile] = []
        for (index, item) in items.enumerated() {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
            files.append(PickedFile(name: "photo-\(index + 1).\(ext)", data: data))
        }
        guard !files.isEmpty else { return }
        await model.attach(files, channel: channelID, parent: parentID)
    }
    #endif

    private var content: String { draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var tooLong: Bool { content.count > ContractConstants.messageContentMax }

    private var canSend: Bool {
        canPost && !tooLong && model.canSend(text: content, channel: channelID, parent: parentID)
    }

    private func send() {
        guard canSend else { return }
        let ok =
            if parentID != nil {
                model.sendReply(draft.wrappedValue)
            } else {
                model.send(draft.wrappedValue)
            }
        guard ok else { return }
        sendPulse.toggle()
        sent()
    }
}
