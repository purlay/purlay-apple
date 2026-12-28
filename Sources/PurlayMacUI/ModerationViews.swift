#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

/// Tells those who decide about a message or a person: why, a note if wished, and who reads it, said before it is sent. Once it is,
/// blocking the person is offered, which is the reporter's own to do.
struct ReportSheet: View {
    let model: AppModel
    let target: ReportTarget
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason?
    @State private var note = ""
    @State private var sending = false
    @State private var outcome: ReportSending?
    @State private var blocking: User?

    init(model: AppModel, target: ReportTarget, outcome: ReportSending? = nil) {
        self.model = model
        self.target = target
        _outcome = State(initialValue: outcome)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space4) {
            if outcome == .sent { sent } else { form }
        }
        .padding(Spacing.space6)
        .frame(width: 440)
        .background(Brand.surface100)
        .interactiveDismissDisabled(sending)
        .modifier(BlockDialog(model: model, person: $blocking) { dismiss() })
    }

    @ViewBuilder private var form: some View {
        switch target {
        case .message(let message):
            Text(SharedWords.reportMessageTitle).font(.title2.bold())
            HStack(alignment: .top, spacing: Spacing.space3) {
                Avatar(user: message.sender, size: Size.sizeAvatar)
                VStack(alignment: .leading, spacing: Spacing.space0_5) {
                    if let name = message.sender?.displayName { Text(name).font(.callout.weight(.semibold)) }
                    if !message.content.isEmpty {
                        MessageSummary(content: message.content).lineLimit(3)
                    } else if let file = message.attachments.first {
                        Label(file.fileName, systemImage: "paperclip").lineLimit(1)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        case .person(let user):
            Text(SharedWords.reportPersonTitle(user.displayName)).font(.title2.bold())
        }
        Text(readers)
            .font(.callout).foregroundStyle(Brand.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: Spacing.space2) {
            Text(SharedWords.reportQuestion).font(.headline)
            Picker(selection: $reason) {
                ForEach(AppModel.reportReasons, id: \.self) { reason in
                    Text(SharedWords.reportReason(reason)).tag(ReportReason?.some(reason))
                }
            } label: {
                Text(SharedWords.reportQuestion)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
        TextField(text: $note, axis: .vertical) { Text(SharedWords.reportNote) }
            .lineLimit(2...5)
            .textFieldStyle(.roundedBorder)
            .onChange(of: note) { _, next in
                let kept = AppModel.reportNote(next)
                if kept != next { note = kept }
            }
        if let outcome, let problem = SharedWords.reportProblem(outcome) {
            Text(problem)
                .font(.callout).foregroundStyle(Colors.dangerText.style)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: Spacing.space2) {
            Spacer()
            if sending { ProgressView().controlSize(.small) }
            Button(role: .cancel) {
                dismiss()
            } label: {
                Text(SharedWords.cancel)
            }
            .keyboardShortcut(.cancelAction)
            .purlayActionButton(.secondary)
            Button {
                Task { await send() }
            } label: {
                Text(SharedWords.sendReport)
            }
            .keyboardShortcut(.defaultAction)
            .purlayActionButton(.primary)
            .disabled(reason == nil)
        }
        .disabled(sending)
    }

    @ViewBuilder private var sent: some View {
        let blockable = target.person.flatMap { model.canBlock($0) && !model.isBlocked($0.id) ? $0 : nil }
        Label {
            Text(SharedWords.reportSent)
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Colors.successText.style)
        }
        .font(.title2.bold())
        if let blockable {
            Text(SharedWords.reportThenBlock(blockable.displayName))
                .foregroundStyle(Brand.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: Spacing.space2) {
            if let blockable {
                Button {
                    blocking = blockable
                } label: {
                    Text(SharedWords.blockPerson(blockable.displayName)).lineLimit(1)
                }
                .purlayActionButton(.destructive)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Text(SharedWords.done)
            }
            .keyboardShortcut(.defaultAction)
            .purlayActionButton(.primary)
        }
    }

    private var readers: LocalizedStringResource {
        switch target {
        case .message: SharedWords.reportMessageReaders
        case .person: SharedWords.reportPersonReaders
        }
    }

    private func send() async {
        guard let reason, !sending else { return }
        sending = true
        outcome = nil
        let answer = await model.report(target, reason: reason, note: note)
        sending = false
        outcome = answer
        // The sheet changes under VoiceOver's focus, or a line appears above it: said either way.
        AccessibilityNotification.Announcement(
            String(localized: SharedWords.reportProblem(answer) ?? SharedWords.reportSent)
        ).post()
    }
}

/// Asks before a person is blocked, saying what it does.
struct BlockDialog: ViewModifier {
    let model: AppModel
    @Binding var person: User?
    var blocked: () -> Void = {}

    func body(content: Content) -> some View {
        content.confirmationDialog(
            Text(SharedWords.blockTitle(person?.displayName ?? "")),
            isPresented: Binding(get: { person != nil }, set: { if !$0 { person = nil } }),
            titleVisibility: .visible, presenting: person
        ) { user in
            Button(role: .destructive) {
                Task { if await model.block(user) { blocked() } }
            } label: {
                Text(SharedWords.block)
            }
            Button(role: .cancel) {
            } label: {
                Text(SharedWords.cancel)
            }
        } message: { _ in
            Text(SharedWords.blockDetail)
        }
    }
}

/// Lifts a block where it shows. No question first: nothing is lost by it.
struct UnblockButton: View {
    let model: AppModel
    let user: User

    var body: some View {
        Button {
            Task { await model.unblock(user) }
        } label: {
            Text(SharedWords.unblock)
        }
        .purlayActionButton(.secondary, compact: true)
        .disabled(model.isChangingBlock(user.id))
        .accessibilityLabel(Text(SharedWords.unblockPerson(user.displayName)))
    }
}

/// In the place of the words of somebody the person blocks. The server keeps the words back while the block stands, so the way to
/// see them is to lift it.
struct BlockedMessageNote: View {
    let model: AppModel
    let sender: User?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.space3) {
            Text(SharedWords.blockedMessage)
                .typeStyle(Typography.body)
                .italic()
                .foregroundStyle(Brand.inkMuted)
            if let sender { UnblockButton(model: model, user: sender) }
        }
    }
}

/// Where the message box would be in a conversation closed by the person's own block.
struct BlockedConversationNote: View {
    let model: AppModel
    let user: User

    var body: some View {
        HStack(spacing: Spacing.space3) {
            Label {
                Text(SharedWords.blockedConversation)
            } icon: {
                Image(systemName: "hand.raised")
            }
            .typeStyle(Typography.label)
            .foregroundStyle(Brand.inkMuted)
            Spacer(minLength: 0)
            UnblockButton(model: model, user: user)
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.workSurface, in: .rect(cornerRadius: Radius.radiusXl))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.radiusXl)
                .strokeBorder(Brand.workBorder, lineWidth: Stroke.strokeHairline)
        }
        .purlayTokenShadow(Shadows.shadowCard, intensity: 0.22)
        .frame(maxWidth: Size.sizeFeedMax)
        .padding(.horizontal, Spacing.space4)
        .padding(.bottom, Spacing.space3)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// What a message of somebody else's offers about them: telling those who decide, and blocking its author.
struct ModerationMenuItems: View {
    let message: Message
    let model: AppModel

    var body: some View {
        let author = model.blockable(message)
        if model.canReport(message) || author != nil { Divider() }
        if model.canReport(message) {
            Button {
                model.reportTarget = .message(message)
            } label: {
                Label {
                    Text(SharedWords.reportMenu)
                } icon: {
                    Image(systemName: "flag")
                }
            }
        }
        if let author {
            Button(role: .destructive) {
                model.blockTarget = author
            } label: {
                Label {
                    Text(SharedWords.blockPerson(author.displayName))
                } icon: {
                    Image(systemName: "hand.raised")
                }
            }
        }
    }
}

/// Whom the person blocks, in the account's settings: latest first, each with the way out of it.
struct BlockedPeopleSection: View {
    let model: AppModel

    var body: some View {
        Section {
            switch model.blockedPeopleStatus {
            case .idle, .loading:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                    .accessibilityLabel(Text(SharedWords.blockedPeopleLoading))
            case .failed:
                HStack {
                    Text(SharedWords.blockedPeopleFailed).foregroundStyle(Brand.inkMuted)
                    Spacer()
                    Button {
                        Task { await model.loadBlockedPeople() }
                    } label: {
                        Text(EngineWords.tryAgain)
                    }
                }
            case .loaded:
                if model.blockedPeople.isEmpty {
                    Text(SharedWords.blockedPeopleNone).foregroundStyle(Brand.inkMuted)
                } else {
                    ForEach(model.blockedPeople, id: \.user.id) { row($0) }
                }
            }
        } header: {
            Text(SharedWords.blockedPeople)
        } footer: {
            Text(SharedWords.blockedPeopleHint)
                .font(.caption).foregroundStyle(Brand.inkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task { await model.loadBlockedPeople() }
    }

    private func row(_ blocked: BlockedPerson) -> some View {
        HStack(spacing: Spacing.space3) {
            Avatar(user: blocked.user, size: Size.sizeAvatar)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(blocked.user.displayName).lineLimit(1)
                Text(SharedWords.blockedOn(blocked.blockedAt.date))
                    .font(.caption).foregroundStyle(Brand.inkMuted)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            UnblockButton(model: model, user: blocked.user)
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
