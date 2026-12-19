import ImageIO
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

/// Decodes and downsamples image bytes off the main actor so scrolling feeds never hitch at 120 Hz.
enum ImageDownsampler {
    static func downsample(data: Data, maxPixelSize: CGFloat) async -> CGImage? {
        await Task.detached(priority: .userInitiated) {
            let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
            guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
                return nil
            }
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(64, Int(maxPixelSize)),
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
        }.value
    }
}

struct AttachmentCardView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let attachment: Attachment
    let model: AppModel
    let words: ChatStrings

    @State private var thumbnail: CGImage?
    @State private var loaded = false
    @State private var showingPreview = false

    var body: some View {
        Group {
            if attachment.kind == .image {
                imageCard
            } else {
                fileCard
            }
        }
        .sheet(isPresented: $showingPreview) {
            AttachmentPreviewSheet(attachment: attachment, model: model, words: words)
        }
    }

    private var imageCard: some View {
        Button {
            showingPreview = true
        } label: {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: 220)
                        .clipped()
                } else {
                    HStack(spacing: Spacing.space2) {
                        if !loaded {
                            ProgressView()
                        } else {
                            Image(systemName: "photo")
                                .foregroundStyle(Brand.accentText)
                        }
                        fileMetadata
                    }
                    .padding(.horizontal, Spacing.space3)
                    .padding(.vertical, Spacing.space2)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                }
            }
            .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                    .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous))
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .task(id: attachment.id) {
            defer { loaded = true }
            guard let data = await model.attachmentData(attachment, thumbnail: true) else { return }
            thumbnail = await ImageDownsampler.downsample(data: data, maxPixelSize: 640)
        }
    }

    private var fileCard: some View {
        HStack(spacing: Spacing.space2) {
            Image(systemName: icon(for: attachment.kind))
                .foregroundStyle(Brand.accentText)
                .frame(width: 24)
            fileMetadata
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusMd))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusMd)
                .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
    }

    private var fileMetadata: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: attachment.fileName)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(ByteCountFormatter.string(fromByteCount: Int64(attachment.sizeBytes), countStyle: .file))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Brand.subtleInk(contrast))
        }
    }

    private func icon(for kind: AttachmentKind) -> String {
        switch kind {
        case .image: "photo"
        case .video: "film"
        case .audio: "waveform"
        default: "doc"
        }
    }
}

private struct AttachmentPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let attachment: Attachment
    let model: AppModel
    let words: ChatStrings

    @State private var fullImage: CGImage?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ZStack {
                Brand.surface000.ignoresSafeArea()
                if let fullImage {
                    Image(decorative: fullImage, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding()
                } else if loading {
                    ProgressView()
                } else {
                    ContentUnavailableView {
                        Label {
                            Text(verbatim: attachment.fileName)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        } icon: {
                            Image(systemName: "photo")
                        }
                    } actions: {
                        Button {
                            Task { await loadImage() }
                        } label: {
                            Text(words.tryAgain)
                        }
                        .purlayButton(.primary)
                    }
                }
            }
            .navigationTitle(Text(verbatim: attachment.fileName))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PurlayCloseButton(Text(words.dismiss)) { dismiss() }
                }
            }
        }
        .presentationBackground(Brand.surface000)
        .task(id: attachment.id) {
            await loadImage()
        }
    }

    private func loadImage() async {
        loading = true
        defer { loading = false }
        guard let data = await model.attachmentData(attachment, thumbnail: false) else { return }
        fullImage = await ImageDownsampler.downsample(data: data, maxPixelSize: 1800)
    }
}
