import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import TelegramStringFormatting
import PersistentStringHash

// OldGram: the rows of the 2к17 Notifications tab's second segment, "Комментарии" (NotificationsScreen2k17): the replies
// to the account's comments, which Telegram collects in its Replies chat (the service user @replies), newest first.
//
// The Replies chat is a user's chat whose messages are copies of the replies, forwarded from the discussion groups:
// - who replied is the forward's author (or the original author's, or only a signature), not the message's author,
//   which is the Replies user itself; Telegram's Replies chat shows them so (ChatMessageBubbleItemNode);
// - the reply itself, in its discussion group, is the message's source (SourceReferenceMessageAttribute);
// - the comment it answers is the message's reply (ReplyMessageAttribute.messageId, the comment's text in the message's
//   associated messages once it is stored, which the history's fill fetches), with the comment thread's top message
//   (ReplyMessageAttribute.threadMessageId), which a tap opens at the reply (NotificationsOpener2k17).
//
// The chat's history is followed as Telegram's own chat screens follow one (AccountViewTracker's history view around
// the newest messages): what is stored comes at once, and the gaps in it (holes) are fetched from the server while it
// is followed, the first page of a chat never opened included. The history is followed while the feed exists, so new
// replies come in as they arrive. The feed marks nothing read itself: it gives the chat's newest message
// (RepliesFeedState2k17.newestIndex), which the screen reads up to while the Comments segment is on screen
// (NotificationsScreen2k17).
//
// The Replies user is in the account's database once the account has had a reply (or opened the chat). If it is not,
// it is resolved by its username (once, cached for two days by Telegram, a failed resolution too): a history view of a
// user who is not stored would stay loading for ever.

/// A row of the Comments segment: a reply to one of the account's comments.
struct NotificationsReply2k17: Equatable {
    /// The message in the Replies chat: the row's identity.
    let id: EngineMessage.Id
    /// Its place in the chat's history, for whether it is read (EnginePeerReadCounters.isIncomingMessageIndexRead).
    let index: EngineMessage.Index
    /// Who replied, for the avatar: the person, or the channel they replied as. When only their name is known (a
    /// signature), a stand-in user with that name, as Telegram's Replies chat draws it (letters on a colour).
    let author: EnginePeer
    /// Their name, in bold before the action (EnginePeer.displayTitle in the app's language and name order).
    let authorName: String
    /// The comment replied to, when known: the part quoted, or the comment's text (or Telegram's description of its
    /// media, "Photo"), with its line breaks folded. Neither truncated nor in quotation marks. Nil while the comment is
    /// not stored (it is being fetched, or was deleted).
    let commentText: String?
    /// The reply's own text, its line breaks kept; or, for a reply with no text, Telegram's description of its media
    /// ("Photo", "Sticker 😀", a file's name), in the app's language.
    let text: String
    /// Whether `text` is such a description rather than the reply's words.
    let isMediaDescription: Bool
    /// When the reply was sent (seconds since 1970), for the date line (NotificationsDateFormatter2k17).
    let timestamp: Int32
    /// The preview on the right: the reply's photo, or its video's preview; nil for a reply without one.
    let thumbnail: NotificationsThumbnail2k17?
    /// What a tap opens (NotificationsOpener2k17): the comment thread at the reply, or the discussion group at it.
    let target: NotificationsTarget2k17
}

/// The Comments segment's rows, and how far they are loaded.
struct RepliesFeedState2k17: Equatable {
    /// The replies, newest first.
    let replies: [NotificationsReply2k17]
    /// True while nothing is known yet (the Replies user is being found, or the first page loads): an empty list is
    /// not known to be empty (a spinner, or nothing). Once false, an empty list shows the empty text.
    let isLoading: Bool
    /// Whether older replies exist beyond the rows: loadMore() then loads them (call it as the list nears its end).
    let canLoadMore: Bool
    /// Whether older replies are being loaded (a spinner under the rows).
    let isLoadingMore: Bool
    /// The chat's newest message, a reply or not, once the history has been loaded up to it with nothing missing after
    /// it: what reading the chat reads up to, as opening it does. Nil until then; it stays while a grown window loads.
    let newestIndex: EngineMessage.Index?
}

/// The Replies user's id: the production servers' first, the test servers' second (the order reversed on the test
/// servers). TelegramCore knows the two only as PeerId.isReplies. The bell's badge counts both (NotificationsScreen2k17).
func repliesFeed2k17PeerIds(testingEnvironment: Bool) -> (EnginePeer.Id, EnginePeer.Id) {
    let production = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(1271266957))
    let test = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(708513))
    return testingEnvironment ? (test, production) : (production, test)
}

/// A stand-in user named `name`, for a reply whose author is known only by name: the id Telegram's Replies chat gives
/// one (ChatMessageBubbleItemNode), so that the avatar's colour is the same as there.
private func repliesFeed2k17NamedAuthor(name: String) -> EnginePeer {
    let id = EnginePeer.Id(namespace: Namespaces.Peer.Empty, id: EnginePeer.Id.Id._internalFromInt64Value(Int64(name.persistentHashValue % 32)))
    return .user(TelegramUser(id: id, accessHash: nil, firstName: name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil))
}

/// The messages of the Replies chat that make its rows, newest first, from `messages`, oldest first as the history view
/// gives them. A reply of several photos or videos (an album) is one message for each, which the Replies chat shows as
/// one bubble: it is one row too, made from its message with the caption, or else from its first one.
private func repliesFeed2k17RowMessages(_ messages: [EngineMessage]) -> [EngineMessage] {
    var albums: [[EngineMessage]] = []
    for message in messages.reversed() {
        if let groupingKey = message.groupingKey, let previous = albums.last?.last, previous.groupingKey == groupingKey {
            albums[albums.count - 1].append(message)
        } else {
            albums.append([message])
        }
    }
    return albums.compactMap { album -> EngineMessage? in
        // Newest first: the album's first message is the last here.
        return album.first(where: { message in
            return !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) ?? album.last
    }
}

/// The row of `message`, a message of the Replies chat (`repliesPeer`), or nil for a message that is not a reply (a
/// service message). `presentationData` and `contentSettings` are for the texts.
func notificationsReply2k17(message: EngineMessage, repliesPeer: EnginePeer, presentationData: PresentationData, contentSettings: ContentSettings, accountPeerId: EnginePeer.Id) -> NotificationsReply2k17? {
    var sourceReference: SourceReferenceMessageAttribute?
    var replyAttribute: ReplyMessageAttribute?
    var quotedReplyAttribute: QuotedReplyMessageAttribute?
    for attribute in message.attributes {
        if let attribute = attribute as? SourceReferenceMessageAttribute {
            sourceReference = attribute
        } else if let attribute = attribute as? ReplyMessageAttribute {
            replyAttribute = attribute
        } else if let attribute = attribute as? QuotedReplyMessageAttribute {
            quotedReplyAttribute = attribute
        }
    }
    guard message.forwardInfo != nil || sourceReference != nil else {
        return nil
    }
    let peers = message.enginePeers

    // Who replied, in the order Telegram's Replies chat takes them (ChatMessageBubbleItemNode).
    var author: EnginePeer?
    var authorSignature: String?
    if let forwardInfo = message.forwardInfo {
        author = forwardInfo.author.map { EnginePeer($0) }
        if let originalAuthorId = message.sourceAuthorInfo?.originalAuthor, let originalAuthor = peers[originalAuthorId] {
            author = originalAuthor
        } else if let originalAuthorName = message.sourceAuthorInfo?.originalAuthorName {
            author = nil
            authorSignature = originalAuthorName
        } else if author == nil {
            authorSignature = forwardInfo.authorSignature
        }
    }
    let effectiveAuthor: EnginePeer
    if let author {
        effectiveAuthor = author
    } else if let authorSignature, !authorSignature.isEmpty {
        effectiveAuthor = repliesFeed2k17NamedAuthor(name: authorSignature)
    } else if let sourceReference, let group = peers[sourceReference.messageId.peerId] {
        effectiveAuthor = group
    } else {
        effectiveAuthor = repliesPeer
    }

    // The comment replied to, in the order of the reply header of Telegram's bubbles (ChatMessageReplyInfoNode): the
    // part quoted, the comment, the quote of a comment out of reach.
    var commentText: String?
    if let replyAttribute {
        if let quote = replyAttribute.quote, !quote.text.isEmpty {
            commentText = foldLineBreaks(quote.text)
        } else if let comment = message.associatedMessages[replyAttribute.messageId] {
            let description = descriptionStringForMessage(contentSettings: contentSettings, message: EngineMessage(comment), strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: accountPeerId).0.string
            if !description.isEmpty {
                commentText = description
            }
        }
    }
    if commentText == nil, let quote = quotedReplyAttribute?.quote, !quote.text.isEmpty {
        commentText = foldLineBreaks(quote.text)
    }

    // The reply's words, or what its media is.
    let text: String
    let isMediaDescription: Bool
    let trimmedText = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedText.isEmpty {
        text = trimmedText
        isMediaDescription = false
    } else {
        text = descriptionStringForMessage(contentSettings: contentSettings, message: message, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: accountPeerId).0.string
        isMediaDescription = true
    }

    // A tap: the thread at the reply, as Telegram's "View Reply" opens it; the discussion group at the reply when the
    // reply names no thread or the thread cannot be fetched; this chat at the message when not even the group is known.
    let target: NotificationsTarget2k17
    if let sourceReference {
        let fallbackPeer: EnginePeer
        let fallbackMessageId: EngineMessage.Id
        if let group = peers[sourceReference.messageId.peerId] {
            fallbackPeer = group
            fallbackMessageId = sourceReference.messageId
        } else {
            fallbackPeer = repliesPeer
            fallbackMessageId = message.id
        }
        if let threadMessageId = replyAttribute?.threadMessageId {
            target = .commentThread(threadMessageId: threadMessageId, messageId: sourceReference.messageId, fallbackPeer: fallbackPeer, fallbackMessageId: fallbackMessageId)
        } else {
            target = .chatMessage(peer: fallbackPeer, messageId: fallbackMessageId)
        }
    } else {
        target = .chatMessage(peer: repliesPeer, messageId: message.id)
    }

    return NotificationsReply2k17(
        id: message.id,
        index: message.index,
        author: effectiveAuthor,
        authorName: effectiveAuthor.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder),
        commentText: commentText,
        text: text,
        isMediaDescription: isMediaDescription,
        timestamp: message.timestamp,
        thumbnail: notificationsThumbnail2k17(message: message),
        target: target
    )
}

/// The Comments segment's data, for one screen: the Replies chat's messages, newest first, a page at a time. Main
/// thread only.
final class RepliesFeed2k17 {
    /// The replies loaded first, and the more each loadMore() asks for (Telegram fetches 100 at a time).
    static let pageSize: Int = 50
    /// The most replies ever loaded: the window of the history grows by pageSize up to this, and older ones are not
    /// shown (a cap on what one history view keeps).
    static let maxCount: Int = 500

    /// What one emission of the history view gave.
    private struct Page {
        /// The window it was asked for (RepliesFeed2k17.count when it was subscribed).
        let count: Int
        let replies: [NotificationsReply2k17]
        /// The messages in the window, replies or not.
        let entryCount: Int
        /// The view has nothing yet: loading, with no messages.
        let isLoading: Bool
        /// More messages are stored beyond the window.
        let hasEarlierEntries: Bool
        /// A part of the history beyond the messages is not stored yet (it is fetched once it is in the window).
        let holeEarlier: Bool
        /// The chat's newest message, when the view holds it with nothing missing after it and is not loading.
        let newestIndex: EngineMessage.Index?
    }

    private let context: AccountContext
    /// The Replies user, once found.
    private var repliesPeer: EnginePeer?
    private var isResolving = false
    /// Whether a search for the Replies user has ended (found or not).
    private var hasResolved = false
    private let resolveDisposable = MetaDisposable()
    private let historyDisposable = MetaDisposable()
    /// The messages the history's window holds.
    private var count: Int = RepliesFeed2k17.pageSize
    /// The history's last emission for the window asked for.
    private var page: Page?
    /// The rows shown: the last page's, kept while a grown window has nothing yet.
    private var replies: [NotificationsReply2k17] = []
    /// The chat's newest message, the last one a page knew (RepliesFeedState2k17.newestIndex).
    private var newestIndex: EngineMessage.Index?
    private let statePromise = ValuePromise<RepliesFeedState2k17>(RepliesFeedState2k17(replies: [], isLoading: true, canLoadMore: false, isLoadingMore: false, newestIndex: nil), ignoreRepeated: true)

    /// The rows and how far they are loaded, as they change (also with the app's language and name order). Delivered
    /// on the main queue. Nothing is loaded before the first reload().
    var state: Signal<RepliesFeedState2k17, NoError> {
        return self.statePromise.get()
    }

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        self.resolveDisposable.dispose()
        self.historyDisposable.dispose()
    }

    /// Starts following the Replies chat, after finding the Replies user if it is not found yet (again after a search
    /// that found nothing). Once it is followed, it is followed live and this does nothing. For each appearance of the
    /// tab.
    func reload() {
        if self.repliesPeer != nil || self.isResolving {
            return
        }
        self.isResolving = true
        let engine = self.context.engine
        let peerIds = repliesFeed2k17PeerIds(testingEnvironment: self.context.account.testingEnvironment)
        let signal = engine.data.get(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerIds.0),
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerIds.1)
        )
        |> mapToSignal { first, second -> Signal<EnginePeer?, NoError> in
            if let peer = first ?? second {
                return .single(peer)
            }
            return engine.peers.resolvePeerByName(name: "replies", referrer: nil)
            |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
                switch result {
                case .progress:
                    return .complete()
                case let .result(peer):
                    return .single(peer)
                }
            }
            |> take(1)
            |> map { peer -> EnginePeer? in
                if let peer, peer.id.isReplies {
                    return peer
                } else {
                    return nil
                }
            }
        }
        self.resolveDisposable.set((signal
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self else {
                return
            }
            self.isResolving = false
            self.hasResolved = true
            if let peer {
                self.repliesPeer = peer
                self.subscribe()
            } else {
                self.publish()
            }
        }, completed: { [weak self] in
            // A search that ended with no answer at all (which it is not known to do) finds nothing: the next reload
            // searches again.
            guard let self, self.isResolving else {
                return
            }
            self.isResolving = false
            self.hasResolved = true
            self.publish()
        }))
    }

    /// Grows the history's window by a page, if older replies exist and the window has filled; else nothing.
    func loadMore() {
        guard self.repliesPeer != nil, let page = self.page, page.count == self.count, !page.isLoading, page.entryCount >= page.count, page.hasEarlierEntries || page.holeEarlier, self.count < RepliesFeed2k17.maxCount else {
            return
        }
        self.count = min(self.count + RepliesFeed2k17.pageSize, RepliesFeed2k17.maxCount)
        self.subscribe()
        self.publish()
    }

    /// Follows the history's newest `count` messages (the previous window's subscription ends).
    private func subscribe() {
        guard let repliesPeer = self.repliesPeer else {
            return
        }
        let context = self.context
        let accountPeerId = context.account.peerId
        let count = self.count
        let history = context.account.viewTracker.aroundMessageHistoryViewForLocation(.peer(peerId: repliesPeer.id, threadId: nil), index: .upperBound, anchorIndex: .upperBound, count: count, fixedCombinedReadStates: nil)
        let signal = combineLatest(history, notifications2k17TextPresentationData(context: context))
        |> map { history, presentationData -> Page in
            let view = history.0
            let contentSettings = context.currentContentSettings.with { $0 }
            var replies: [NotificationsReply2k17] = []
            // The view's messages are oldest first; the rows newest first, an album as one row.
            let messages = view.entries.map { entry -> EngineMessage in
                return EngineMessage(entry.message)
            }
            for message in repliesFeed2k17RowMessages(messages) {
                if let reply = notificationsReply2k17(message: message, repliesPeer: repliesPeer, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: accountPeerId) {
                    replies.append(reply)
                }
            }
            // The newest message, unless more of the history after it is still to come.
            let newestIndex: EngineMessage.Index?
            if view.isLoading || view.laterId != nil || view.holeLater {
                newestIndex = nil
            } else {
                newestIndex = messages.last?.index
            }
            return Page(count: count, replies: replies, entryCount: view.entries.count, isLoading: view.isLoading, hasEarlierEntries: view.earlierId != nil, holeEarlier: view.holeEarlier, newestIndex: newestIndex)
        }
        self.historyDisposable.set((signal
        |> deliverOnMainQueue).start(next: { [weak self] page in
            guard let self, page.count == self.count else {
                return
            }
            self.page = page
            // A grown window may first come empty and loading: the rows shown stay until it has its messages.
            if !(page.isLoading && page.replies.isEmpty) {
                self.replies = page.replies
            }
            if let newestIndex = page.newestIndex {
                self.newestIndex = newestIndex
            }
            self.publish()
        }))
    }

    private func publish() {
        var isLoading = false
        var canLoadMore = false
        var isLoadingMore = false
        if self.replies.isEmpty {
            if let page = self.page {
                isLoading = page.isLoading
            } else if self.repliesPeer != nil {
                isLoading = true
            } else {
                isLoading = !self.hasResolved
            }
        } else if let page = self.page {
            if page.count != self.count {
                // A grown window, not in yet.
                isLoadingMore = true
            } else {
                let isWindowFull = page.entryCount >= page.count
                canLoadMore = !page.isLoading && isWindowFull && (page.hasEarlierEntries || page.holeEarlier) && self.count < RepliesFeed2k17.maxCount
                // A window not full with history beyond it is being filled from the server.
                isLoadingMore = page.isLoading || (!isWindowFull && page.holeEarlier)
            }
        }
        self.statePromise.set(RepliesFeedState2k17(replies: self.replies, isLoading: isLoading, canLoadMore: canLoadMore, isLoadingMore: isLoadingMore, newestIndex: self.newestIndex))
    }
}
