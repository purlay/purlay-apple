import PurlayDesign
import PurlayTokens
import PurlayWords
import SwiftUI

/// Load-failure notice banner with a retry action that stacks cleanly on compact iPhone widths.
struct ProjectsLoadErrorBanner: View {
    let message: LocalizedStringResource
    let onDismiss: () -> Void
    let onRetry: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isCompact: Bool {
        #if os(macOS)
        return false
        #else
        return horizontalSizeClass == .compact
        #endif
    }

    var body: some View {
        if isCompact {
            VStack(alignment: .leading, spacing: Spacing.space2) {
                banner
                Button(action: onRetry) {
                    Text(EngineWords.tryAgain)
                }
                .purlayActionButton(.secondary, compact: true, shape: .capsule)
            }
        } else {
            HStack(spacing: Spacing.space2) {
                banner
                Button(action: onRetry) {
                    Text(EngineWords.tryAgain)
                }
                .purlayActionButton(.secondary, shape: .capsule)
            }
        }
    }

    private var banner: some View {
        PurlayNoticeBanner(
            message: Text(message),
            dismissLabel: Text(EngineWords.dismiss),
            onDismiss: onDismiss
        )
    }
}
