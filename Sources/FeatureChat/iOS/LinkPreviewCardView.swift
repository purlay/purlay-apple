import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

private struct LinkBrowserTarget: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
}

struct LinkPreviewCardView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.openURL) private var openURL
    let message: Message
    let model: AppModel
    let words: ChatStrings

    @State private var card: LinkPreviewCard?
    @State private var inAppTarget: LinkBrowserTarget?

    var body: some View {
        ZStack(alignment: .leading) {
            if let card {
                VStack(alignment: .leading, spacing: Spacing.space2_5) {
                    Button {
                        inAppTarget = LinkBrowserTarget(url: card.url, title: card.title)
                    } label: {
                        HStack(alignment: .top, spacing: Spacing.space3) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: card.host)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Brand.accentText)
                                    .lineLimit(1)
                                Text(verbatim: card.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Brand.ink)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let summary = card.summary, !summary.isEmpty {
                                    Text(verbatim: summary)
                                        .font(.footnote)
                                        .foregroundStyle(Brand.quietInk(contrast))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 0)
                            if let imageURL = card.imageURL {
                                AsyncImage(url: imageURL) { phase in
                                    switch phase {
                                    case .success(let image):
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 56, height: 56)
                                            .clipShape(RoundedRectangle(cornerRadius: Radius.radiusMd))
                                    case .empty:
                                        Color.clear
                                            .frame(width: 56, height: 56)
                                    case .failure:
                                        EmptyView()
                                    @unknown default:
                                        EmptyView()
                                    }
                                }
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.space2) {
                            openInAppButton(for: card)
                            openInBrowserButton(for: card)
                        }
                        VStack(alignment: .leading, spacing: Spacing.space2) {
                            openInAppButton(for: card)
                            openInBrowserButton(for: card)
                        }
                    }
                }
                .padding(Spacing.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.radiusCard, style: .continuous)
                        .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                }
                .purlayPointerHover()
                .padding(.top, 2)
            }
        }
        .sheet(item: $inAppTarget) { target in
            PurlayInAppBrowserSheet(
                url: target.url,
                title: target.title,
                openInBrowserLabel: Text(words.openInBrowser),
                closeLabel: Text(words.close),
                onOpenInBrowser: { openURL(target.url) },
                onClose: { inAppTarget = nil }
            )
        }
        .task(id: message.id) {
            guard message.content.contains("https://") else { return }
            if let serverCard = await model.linkPreview(for: message) {
                card = serverCard
            } else if let url = LinkCandidates.urls(in: message.content).first {
                let host = url.host(percentEncoded: false) ?? url.absoluteString
                card = LinkPreviewCard(url: url, title: host, summary: url.absoluteString, imageURL: nil)
            } else {
                card = nil
            }
        }
    }

    private func openInAppButton(for card: LinkPreviewCard) -> some View {
        Button {
            inAppTarget = LinkBrowserTarget(url: card.url, title: card.title)
        } label: {
            Label {
                Text(words.openInApp)
            } icon: {
                Image(systemName: "macwindow")
            }
        }
        .purlayActionButton(.secondary, compact: true, shape: .capsule)
    }

    private func openInBrowserButton(for card: LinkPreviewCard) -> some View {
        Button {
            openURL(card.url)
        } label: {
            Label {
                Text(words.openInBrowser)
            } icon: {
                Image(systemName: "safari")
            }
        }
        .purlayActionButton(.ghost, compact: true, shape: .capsule)
    }
}
