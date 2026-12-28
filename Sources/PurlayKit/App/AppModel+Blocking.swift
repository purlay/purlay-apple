import Foundation
import PurlayContract

/// Blocking a person (D-478): what they write is hidden from the person here and on the server, neither can write to the other in
/// a conversation of two, and nobody is told. It holds in every workspace of the server, so it is the account's, kept by the
/// model that owns the session.
extension AppModel {
    /// Whether the server can block at all; without it nothing of it is offered.
    public var supportsBlocking: Bool { serverInfo?.capabilities?.personBlocking == true }

    /// Whom the person blocks, latest first, as the server lists them.
    public var blockedPeople: [BlockedPerson] { (sessionOwner ?? self).storedBlocks }
    public var blockedPeopleStatus: SavedStatus { (sessionOwner ?? self).storedBlocksStatus }

    public func isBlocked(_ user: Uuid) -> Bool { blockedPeople.contains { $0.user.id == user } }

    /// A block, or its lifting, is on its way: the button that asked waits.
    public func isChangingBlock(_ user: Uuid) -> Bool { (sessionOwner ?? self).changingBlocks.contains(user) }

    /// Whether this is somebody the person can block: anybody but themselves.
    public func canBlock(_ user: User) -> Bool { supportsBlocking && me != nil && user.id != me?.user.id }

    /// Who wrote a message, when it is a person who can be blocked for it: not the person themselves, nor an integration, which
    /// writes under a name of its own.
    public func blockable(_ message: Message) -> User? {
        guard message.incomingWebhook == nil, message.githubEvent == nil, let sender = message.sender,
            canBlock(sender)
        else { return nil }
        return sender
    }

    /// The other person of a conversation of two, while the person blocks them: nothing can be written there, and the place of the
    /// message box says so. In a larger conversation they read each other's words, minus theirs.
    public func blockedPeer(in channel: Uuid) -> User? {
        guard supportsBlocking, let channel = chat.channels[channel], channel.type == .directMessage,
            channel.peers.count == 1,
            let peer = channel.peers.first, isBlocked(peer.id)
        else { return nil }
        return peer
    }

    /// Reads whom the person blocks: at the start, after the socket was away, and when another device changed it.
    @discardableResult
    public func loadBlockedPeople() async -> Bool {
        if let sessionOwner { return await sessionOwner.loadBlockedPeople() }
        guard supportsBlocking, let api else { return true }
        let context = contextGeneration
        blocksGeneration += 1
        let generation = blocksGeneration
        let first = storedBlocksStatus != .loaded
        if first { storedBlocksStatus = .loading }
        do {
            let list = try await api.getMyBlocks()
            // A change made while this was on its way knows better; it asks again itself.
            guard context == contextGeneration, generation == blocksGeneration else { return true }
            storedBlocks = list
            storedBlocksStatus = .loaded
            let now = Set(list.map(\.user.id))
            if let engine {
                for gone in engine.chat.blocked.subtracting(now) { engine.setBlocked(gone, false, announced: !first) }
                for new in now.subtracting(engine.chat.blocked) { engine.setBlocked(new, true, announced: !first) }
            }
            return true
        } catch {
            guard context == contextGeneration, generation == blocksGeneration else { return true }
            if first { storedBlocksStatus = .failed }
            return TransportError.isCancellation(error) || (error as? APIError)?.isMissingRoute == true
        }
    }

    /// Blocks a person. What they wrote leaves the screen once the server has taken it; a refusal is said and changes nothing.
    @discardableResult
    public func block(_ user: User) async -> Bool {
        if let sessionOwner { return await sessionOwner.block(user) }
        guard canBlock(user) else { return false }
        return await changeBlock(user, failure: .blockFailed) { api in
            let blocked = try await api.blockPerson(userId: user.id.value)
            return { model in
                model.storedBlocks.removeAll { $0.user.id == user.id }
                model.storedBlocks.insert(blocked, at: 0)
                model.engine?.setBlocked(user.id, true)
            }
        }
    }

    /// Lifts a block: what they wrote comes back, read again from the server.
    @discardableResult
    public func unblock(_ user: User) async -> Bool {
        if let sessionOwner { return await sessionOwner.unblock(user) }
        guard supportsBlocking else { return false }
        return await changeBlock(user, failure: .unblockFailed) { api in
            try await api.unblockPerson(userId: user.id.value)
            return { model in
                model.storedBlocks.removeAll { $0.user.id == user.id }
                model.engine?.setBlocked(user.id, false)
            }
        }
    }

    private func changeBlock(
        _ user: User, failure: Notice.Kind,
        _ write: (PurlayAPI) async throws -> (@MainActor (AppModel) -> Void)
    ) async -> Bool {
        guard let api, !changingBlocks.contains(user.id) else { return false }
        let context = contextGeneration
        changingBlocks.insert(user.id)
        defer { if context == contextGeneration { changingBlocks.remove(user.id) } }
        do {
            let apply = try await write(api)
            guard context == contextGeneration else { return false }
            blocksGeneration += 1
            apply(self)
            // A list that was on its way does not know this change: it is asked for again.
            if storedBlocksStatus != .loaded { reread(.blockList) { await $0.loadBlockedPeople() } }
            return true
        } catch {
            guard context == contextGeneration else { return false }
            say(failure)
            return false
        }
    }

    // MARK: What a block means for what is held

    /// The person blocked somebody, or no longer does, here or on another device. Their words leave every list at once; what is no
    /// longer hidden is the server's to say, so on a block lifted the lists are read again.
    func blockChanged(_ user: Uuid, on: Bool) {
        if on {
            let theirs = { (message: Message) in message.sender?.id == user }
            if let thread {
                for reply in thread.replies where theirs(reply) {
                    self.thread?.update(reply.id) { $0 = $0.fromBlockedPerson() }
                }
            }
            if let root = threadRootCopy, theirs(root) { threadRootCopy = root.fromBlockedPerson() }
            searchResults.removeAll(where: theirs)
            savedItems.removeAll { theirs($0.message) }
            unresolvedItems.removeAll(where: theirs)
            inboxNotes.removeAll { theirs($0.message) }
            rebuildInbox()
            if let target = reminderTarget, theirs(target) { reminderTarget = nil }
            if let target = deletionTarget, theirs(target) { deletionTarget = nil }
            if sessionOwner == nil {
                for channel in pins.keys { pins[channel]?.removeAll { theirs($0.message) } }
                storedReminders.removeAll { theirs($0.message) }
                syncReminderNotices()
            }
        } else {
            if sessionOwner == nil { storedBlocks.removeAll { $0.user.id == user } }
            Task { await self.rereadHeldMessages(of: user) }
            if let channel = selectedChannel { reread(.pins(channel: channel)) { await $0.reloadPins(channel) } }
            if thread != nil { Task { await self.reloadThread() } }
            if unresolvedOpen { Task { await self.loadUnresolved() } }
            if inboxOpen { Task { await self.setInboxFilter(self.inboxFilter) } }
            if searchStatus == .done { Task { await self.search(self.searchInput) } }
        }
        guard sessionOwner == nil, let workspace else { return }
        // What is saved and what is reminded of: marks with no words, which the server leaves out of a block's lists.
        reread(.saved(workspace: workspace.id)) { await $0.reloadSaved() }
        if !on { reread(.reminders(workspace: workspace.id)) { await $0.loadReminders() } }
    }

    /// How many pages of the open channel are read again for words that come back, before it is read afresh instead.
    private static let heldPagesMax = 20

    /// Reads again what the open channel holds of a person no longer blocked, in place, so the reader is not moved. A channel that
    /// is not open is read when it is opened.
    func rereadHeldMessages(of user: Uuid) async {
        guard chatAvailable, let api, let engine, let channel = selectedChannel, let window = chat.windows[channel],
            let oldest = window.messages.first(where: { $0.sender?.id == user && $0.isFromBlockedPerson })?.id,
            let newest = window.messages.last?.id
        else { return }
        let context = contextGeneration
        let size = ContractConstants.pageLimit.max
        do {
            // The page before a message leaves that message out, and a window short of the present ends at one.
            if !window.reachesNewest, let previous = window.messages.dropLast().last?.id {
                let last = try await api.listMessages(
                    channelId: channel.value, query: PageQuery(after: previous, limit: 1))
                guard context == contextGeneration else { return }
                engine.replaceHeld(last.data, in: channel)
            }
            var before: Uuid? = window.reachesNewest ? nil : newest
            for _ in 0..<Self.heldPagesMax {
                let page = try await api.listMessages(
                    channelId: channel.value, query: PageQuery(before: before, limit: size))
                guard context == contextGeneration else { return }
                engine.replaceHeld(page.data, in: channel)
                guard let next = page.nextCursor, let reached = page.data.map(\.id).min(), reached > oldest else {
                    sync()
                    return
                }
                before = next
            }
            if selectedChannel == channel { await open(channel) }
        } catch {
            guard context == contextGeneration else { return }
            say(.loadFailed)
        }
    }
}
