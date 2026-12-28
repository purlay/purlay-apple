import PurlayContract
import PurlayDesign
import PurlayKit
import PurlayTokens
import PurlayWords
import SwiftUI
import UniformTypeIdentifiers

#if os(iOS) && canImport(PhotosUI)
import PhotosUI
#endif

struct ChannelComposer: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let scope: ChatScope
    let channelID: Uuid
    var parentID: Uuid?
    let words: ChatStrings
    let sent: () -> Void

    @State private var text = ""
    @FocusState private var focused: Bool
    @State private var sendPulse = false
    @State private var suggestionPickPulse = false
    @State private var slashFeedback: LocalizedStringResource?
    @State private var showingFileImporter = false
    @State private var showingScheduleSheet = false
    @State private var loadedMentionPeople = false
    #if os(iOS) && canImport(PhotosUI)
    @State private var showingPhotoPicker = false
    @State private var pickedItems: [PhotosPickerItem] = []
    #endif

    private var model: AppModel { scope.model }
    private var uploads: [Upload] { model.uploads(channel: channelID, parent: parentID) }
    private var canPost: Bool {
        if parentID != nil {
            return scope.channel(channelID) != nil && blockedPeer == nil
        }
        return scope.canPost(in: channelID)
    }

    /// The other person of this conversation of two, while the person blocks them.
    private var blockedPeer: User? { model.blockedPeer(in: channelID) }

    private var caret: Int { text.utf16.count }

    private var activeMention: (query: MentionQuery, suggestions: [User])? {
        guard let meID = model.me?.user.id,
            let query = MentionSuggest.query(text, caret: caret)
        else { return nil }
        let offerable = MentionSuggest.offerable(model.mentionCandidates, selfID: meID)
        let suggestions = MentionSuggest.suggest(offerable, query.query)
        return suggestions.isEmpty ? nil : (query, suggestions)
    }

    private var activeEmoji: (query: EmojiShortcode.Query, matches: [ReactionEmoji])? {
        guard let query = EmojiShortcode.query(text, caret: caret) else { return nil }
        let matches = EmojiShortcode.matches(query)
        return matches.isEmpty ? nil : (query, matches)
    }

    private var activeSlash: [SlashCommand] {
        guard parentID == nil, let query = SlashCommand.query(text, caret: caret) else { return [] }
        return SlashCommand.matching(query)
    }

    private var suggestionKey: String {
        if let activeMention {
            return "mention:\(activeMention.suggestions.map(\.id.value).joined(separator: ","))"
        }
        if let activeEmoji {
            return "emoji:\(activeEmoji.matches.map(\.id).joined(separator: ","))"
        }
        if !activeSlash.isEmpty {
            return "slash:\(activeSlash.map(\.rawValue).joined(separator: ","))"
        }
        return ""
    }

    private var barTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }

    var body: some View {
        let isCompactLayout = horizontalSizeClass == .compact
        return VStack(alignment: .leading, spacing: Spacing.space1) {
            if canPost {
                suggestionStrip
                    .transition(barTransition)

                if !uploads.isEmpty {
                    uploadStrip
                        .transition(barTransition)
                }

                if let slashFeedback {
                    Text(slashFeedback)
                        .font(.footnote)
                        .foregroundStyle(Brand.dangerText)
                        .padding(.horizontal, Spacing.space2)
                }

                PurlayGlassGroup(spacing: isCompactLayout ? Spacing.space1_5 : Spacing.space2) {
                    HStack(alignment: .bottom, spacing: isCompactLayout ? Spacing.space1_5 : Spacing.space2) {
                        attachmentMenu

                        TextField(text: $text, axis: .vertical) {
                            Text(parentID == nil ? words.writeMessage : words.writeReply)
                        }
                        .focused($focused)
                        .foregroundStyle(Brand.ink)
                        .lineLimit(1...5)
                        .padding(.horizontal, Spacing.space4)
                        .padding(.vertical, Spacing.space2)
                        .frame(minHeight: Size.sizeTouch)
                        .purlaySurface(.floatingControl, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(
                                    contrast == .increased ? Brand.borderStrong : Brand.composerRest,
                                    lineWidth: Stroke.strokeHairline
                                )
                                .allowsHitTesting(false)
                        }
                        .accessibilityIdentifier(parentID == nil ? "chat.composer" : "chat.thread.composer")

                        sendButton
                    }
                }

                if tooLong {
                    Text(words.messageTooLong)
                        .font(.footnote)
                        .foregroundStyle(Brand.dangerText)
                        .padding(.horizontal, Spacing.space2)
                }
            } else if let blockedPeer {
                blockedBar(blockedPeer)
            } else {
                Text(words.channelReadOnly)
                    .font(.footnote)
                    .foregroundStyle(Brand.ink)
                    .padding(.horizontal, Spacing.space4)
                    .padding(.vertical, Spacing.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .purlaySurface(.floatingControl, in: Capsule())
            }
        }
        .padding(.horizontal, isCompactLayout ? Spacing.space3 : Spacing.space4)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: ChatLayout.readableWidth)
        .frame(maxWidth: .infinity)
        .purlayAnimation(.snappy, value: suggestionKey)
        .purlayAnimation(.snappy, value: uploads.map(\.id))
        .purlayAnimation(.snappy, value: slashFeedback != nil)
        .sensoryFeedback(.selection, trigger: suggestionPickPulse)
        .onAppear {
            text = model.draft(for: channelID, parent: parentID)
            takeHandedBack()
        }
        .onChange(of: text) { _, next in
            slashFeedback = nil
            model.setDraft(next, for: channelID, parent: parentID)
            model.noteTyping(next, in: channelID, parent: parentID)
            if !loadedMentionPeople && next.contains("@") && model.workspacePeople.isEmpty {
                loadedMentionPeople = true
                Task { _ = await model.refreshPeople() }
            }
        }
        .onChange(of: model.handedBackCount) { _, _ in
            if takeHandedBack() { focused = true }
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            handleImportedFiles(result)
        }
        .sheet(isPresented: $showingScheduleSheet) {
            ScheduleMessageSheet(
                model: model,
                channel: channelID,
                parent: parentID,
                text: content,
                words: words
            ) {
                text = ""
                sendPulse.toggle()
            }
        }
    }

    /// Where the message box would be in a conversation closed by the person's own block: that it is, and the way to open it.
    private func blockedBar(_ user: User) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.space3) {
                blockedWords.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                UnblockButton(model: model, user: user)
            }
            VStack(alignment: .leading, spacing: 0) {
                blockedWords
                UnblockButton(model: model, user: user)
            }
        }
        .padding(.horizontal, Spacing.space4)
        .padding(.vertical, Spacing.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .purlaySurface(.floatingControl, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.composer.blocked")
    }

    private var blockedWords: some View {
        Text(SharedWords.blockedConversation)
            .font(.footnote)
            .foregroundStyle(Brand.ink)
    }

    /// Words given back to be changed go above what has been written since, so neither is lost.
    @discardableResult
    private func takeHandedBack() -> Bool {
        guard let handed = model.takeHandedBack(channel: channelID, parent: parentID) else { return false }
        text = text.isEmpty || text == handed ? handed : "\(handed)\n\n\(text)"
        model.setDraft(text, for: channelID, parent: parentID)
        return true
    }

    @ViewBuilder
    private var suggestionStrip: some View {
        if let activeMention {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.space2) {
                    ForEach(activeMention.suggestions, id: \.id) { person in
                        Button {
                            let edited = MentionSuggest.insert(
                                text, activeMention.query, username: person.username)
                            text = edited.text
                            suggestionPickPulse.toggle()
                        } label: {
                            HStack(spacing: Spacing.space2) {
                                AvatarView(
                                    name: person.displayName,
                                    seed: person.id.value,
                                    size: 22,
                                    presence: model.chat.presence[person.id],
                                    ringBackground: Brand.surface200)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(verbatim: person.displayName)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Brand.ink)
                                    Text(verbatim: "@\(person.username)")
                                        .font(.caption2)
                                        .foregroundStyle(Brand.subtleInk(contrast))
                                }
                            }
                            .padding(.horizontal, Spacing.space2_5)
                            .padding(.vertical, 6)
                            .background(Brand.surface200, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                            }
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .purlayPointerHover()
                    }
                }
            }
        } else if let activeEmoji {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.space2) {
                    ForEach(activeEmoji.matches) { entry in
                        Button {
                            let updated = EmojiShortcode.insert(
                                entry.symbol,
                                for: activeEmoji.query,
                                in: text,
                                caret: caret,
                                trailingSpace: true
                            )
                            text = updated.text
                            suggestionPickPulse.toggle()
                        } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: entry.symbol)
                                Text(verbatim: entry.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Brand.ink)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, Spacing.space2_5)
                            .padding(.vertical, 6)
                            .background(Brand.surface200, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                            }
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .purlayPointerHover()
                    }
                }
            }
        } else if !activeSlash.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.space2) {
                    ForEach(activeSlash, id: \.self) { command in
                        Button {
                            text = "/\(command.rawValue) "
                            suggestionPickPulse.toggle()
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: "/\(command.rawValue)")
                                    .font(.caption.weight(.semibold).monospaced())
                                    .foregroundStyle(Brand.accentText)
                                Text(slashDescription(for: command))
                                    .font(.caption2)
                                    .foregroundStyle(Brand.subtleInk(contrast))
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, Spacing.space3)
                            .padding(.vertical, 6)
                            .background(Brand.surface200, in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
                            }
                            .frame(minHeight: Size.sizeTouch)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .purlayPointerHover()
                    }
                }
            }
        }
    }

    private var attachmentMenu: some View {
        Menu {
            #if os(iOS) && canImport(PhotosUI)
            Button {
                showingPhotoPicker = true
            } label: {
                Label {
                    Text(words.attachPhoto)
                } icon: {
                    Image(systemName: "photo.on.rectangle")
                }
            }
            #endif
            Button {
                showingFileImporter = true
            } label: {
                Label {
                    Text(words.attachFile)
                } icon: {
                    Image(systemName: "doc")
                }
            }
        } label: {
            Label {
                Text(words.attachPhoto)
            } icon: {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
            }
            .labelStyle(.iconOnly)
            .frame(width: Size.sizeTouch, height: Size.sizeTouch)
            .foregroundStyle(Brand.ink)
            .purlayInteractiveSurface(.floatingControl, in: Circle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        #if os(iOS) && canImport(PhotosUI)
        .photosPicker(
            isPresented: $showingPhotoPicker,
            selection: $pickedItems,
            maxSelectionCount: ContractConstants.attachmentsPerMessageMax,
            matching: .images
        )
        .onChange(of: pickedItems) { _, items in
            guard !items.isEmpty else { return }
            let chosen = items
            pickedItems = []
            Task { await attachPhotos(chosen) }
        }
        #endif
    }

    private var sendButton: some View {
        Button(action: send) {
            Label {
                Text(parentID == nil ? words.sendMessage : words.sendReply)
            } icon: {
                Image(systemName: "arrow.up")
                    .font(.body.weight(.semibold))
            }
            .labelStyle(.iconOnly)
            .frame(width: Size.sizeTouch, height: Size.sizeTouch)
            .foregroundStyle(canSend ? Brand.onAccent : Brand.inkMuted)
            .purlayComposerSendChrome(active: canSend)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .purlayPointerHover()
        .disabled(!canSend)
        .accessibilityIdentifier(parentID == nil ? "chat.send" : "chat.thread.send")
        .contextMenu {
            if model.supportsScheduling && model.canSchedule(text: content, channel: channelID, parent: parentID) {
                Button {
                    showingScheduleSheet = true
                } label: {
                    Label {
                        Text(words.sendLater)
                    } icon: {
                        Image(systemName: "clock")
                    }
                }
            }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .light), trigger: sendPulse)
        #else
        .sensoryFeedback(.selection, trigger: sendPulse)
        #endif
    }

    private var uploadStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.space2) {
                ForEach(uploads) { upload in
                    uploadChip(upload)
                }
            }
        }
        .padding(.bottom, 2)
    }

    private func uploadChip(_ upload: Upload) -> some View {
        HStack(spacing: Spacing.space2) {
            switch upload.state {
            case .uploading:
                ProgressView()
                    .controlSize(.small)
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Brand.successText)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(Brand.dangerText)
            }

            Text(verbatim: upload.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(Brand.ink)
                .lineLimit(1)
                .frame(maxWidth: 140)

            if case .failed(let failure) = upload.state, failure.canRetry {
                Button {
                    Task { await model.retryUpload(upload.id, channel: channelID, parent: parentID) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Brand.accentText)
                        .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .purlayPointerHover()
                .accessibilityLabel(Text(words.retryUpload))
            }

            Button {
                Task { await model.removeUpload(upload.id, channel: channelID, parent: parentID) }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(Brand.subtleInk(contrast))
                    .frame(minWidth: Size.sizeTouch, minHeight: Size.sizeTouch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .purlayPointerHover()
            .accessibilityLabel(Text(words.removeAttachment))
        }
        .padding(.leading, Spacing.space3)
        .padding(.trailing, Spacing.space1)
        .background(
            upload.hasFailed ? Brand.dangerSubtle : Brand.surface050,
            in: Capsule()
        )
        .overlay {
            Capsule().strokeBorder(Brand.hairline(contrast), lineWidth: Stroke.strokeHairline)
        }
    }

    private func slashDescription(for command: SlashCommand) -> LocalizedStringResource {
        switch command {
        case .me: words.slashMeDesc
        case .shrug: words.slashShrugDesc
        case .mute: words.slashMuteDesc
        case .unmute: words.slashUnmuteDesc
        case .star: words.slashStarDesc
        case .unstar: words.slashUnstarDesc
        case .invite: words.slashInviteDesc
        case .leave: words.slashLeaveDesc
        case .deepwork: words.slashDeepWorkDesc
        case .search: words.slashSearchDesc
        }
    }

    private func handleImportedFiles(_ result: Result<[URL], any Error>) {
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        var files: [PickedFile] = []
        var unreadNames: [String] = []
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            if let data = try? Data(contentsOf: url) {
                files.append(PickedFile(name: url.lastPathComponent, data: data))
            } else {
                unreadNames.append(url.lastPathComponent)
            }
        }
        if !unreadNames.isEmpty {
            model.filesNotRead(unreadNames)
        }
        guard !files.isEmpty else { return }
        Task { await model.attach(files, channel: channelID, parent: parentID) }
    }

    #if os(iOS) && canImport(PhotosUI)
    private func attachPhotos(_ items: [PhotosPickerItem]) async {
        var files: [PickedFile] = []
        for (index, item) in items.enumerated() {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
            files.append(PickedFile(name: "photo-\(index + 1).\(ext)", data: data))
        }
        guard !files.isEmpty else { return }
        await model.attach(files, channel: channelID, parent: parentID)
    }
    #endif

    private var content: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var tooLong: Bool { content.count > ContractConstants.messageContentMax }

    private var canSend: Bool {
        canPost && !tooLong && model.canSend(text: content, channel: channelID, parent: parentID)
    }

    private func send() {
        guard canSend else { return }
        if parentID == nil, let slash = SlashCommand.parse(content) {
            Task { await executeSlash(slash) }
            return
        }
        let ok =
            if parentID != nil {
                model.sendReply(text)
            } else {
                model.send(text)
            }
        guard ok else { return }
        text = ""
        sendPulse.toggle()
        sent()
    }

    private func executeSlash(_ line: SlashCommand.Line) async {
        let outcome = await model.runSlash(line)
        switch outcome {
        case .send(let outgoing):
            if model.send(outgoing) {
                text = ""
                sendPulse.toggle()
                sent()
            }
        case .done:
            text = ""
            model.setDraft("", for: channelID, parent: parentID)
            sendPulse.toggle()
        case .refused(let refusal):
            switch refusal {
            case .unknown:
                slashFeedback = words.slashUnknown
            case .usage, .notMember, .nobody, .failed:
                slashFeedback = words.slashFailed
            }
        }
    }
}
