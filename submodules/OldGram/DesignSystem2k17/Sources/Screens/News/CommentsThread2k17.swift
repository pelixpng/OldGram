import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import TextFormat
import LocalizedPeerData

// OldGram: the data of the 2к17 «Запись» screen (PostScreen2k17): a channel post's comments, live, grouped in the
// reference's two levels (NewsCommentsState2k17), and what can be done with them. A post's comments are its thread in
// the channel's discussion group, read as Telegram's own thread chat reads it:
// - The thread is resolved with the call the feed made (fetchChannelReplyThreadMessage), anchored at the newest comment
//   (the post's ReplyThreadMessageAttribute.maxMessageId), so that the newest comments, which the reference showed,
//   come in the same round trip as getDiscussionMessage.
// - The comments are a history view of the thread (`context.chatLocationInput(for: .replyThread)` with one context
//   holder for the screen's life, the `.thread` input Telegram's chat builds), the newest `count` of them, live: new
//   comments, edits, deletions, reactions and the account's pending ones. Its holes are filled by the thread's hole
//   tracker, which lives in the holder. «Показать ещё» grows the window; new comments grow it too, so that what was
//   loaded stays (a view anchored at the newest would drop its oldest). The comments shown never shrink to a part of
//   them while a window comes in or a hole under the newest is filled (pageUpdated): the screen keeps the reader's
//   place by its rows.
// - While the view is subscribed, a discussion group the account is not in is polled (Telegram's polledChannel), as
//   its thread chat would be: the view lives as long as this object, which the screen drops when it is popped.
// - A comment is sent as Telegram's chat sends one (enqueueMessages, a reply to the thread's root or to the comment
//   answered), with the author chosen («от своего имени», send-as), after the checks Telegram's input panel makes.
// - The newest comment on screen marks the thread read up to it (as the thread chat does); nothing else is marked read.
//
// Two levels, as the reference's comment threads (2019) had: a comment to the post starts a thread; every comment that
// answers a comment of it, at any depth, is listed under it, oldest first. A comment whose chain up to the post is
// broken (the comment it answers is older than the ones loaded, or deleted) is put under the topmost comment of its
// chain that is loaded; comments whose chains break at the same missing comment share a thread (the oldest of them is
// its first comment), as they would share the missing comment's thread.

/// The thread's sizes and times.
private enum CommentsThread2k17Limits {
    /// The comments read at first: enough for the threads of the newest ones to come with their answers.
    static let initialCount: Int = 50
    /// What «Показать ещё» adds.
    static let pageSize: Int = 50
    /// The most comments read; beyond them the thread is read in Telegram's own chat.
    static let maxCount: Int = 1000
    /// How long the thread's resolution may wait for the server before the screen offers a retry.
    static let resolveTimeout: Double = 10.0
    /// The longest message Telegram sends: a longer comment is sent in parts, as Telegram's chat sends it.
    static let maxTextLength: Int = 4096
}

/// What the history view of the thread shows, taken off the main queue.
private struct CommentsThread2k17Page {
    /// The window asked for.
    let count: Int
    /// The comments, oldest first: the view's messages but service messages and empty ones.
    let messages: [EngineMessage]
    /// The view's entries, service messages included (the window is full when they reach `count`).
    let entryCount: Int
    let isLoading: Bool
    /// A stored comment is older than the window.
    let hasEarlierEntries: Bool
    /// The thread's history older than the window is not stored yet.
    let holeEarlier: Bool
}

/// The discussion group's stored full info, the part the comments use.
private struct CommentsThread2k17GroupInfo: Equatable {
    /// The author the account last chose for the group (nil: the account).
    var sendAsPeerId: EnginePeer.Id?
    /// Slow mode: the account may write again at this time.
    var slowModeValidUntil: Int32?
    /// What a message of the account costs there, set for it alone (zero: nothing); nil: the group's price.
    var personalPaidStars: StarsAmount?
    /// Boosts let the account past the group's default restrictions.
    var canBypassRestrictions: Bool
    /// The reactions the group allows; nil while not known.
    var reactionSettings: PeerReactionSettings?
}

/// The few texts the data makes itself (the reasons the input bar gives in place of the field); the screen's own are
/// PostScreen2k17Strings.
private struct CommentsThread2k17Texts {
    let frozen: String
    let restricted: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.frozen = "Ваш аккаунт заморожен, комментировать нельзя."
            self.restricted = "Вы не можете комментировать эту запись."
        } else {
            self.frozen = "Your account is frozen, you can't comment."
            self.restricted = "You can't comment on this post."
        }
    }
}

/// Whether `message` makes (part of) a comment: neither a service message nor an empty one, and with an author.
private func commentsThread2k17IsComment(_ message: EngineMessage) -> Bool {
    if message.media.contains(where: { $0 is TelegramMediaAction }) {
        return false
    }
    if message.text.isEmpty && message.media.isEmpty {
        return false
    }
    return message.author != nil
}

/// `messages` (oldest first) in runs: an album's messages (the same grouping key, in a row) together, any other one
/// alone.
private func commentsThread2k17Groups(_ messages: [EngineMessage]) -> [[EngineMessage]] {
    var groups: [[EngineMessage]] = []
    for message in messages {
        if let groupingKey = message.groupingKey, let previous = groups.last?.last, previous.groupingKey == groupingKey {
            groups[groups.count - 1].append(message)
        } else {
            groups.append([message])
        }
    }
    return groups
}

/// The message `message` answers, if it answers anything.
private func commentsThread2k17ReplyAttribute(_ message: EngineMessage) -> ReplyMessageAttribute? {
    for attribute in message.attributes {
        if let attribute = attribute as? ReplyMessageAttribute {
            return attribute
        }
    }
    return nil
}

/// How a comment names the author of the comment it answers: a person's first name, a community's title.
private func commentsThread2k17ReplyName(_ peer: EnginePeer) -> String? {
    let name = peer.compactDisplayTitle
    return name.isEmpty ? nil : name
}

/// The post's message that carries its thread (ReplyThreadMessageAttribute): an album's one, else the newest.
private func commentsThread2k17HeadMessage(_ post: NewsFeedPost2k17) -> EngineMessage? {
    if let message = post.messages.first(where: { message in
        return message.attributes.contains(where: { $0 is ReplyThreadMessageAttribute })
    }) {
        return message
    }
    return post.messages.last
}

/// The thread's head attribute of the post, if stored: the comments' group, their count and the newest comment's id.
private func commentsThread2k17ReplyThreadAttribute(_ post: NewsFeedPost2k17) -> ReplyThreadMessageAttribute? {
    guard let message = commentsThread2k17HeadMessage(post) else {
        return nil
    }
    for attribute in message.attributes {
        if let attribute = attribute as? ReplyThreadMessageAttribute {
            return attribute
        }
    }
    return nil
}

/// `text` in parts Telegram sends (at most `limit` UTF-16 units each, cut between characters).
private func commentsThread2k17Parts(_ text: String, limit: Int) -> [String] {
    if text.utf16.count <= limit {
        return [text]
    }
    var parts: [String] = []
    var current = ""
    var currentLength = 0
    for character in text {
        let length = character.utf16.count
        if currentLength + length > limit && !current.isEmpty {
            parts.append(current)
            current = ""
            currentLength = 0
        }
        current.append(character)
        currentLength += length
    }
    if !current.isEmpty {
        parts.append(current)
    }
    return parts
}

/// The comments of `messages` (oldest first) as rows: an album is one row. `rootId` is the thread's root (the group's
/// copy of the post), which a comment to the post answers.
private func commentsThread2k17Comments(_ messages: [EngineMessage], rootId: EngineMessage.Id?, group: TelegramChannel?) -> [NewsComment2k17] {
    var messageById: [EngineMessage.Id: EngineMessage] = [:]
    for message in messages {
        messageById[message.id] = message
    }
    let canDeleteAny = group?.hasPermission(.deleteAllMessages) ?? false

    var comments: [NewsComment2k17] = []
    for rowMessages in commentsThread2k17Groups(messages) {
        let first = rowMessages[0]

        // The answered comment: none when it answers the post (the root), or a message outside the discussion.
        var replyTo: NewsCommentReply2k17?
        if let attribute = commentsThread2k17ReplyAttribute(first), attribute.messageId != rootId, attribute.messageId.peerId == first.id.peerId {
            let target = messageById[attribute.messageId] ?? first.associatedMessages[attribute.messageId].map { EngineMessage($0) }
            let targetAuthor = target?.author
            let isCommunity: Bool
            if let targetAuthor, case .user = targetAuthor {
                isCommunity = false
            } else {
                isCommunity = targetAuthor != nil
            }
            replyTo = NewsCommentReply2k17(id: attribute.messageId, authorName: targetAuthor.flatMap(commentsThread2k17ReplyName), isCommunity: isCommunity)
        }

        // The likes, as the feed's: an album's reactions are on the message that has any (its first, in Telegram).
        let reactionsMessage = rowMessages.first(where: { !($0.effectiveReactions(isTags: false) ?? []).isEmpty }) ?? first
        var likeCount = 0
        var isLiked = false
        for reaction in reactionsMessage.effectiveReactions(isTags: false) ?? [] {
            if case .stars = reaction.value {
                continue
            }
            likeCount += Int(reaction.count)
            if reaction.isSelected {
                isLiked = true
            }
        }

        var authorSignature: String?
        for attribute in first.attributes {
            if let attribute = attribute as? AuthorSignatureMessageAttribute, !attribute.signature.isEmpty {
                authorSignature = attribute.signature
                break
            }
        }

        let isOutgoing = !first.flags.contains(.Incoming)
        comments.append(NewsComment2k17(
            stableId: first.stableId,
            messages: rowMessages,
            author: first.author,
            authorSignature: authorSignature,
            replyTo: replyTo,
            likeCount: likeCount,
            isLiked: isLiked,
            isOutgoing: isOutgoing,
            isSending: rowMessages.contains(where: { $0.flags.isSending }),
            isFailed: rowMessages.contains(where: { $0.flags.contains(.Failed) }),
            canDelete: isOutgoing || canDeleteAny,
            canReport: !isOutgoing && first.id.namespace == Namespaces.Message.Cloud
        ))
    }
    return comments
}

/// `comments` (oldest first) in the reference's two levels. Each comment goes under the first comment of its thread:
/// the topmost comment of its chain of answers that is loaded. A chain is followed through comments older than the one
/// answering them (replies always answer older comments, which also keeps a broken order from making a loop). Comments
/// whose chains stop at the same comment not loaded share one thread, under the oldest of them.
private func commentsThread2k17Threads(_ comments: [NewsComment2k17]) -> [NewsCommentThread2k17] {
    var rowByMessageId: [EngineMessage.Id: Int] = [:]
    for (i, comment) in comments.enumerated() {
        for message in comment.messages {
            rowByMessageId[message.id] = i
        }
    }

    // Each row's thread head: itself, or the head of the older loaded comment it answers.
    var head: [Int] = []
    // A head's missing link: the comment not loaded that it answers.
    var missing: [EngineMessage.Id?] = []
    head.reserveCapacity(comments.count)
    missing.reserveCapacity(comments.count)
    for (i, comment) in comments.enumerated() {
        if let reply = comment.replyTo {
            if let parent = rowByMessageId[reply.id], parent < i {
                head.append(head[parent])
                missing.append(nil)
            } else {
                head.append(i)
                missing.append(reply.id)
            }
        } else {
            head.append(i)
            missing.append(nil)
        }
    }

    var roots: [NewsComment2k17] = []
    var replies: [[NewsComment2k17]] = []
    var threadByRow: [Int: Int] = [:]
    var threadByMissing: [EngineMessage.Id: Int] = [:]
    for (i, comment) in comments.enumerated() {
        if head[i] != i {
            if let thread = threadByRow[head[i]] {
                replies[thread].append(comment)
            }
        } else if let missingId = missing[i], let thread = threadByMissing[missingId] {
            threadByRow[i] = thread
            replies[thread].append(comment)
        } else {
            let thread = roots.count
            roots.append(comment)
            replies.append([])
            threadByRow[i] = thread
            if let missingId = missing[i] {
                threadByMissing[missingId] = thread
            }
        }
    }

    var threads: [NewsCommentThread2k17] = []
    threads.reserveCapacity(roots.count)
    for i in 0 ..< roots.count {
        threads.append(NewsCommentThread2k17(root: roots[i], replies: replies[i]))
    }
    return threads
}

/// A channel post's comments (NewsCommentsState2k17) and the live post, for one «Запись» screen. Main thread only.
/// Nothing is read before start(); everything stops when it is released.
final class CommentsThread2k17 {
    private let context: AccountContext
    /// The post's message that carries its thread: what the thread is resolved from.
    private let headMessageId: EngineMessage.Id
    private let texts: CommentsThread2k17Texts

    private let statePromise: ValuePromise<NewsCommentsState2k17>
    private let postPromise: ValuePromise<NewsFeedPost2k17>

    /// The current state at once on subscription, then every change, on the main queue.
    var state: Signal<NewsCommentsState2k17, NoError> {
        return self.statePromise.get()
    }
    /// The state last published.
    private(set) var currentState: NewsCommentsState2k17

    /// The live post (its counters, reactions) for the card on top: the feed's at once, then every change.
    var post: Signal<NewsFeedPost2k17, NoError> {
        return self.postPromise.get()
    }
    private var currentPost: NewsFeedPost2k17
    /// The post's thread head attribute, live (the comments' group, their count).
    private var replyThreadAttribute: ReplyThreadMessageAttribute?

    /// The thread's context (its hole tracker, its read state), shared with the gallery and Telegram's thread chat.
    private let holder = Atomic<ChatLocationContextHolder?>(value: nil)
    private var thread: ChatReplyThreadMessage?

    private var isStarted = false
    /// The thread could not be resolved (the screen offers a retry).
    private var resolveFailed = false
    private let resolveDisposable = MetaDisposable()

    /// The comments asked for: the newest ones.
    private var count = CommentsThread2k17Limits.initialCount
    private var page: CommentsThread2k17Page?
    /// The comments shown, oldest first: the page's, or while a grown window comes in, the ones shown before.
    private var messages: [EngineMessage] = []
    /// «Показать ещё» grew the window, which is not in yet.
    private var isLoadingOlderRequested = false
    private let historyDisposable = MetaDisposable()

    /// The discussion group: the post's (known before the thread), then the thread's.
    private var groupId: EnginePeer.Id?
    private var groupPeer: EnginePeer?
    private var groupInfo: CommentsThread2k17GroupInfo?
    private var accountPeer: EnginePeer?
    /// The authors the server offers for the group (send-as), as Telegram asks for them.
    private var availableSendAsPeers: [SendAsPeer] = []
    /// The author the account chose here, until the group's stored info says so too.
    private var sendAsOverride: EnginePeer.Id?
    private let groupDisposable = MetaDisposable()
    private let sendAsDisposable = MetaDisposable()
    private let sendAsUpdateDisposable = MetaDisposable()
    private let joinDisposable = MetaDisposable()
    private var isJoining = false
    /// The full info asked of the server once for a peer that has none stored (the group, the channel).
    private var requestedFullInfoPeerIds = Set<EnginePeer.Id>()
    private let fullInfoDisposables = DisposableSet()

    private let postDisposable = MetaDisposable()

    /// Slow mode's end, when the bar is to take the field back; a later schedule replaces an earlier one.
    private var slowmodeGeneration = 0
    private var slowmodeScheduledUntil: Int32?

    /// The comments whose reactions were last asked of the server, so that only the ones newly on screen are.
    private var reportedIds = Set<EngineMessage.Id>()
    /// The thread is read up to this comment (the server's read state, then the newest shown).
    private var readUpToId: Int32 = 0

    init(context: AccountContext, post: NewsFeedPost2k17) {
        self.context = context
        self.headMessageId = commentsThread2k17HeadMessage(post)?.id ?? post.id
        self.texts = CommentsThread2k17Texts(languageCode: context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)
        self.currentPost = post
        self.postPromise = ValuePromise(post, ignoreRepeated: true)
        self.replyThreadAttribute = commentsThread2k17ReplyThreadAttribute(post)
        self.groupId = self.replyThreadAttribute?.commentsPeerId

        var state = NewsCommentsState2k17()
        state.totalCount = Int(self.replyThreadAttribute?.count ?? 0)
        self.currentState = state
        self.statePromise = ValuePromise(state, ignoreRepeated: true)
    }

    deinit {
        self.resolveDisposable.dispose()
        self.historyDisposable.dispose()
        self.groupDisposable.dispose()
        self.sendAsDisposable.dispose()
        self.sendAsUpdateDisposable.dispose()
        self.joinDisposable.dispose()
        self.fullInfoDisposables.dispose()
        self.postDisposable.dispose()
    }

    // MARK: Interface

    /// Resolves the thread and reads its comments, watches the post and the discussion group. Idempotent.
    func start() {
        if self.isStarted {
            return
        }
        self.isStarted = true
        self.subscribePost()
        if let groupId = self.groupId {
            self.subscribeGroup(groupId)
        }
        // The post's reactions, as its channel's chat asks for the posts it shows (the feed did too, at most every 20 s).
        if let message = self.currentPost.reactionsMessage, message.id.namespace == Namespaces.Message.Cloud {
            self.context.account.viewTracker.updateReactionsForMessageIds(messageIds: Set([message.id]))
        }
        self.resolve()
    }

    /// After a failure (phase .failed): resolves the thread again.
    func retry() {
        guard self.isStarted, self.thread == nil, self.resolveFailed else {
            return
        }
        self.resolve()
    }

    /// «Показать ещё»: grows the window by a page, if older comments exist and the window has filled; else nothing.
    func loadOlder() {
        guard self.thread != nil, let page = self.page, page.count == self.count, !page.isLoading, page.entryCount >= page.count, page.hasEarlierEntries || page.holeEarlier, self.count < CommentsThread2k17Limits.maxCount else {
            return
        }
        self.count = min(self.count + CommentsThread2k17Limits.pageSize, CommentsThread2k17Limits.maxCount)
        self.isLoadingOlderRequested = true
        self.subscribeHistory()
        self.updateState()
    }

    /// Sends a comment: an answer to `replyTo` (a comment of the thread), or with nil to the post. It shows at once as
    /// the account's pending comment. Returns false when it cannot be sent now: the thread is not resolved, the bar is
    /// not `.available` (join, restricted, slow mode), the text is empty, or the group charges for comments (`paidStars`:
    /// the screen sends those in Telegram's thread chat, which asks before paying).
    func send(text: String, replyTo: EngineMessage.Id?) -> Bool {
        guard let thread = self.thread, let rootId = thread.effectiveMessageId else {
            return false
        }
        guard case let .available(sendAsPeers, currentSendAs, paidStars) = self.currentState.composer, paidStars == nil else {
            return false
        }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return false
        }
        // A comment of the thread that is sent (a pending one has no id the server knows), else the post.
        var target = rootId
        if let replyTo, replyTo.peerId == thread.peerId, replyTo.namespace == Namespaces.Message.Cloud {
            target = replyTo
        }

        var messages: [EnqueueMessage] = []
        for part in commentsThread2k17Parts(text, limit: CommentsThread2k17Limits.maxTextLength) {
            var attributes: [EngineMessage.Attribute] = []
            let entities = generateTextEntities(part, enabledTypes: .all)
            if !entities.isEmpty {
                attributes.append(TextEntitiesMessageAttribute(entities: entities))
            }
            if let currentSendAs, !sendAsPeers.isEmpty {
                attributes.append(SendAsMessageAttribute(peerId: currentSendAs))
            }
            // No thread id: the enqueue takes the thread from the message answered (the root's thread), as Telegram's
            // chat sends in a post's comments (chatReplyThreadSendDefaults).
            messages.append(.message(text: part, attributes: attributes, inlineStickers: [:], mediaReference: nil, threadId: nil, replyToMessageId: EngineMessageReplySubject(messageId: target, quote: nil, innerSubject: nil), replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: []))
        }
        let _ = enqueueMessages(account: self.context.account, peerId: thread.peerId, messages: messages).start()
        return true
    }

    /// The comment's heart: the account's reaction taken back, or a ❤ (the first reaction the group allows when it does
    /// not allow ❤). Nothing when the group allows none or bars the account from reacting.
    func toggleLike(comment: NewsComment2k17) {
        if comment.isLiked {
            self.setReaction(comment: comment, reaction: nil)
            return
        }
        let heart: MessageReaction.Reaction = .builtin("\u{2764}")
        switch self.currentState.allowedReactions {
        case .none, .all:
            self.setReaction(comment: comment, reaction: heart)
        case let .limited(reactions):
            if reactions.contains(heart) {
                self.setReaction(comment: comment, reaction: heart)
            } else if let reaction = reactions.first(where: { reaction in
                if case .stars = reaction {
                    return false
                }
                return true
            }) {
                self.setReaction(comment: comment, reaction: reaction)
            }
        case .empty:
            break
        }
    }

    /// The account's reaction on the comment (the reaction picker's choice): `reaction` in place of its own, or with
    /// nil none. It shows at once (a pending reaction, which the history view brings) and is sent after. A paid
    /// reaction (stars) is not set here.
    func setReaction(comment: NewsComment2k17, reaction: MessageReaction.Reaction?) {
        let message = comment.messages.first(where: { !($0.effectiveReactions(isTags: false) ?? []).isEmpty }) ?? comment.message
        guard message.id.namespace == Namespaces.Message.Cloud else {
            return
        }
        if reaction != nil, let groupPeer = self.groupPeer, !canSendReactionsToPeer(groupPeer, ignoreDefault: self.groupInfo?.canBypassRestrictions ?? false) {
            return
        }
        var reactions: [UpdateMessageReaction] = []
        if let reaction {
            switch reaction {
            case let .builtin(value):
                reactions = [.builtin(value)]
            case let .custom(fileId):
                reactions = [.custom(fileId: fileId, file: nil)]
            case .stars:
                return
            }
        }
        self.context.engine.messages.setMessageReactions(ids: [message.id], reactions: reactions)
    }

    /// Deletes the comment (its album's messages) for everyone: the account's own, or any with the group's right to
    /// delete messages (`canDelete`). A pending or failed comment of the account is dropped.
    func delete(comment: NewsComment2k17) {
        guard comment.canDelete else {
            return
        }
        let _ = self.context.engine.messages.deleteMessagesInteractively(messageIds: comment.messages.map { $0.id }, type: .forEveryone).start()
    }

    /// Sends a failed comment again.
    func resend(comment: NewsComment2k17) {
        let ids = comment.messages.filter { $0.flags.contains(.Failed) }.map { $0.id }
        if ids.isEmpty {
            return
        }
        let _ = resendMessages(account: self.context.account, messageIds: ids).start()
    }

    /// The author the next comments are sent as (one of the composer's `sendAsPeers`): kept as the group's default on
    /// the server, as Telegram's chat keeps it, and used here at once.
    func setSendAs(_ peerId: EnginePeer.Id) {
        guard let groupId = self.groupId else {
            return
        }
        self.sendAsOverride = peerId
        self.updateState()
        self.sendAsUpdateDisposable.set(self.context.engine.peers.updatePeerSendAsPeer(peerId: groupId, sendAs: peerId).start())
    }

    /// Joins the discussion group (composer `.join`): the bar takes the field once the group says the account is in.
    /// A group that approves its members gets a join request, and the bar stays.
    func join() {
        guard let groupId = self.groupId, !self.isJoining else {
            return
        }
        self.isJoining = true
        self.joinDisposable.set((self.context.engine.peers.joinChannel(peerId: groupId, hash: nil)
        |> deliverOnMainQueue).start(error: { [weak self] _ in
            self?.isJoining = false
        }, completed: { [weak self] in
            self?.isJoining = false
        }))
    }

    /// The comments on screen, as the ids of their messages (an album's any): their reactions are asked of the server
    /// (the group does not push them to an account that is not in it; at most every 20 s each), and the newest of them
    /// marks the thread read up to it.
    func setVisibleComments(_ ids: [EngineMessage.Id]) {
        let idSet = Set(ids)
        var messageIds = Set<EngineMessage.Id>()
        var newest: EngineMessage?
        for message in self.messages {
            if !idSet.contains(message.id) {
                continue
            }
            messageIds.insert(message.id)
            if message.id.namespace == Namespaces.Message.Cloud {
                if let current = newest {
                    if message.index > current.index {
                        newest = message
                    }
                } else {
                    newest = message
                }
            }
        }
        // An album's other messages carry its reactions too.
        for comment in self.currentState.threads.flatMap({ [$0.root] + $0.replies }) {
            if comment.messages.contains(where: { messageIds.contains($0.id) }) {
                for message in comment.messages {
                    messageIds.insert(message.id)
                }
            }
        }

        let added = Set(messageIds.subtracting(self.reportedIds).filter { $0.namespace == Namespaces.Message.Cloud })
        self.reportedIds = messageIds
        if !added.isEmpty {
            self.context.account.viewTracker.updateReactionsForMessageIds(messageIds: added)
        }

        if let thread = self.thread, let newest, newest.id.id > self.readUpToId {
            self.readUpToId = newest.id.id
            self.context.applyMaxReadIndex(for: .replyThread(message: thread), contextHolder: self.holder, messageIndex: newest.index)
        }
    }

    /// The thread's chat location (nil until it is resolved), for the gallery and Telegram's thread chat.
    var chatLocation: ChatLocation? {
        return self.thread.map { .replyThread(message: $0) }
    }

    var chatLocationContextHolder: Atomic<ChatLocationContextHolder?> {
        return self.holder
    }

    // MARK: The thread

    private func resolve() {
        self.resolveFailed = false
        self.updateState()
        let atMessageId = self.replyThreadAttribute?.maxMessageId
        self.resolveDisposable.set((self.context.engine.messages.fetchChannelReplyThreadMessage(messageId: self.headMessageId, atMessageId: atMessageId)
        |> timeout(CommentsThread2k17Limits.resolveTimeout, queue: Queue.mainQueue(), alternate: .fail(.generic))
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] thread in
            self?.resolved(thread)
        }, error: { [weak self] _ in
            guard let self else {
                return
            }
            self.resolveFailed = true
            self.updateState()
        }, completed: { [weak self] in
            guard let self, self.thread == nil else {
                return
            }
            self.resolveFailed = true
            self.updateState()
        }))
    }

    private func resolved(_ thread: ChatReplyThreadMessage) {
        // A thread whose first fill failed (isNotAvailable) is opened all the same, as Telegram's chat opens it: the
        // thread's hole tracker asks for its comments again.
        self.thread = thread
        self.readUpToId = max(self.readUpToId, thread.maxReadIncomingMessageId?.id ?? 0)
        if self.groupId != thread.peerId {
            self.groupId = thread.peerId
            self.subscribeGroup(thread.peerId)
        }
        self.subscribeHistory()
        self.updateState()
    }

    /// Follows the thread's newest `count` comments (the previous window's subscription ends).
    private func subscribeHistory() {
        guard let thread = self.thread else {
            return
        }
        let count = self.count
        let rootId = thread.effectiveMessageId
        let input = self.context.chatLocationInput(for: .replyThread(message: thread), contextHolder: self.holder)
        let signal = self.context.account.viewTracker.aroundMessageHistoryViewForLocation(input, index: .upperBound, anchorIndex: .upperBound, count: count, fixedCombinedReadStates: nil)
        |> map { history -> CommentsThread2k17Page in
            let view = history.0
            var messages: [EngineMessage] = []
            messages.reserveCapacity(view.entries.count)
            for entry in view.entries {
                let message = EngineMessage(entry.message)
                // The thread's root (the group's copy of the post) is the card on top, never a comment.
                if message.id != rootId && commentsThread2k17IsComment(message) {
                    messages.append(message)
                }
            }
            return CommentsThread2k17Page(count: count, messages: messages, entryCount: view.entries.count, isLoading: view.isLoading, hasEarlierEntries: view.earlierId != nil, holeEarlier: view.holeEarlier)
        }
        self.historyDisposable.set((signal
        |> deliverOnMainQueue).start(next: { [weak self] page in
            self?.pageUpdated(page)
        }))
    }

    /// Takes the view's page, unless it does not go down to the oldest comment shown while older ones exist: the
    /// comments shown never shrink to a part of them because of the window (the list's rows would go, and with them
    /// the reader's place).
    /// - A full window that new comments slid (its oldest dropped out) grows by the comments that dropped, which stay
    ///   shown until it is in (the reference kept what was loaded).
    /// - A window coming in, or one cut short by a hole under its newest comments, shows nothing new: the comments shown
    ///   and the row over them stay as they are until it reaches them. A comment stored out of order above missing ones
    ///   gets a hole under it, and the thread's view is made anew with it (ReplyThreadHoleTracker), without the comments
    ///   shown: anchored at the newest, it then has only the comments above the hole. That comment comes once the hole
    ///   is filled, as Telegram's open views hold such a message back.
    /// - At the most comments read, the window slides: its oldest comments drop out.
    private func pageUpdated(_ page: CommentsThread2k17Page) {
        guard page.count == self.count else {
            return
        }
        let hasOlder = page.hasEarlierEntries || page.holeEarlier
        let isFull = page.entryCount >= page.count
        var reachesShown = true
        if let shownOldest = self.messages.first?.index, hasOlder || page.isLoading {
            if let oldest = page.messages.first?.index {
                reachesShown = oldest <= shownOldest
            } else {
                reachesShown = false
            }
        }
        if !reachesShown {
            if !page.isLoading && isFull && self.count < CommentsThread2k17Limits.maxCount {
                let oldest = page.messages.first?.index
                let dropped = self.messages.filter { message in
                    return oldest.map { message.index < $0 } ?? true
                }
                self.page = page
                self.messages = dropped + page.messages
                self.count = min(self.count + max(1, dropped.count), CommentsThread2k17Limits.maxCount)
                self.subscribeHistory()
                self.updateState()
                return
            }
            if page.isLoading || !isFull {
                return
            }
        }
        self.page = page
        // «Показать ещё» is done once its window is in: full, or with nothing older (not while the hole above is filled).
        if !page.isLoading && (isFull || !hasOlder) {
            self.isLoadingOlderRequested = false
        }
        self.messages = page.messages
        self.updateState()
    }

    // MARK: The discussion group

    /// Watches the group (the account's membership and rights, its stored full info) and asks for its send-as authors.
    private func subscribeGroup(_ groupId: EnginePeer.Id) {
        self.groupPeer = nil
        self.groupInfo = nil
        self.availableSendAsPeers = []
        self.groupDisposable.set((self.context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.Peer(id: groupId),
            TelegramEngine.EngineData.Item.Peer.CachedData(id: groupId),
            TelegramEngine.EngineData.Item.Peer.Peer(id: self.context.account.peerId)
        )
        |> deliverOnMainQueue).start(next: { [weak self] peer, cachedData, accountPeer in
            guard let self, self.groupId == groupId else {
                return
            }
            self.groupPeer = peer
            self.accountPeer = accountPeer
            if let cachedData = cachedData as? CachedChannelData {
                var canBypassRestrictions = false
                if let boostsToUnrestrict = cachedData.boostsToUnrestrict, boostsToUnrestrict > 0, let appliedBoosts = cachedData.appliedBoosts, appliedBoosts >= boostsToUnrestrict {
                    canBypassRestrictions = true
                }
                self.groupInfo = CommentsThread2k17GroupInfo(
                    sendAsPeerId: cachedData.sendAsPeerId,
                    slowModeValidUntil: cachedData.slowModeValidUntilTimestamp,
                    personalPaidStars: cachedData.sendPaidMessageStars,
                    canBypassRestrictions: canBypassRestrictions,
                    reactionSettings: cachedData.reactionSettings.knownValue
                )
                if cachedData.sendAsPeerId == self.sendAsOverride {
                    self.sendAsOverride = nil
                }
            } else {
                self.groupInfo = nil
            }
            // A group never opened has no full info stored (its reactions, slow mode, send-as default): asked once, as
            // its chat would on opening.
            if self.groupInfo?.reactionSettings == nil {
                self.requestFullInfo(groupId)
            }
            self.updateState()
        }))
        self.sendAsDisposable.set((self.context.engine.peers.sendAsAvailablePeers(peerId: groupId)
        |> deliverOnMainQueue).start(next: { [weak self] peers in
            guard let self, self.groupId == groupId else {
                return
            }
            self.availableSendAsPeers = peers
            self.updateState()
        }))
    }

    private func requestFullInfo(_ peerId: EnginePeer.Id) {
        if self.requestedFullInfoPeerIds.insert(peerId).inserted {
            self.fullInfoDisposables.add(self.context.engine.peers.fetchAndUpdateCachedPeerData(peerId: peerId).start())
        }
    }

    /// The authors the account may write as, as Telegram's chat lists them: an admin who may stay anonymous gets the
    /// group itself, anyone else the account first; none when there is no choice. Authors that need Premium are left
    /// out for an account without it.
    private func sendAsPeers(group: TelegramChannel) -> [EnginePeer] {
        if self.availableSendAsPeers.isEmpty {
            return []
        }
        var peers: [SendAsPeer]
        if case .group = group.info, group.hasPermission(.canBeAnonymous) {
            peers = self.availableSendAsPeers
            if !peers.contains(where: { $0.peer.id == group.id }) {
                peers.insert(SendAsPeer(peer: .channel(group), subscribers: 0, isPremiumRequired: false), at: 0)
            }
        } else {
            peers = self.availableSendAsPeers.filter { $0.peer.id != group.id }
            if let accountPeer = self.accountPeer {
                peers.insert(SendAsPeer(peer: accountPeer, subscribers: nil, isPremiumRequired: false), at: 0)
            }
        }
        if !(self.accountPeer?.isPremium ?? false) {
            peers = peers.filter { !$0.isPremiumRequired }
        }
        if peers.count <= 1 {
            return []
        }
        return peers.map { $0.peer }
    }

    /// What the input bar can do, by the checks Telegram's input panel makes for a post's comments.
    private func composer(phase: NewsCommentsState2k17.Phase) -> NewsCommentsComposer2k17 {
        switch phase {
        case .notAvailable, .failed:
            return .hidden
        case .resolving, .loaded:
            break
        }
        guard let groupPeer = self.groupPeer, case let .channel(group) = groupPeer else {
            return .hidden
        }
        if self.context.isFrozen {
            return .restricted(self.texts.frozen)
        }
        // A post's comments count a group the account left as joined, unless the group lets only its members write.
        switch group.participationStatus {
        case .kicked:
            return .hidden
        case .left:
            if group.flags.contains(.joinToSend) {
                return .join(isRequest: group.flags.contains(.requestToJoin))
            }
        case .member:
            break
        }
        let info = self.groupInfo
        if !(info?.canBypassRestrictions ?? false) && !group.hasPermission(.sendText) {
            return .restricted(self.texts.restricted)
        }
        let isAdmin = group.flags.contains(.isCreator) || group.adminRights != nil
        if !isAdmin, let until = info?.slowModeValidUntil, until > Int32(Date().timeIntervalSince1970) {
            self.scheduleSlowmodeEnd(until)
            return .slowmode(until: until)
        }
        var paidStars: StarsAmount?
        if !isAdmin {
            if let personal = info?.personalPaidStars {
                paidStars = personal == .zero ? nil : personal
            } else {
                paidStars = group.sendPaidMessageStars
            }
        }
        let sendAsPeers = self.sendAsPeers(group: group)
        var currentSendAs: EnginePeer.Id?
        if let peerId = self.sendAsOverride ?? info?.sendAsPeerId, sendAsPeers.contains(where: { $0.id == peerId }) {
            currentSendAs = peerId
        }
        return .available(sendAsPeers: sendAsPeers, currentSendAs: currentSendAs, paidStars: paidStars.flatMap { $0 == .zero ? nil : $0.value })
    }

    /// Publishes again when slow mode ends, so that the bar takes the field back.
    private func scheduleSlowmodeEnd(_ until: Int32) {
        if self.slowmodeScheduledUntil == until {
            return
        }
        self.slowmodeScheduledUntil = until
        self.slowmodeGeneration += 1
        let generation = self.slowmodeGeneration
        let delay = max(0.0, Double(until) - Date().timeIntervalSince1970) + 0.5
        Queue.mainQueue().after(delay, { [weak self] in
            guard let self, self.slowmodeGeneration == generation else {
                return
            }
            self.slowmodeScheduledUntil = nil
            self.updateState()
        })
    }

    // MARK: The post

    /// Watches the post's messages (its counters, reactions, edits, its comment count), its channel and the reactions
    /// the channel allows.
    private func subscribePost() {
        let ids = Set(self.currentPost.messages.map { $0.id })
        let channelId = self.currentPost.channel.id
        self.postDisposable.set((self.context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Messages.Messages(ids: ids),
            TelegramEngine.EngineData.Item.Peer.Peer(id: channelId),
            TelegramEngine.EngineData.Item.Peer.ReactionSettings(id: channelId)
        )
        |> deliverOnMainQueue).start(next: { [weak self] messages, channel, reactionSettings in
            self?.postUpdated(messages: messages, channel: channel, reactionSettings: reactionSettings)
        }))
    }

    private func postUpdated(messages: [EngineMessage.Id: EngineMessage], channel: EnginePeer?, reactionSettings: EnginePeerCachedInfoItem<PeerReactionSettings>) {
        let previous = self.currentPost
        // A message deleted leaves the album; a post deleted whole stays as it was last.
        var updated: [EngineMessage] = []
        for message in previous.messages {
            if let current = messages[message.id] {
                updated.append(current)
            }
        }
        updated.sort(by: { $0.index < $1.index })
        if reactionSettings.knownValue == nil {
            self.requestFullInfo(previous.channel.id)
        }
        let settings = reactionSettings.knownValue
        guard let newest = updated.last else {
            return
        }
        let post = NewsFeedPost2k17(
            key: newest.index,
            messages: updated,
            channel: channel ?? previous.channel,
            allowedReactions: settings?.allowedReactions ?? previous.allowedReactions,
            maxReactionCount: settings?.maxReactionCount.map { Int($0) } ?? previous.maxReactionCount,
            // A channel's pinned post keeps its mark (its wall's card), the post screen's header being the same card.
            isPinned: previous.isPinned
        )
        self.currentPost = post
        self.replyThreadAttribute = commentsThread2k17ReplyThreadAttribute(post)
        self.postPromise.set(post)
        self.updateState()
    }

    // MARK: The state

    private func phase() -> NewsCommentsState2k17.Phase {
        if self.thread == nil {
            if self.resolveFailed {
                // A post whose channel has no discussion (any more): nothing to retry.
                return self.replyThreadAttribute?.commentsPeerId == nil ? .notAvailable : .failed
            }
            return .resolving
        }
        guard let page = self.page else {
            return .resolving
        }
        if page.isLoading && self.messages.isEmpty {
            return .resolving
        }
        return .loaded
    }

    /// Publishes now.
    private func updateState() {
        let phase = self.phase()
        var state = NewsCommentsState2k17()
        state.phase = phase

        var loadedCount = 0
        if phase == .loaded, let page = self.page {
            var messages = self.messages
            // An album cut by the window's top edge: its first messages are older than the window. It waits for them.
            if page.hasEarlierEntries || page.holeEarlier, let first = messages.first, let groupingKey = first.groupingKey {
                while let message = messages.first, message.groupingKey == groupingKey {
                    messages.removeFirst()
                }
            }
            loadedCount = messages.filter({ $0.id.namespace == Namespaces.Message.Cloud }).count
            var group: TelegramChannel?
            if let groupPeer = self.groupPeer, case let .channel(channel) = groupPeer {
                group = channel
            }
            let comments = commentsThread2k17Comments(messages, rootId: self.thread?.effectiveMessageId, group: group)
            state.threads = commentsThread2k17Threads(comments)

            let isWindowFull = page.entryCount >= page.count
            let hasOlder = page.hasEarlierEntries || page.holeEarlier
            // (A window grown by new comments, not in yet, keeps the row as it was.)
            state.canLoadOlder = !self.isLoadingOlderRequested && !page.isLoading && isWindowFull && hasOlder && self.count < CommentsThread2k17Limits.maxCount
            state.isLoadingOlder = self.isLoadingOlderRequested || (page.isLoading && !self.messages.isEmpty && hasOlder)
        }

        // M is the post's comment count, which the server's answers keep up to date; it may lag behind the comments
        // loaded (deleted ones are counted down later).
        let total = max(Int(self.replyThreadAttribute?.count ?? 0), loadedCount)
        state.totalCount = total
        if let page = self.page, phase == .loaded, state.canLoadOlder || state.isLoadingOlder {
            var hidden = max(0, total - loadedCount)
            if page.hasEarlierEntries {
                // A stored comment older than the window: at least one, whatever the count says.
                hidden = max(hidden, 1)
            }
            state.hiddenOlderCount = hidden
        }

        state.composer = self.composer(phase: phase)
        state.allowedReactions = self.groupInfo?.reactionSettings?.allowedReactions
        state.maxReactionCount = self.groupInfo?.reactionSettings?.maxReactionCount.map { Int($0) }

        self.currentState = state
        self.statePromise.set(state)
    }
}
