#if os(macOS)
import AppKit
import ImageIO
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// Where a file comes from: the open panel, a drop, or the pasteboard. Each becomes the same thing: a name and bytes.
enum PickedFiles {
    /// What was read, and the names of what could not be: a file that is gone, or that the sandbox will not open, is said and
    /// not dropped, and a read that failed is never taken for an empty file.
    struct Batch: Sendable {
        var files: [PickedFile] = []
        var unreadable: [String] = []
    }

    /// Reads files at most one byte past what a message may hold, so a huge file is refused for being huge without being held in memory.
    static func read(_ urls: [URL]) async -> Batch {
        await Task.detached(priority: .userInitiated) {
            var batch = Batch()
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    let data = try handle.read(upToCount: ContractConstants.attachmentBytesMax + 1) ?? Data()
                    batch.files.append(PickedFile(name: url.lastPathComponent, data: data))
                } catch {
                    batch.unreadable.append(url.lastPathComponent)
                }
            }
            return batch
        }.value
    }

    private static let jpegType = NSPasteboard.PasteboardType(UTType.jpeg.identifier)
    private static let gifType = NSPasteboard.PasteboardType(UTType.gif.identifier)
    private static let webpType = NSPasteboard.PasteboardType(UTType.webP.identifier)
    private static let heicType = NSPasteboard.PasteboardType(UTType.heic.identifier)

    /// Files copied in the Finder, or a picture copied from anywhere: a screenshot has no file, only its pixels.
    @MainActor
    static func fromPasteboard(_ pasteboard: NSPasteboard) async -> Batch {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            as? [URL], !urls.isEmpty
        {
            return await read(urls)
        }
        if let png = pasteboard.data(forType: .png) {
            return Batch(files: [PickedFile(name: "Pasted image.png", data: png)])
        }
        if let jpeg = pasteboard.data(forType: jpegType) {
            return Batch(files: [PickedFile(name: "Pasted image.jpg", data: jpeg)])
        }
        if let gif = pasteboard.data(forType: gifType) {
            return Batch(files: [PickedFile(name: "Pasted image.gif", data: gif)])
        }
        if let webp = pasteboard.data(forType: webpType) {
            return Batch(files: [PickedFile(name: "Pasted image.webp", data: webp)])
        }
        if let tiff = pasteboard.data(forType: .tiff), let png = pngData(from: tiff) {
            return Batch(files: [PickedFile(name: "Pasted image.png", data: png)])
        }
        if let heic = pasteboard.data(forType: heicType), let png = pngData(from: heic) {
            return Batch(files: [PickedFile(name: "Pasted image.png", data: png)])
        }
        return Batch()
    }

    @MainActor
    static func choose() async -> Batch {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = String(localized: "Choose files to attach")
        guard panel.runModal() == .OK else { return Batch() }
        return await read(panel.urls)
    }

    static func pasteboardHasFiles(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            || pasteboardHasImageData(pasteboard)
    }

    /// Returns true when `pasteboard` carries file URLs (even if Finder also placed the filename in `.string`)
    /// or image pixels without rich/multi-line text prose.
    static func shouldAttachFromPasteboard(_ pasteboard: NSPasteboard) -> Bool {
        if pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) {
            return true
        }
        guard pasteboardHasImageData(pasteboard) else { return false }
        let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if text.isEmpty { return true }
        let hasRichText = pasteboard.data(forType: .rtf) != nil || pasteboard.data(forType: .rtfd) != nil
        guard !hasRichText, !text.contains("\n") else { return false }
        return URL(string: text)?.scheme?.hasPrefix("http") == true || text.count <= 120
    }

    private static func pasteboardHasImageData(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.data(forType: .png) != nil
            || pasteboard.data(forType: .tiff) != nil
            || pasteboard.data(forType: jpegType) != nil
            || pasteboard.data(forType: gifType) != nil
            || pasteboard.data(forType: webpType) != nil
            || pasteboard.data(forType: heicType) != nil
    }

    private static func pngData(from raw: Data) -> Data? {
        if let bitmap = NSBitmapImageRep(data: raw), let png = bitmap.representation(using: .png, properties: [:]) {
            return png
        }
        guard let source = CGImageSourceCreateWithData(raw as CFData, nil),
            let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let mutableData = CFDataCreateMutable(nil, 0),
            let destination = CGImageDestinationCreateWithData(
                mutableData, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return mutableData as Data
    }
}

private func sizeText(_ bytes: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}

/// The files in a box, each saying where it stands: on its way, ready, or why not, with Retry only where trying again can help and
/// Remove always. A message goes when each is ready.
struct UploadChips: View {
    let model: AppModel
    let channel: Uuid
    let parent: Uuid?

    var body: some View {
        let held = model.uploads(channel: channel, parent: parent)
        if !held.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.space2) {
                    ForEach(held) { upload in
                        UploadChip(model: model, upload: upload, channel: channel, parent: parent)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }
                }
                .padding(.vertical, Stroke.strokeFocus)
            }
        }
    }
}

private struct UploadChip: View {
    let model: AppModel
    let upload: Upload
    let channel: Uuid
    let parent: Uuid?

    var body: some View {
        HStack(spacing: Spacing.space2) {
            switch upload.state {
            case .uploading: ProgressView().controlSize(.small)
            case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(Brand.success)
            case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Brand.danger)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(upload.name).lineLimit(1).truncationMode(.middle).font(.callout)
                switch upload.state {
                case .uploading:
                    Text("Sending… \(sizeText(upload.size))").font(.caption).foregroundStyle(Brand.inkMuted)
                case .done: Text(sizeText(upload.size)).font(.caption).foregroundStyle(Brand.inkMuted)
                case .failed(let failure):
                    Text(EngineWords.upload(failure)).font(.caption).foregroundStyle(Colors.dangerText.style).lineLimit(
                        2)
                }
            }
            if case .failed(let failure) = upload.state, failure.canRetry {
                Button("Retry") { Task { await model.retryUpload(upload.id, channel: channel, parent: parent) } }
                    .purlayActionButton(.secondary, compact: true)
            }
            Button {
                Task { await model.removeUpload(upload.id, channel: channel, parent: parent) }
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(Brand.inkMuted)
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help(Text(SharedWords.remove))
            .accessibilityLabel("Remove \(upload.name)")
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.vertical, Spacing.space1)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusMd))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusMd)
                .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
        }
        .frame(maxWidth: Size.sizeAttachment)
    }
}

/// What a message carries: a picture drawn small where it is, a file as a chip. A click previews either in Quick Look, as the
/// Finder does; saving is in the menu. The bytes come through the app, which holds the session; there is no public address to a file.
private struct LightboxTarget: Identifiable {
    let id = UUID()
    let attachment: PurlayContract.Attachment
}

struct AttachmentList: View {
    let model: AppModel
    let attachments: [PurlayContract.Attachment]
    @State private var previewing: URL?
    @State private var previews: [URL] = []
    @State private var lightboxTarget: LightboxTarget?

    private var imageAttachments: [PurlayContract.Attachment] {
        attachments.filter { $0.kind == .image }
    }

    var body: some View {
        if !attachments.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                ForEach(attachments, id: \.id) { attachment in
                    Group {
                        if attachment.kind == .image {
                            PictureView(model: model, attachment: attachment) {
                                lightboxTarget = LightboxTarget(attachment: attachment)
                            }
                        } else {
                            FileChip(model: model, attachment: attachment, preview: { preview(attachment) })
                        }
                    }
                    .contextMenu {
                        AttachmentMenu(model: model, attachment: attachment) {
                            if attachment.kind == .image {
                                lightboxTarget = LightboxTarget(attachment: attachment)
                            } else {
                                preview(attachment)
                            }
                        }
                    }
                }
            }
            .padding(.top, Stroke.strokeFocus)
            .quickLookPreview($previewing, in: previews)
            .sheet(item: $lightboxTarget) { selected in
                ImageLightboxSheet(
                    model: model,
                    images: imageAttachments.isEmpty ? [selected.attachment] : imageAttachments,
                    initial: selected.attachment,
                    onQuickLook: { current in
                        lightboxTarget = nil
                        preview(current)
                    },
                    onClose: { lightboxTarget = nil }
                )
            }
        }
    }

    /// Opens Quick Look on the chosen file as soon as it is in the app's own caches, then adds the message's other files (each
    /// written once) so the arrow keys step through them as they do in the Finder. The chosen one never waits for the rest.
    private func preview(_ attachment: PurlayContract.Attachment) {
        Task {
            guard let chosen = await QuickLookFiles.url(model: model, attachment: attachment) else {
                NSSound.beep()
                return
            }
            previews = [chosen]
            previewing = chosen
            var urls: [URL] = []
            for item in attachments {
                if item.id == attachment.id {
                    urls.append(chosen)
                } else if let url = await QuickLookFiles.url(model: model, attachment: item) {
                    urls.append(url)
                }
            }
            // Closed meanwhile: nothing to step through.
            guard previewing != nil else { return }
            previews = urls
        }
    }
}

/// What can be done to a file: look at it, save it, copy it, share it.
private struct AttachmentMenu: View {
    let model: AppModel
    let attachment: PurlayContract.Attachment
    let preview: () -> Void

    var body: some View {
        Button("Quick Look", systemImage: "eye", action: preview)
        Button("Save As…", systemImage: "square.and.arrow.down") {
            Task { await FileSaving.save(model: model, attachment: attachment) }
        }
        if attachment.kind == .image {
            Button("Copy Image", systemImage: "doc.on.doc") {
                Task {
                    guard let data = await model.attachmentData(attachment, thumbnail: false),
                        let image = NSImage(data: data)
                    else { return NSSound.beep() }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([image])
                }
            }
        }
        Button("Copy File Name", systemImage: "textformat") { Clipboard.copy(attachment.fileName) }
    }
}

private struct PictureView: View {
    let model: AppModel
    let attachment: PurlayContract.Attachment
    let preview: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: NSImage?
    @State private var failed = false

    /// The picture's own shape, known before its bytes, so the feed keeps its place when it lands.
    private var aspect: Double? {
        guard let width = attachment.width, let height = attachment.height, width > 0, height > 0 else { return nil }
        return Double(width) / Double(height)
    }

    var body: some View {
        Group {
            if let image {
                Button(action: preview) {
                    Image(nsImage: image).resizable().scaledToFit()
                }
                .buttonStyle(.plain)
                .frame(maxWidth: Size.sizeAttachment + Spacing.space10, maxHeight: Size.sizeSidebar)
                .clipShape(.rect(cornerRadius: Radius.radiusXl))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusXl)
                        .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                }
                .help("\(attachment.fileName): click to preview")
                .accessibilityLabel(attachment.fileName)
                .accessibilityHint("Opens in Quick Look")
                .transition(.opacity)
            } else if failed {
                FileChip(model: model, attachment: attachment, preview: preview)
            } else {
                RoundedRectangle(cornerRadius: Radius.radiusXl)
                    .fill(Brand.surface050)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.radiusXl)
                            .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                    }
                    .aspectRatio(aspect ?? 1.6, contentMode: .fit)
                    .frame(maxWidth: Size.sizeAttachment + Spacing.space10, maxHeight: Size.sizeSidebar)
                    .overlay(ProgressView().controlSize(.small))
                    .accessibilityLabel(Text("Loading \(attachment.fileName)"))
            }
        }
        .animation(reduceMotion ? nil : Motion.easingStandard.animation(Motion.durationOverlay), value: image != nil)
        .task(id: attachment.id) {
            failed = false
            // The small picture if there is one, the picture itself if there is not; decoded away from the main actor.
            var data = await model.attachmentData(attachment, thumbnail: true)
            if data == nil { data = await model.attachmentData(attachment, thumbnail: false) }
            var loaded: NSImage?
            if let data { loaded = await QuickLookFiles.image(data) }
            // A row that scrolled away stopped its load; that is not a picture that failed, and it loads when it is back.
            guard !Task.isCancelled else { return }
            if let loaded { image = loaded } else { failed = true }
        }
    }
}

private struct FileChip: View {
    let model: AppModel
    let attachment: PurlayContract.Attachment
    let preview: () -> Void
    @State private var saving = false

    var body: some View {
        HStack(spacing: Spacing.space2) {
            Button(action: preview) {
                HStack(spacing: Spacing.space2) {
                    Image(nsImage: NSWorkspace.shared.icon(for: UTType(mimeType: attachment.mimeType) ?? .data))
                        .resizable().frame(width: Size.sizeAvatar, height: Size.sizeAvatar)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(attachment.fileName).lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(Brand.ink)
                        Text(sizeText(attachment.sizeBytes)).font(.caption).foregroundStyle(Brand.inkMuted)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Preview \(attachment.fileName)")
            .accessibilityLabel("\(attachment.fileName), \(sizeText(attachment.sizeBytes))")
            .accessibilityHint("Opens in Quick Look")
            Button {
                saving = true
                Task {
                    await FileSaving.save(model: model, attachment: attachment)
                    saving = false
                }
            } label: {
                if saving {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.down.circle")
                }
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .disabled(saving)
            .help("Save \(attachment.fileName)…")
            .accessibilityLabel("Save \(attachment.fileName)")
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: Size.sizeAttachment, alignment: .leading)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusMd))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusMd)
                .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
        }
    }
}

/// Files Quick Look can open: the bytes written once into the session's caches (`AppModel.previewsDirectory`, removed when the
/// person signs out) under the file's own (made safe) name.
enum QuickLookFiles {
    @MainActor
    static func url(model: AppModel, attachment: PurlayContract.Attachment) async -> URL? {
        let folder = model.previewsDirectory.appending(path: attachment.id.value, directoryHint: .isDirectory)
        let url = folder.appending(path: UploadRules.savingName(attachment.fileName))
        if FileManager.default.fileExists(atPath: url.path) { return url }
        guard let data = await model.attachmentData(attachment, thumbnail: false) else { return nil }
        return await write(data, to: url, in: folder)
    }

    private static func write(_ data: Data, to url: URL, in folder: URL) async -> URL? {
        await Task.detached(priority: .userInitiated) {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                return url
            } catch {
                return nil
            }
        }.value
    }

    /// The longest side a picture in the feed is decoded at, in pixels: past twice its widest frame, the rest is never seen there.
    /// Quick Look opens the file itself, at full size.
    private static let feedPixelsMax = 1_600

    /// Decodes a picture off the main actor, at no more than the feed shows, so a large one never stalls the feed or stays in
    /// memory at full size. `NSImage(data:)` would only wrap the bytes and decode them while the feed draws.
    static func image(_ data: Data) async -> NSImage? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: feedPixelsMax,
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        }.value
    }
}

@MainActor
enum FileSaving {
    /// Asks where, then writes the bytes the server brokered. Nothing is written without being asked for, and a name from a stranger never
    /// chooses a place: the panel starts at the downloads and the person decides.
    static func save(model: AppModel, attachment: PurlayContract.Attachment) async {
        guard let data = await model.attachmentData(attachment, thumbnail: false) else {
            NSSound.beep()
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = UploadRules.savingName(attachment.fileName)
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // A large file is written off the main actor, so the window keeps drawing while it goes to disk.
        let written = await Task.detached(priority: .userInitiated) {
            (try? data.write(to: url, options: .atomic)) != nil
        }.value
        if !written { model.fileNotWritten() }
    }
}

private struct ImageLightboxSheet: View {
    let model: AppModel
    let images: [PurlayContract.Attachment]
    let initial: PurlayContract.Attachment
    let onQuickLook: (PurlayContract.Attachment) -> Void
    let onClose: () -> Void

    @State private var currentID: Uuid
    @State private var fullImage: NSImage?
    @State private var loadFailed = false
    @State private var reloadToken = 0
    @State private var zoomed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        model: AppModel,
        images: [PurlayContract.Attachment],
        initial: PurlayContract.Attachment,
        onQuickLook: @escaping (PurlayContract.Attachment) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.model = model
        self.images = images
        self.initial = initial
        self.onQuickLook = onQuickLook
        self.onClose = onClose
        _currentID = State(initialValue: initial.id)
    }

    private var activeIndex: Int {
        images.firstIndex(where: { $0.id == currentID }) ?? 0
    }

    private var current: PurlayContract.Attachment {
        images.indices.contains(activeIndex) ? images[activeIndex] : initial
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.space2_5) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: current.fileName)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1)
                    Text(verbatim: sizeText(current.sizeBytes))
                        .font(.caption2)
                        .foregroundStyle(Brand.inkMuted)
                }

                Spacer(minLength: Spacing.space2)

                if images.count > 1 {
                    Button {
                        step(-1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .purlayActionButton(.secondary, compact: true, shape: .circle)
                    .disabled(activeIndex == 0)
                    .accessibilityLabel("Previous")

                    Text(verbatim: "\(activeIndex + 1) / \(images.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Brand.inkMuted)

                    Button {
                        step(1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .purlayActionButton(.secondary, compact: true, shape: .circle)
                    .disabled(activeIndex >= images.count - 1)
                    .accessibilityLabel("Next")
                }

                Button("Copy Image", systemImage: "doc.on.doc") {
                    guard let fullImage else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([fullImage])
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
                .disabled(fullImage == nil)

                Button("Save As…", systemImage: "square.and.arrow.down") {
                    Task { await FileSaving.save(model: model, attachment: current) }
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)

                Button("Quick Look", systemImage: "eye") {
                    onQuickLook(current)
                }
                .purlayActionButton(.ghost, compact: true, shape: .capsule)

                Button(action: onClose) {
                    Label {
                        Text(SharedWords.close)
                    } icon: {
                        Image(systemName: "xmark")
                    }
                }
                .labelStyle(.iconOnly)
                .purlayActionButton(.ghost, compact: true, shape: .circle)
                .help(Text(SharedWords.close))
            }
            .padding(.horizontal, Spacing.space4)
            .padding(.vertical, Spacing.space2_5)
            .background(Brand.surfaceRaised2)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Brand.borderSubtle)
                    .frame(height: Stroke.strokeHairline)
            }

            ZStack {
                Brand.surface000
                    .overlay(Brand.scrim.opacity(0.18))
                    .contentShape(.rect)
                    .onTapGesture(perform: onClose)

                if let fullImage {
                    Image(nsImage: fullImage)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(zoomed ? 1.85 : 1)
                        .clipShape(.rect(cornerRadius: Radius.radiusMd))
                        .padding(Spacing.space6)
                        .contentShape(.rect)
                        .onTapGesture(count: 2) {
                            withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
                                zoomed.toggle()
                            }
                        }
                        .onTapGesture {
                            // Keep clicks directly on the image from closing the lightbox.
                        }
                } else if loadFailed {
                    VStack(spacing: Spacing.space3) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 32, weight: .medium))
                            .foregroundStyle(Brand.inkMuted)
                        Text("Could not load image.")
                            .font(.headline)
                            .foregroundStyle(Brand.ink)
                        Button {
                            reloadToken &+= 1
                        } label: {
                            Text(EngineWords.tryAgain)
                        }
                        .purlayActionButton(.secondary, shape: .capsule)
                    }
                    .padding(Spacing.space6)
                    .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusXl))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.radiusXl)
                            .strokeBorder(Brand.borderSubtle, lineWidth: Stroke.strokeHairline)
                    }
                } else {
                    ProgressView()
                        .controlSize(.large)
                        .tint(Brand.accent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 780, idealWidth: 920, minHeight: 560, idealHeight: 660)
        .background(Brand.surface100)
        .onExitCommand(perform: onClose)
        .onKeyPress(.leftArrow) {
            step(-1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            step(1)
            return .handled
        }
        .task(id: "\(currentID.value)-\(reloadToken)") {
            zoomed = false
            fullImage = nil
            loadFailed = false
            var data = await model.attachmentData(current, thumbnail: false)
            if data == nil { data = await model.attachmentData(current, thumbnail: true) }
            guard !Task.isCancelled else { return }
            guard let data, let decoded = await QuickLookFiles.image(data) ?? NSImage(data: data) else {
                loadFailed = true
                return
            }
            fullImage = decoded
        }
    }

    private func step(_ delta: Int) {
        let next = activeIndex + delta
        guard images.indices.contains(next) else { return }
        withAnimation(Motion.snappy.animation(reduceMotion: reduceMotion)) {
            currentID = images[next].id
        }
    }
}
#endif
