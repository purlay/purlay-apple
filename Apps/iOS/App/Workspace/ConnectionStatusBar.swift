import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct ConnectionStatusBar: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let status: Connection.Status
    let degradedCount: Int
    let isRateLimited: Bool
    let onRetry: () -> Void

    private enum DisplayState: Equatable {
        case reconnecting
        case offline
        case degraded
        case rateLimited
    }

    private var state: DisplayState? {
        if isRateLimited { return .rateLimited }
        switch status {
        case .waiting, .connecting:
            return .reconnecting
        case .ended:
            return .offline
        case .idle, .open:
            return degradedCount > 0 ? .degraded : nil
        }
    }

    var body: some View {
        Group {
            if let state {
                HStack(spacing: Spacing.space2) {
                    statusLeading(state)
                    Text(statusText(state))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(statusTone(state).ink)
                        .lineLimit(2)
                    if state == .offline || state == .degraded {
                        Button {
                            onRetry()
                        } label: {
                            Text(EngineWords.tryAgain)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Brand.accentText)
                                .padding(.horizontal, Spacing.space2_5)
                                .padding(.vertical, Spacing.space1_5)
                                .background(Brand.surface100, in: Capsule())
                                .overlay {
                                    Capsule()
                                        .strokeBorder(
                                            contrast == .increased ? Brand.borderStrong : statusTone(state).edge,
                                            lineWidth: Stroke.strokeHairline)
                                }
                                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                    }
                }
                .padding(.leading, Spacing.space3)
                .padding(.trailing, (state == .offline || state == .degraded) ? Spacing.space1_5 : Spacing.space3)
                .padding(.vertical, (state == .offline || state == .degraded) ? 0 : Spacing.space1_5)
                .background(statusTone(state).background, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(
                            contrast == .increased ? Brand.borderStrong : statusTone(state).edge,
                            lineWidth: Stroke.strokeHairline)
                }
                .purlayTokenShadow(Shadows.shadowRaised, intensity: 0.3)
                .padding(.horizontal, Spacing.space4)
                .padding(.top, Spacing.space1)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .combine)
            }
        }
        .purlayAnimation(.smooth, value: state)
    }

    @ViewBuilder
    private func statusLeading(_ state: DisplayState) -> some View {
        switch state {
        case .reconnecting:
            ProgressView()
                .controlSize(.small)
        case .offline:
            Image(systemName: "wifi.slash")
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusTone(state).ink)
        case .degraded:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusTone(state).ink)
        case .rateLimited:
            Image(systemName: "clock.badge.exclamationmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusTone(state).ink)
        }
    }

    private func statusText(_ state: DisplayState) -> LocalizedStringResource {
        switch state {
        case .reconnecting: Words.reconnectingStatus
        case .offline: Words.offlineStatus
        case .degraded: Words.degradedStatus
        case .rateLimited: Words.rateLimitedStatus
        }
    }

    private func statusTone(_ state: DisplayState) -> PurlayTone {
        switch state {
        case .reconnecting, .degraded, .rateLimited: .amber
        case .offline: .red
        }
    }
}
