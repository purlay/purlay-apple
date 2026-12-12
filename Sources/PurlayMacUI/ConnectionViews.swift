#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// What the connection is doing, said only when it is not simply working: a bar above the messages.
struct ConnectionBar: View {
    let status: Connection.Status
    let degradedCount: Int
    let retry: () -> Void

    var body: some View {
        if let text {
            HStack(spacing: Spacing.space2) {
                if status == .waiting || status == .connecting { ProgressView().controlSize(.small) }
                Text(text).font(.callout)
                Spacer()
                if degradedCount > 0 { Button("Retry", action: retry).buttonStyle(.link) }
            }
            .padding(.horizontal, Spacing.space3)
            .padding(.vertical, Spacing.space1 + Stroke.strokeFocus)
            .background(Brand.surface050)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Brand.borderSubtle)
                    .frame(height: Stroke.strokeHairline)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var text: String? {
        switch status {
        case .waiting, .connecting:
            return String(localized: "Reconnecting… Messages you send will go when the connection is back.")
        case .ended:
            return String(localized: "Disconnected.")
        case .idle, .open:
            return degradedCount > 0 ? String(localized: "Some channels are not updating live.") : nil
        }
    }
}

struct NoticeBanner: View {
    let notice: Notice
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let words = EngineWords.notice(notice.kind) {
                Text(words).font(.callout)
            }
            Spacer()
            Button(action: dismiss) { Text(EngineWords.dismiss) }.buttonStyle(.link).help("Dismiss this notice")
        }
        .padding(.horizontal, Spacing.space3)
        .padding(.vertical, Spacing.space2)
        .background(Brand.surface050)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Brand.borderSubtle)
                .frame(height: Stroke.strokeHairline)
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
