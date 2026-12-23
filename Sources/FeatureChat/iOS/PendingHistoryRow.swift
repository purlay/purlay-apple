import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct PendingHistoryRow: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let message: PendingMessage
    let words: ChatStrings
    let retry: (() -> Void)?
    /// Gives the words back to the box they were written in, to be changed.
    let edit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.space2) {
            if message.delivery == .failed {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Brand.danger)
                    .frame(width: Stroke.strokeMarker)
            }

            VStack(alignment: .leading, spacing: Spacing.space1) {
                Text(verbatim: message.content)
                    .font(.body)
                    .foregroundStyle(message.delivery == .sending ? Brand.quietInk(contrast) : Brand.ink)
                    .textSelection(.enabled)

                HStack(spacing: Spacing.space1) {
                    Image(systemName: statusSymbol)
                        .font(.caption)
                    Text(status)
                        .font(.footnote)
                }
                .foregroundStyle(message.delivery == .failed ? Brand.dangerText : Brand.subtleInk(contrast))

                if case .forbiddenWord? = refusal {
                    Button(action: edit) {
                        Text(words.editMessage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Brand.accentText)
                            .frame(minHeight: Size.sizeTouch, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                    .accessibilityIdentifier("chat.outbox.edit")
                } else if message.delivery == .failed, refusal?.canRetry != false, let retry {
                    Button(action: retry) {
                        Text(words.retryMessage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Brand.accentText)
                            .frame(minHeight: Size.sizeTouch, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .purlayPointerHover()
                    .accessibilityIdentifier("chat.outbox.retry")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.space2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.pending.\(message.id.value)")
    }

    private var status: LocalizedStringResource {
        switch message.delivery {
        case .sending: words.sendingMessage
        case .sent: words.sentMessage
        case .failed: SharedWords.sendRefusal(refusal) ?? words.messageSendFailed
        }
    }

    /// Why it did not go, while it has not.
    private var refusal: SendFailure? { message.delivery == .failed ? message.reason : nil }

    private var statusSymbol: String {
        switch message.delivery {
        case .sending: "clock"
        case .sent: "checkmark"
        case .failed: "exclamationmark.triangle.fill"
        }
    }
}

extension PendingHistoryRow {
    /// A sent message keeps the id the app made for it, so the row it arrives as would share the waiting row's identity in the
    /// same list, and a lazy stack kept drawing "Sending…" in its place. The waiting row is named apart.
    nonisolated static func rowID(_ id: Uuid) -> String { "pending-\(id.value)" }
}

extension PendingMessage {
    var rowID: String { PendingHistoryRow.rowID(id) }
}
