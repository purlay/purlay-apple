#if os(macOS)
import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI

extension EnvironmentValues {
    /// The most lines a message box grows to, set by the view it sits in from the height it has (`ComposerRows`).
    @Entry var composerRowLimit: CGFloat = ComposerRows.most
}

/// How tall a message box may grow: a quarter of the height of the view it sits in, two lines at the least and twelve at the
/// most, so a long message in a short window scrolls in its box and leaves the conversation in view.
enum ComposerRows {
    static let most: CGFloat = 12
    static let least: CGFloat = 2

    static func limit(forHeight height: CGFloat) -> CGFloat {
        guard height > 0 else { return most }
        return min(most, max(least, (height / 4 / Typography.body.lineHeightPoints).rounded(.down)))
    }
}

/// Where a message is written: a row for every construct the renderer draws, the box, and under it what is left before the limit and
/// Send (`UX.md` §5). What is half written is kept for the channel, so a switch, a quit or a crash does not lose it.
struct ComposerView: View {
    let model: AppModel
    let channel: Uuid
    /// The root this answers, or nil for the channel's own box: a reply keeps its draft apart from the channel's.
    var parent: Uuid?
    let placeholder: String
    /// In the thread panel: a little shorter, and the hint line left out.
    var compact = false
    @State private var state = ComposerState()
    /// The draft is read once the box appears, not while it is made: a read in `init` is a read in the parent's body, and the
    /// feed above would be drawn again at every save of the draft.
    @State private var draftLoaded = false
    @AppStorage("composer.hints") private var showHints = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.composerRowLimit) private var rowLimit
    @State private var previewing = false
    @State private var scheduling = false
    @State private var saving: Task<Void, Never>?

    init(model: AppModel, channel: Uuid, parent: Uuid? = nil, placeholder: String, compact: Bool = false) {
        self.model = model
        self.channel = channel
        self.parent = parent
        self.placeholder = placeholder
        self.compact = compact
    }

    /// Only the channel's own box answers a call for the keyboard: a reply box and an edit box are taken by being pressed.
    private var answersFocusRequests: Bool { parent == nil && !compact }

    private var canSend: Bool { model.canSend(text: state.text, channel: channel, parent: parent) }
    @State private var dropping = false
    private var over: Bool { ComposerText.unitsOver(state.text) > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space2) {
            if !state.commands.isEmpty { CommandList(state: state) }
            if !state.suggestions.isEmpty { SuggestionList(state: state) }
            if state.suggestions.isEmpty && !state.emoji.isEmpty { EmojiSuggestionList(state: state) }
            if let notice = state.notice { InlineInformation(text: notice) { state.notice = nil } }
            TypingLine(model: model, channel: channel)
            UploadChips(model: model, channel: channel, parent: parent)
            if model.isWaiting(channel: channel, parent: parent) {
                Label("Goes when the files are up", systemImage: "clock")
                    .typeStyle(Typography.caption)
                    .foregroundStyle(Brand.inkMuted)
            }
            card
            if !compact && showHints { hints }
        }
        .onChange(of: model.composerFocus) { _, request in
            if answersFocusRequests { state.focusAndType?(request.typeAhead) }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.top, Spacing.space2)
        .padding(.bottom, Spacing.space3)
        .frame(maxWidth: compact ? .infinity : Size.sizeFeedMax)
        .frame(maxWidth: .infinity)
        .dropDestination(for: URL.self) { urls, _ in
            Task { add(await PickedFiles.read(urls.filter(\.isFileURL))) }
            return !urls.isEmpty
        } isTargeted: {
            dropping = $0
        }
        .sheet(isPresented: $scheduling) {
            ScheduleMessageSheet(model: model, channel: channel, parent: parent, text: state.text) {
                saving?.cancel()
                state.replaceAll?("")
                state.text = ""
            }
        }
        .onAppear {
            if !draftLoaded {
                draftLoaded = true
                state.text = model.draft(for: channel, parent: parent)
            }
            state.togglePreview = { previewing.toggle() }
            // Words a waiting send gave back while no box was showing come first, ahead of what was written since. Asked here, not
            // while the view is made: a view that writes to what it watches is drawn again, and again.
            if let words = model.takeHandedBack(channel: channel, parent: parent) {
                let merged = state.text.isEmpty ? words : words + "\n\n" + state.text
                state.replaceText(merged)
            }
        }
        .onChange(of: state.text) { _, text in remember(text) }
        .onChange(of: model.handedBackCount) {
            guard let words = model.takeHandedBack(channel: channel, parent: parent) else { return }
            state.replaceText(state.text.isEmpty ? words : words + "\n\n" + state.text)
        }
        .onDisappear {
            saving?.cancel()
            model.setDraft(state.text, for: channel, parent: parent)
        }
    }

    /// The box: what is written (or its preview), then a row of what can be done to it and Send. Opaque, so the feed that
    /// scrolls under it is softened by the scroll edge and never read through it; its edge is the accent while it has the keyboard.
    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            FormatRow(state: state, previewing: $previewing)
                .padding(.horizontal, Spacing.space2)
                .padding(.top, Spacing.space1 + Stroke.strokeFocus)
                .padding(.bottom, Spacing.space1)
            Rectangle()
                .fill(Brand.borderSubtle)
                .frame(height: Stroke.strokeHairline)
            if previewing {
                HStack {
                    Label("Preview", systemImage: "eye")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Brand.inkMuted)
                    Spacer()
                    Button("Back to Editing") { previewing = false }
                        .buttonStyle(.link)
                        .keyboardShortcut("p", modifiers: [.command, .shift])
                }
                .padding(.horizontal, Spacing.space3)
                .padding(.top, Spacing.space2)
                .padding(.bottom, Spacing.space1)
                ScrollView(.vertical) {
                    Group {
                        if state.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(placeholder)
                                .typeStyle(Typography.body)
                                .foregroundStyle(Brand.inkSubtle)
                        } else {
                            MessageBody(text: state.text)
                        }
                    }
                    .padding(.horizontal, Spacing.space3)
                    .padding(.vertical, Spacing.space2)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollIndicators(.automatic)
                .frame(
                    maxWidth: .infinity,
                    minHeight: Typography.body.lineHeightPoints * 2,
                    maxHeight: Typography.body.lineHeightPoints * rowLimit,
                    alignment: .topLeading
                )
            } else {
                ComposerTextView(
                    state: state, placeholder: placeholder, candidates: { model.mentionCandidates }, onSend: send,
                    onPeopleMissing: { Task { await model.refreshPeople() } },
                    onCancel: { model.dismissTopmost() },
                    takesFocus: true,
                    onEdit: { text in model.noteTyping(text, in: channel, parent: parent) },
                    onEditLast: parent == nil ? { _ = model.editLastMessage() } : nil, onFiles: { files in add(files) },
                    minRows: compact ? 2 : 3,
                    maxRows: rowLimit
                )
                .padding(.horizontal, Spacing.space2)
                .padding(.top, Spacing.space1)
            }
            actions
        }
        // Floating glass composer dock with tonal elevation and focus ring.
        .modifier(
            ControlSurface(
                radius: Radius.radiusOverlay,
                borderColor: dropping ? Brand.accent : (state.isFocused ? Brand.composerFocus : Brand.composerRest),
                borderWidth: dropping ? Stroke.strokeFocus : Stroke.strokeHairline
            )
        )
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: state.isFocused)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: dropping)
    }

    private var actions: some View {
        HStack(spacing: Spacing.space1) {
            Button(action: attach) {
                Image(systemName: "plus")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Attach files")
            .accessibilityLabel("Attach files")
            Button {
                state.insertMarkdown?(.mention)
            } label: {
                Image(systemName: "at")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Mention someone")
            .accessibilityLabel("Mention someone")
            .disabled(previewing)
            Button {
                state.showEmoji?()
            } label: {
                Image(systemName: "face.smiling")
            }
            .purlayActionButton(.ghost, compact: true, shape: .circle)
            .help("Emoji and Symbols").accessibilityLabel("Emoji and Symbols")
            .disabled(previewing)
            Spacer(minLength: Spacing.space2)
            if let left = ComposerText.unitsLeft(state.text) {
                Text(left, format: .number)
                    .typeStyle(Typography.caption)
                    .monospacedDigit()
                    .foregroundStyle(left < 0 ? AnyShapeStyle(Colors.dangerText.style) : AnyShapeStyle(Brand.inkSubtle))
                    .accessibilityLabel(
                        left < 0 ? Text("\(-left) characters over the limit") : Text("\(left) characters left"))
            }
            if model.supportsScheduling {
                Button {
                    scheduling = true
                } label: {
                    Image(systemName: "clock")
                }
                .purlayActionButton(.ghost, compact: true, shape: .circle)
                .help("Schedule message…").accessibilityLabel("Schedule message")
                .disabled(!model.canSchedule(text: state.text, channel: channel, parent: parent) || state.isRewriting)
            }
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 13, weight: .bold))
            }
            .purlayActionButton(.primary, compact: false, shape: .circle)
            .disabled(!canSend || over || state.isRewriting)
            .accessibilityLabel(Text(SharedWords.send))
            .help("Send  ↩")
        }
        .padding(.horizontal, Spacing.space2)
        .padding(.bottom, Spacing.space2)
    }

    private var hints: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space2) {
                if !state.text.isEmpty {
                    Label(
                        model.draft(for: channel, parent: parent) == state.text
                            ? "Draft saved on this Mac" : "Saving draft…", systemImage: "checkmark")
                    Spacer(minLength: Spacing.space3)
                }
                HStack(spacing: Spacing.space1) {
                    KeycapPill("↩")
                    Text(SharedWords.send)
                }
                Text("·")
                HStack(spacing: Spacing.space1) {
                    KeycapPill("⇧↩")
                    Text("New line")
                }
            }
            HStack(spacing: Spacing.space1_5) {
                HStack(spacing: Spacing.space1) {
                    KeycapPill("↩")
                    Text(SharedWords.send)
                }
                Text("·")
                HStack(spacing: Spacing.space1) {
                    KeycapPill("⇧↩")
                    Text("New line")
                }
            }
        }
        .typeStyle(Typography.caption)
        .foregroundStyle(Brand.inkMuted)
        .padding(.horizontal, Spacing.space2)
        .accessibilityHidden(true)
    }

    /// Writes the draft a moment after the last key, not at every one.
    private func remember(_ text: String) {
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { model.setDraft(text, for: channel, parent: parent) }
        }
    }

    private func attach() { Task { add(await PickedFiles.choose()) } }

    private func add(_ batch: PickedFiles.Batch) {
        if !batch.unreadable.isEmpty { model.filesNotRead(batch.unreadable) }
        guard !batch.files.isEmpty else { return }
        Task { await model.attach(batch.files, channel: channel, parent: parent) }
    }

    private func send() {
        // A rewrite in progress is not the message yet: Return belongs to Writing Tools until it ends.
        guard !state.isRewriting else { return }
        if let line = SlashCommand.parse(state.text) {
            Task { await run(line) }
            return
        }
        if let name = ComposerText.broadcastMention(state.text) {
            state.notice =
                "\(name) would reach everybody, and Purlay does not send to everybody. Mention people by name."
            return
        }
        submit(state.text)
    }

    private func submit(_ words: String) {
        guard parent == nil ? model.send(words) : model.sendReply(words) else { return }
        saving?.cancel()
        state.notice = nil
        state.replaceText("")
    }

    /// A command is run through what the app already does for it; only `/me`, `/shrug` and `//` words are sent.
    private func run(_ line: SlashCommand.Line) async {
        switch await model.runSlash(line) {
        case .send(let words):
            submit(words)
        case .done(let done):
            saving?.cancel()
            state.replaceText("")
            state.notice = SlashWords.done(done)
        case .refused(let refusal):
            state.notice = SlashWords.refused(refusal)
        }
    }
}

private struct ComposerToggleButton: View {
    let systemImage: String
    let isActive: Bool
    let helpText: LocalizedStringKey
    let accessibilityText: LocalizedStringKey
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.callout.weight(.medium))
                .foregroundStyle(isActive ? Brand.accentText : (hovering ? Brand.ink : Brand.inkMuted))
                .frame(minWidth: Size.sizeControlS, minHeight: Size.sizeControlS)
                .background(
                    isActive ? Brand.navSelected : (hovering ? Brand.navHover : .clear),
                    in: .circle
                )
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hovering)
        .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: isActive)
        .help(helpText)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

private struct FormatRow: View {
    let state: ComposerState
    @Binding var previewing: Bool

    var body: some View {
        HStack(spacing: Spacing.space1) {
            // Every button where they fit; in a narrow box (the thread panel) the inline ones stay and the blocks go in a menu;
            // narrower still (an inspector the split view squeezed, or larger text) all of them go in one menu, so no button is
            // ever cut in half under Preview.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.space0_5) {
                    inline
                    Divider().frame(height: Size.sizeIconMd).padding(.horizontal, Spacing.space1)
                    blocks
                }
                HStack(spacing: Spacing.space0_5) {
                    inline
                    formatMenu("ellipsis", "More formatting") { blockItems }
                }
                formatMenu("textformat", "Formatting") {
                    menuItem("Bold  ⌘B", .bold)
                    menuItem("Italic  ⌘I", .italic)
                    menuItem("Strikethrough  ⇧⌘X", .strike)
                    menuItem("Code  ⌘E", .inlineCode)
                    menuItem("Link  ⇧⌘U", .link)
                    Divider()
                    blockItems
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ComposerToggleButton(
                systemImage: "eye",
                isActive: previewing,
                helpText: "Preview  ⇧⌘P",
                accessibilityText: "Preview"
            ) {
                previewing.toggle()
            }
        }
    }

    @ViewBuilder private var inline: some View {
        button("bold", "Bold  ⌘B", .bold)
        button("italic", "Italic  ⌘I", .italic)
        button("strikethrough", "Strikethrough  ⇧⌘X", .strike)
        button("chevron.left.forwardslash.chevron.right", "Code  ⌘E", .inlineCode)
        button("link", "Link  ⇧⌘U", .link)
    }

    @ViewBuilder private var blocks: some View {
        button("list.bullet", "Bulleted list  ⇧⌘8", .bullets)
        button("list.number", "Numbered list  ⇧⌘7", .numbers)
        button("text.quote", "Quote  ⇧⌘9", .quote)
        button("curlybraces", "Code block", .code)
    }

    @ViewBuilder private var blockItems: some View {
        menuItem("Bulleted list  ⇧⌘8", .bullets)
        menuItem("Numbered list  ⇧⌘7", .numbers)
        menuItem("Quote  ⇧⌘9", .quote)
        menuItem("Code block", .code)
    }

    private func formatMenu(
        _ symbol: String, _ title: LocalizedStringKey, @ViewBuilder items: () -> some View
    ) -> some View {
        Menu {
            items()
        } label: {
            Image(systemName: symbol)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .purlayActionButton(.ghost, compact: true, shape: .circle)
        .help(title)
        .accessibilityLabel(title)
        .disabled(previewing)
    }

    private func menuItem(_ title: LocalizedStringKey, _ kind: MarkdownKind) -> some View {
        Button(title) { state.insertMarkdown?(kind) }
    }

    private func button(_ symbol: String, _ help: LocalizedStringKey, _ kind: MarkdownKind) -> some View {
        Button {
            state.insertMarkdown?(kind)
        } label: {
            Image(systemName: symbol)
        }
        .purlayActionButton(.ghost, compact: true, shape: .circle)
        .help(help)
        .accessibilityLabel(help)
        .disabled(previewing)
    }
}

/// Who a mention written here would reach, found by name or handle without case or accents. Enter or Tab writes `@handle`.
private struct SuggestionList: View {
    let state: ComposerState
    @State private var hoveredIndex: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space0_5) {
            ForEach(Array(state.suggestions.enumerated()), id: \.element.id) { index, person in
                let selected = index == state.highlighted
                let hovered = hoveredIndex == index
                Button {
                    state.choose?(person)
                } label: {
                    HStack(spacing: Spacing.space2) {
                        Avatar(user: person, size: Size.sizeAvatarSm)
                        Text(person.displayName).foregroundStyle(Brand.ink).lineLimit(1)
                        Text("@\(person.username)").foregroundStyle(Brand.inkMuted).lineLimit(1)
                        Spacer()
                    }
                    .typeStyle(Typography.body)
                    .padding(.horizontal, Spacing.space2)
                    .padding(.vertical, Spacing.space1)
                    .contentShape(.rect)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: Radius.radiusMd).fill(Brand.navSelected)
                        } else if hovered {
                            RoundedRectangle(cornerRadius: Radius.radiusMd).fill(Brand.navHover)
                        }
                    }
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    hoveredIndex = isHovered ? index : (hoveredIndex == index ? nil : hoveredIndex)
                }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hoveredIndex)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(Spacing.space1)
        .modifier(ControlSurface(radius: Radius.radiusXl))
    }
}

/// The emoji a `:name` could be: Enter or Tab writes the one highlighted, as the list of people does.
private struct EmojiSuggestionList: View {
    let state: ComposerState
    @State private var hoveredIndex: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.space0_5) {
            ForEach(Array(state.emoji.enumerated()), id: \.element.id) { index, emoji in
                let selected = index == state.highlighted
                let hovered = hoveredIndex == index
                Button {
                    state.chooseEmoji?(emoji)
                } label: {
                    HStack(spacing: Spacing.space2) {
                        Text(emoji.symbol).frame(width: Size.sizeAvatarSm)
                        Text(emoji.name).foregroundStyle(Brand.ink).lineLimit(1)
                        Spacer()
                    }
                    .typeStyle(Typography.body)
                    .padding(.horizontal, Spacing.space2)
                    .padding(.vertical, Spacing.space1)
                    .contentShape(.rect)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: Radius.radiusMd).fill(Brand.navSelected)
                        } else if hovered {
                            RoundedRectangle(cornerRadius: Radius.radiusMd).fill(Brand.navHover)
                        }
                    }
                }
                .buttonStyle(.plain)
                .onHover { isHovered in
                    hoveredIndex = isHovered ? index : (hoveredIndex == index ? nil : hoveredIndex)
                }
                .animation(Motion.snappy.animation(reduceMotion: reduceMotion), value: hoveredIndex)
                .accessibilityLabel(Text("\(emoji.symbol) \(emoji.name)"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(Spacing.space1)
        .modifier(ControlSurface(radius: Radius.radiusXl))
    }
}

struct InlineInformation: View {
    let text: LocalizedStringKey
    let dismiss: (() -> Void)?

    var body: some View {
        HStack {
            Image(systemName: "info.circle").accessibilityHidden(true)
            Text(text).foregroundStyle(Brand.ink).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if let dismiss {
                Button(action: dismiss) {
                    Label {
                        Text(EngineWords.dismiss)
                    } icon: {
                        Image(systemName: "xmark")
                    }
                }
                .labelStyle(.iconOnly)
                .purlayActionButton(.ghost, compact: true, shape: .circle)
            }
        }
        .font(.callout)
        .foregroundStyle(Brand.inkMuted)
        .padding(Spacing.space2)
        .background(Brand.surface200.opacity(0.75), in: .rect(cornerRadius: Radius.radiusMd))
    }
}
#endif
