import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Lifts a block where it shows: in the place of a message, and of the message box. No question first: nothing is lost by it.
struct UnblockButton: View {
    let model: AppModel
    let user: User

    var body: some View {
        Button {
            Task { await model.unblock(user) }
        } label: {
            Text(SharedWords.unblock)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.accentText)
                .frame(minHeight: Size.sizeTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .disabled(model.isChangingBlock(user.id))
        .accessibilityLabel(Text(SharedWords.unblockPerson(user.displayName)))
        .accessibilityIdentifier("chat.unblock")
    }
}

/// What the engine could not do, in the sheet where it was asked: the app's own notices are behind the sheet.
struct NoticeLine: View {
    let model: AppModel
    let concerns: (Notice.Kind) -> Bool

    private var notice: Notice? { model.notices.last { concerns($0.kind) } }

    var body: some View {
        if let notice, let words = EngineWords.notice(notice.kind) {
            Text(words)
                .font(.footnote)
                .foregroundStyle(Brand.dangerText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onDisappear { model.dismiss(notice) }
        }
    }
}

extension View {
    /// Asks before a person is blocked, saying what it does. An alert and not a popover, so Cancel is always there to see.
    func blockQuestion(model: AppModel, person: Binding<User?>, blocked: @escaping () -> Void = {}) -> some View {
        alert(
            Text(SharedWords.blockTitle(person.wrappedValue?.displayName ?? "")),
            isPresented: Binding(get: { person.wrappedValue != nil }, set: { if !$0 { person.wrappedValue = nil } }),
            presenting: person.wrappedValue
        ) { user in
            Button(role: .destructive) {
                Task { if await model.block(user) { blocked() } }
            } label: {
                Text(SharedWords.block)
            }
            .accessibilityIdentifier("block.confirm")
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: { _ in
            Text(SharedWords.blockDetail)
        }
    }
}
