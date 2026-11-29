import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import SwiftUI

struct LinkPreviewCardView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.openURL) private var openURL
    let message: Message
    let model: AppModel

    @State private var card: LinkPreviewCard?

    var body: some View {
        ZStack(alignment: .leading) {
            if let card {
                Button {
                    openURL(card.url)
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
                    .padding(Spacing.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Brand.surface050, in: RoundedRectangle(cornerRadius: Radius.radiusXl))
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.radiusXl)
                            .strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: Radius.radiusXl))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .task(id: message.id) {
            guard message.content.contains("https://") else { return }
            card = await model.linkPreview(for: message)
        }
    }
}
