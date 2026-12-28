import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

struct PendingHistoryRow: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let message: PendingMessage
    /// Why it did not go, as it stands now (`AppModel.failure(of:)`).
    let failure: SendFailure?
    let words: ChatStrings
    /// Sends it again; nil where that is not offered.
    let retry: (() -> Void)?
    /// Gives the words back to the box they were written in, to be changed.
    let edit: () -> Void
    let discard: () -> Void
    @State private var confirmingDiscard = false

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

                if message.delivery == .failed { actions }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.space2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.pending.\(message.id.value)")
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space6) { actionButtons }
            VStack(alignment: .leading, spacing: 0) { actionButtons }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if case .forbiddenWord? = failure {
            action(words.editMessage, Brand.accentText, identifier: "chat.outbox.edit", perform: edit)
        } else if let retry {
            action(words.retryMessage, Brand.accentText, identifier: "chat.outbox.retry", perform: retry)
        }
        action(SharedWords.delete, Brand.dangerText, identifier: "chat.outbox.delete") { confirmingDiscard = true }
            .confirmationDialog(
                Text(SharedWords.deleteUnsent), isPresented: $confirmingDiscard, titleVisibility: .visible
            ) {
                Button(role: .destructive, action: discard) { Text(SharedWords.delete) }
                    .accessibilityIdentifier("chat.outbox.delete.confirm")
            } message: {
                Text(SharedWords.deleteUnsentDetail)
            }
    }

    private func action(
        _ title: LocalizedStringResource, _ color: Color, identifier: String, perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .accessibilityIdentifier(identifier)
    }

    private var status: LocalizedStringResource {
        switch message.delivery {
        case .sending: words.sendingMessage
        case .sent: words.sentMessage
        case .failed: SharedWords.sendRefusal(failure) ?? words.messageSendFailed
        }
    }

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
