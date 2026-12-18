import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the data of the 2к17 News feed (NewsScreen2k17): every post of the broadcast channels the account is
// subscribed to in one of Telegram's chat lists, newest first, as the reference's news «По времени публикации» listed
// them in 2018: the main list (the muted channels and the ones in folders included) for «Новости», the archive for
// «Архив» (the title menu's choice, NewsMenu2k17View), so that the news has nothing of the archive. No ads: a channel's
// history has none.
//
// Telegram has no such list an app of its own api_id may read (its feed, feed.getFeed, is the official app's), so the
// feed is merged on the device from each channel's history, lazily:
// - The channels and their newest posts come from the feed's chat list, the main one or the archive (chats in folders
//   are in the main one), as the Groups screen takes them (GroupsCommunities2k17). Each channel has a cursor: its posts read
//   so far, newest first, and its frontier, the oldest message read. Everything of the channel older than the frontier
//   is unknown; everything from it up to the newest message is read.
// - The feed lists the posts at or above the highest frontier (the emission bound). A post not read yet is below its
//   channel's frontier, so below the bound: the rows listed are final and never move, and reading more only adds rows
//   under them.
// - A page reads the channels whose frontiers are highest (they hold the bound up), three at a time, until a page more
//   of posts is above the bound. A channel whose newest post is older than the bound is never read, so the cost follows
//   how many channels posted in the time the feed covers, not how many there are.
// - A channel is read with a history view (AccountViewTracker's, as Telegram's chats read theirs) around its frontier,
//   closed as soon as its page is in. What is stored comes at once; a gap is fetched from the server (messages.
//   getHistory) and stored, so the posts' reactions, counters and edits stay live, and opening a post in its channel
//   shows it from the store. A view left open would poll its channel (getChannelDifference) every few seconds.
// - New posts are not slipped in above the rows while the user reads: the chat list's newer posts are counted (the
//   reference's «Свежие новости» pill), and a refresh rebuilds the feed from the top, quickly, since what was read is
//   stored.
// - The posts on screen are watched (EngineData's Messages) for edits, deletions, views and reactions, and their views
//   and reactions are asked of the server as the channel's own chat does, which counts the account's view.
// - Nothing is ever marked read: only a chat screen reads a chat (applyMaxReadIndexInteractively), never the feed.
//
// The same feed with one channel as its source (NewsFeedSource2k17.channel) is that channel's wall on its 2к17 page
// (ChannelScreen2k17), as the reference's community page listed its posts:
// - The channel and its newest message come from a history view of its head held for the feed's lifetime instead of a
//   chat list: as the channel's chat does, it keeps the channel polled while the page is open, so that new posts, edits
//   and deletions come, also for a channel the account is not subscribed to (whose stored history the first view
//   brings up to date). The reads under it are the chat lists' reads.
// - Any channel is shown, subscribed or not, and the wall has no cap: it reads down to the channel's first post, so
//   that its end can say how many posts there are.
// - The channel's pinned post (its full info's) is listed first, marked, and not again among the others; when it is not
//   stored it is asked of the server once.

/// The feed's sizes and times.
private enum NewsFeed2k17Limits {
    /// The posts a page adds (the reference's pages were 25 items).
    static let pageSize: Int = 25
    /// The messages a channel's history view holds on each side of its anchor: the most one read of a channel adds.
    /// Postbox fills a gap 100 messages at a time, so a fill completes a read.
    static let historyWindow: Int = 30
    /// The channels read at once (Telegram's own history preloader fills three chats at a time too).
    static let concurrentReads: Int = 3
    /// The most posts the News tab's feeds list; beyond them, as in the reference, the user refreshes. A channel's wall
    /// has no cap.
    static let maxPosts: Int = 500
    /// The messages a channel's wall's head view holds: its newest message with the rest of an album of up to ten.
    static let channelHeadCount: Int = 11
    /// How long a read may wait for the server: then it keeps what it has, or waits for the next loadMore().
    static let readTimeout: Double = 15.0
    /// Reads that end close together are published as one change.
    static let publishDelay: Double = 0.1
    /// The chats taken from each chat list at first; twice as many while either has more (as GroupsCommunities2k17).
    static let initialChatListCount: Int = 3000
    /// How many times a read takes its view again without messages that hide what the view waits for (readUpdated).
    static let maxReadRestarts: Int = 2
}

/// A subscribed broadcast channel as the chat list gives it.
private struct NewsFeedChannel2k17 {
    let peer: EnginePeer
    /// The channel's place in its chat list: its newest message's index (later for a draft). The only index known of a
    /// channel whose newest message is not stored.
    let listIndex: EngineMessage.Index
    /// Its newest message stored, with the rest of its album, oldest first; empty when none is stored.
    let topMessages: [EngineMessage]
}

/// The subscribed broadcast channels in the feed's chat list.
private struct NewsFeedChannelList2k17 {
    /// From the list's top; each channel once.
    let channels: [NewsFeedChannel2k17]
    /// The chat list has yet to load its top (a fresh store): channels may be missing.
    let isLoading: Bool
    /// The chat list has more chats beyond the window taken.
    let hasMore: Bool

    /// Whether `other` lists the same channels with the same newest messages: a change elsewhere in the chat list (a
    /// message in a private chat) is not one for the feed.
    func isSame(as other: NewsFeedChannelList2k17) -> Bool {
        if self.isLoading != other.isLoading || self.hasMore != other.hasMore || self.channels.count != other.channels.count {
            return false
        }
        for i in 0 ..< self.channels.count {
            let lhs = self.channels[i]
            let rhs = other.channels[i]
            if lhs.peer.id != rhs.peer.id || lhs.listIndex != rhs.listIndex || lhs.topMessages.last?.index != rhs.topMessages.last?.index || lhs.peer != rhs.peer {
                return false
            }
        }
        return true
    }
}

/// One channel's part of the feed. Main thread only.
private final class NewsFeedCursor2k17 {
    var peer: EnginePeer
    /// The channel's newest message when the feed was built (the chat list's index when none was stored): newer posts
    /// wait for a refresh and are counted as fresh news meanwhile.
    let top: EngineMessage.Index
    /// Everything of the channel older than this is unknown; nil once its history is read to its first message. Only
    /// ever lowered, which is what keeps the rows listed in place.
    var frontier: EngineMessage.Index?
    /// The stored message the next read starts from, the oldest one read; nil to start from the newest.
    var anchor: EngineMessage.Index?
    /// The posts read, newest first; each one's messages oldest first (an album's, or one).
    var posts: [[EngineMessage]] = []
    /// A read of it is under way.
    var isReading = false
    /// Its last read waited too long for the server: the next loadMore() reads it again, not the reads in between.
    var isStalled = false

    init(peer: EnginePeer, top: EngineMessage.Index, frontier: EngineMessage.Index, anchor: EngineMessage.Index?) {
        self.peer = peer
        self.top = top
        self.frontier = frontier
        self.anchor = anchor
    }
}

/// One read of a channel: its history view around the cursor's anchor, from the moment it is asked for until its
/// page is in. Main thread only.
private final class NewsFeedRead2k17 {
    let peerId: EnginePeer.Id
    /// The existence check of the anchor, then the history view.
    let disposable = MetaDisposable()
    var timer: SwiftSignalKit.Timer?
    /// The stored message the view is around; nil for the channel's newest.
    var anchor: EngineMessage.Index?
    /// Messages newer than the anchor that the view leaves out besides the ones later than its second.
    var hiddenIds = Set<EngineMessage.Id>()
    /// The times the view was taken again with more messages left out.
    var restarts = 0
    /// The messages older than the frontier that the view last showed above a gap being fetched: what the read keeps
    /// if the fetch outlasts it.
    var olderAboveGap: [EngineMessage] = []

    init(peerId: EnginePeer.Id) {
        self.peerId = peerId
    }
}

/// What a channel's history view shows, taken off the main queue.
private struct NewsFeedHistoryPage2k17 {
    /// Oldest first.
    let messages: [EngineMessage]
    /// The view waits for the server: it shows nothing yet, or only its anchor with a gap right under it.
    let isLoading: Bool
    /// A gap under some of the messages is being fetched; the messages under it are held back until it is.
    let hasGapBelow: Bool
    /// More messages are stored under the window: it is full.
    let hasEarlier: Bool
}

/// A post counted as fresh news: an album once, by its grouping key.
private struct NewsFeedPostIdentity2k17: Hashable {
    let peerId: EnginePeer.Id
    let groupingKey: Int64?
    let messageId: Int32?

    init(_ message: EngineMessage) {
        self.peerId = message.id.peerId
        if let groupingKey = message.groupingKey {
            self.groupingKey = groupingKey
            self.messageId = nil
        } else {
            self.groupingKey = nil
            self.messageId = message.id.id
        }
    }
}

/// The client id the feed's builds give Telegram's view counter (AccountViewTracker.updateViewCountForMessageIds). The
/// counter asks the server again for a message a newer client shows; a refresh takes a new one, so the posts on screen
/// after it are counted again, as a chat opened again counts its own. Kept apart from the chats' ids, which count up
/// from 1.
private var newsFeed2k17NextViewCountClientId: Int32 = 1 << 24

/// Whether `peer` is in the feed: a broadcast channel the account is a member of (its own included), not a channel's
/// direct-message chat (monoforum). Communities and the channels of a community the user collapsed are not in the
/// chat lists at all.
private func newsFeed2k17IsSubscription(_ peer: EnginePeer) -> Bool {
    guard case let .channel(channel) = peer, case .broadcast = channel.info else {
        return false
    }
    return channel.participationStatus == .member && !channel.flags.contains(.isMonoforum)
}

/// Whether `message` makes (part of) a post: a message of the channel's history, neither a service message (a pinned
/// post, a new photo, the channel created) nor an empty one.
private func newsFeed2k17IsPost(_ message: EngineMessage) -> Bool {
    if message.id.namespace != Namespaces.Message.Cloud {
        return false
    }
    if message.media.contains(where: { $0 is TelegramMediaAction }) {
        return false
    }
    if message.text.isEmpty && message.media.isEmpty {
        return false
    }
    return true
}

/// `messages` (oldest first) in runs: an album's messages (the same grouping key, in a row) together, any other one
/// alone.
private func newsFeed2k17Groups(_ messages: [EngineMessage]) -> [[EngineMessage]] {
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

/// The channels of `chatList` from its top (EngineChatList's items are in ascending order, the top last).
private func newsFeed2k17Channels(chatList: EngineChatList) -> NewsFeedChannelList2k17 {
    var channels: [NewsFeedChannel2k17] = []
    var seenIds = Set<EnginePeer.Id>()
    for item in chatList.items.reversed() {
        guard let peer = item.renderedPeer.peer, newsFeed2k17IsSubscription(peer) else {
            continue
        }
        if !seenIds.insert(peer.id).inserted {
            continue
        }
        // The newest message and its album; a message being sent (an admin's post) is not in the history yet.
        let topMessages = item.messages.filter { $0.id.namespace == Namespaces.Message.Cloud }
        let listIndex: EngineMessage.Index
        if case let .chatList(chatListIndex) = item.index {
            listIndex = chatListIndex.messageIndex
        } else if let newest = topMessages.last {
            listIndex = newest.index
        } else {
            continue
        }
        channels.append(NewsFeedChannel2k17(peer: peer, listIndex: listIndex, topMessages: topMessages))
    }
    return NewsFeedChannelList2k17(
        channels: channels,
        isLoading: chatList.isLoading,
        hasMore: chatList.hasEarlier
    )
}

/// A channel's wall's list of one channel, from the channel (nil while not stored) and its head view's messages (oldest
/// first): its newest message with the rest of its album, as a chat list gives a channel. The channel's index is its
/// newest message's, or the channel's upper bound when nothing is stored. It waits (isLoading) for the channel and for
/// the head's fill from the server.
private func newsFeed2k17ChannelHead(peerId: EnginePeer.Id, peer: EnginePeer?, messages: [EngineMessage], isLoading: Bool) -> NewsFeedChannelList2k17 {
    guard let peer else {
        return NewsFeedChannelList2k17(channels: [], isLoading: true, hasMore: false)
    }
    // A message being sent (an admin's post) is not in the history yet.
    let cloudMessages = messages.filter { $0.id.namespace == Namespaces.Message.Cloud }
    var topMessages: [EngineMessage] = []
    if let newest = cloudMessages.last {
        if let groupingKey = newest.groupingKey {
            for message in cloudMessages.reversed() {
                if message.groupingKey != groupingKey {
                    break
                }
                topMessages.insert(message, at: 0)
            }
        } else {
            topMessages = [newest]
        }
    }
    let listIndex = topMessages.last?.index ?? EngineMessage.Index.upperBound(peerId: peerId)
    return NewsFeedChannelList2k17(
        channels: [NewsFeedChannel2k17(peer: peer, listIndex: listIndex, topMessages: topMessages)],
        isLoading: isLoading,
        hasMore: false
    )
}

/// A channel's cursor as the feed is built: its newest post (with its album) is read already, from the chat list.
private func newsFeed2k17Cursor(_ channel: NewsFeedChannel2k17) -> NewsFeedCursor2k17 {
    guard let oldest = channel.topMessages.first, let newest = channel.topMessages.last else {
        // Nothing stored: the chat list's index bounds what the channel may have, and its first read starts from the
        // newest stored.
        return NewsFeedCursor2k17(peer: channel.peer, top: channel.listIndex, frontier: channel.listIndex, anchor: nil)
    }
    let cursor = NewsFeedCursor2k17(peer: channel.peer, top: newest.index, frontier: oldest.index, anchor: oldest.index)
    let messages = channel.topMessages.filter(newsFeed2k17IsPost)
    if !messages.isEmpty {
        cursor.posts = [messages]
    }
    return cursor
}

/// The 2к17 News feed's posts (NewsFeedState2k17), for one screen and one source: a chat list's channels, or one
/// channel (its page's wall). Main thread only. Nothing is read before start().
final class NewsFeed2k17 {
    private let context: AccountContext
    /// What the feed lists: the channels of a chat list, the archive («Архив») or the main one («Новости»), or one
    /// channel's posts (its 2к17 page's wall).
    let source: NewsFeedSource2k17
    /// The feed lists the archive's channels: `source == .chatList(archived: true)`.
    var isArchive: Bool {
        return self.source == .chatList(archived: true)
    }
    /// The most posts listed: NewsFeed2k17Limits.maxPosts for a chat list; none for a channel's wall, which reads down
    /// to the channel's first post.
    private let maxPosts: Int
    private let statePromise: ValuePromise<NewsFeedState2k17>
    /// The state last published.
    private(set) var currentState: NewsFeedState2k17

    /// The current state at once on subscription, then every change, on the main queue.
    var state: Signal<NewsFeedState2k17, NoError> {
        return self.statePromise.get()
    }

    /// start() was called: the feed reads.
    private(set) var isStarted = false
    /// The source's subscription: the chat list, or the channel with its head view.
    private let sourceDisposable = MetaDisposable()
    /// The chats taken from the chat list now.
    private var chatListCount = NewsFeed2k17Limits.initialChatListCount
    /// The channels as the chat list last gave them in full (a channel's wall: the channel as its head view last gave it);
    /// nil before.
    private var channels: [NewsFeedChannel2k17]?
    /// The cursors are built (from the chat list, once it came in full; from the channel's head, once it is filled).
    private var hasSeeded = false
    private var cursors: [EnginePeer.Id: NewsFeedCursor2k17] = [:]
    private var reads: [EnginePeer.Id: NewsFeedRead2k17] = [:]
    /// The posts above the bound that reading goes on to: a page more than what was listed when it was asked for.
    private var target = NewsFeed2k17Limits.pageSize
    /// The posts listed before a refresh, listed on while the rebuilt feed has less than a page; nil when no refresh
    /// is under way.
    private var refreshingPosts: [NewsFeedPost2k17]?
    /// The posts newer than the feed's that the chat list (the channel's head) brought since it was built.
    private var newPostIdentities = Set<NewsFeedPostIdentity2k17>()
    private var hasLoaded = false
    private var isUpdateScheduled = false

    /// The messages watched for changes: the posts on screen and the margin the list adds.
    private var watchedIds = Set<EngineMessage.Id>()
    private let watchDisposable = MetaDisposable()
    /// The messages whose views and reactions were last asked of the server, so that only the ones newly on screen are.
    private var reportedIds = Set<EngineMessage.Id>()
    private var viewCountClientId: Int32
    /// The reactions each channel near the screen allows (and how many different ones a post may carry), once its full
    /// info is stored: the posts carry them (NewsFeedPost2k17.allowedReactions). A channel not in here, or not known yet,
    /// allows any.
    private var reactionSettings: [EnginePeer.Id: EnginePeerCachedInfoItem<PeerReactionSettings>] = [:]
    private var reactionSettingsPeerIds = Set<EnginePeer.Id>()
    private let reactionSettingsDisposable = MetaDisposable()
    /// The channels whose full info the feed asked the server for, once each: a channel never opened has none stored.
    private var requestedFullInfoPeerIds = Set<EnginePeer.Id>()
    private let fullInfoDisposables = DisposableSet()
    /// A channel's wall: its pinned post's messages as stored (oldest first; an album's), empty for none or while not
    /// stored.
    private var pinnedMessages: [EngineMessage] = []
    private let pinnedDisposable = MetaDisposable()
    /// The pinned messages asked of the server, once each.
    private var requestedPinnedIds = Set<EngineMessage.Id>()
    private let pinnedLoadDisposables = DisposableSet()

    /// A feed of `source`'s posts.
    init(context: AccountContext, source: NewsFeedSource2k17) {
        self.context = context
        self.source = source
        switch source {
        case .chatList:
            self.maxPosts = NewsFeed2k17Limits.maxPosts
        case .channel:
            self.maxPosts = Int.max
        }
        let state = NewsFeedState2k17()
        self.currentState = state
        self.statePromise = ValuePromise(state, ignoreRepeated: true)
        self.viewCountClientId = newsFeed2k17NextViewCountClientId
        newsFeed2k17NextViewCountClientId += 1
    }

    /// The News tab's feeds: `archived`, the archive's channels rather than the main chat list's.
    convenience init(context: AccountContext, archived: Bool) {
        self.init(context: context, source: .chatList(archived: archived))
    }

    deinit {
        self.sourceDisposable.dispose()
        self.pinnedDisposable.dispose()
        self.pinnedLoadDisposables.dispose()
        self.watchDisposable.dispose()
        self.reactionSettingsDisposable.dispose()
        self.fullInfoDisposables.dispose()
        for read in self.reads.values {
            read.disposable.dispose()
            read.timer?.invalidate()
        }
    }

    // MARK: Interface

    /// Starts reading (seeds from the chat list or the channel's head, first page). Called when the News tab (the
    /// channel's page) first appears, not when the tab bar makes it, so that a News tab never opened reads nothing;
    /// idempotent.
    func start() {
        if self.isStarted {
            return
        }
        self.isStarted = true
        switch self.source {
        case .chatList:
            self.subscribeChatLists()
        case let .channel(peerId):
            self.subscribeChannel(peerId)
            self.subscribePinnedPost(peerId)
        }
    }

    /// The next page, when the list is near its end (no-op while a page is being read or at the end). A channel whose
    /// read waited too long for the server is read again.
    func loadMore() {
        guard self.hasSeeded, self.refreshingPosts == nil else {
            return
        }
        let shownCount = self.shownCount()
        if shownCount >= self.maxPosts {
            return
        }
        if !self.reads.isEmpty && shownCount < self.target {
            return
        }
        if self.reads.isEmpty {
            for cursor in self.cursors.values {
                cursor.isStalled = false
            }
        }
        self.target = max(self.target, shownCount + NewsFeed2k17Limits.pageSize)
        self.pump()
        self.updateState()
    }

    /// Rebuilds from the top (pull-to-refresh, the «Свежие новости» pill): newPostsCount back to 0. The posts listed stay
    /// until the rebuilt feed has a page, which is quick: what was read is stored.
    func refresh() {
        guard self.isStarted else {
            self.start()
            return
        }
        guard let channels = self.channels else {
            return
        }
        self.cancelReads()
        if self.hasLoaded {
            self.refreshingPosts = self.currentState.posts
        }
        self.newPostIdentities.removeAll()
        self.viewCountClientId = newsFeed2k17NextViewCountClientId
        newsFeed2k17NextViewCountClientId += 1
        self.reportedIds.removeAll()
        self.seed(channels)
        self.pump()
        self.updateState()
    }

    /// The posts on screen (and a margin), as the ids of their messages (an album's any): their messages are watched for
    /// edits, deletions, views and reactions, and their views and reactions refreshed from the server (views counted, as
    /// the channel does).
    func setVisiblePosts(_ ids: [EngineMessage.Id]) {
        let idSet = Set(ids)
        let posts = self.currentState.posts.filter { post in
            return post.messages.contains(where: { idSet.contains($0.id) })
        }
        var messageIds = Set<EngineMessage.Id>()
        var peerIds = Set<EnginePeer.Id>()
        for post in posts {
            peerIds.insert(post.channel.id)
            for message in post.messages {
                messageIds.insert(message.id)
            }
        }

        if messageIds != self.watchedIds {
            self.watchedIds = messageIds
            self.subscribeWatchedMessages()
        }
        if peerIds != self.reactionSettingsPeerIds {
            self.reactionSettingsPeerIds = peerIds
            self.subscribeReactionSettings()
        }

        // As a channel's chat does for the posts it shows (ChatHistoryListNode): the views (messages.getMessagesViews
        // with increment, which counts the account's view, and brings the comments and shares counts too) and the
        // reactions. The tracker itself asks again for a message at most every 30 (views) or 20 (reactions) seconds.
        let added = Set(messageIds.subtracting(self.reportedIds).filter { $0.namespace == Namespaces.Message.Cloud })
        self.reportedIds = messageIds
        if !added.isEmpty {
            self.context.account.viewTracker.updateViewCountForMessageIds(messageIds: added, clientId: self.viewCountClientId)
            self.context.account.viewTracker.updateReactionsForMessageIds(messageIds: added)
        }
    }

    /// The account's reaction on the post (the reaction picker's choice): `reaction` in place of its own, or with nil
    /// none (its own taken back). It is set on the message whose reactions the card shows (an album's first: Telegram
    /// keeps an album's reactions there); it shows at once (a pending reaction stored in the message, which the watched
    /// messages bring) and is sent after. A paid reaction (stars) is not set here.
    func setReaction(post: NewsFeedPost2k17, reaction: MessageReaction.Reaction?) {
        guard let message = post.reactionsMessage, message.id.namespace == Namespaces.Message.Cloud else {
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

    // MARK: The channels

    /// Subscribes to the feed's chat list with the current window, replacing the previous subscription.
    private func subscribeChatLists() {
        let signal = self.context.engine.messages.chatList(group: self.isArchive ? .archive : .root, count: self.chatListCount)
        |> map { chatList -> NewsFeedChannelList2k17 in
            return newsFeed2k17Channels(chatList: chatList)
        }
        |> distinctUntilChanged(isEqual: { lhs, rhs in
            return lhs.isSame(as: rhs)
        })
        |> deliverOnMainQueue
        self.sourceDisposable.set(signal.start(next: { [weak self] list in
            self?.channelsUpdated(list)
        }))
    }

    /// A channel's wall: subscribes to the channel and to its head, a history view at its newest message held for the
    /// feed's lifetime. As the channel's chat's view does, it keeps the channel polled (new posts, edits and deletions,
    /// also for a channel the account is not in, whose stored history its first view brings up to date).
    private func subscribeChannel(_ peerId: EnginePeer.Id) {
        let signal = combineLatest(
            self.context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId)),
            self.context.account.viewTracker.aroundMessageHistoryViewForLocation(
                .peer(peerId: peerId, threadId: nil),
                index: .upperBound,
                anchorIndex: .upperBound,
                count: NewsFeed2k17Limits.channelHeadCount,
                fixedCombinedReadStates: nil
            )
        )
        |> map { peer, history -> NewsFeedChannelList2k17 in
            let view = history.0
            return newsFeed2k17ChannelHead(peerId: peerId, peer: peer, messages: view.entries.map { EngineMessage($0.message) }, isLoading: view.isLoading)
        }
        |> distinctUntilChanged(isEqual: { lhs, rhs in
            return lhs.isSame(as: rhs)
        })
        |> deliverOnMainQueue
        self.sourceDisposable.set(signal.start(next: { [weak self] list in
            self?.channelsUpdated(list)
        }))
    }

    /// The chat list's channels (a channel's wall: the channel's head) changed (or came first): the feed is built once
    /// they are complete. After that a newer post is counted, a channel left is dropped, and a channel joined is added
    /// where it disturbs no row listed, else at the next refresh.
    private func channelsUpdated(_ list: NewsFeedChannelList2k17) {
        if list.hasMore {
            // Chats beyond the window: a larger one, which brings the lists again.
            self.chatListCount *= 2
            self.subscribeChatLists()
            return
        }
        if list.isLoading {
            return
        }
        self.channels = list.channels
        if !self.hasSeeded {
            self.seed(list.channels)
            self.pump()
            self.updateState()
            return
        }

        let bound = self.emissionBound()
        // A channel's wall lists its pinned post first, whatever its date.
        let newestListed = self.currentState.posts.first(where: { !$0.isPinned })?.key
        var changed = false
        var presentIds = Set<EnginePeer.Id>()
        for channel in list.channels {
            presentIds.insert(channel.peer.id)
            if let cursor = self.cursors[channel.peer.id] {
                if cursor.peer != channel.peer {
                    cursor.peer = channel.peer
                    changed = true
                }
                // The posts newer than the feed's top. A channel's wall built while nothing of the channel was stored
                // has the channel's upper bound as its top: the newest post listed since stands for it, and with none
                // listed any post is new unless the channel is being read now (that read lists it). A chat list's index
                // is never that bound.
                var freshAfter: EngineMessage.Index? = cursor.top
                if case .channel = self.source, cursor.top == EngineMessage.Index.upperBound(peerId: cursor.peer.id) {
                    if newestListed == nil && cursor.isReading {
                        continue
                    }
                    freshAfter = newestListed
                }
                for message in channel.topMessages where (freshAfter.map { message.index > $0 } ?? true) && newsFeed2k17IsPost(message) {
                    if self.newPostIdentities.insert(NewsFeedPostIdentity2k17(message)).inserted {
                        changed = true
                    }
                }
            } else {
                // A channel joined. Its frontier above the bound would raise the bound and take rows away: it waits for
                // the next refresh then, unless there are no rows.
                let cursor = newsFeed2k17Cursor(channel)
                var fitsUnderRows = self.currentState.posts.isEmpty
                if let bound, let frontier = cursor.frontier, frontier < bound {
                    fitsUnderRows = true
                }
                if fitsUnderRows {
                    self.cursors[channel.peer.id] = cursor
                    changed = true
                } else if let newestListed {
                    for message in channel.topMessages where message.index > newestListed && newsFeed2k17IsPost(message) {
                        if self.newPostIdentities.insert(NewsFeedPostIdentity2k17(message)).inserted {
                            changed = true
                        }
                    }
                }
            }
        }
        for peerId in Array(self.cursors.keys) where !presentIds.contains(peerId) {
            // A channel left: its posts go.
            if let read = self.reads[peerId] {
                self.endRead(read)
            }
            self.cursors.removeValue(forKey: peerId)
            changed = true
        }
        if changed {
            self.pump()
            self.setNeedsUpdate()
        }
    }

    /// Builds the cursors from `channels`, each with its newest post: the first page shows the newest channel's at once.
    private func seed(_ channels: [NewsFeedChannel2k17]) {
        var cursors: [EnginePeer.Id: NewsFeedCursor2k17] = [:]
        for channel in channels {
            cursors[channel.peer.id] = newsFeed2k17Cursor(channel)
        }
        self.cursors = cursors
        self.hasSeeded = true
        self.target = NewsFeed2k17Limits.pageSize
    }

    // MARK: Reading

    /// The highest frontier: every post at or above it is final. Nil once every channel is read to its start.
    private func emissionBound() -> EngineMessage.Index? {
        var bound: EngineMessage.Index?
        for cursor in self.cursors.values {
            if let frontier = cursor.frontier, bound.map({ frontier > $0 }) ?? true {
                bound = frontier
            }
        }
        return bound
    }

    /// The posts at or above the bound.
    private func shownCount() -> Int {
        let bound = self.emissionBound()
        var count = 0
        for cursor in self.cursors.values {
            for post in cursor.posts {
                if let bound, let newest = post.last, newest.index < bound {
                    break
                }
                count += 1
            }
        }
        return count
    }

    /// Starts reads until a page more of posts is above the bound: the channels with the highest frontiers, the ones
    /// that hold the bound up, at most `concurrentReads` at once. A stalled one waits for the next loadMore(), and the
    /// ones under it are not read meanwhile (they would not lower the bound).
    private func pump() {
        guard self.hasSeeded else {
            return
        }
        let shownCount = self.shownCount()
        if shownCount >= self.target || shownCount >= self.maxPosts {
            return
        }
        let ranked = self.cursors.values.compactMap { cursor -> (EngineMessage.Index, NewsFeedCursor2k17)? in
            return cursor.frontier.map { ($0, cursor) }
        }.sorted(by: { lhs, rhs in
            return lhs.0 > rhs.0
        })
        for (_, cursor) in ranked.prefix(NewsFeed2k17Limits.concurrentReads) {
            if self.reads.count >= NewsFeed2k17Limits.concurrentReads || cursor.isStalled {
                // The bound cannot go below a stalled channel's frontier: reading the channels under it would only read
                // ahead, and on and on while the stall lasts.
                break
            }
            if cursor.isReading {
                continue
            }
            self.startRead(cursor)
        }
    }

    private func startRead(_ cursor: NewsFeedCursor2k17) {
        let read = NewsFeedRead2k17(peerId: cursor.peer.id)
        cursor.isReading = true
        self.reads[read.peerId] = read
        let timer = SwiftSignalKit.Timer(timeout: NewsFeed2k17Limits.readTimeout, repeat: false, completion: { [weak self, weak read] in
            guard let self, let read else {
                return
            }
            self.readTimedOut(read)
        }, queue: Queue.mainQueue())
        read.timer = timer
        timer.start()

        guard let anchor = cursor.anchor else {
            self.subscribeHistory(read)
            return
        }
        // The anchor is the oldest message read. If it was deleted since, a view around it would stand on no message,
        // and Postbox would then fetch the gap under it from that gap's bottom up (the channel's oldest messages first):
        // the oldest message read that is still stored is taken instead.
        var ids = Set<EngineMessage.Id>()
        ids.insert(anchor.id)
        for post in cursor.posts {
            for message in post {
                ids.insert(message.id)
            }
        }
        read.disposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Messages.Messages(ids: ids))
        |> deliverOnMainQueue).start(next: { [weak self, weak read] messages in
            guard let self, let read, self.reads[read.peerId] === read else {
                return
            }
            if messages[anchor.id] != nil {
                read.anchor = anchor
            } else if let oldest = messages.values.map({ $0.index }).min() {
                read.anchor = oldest
            } else {
                // Nothing read of the channel is stored any more (its history was cleared).
                self.finish(read, older: [], reachedStart: true)
                return
            }
            self.subscribeHistory(read)
        }))
    }

    /// Takes the read's history view (again, with its current anchor and messages left out). The new view starts before
    /// the previous one ends, so the channel's polling (which a view starts after a second) does not start over.
    private func subscribeHistory(_ read: NewsFeedRead2k17) {
        guard let cursor = self.cursors[read.peerId] else {
            return
        }
        // Around an anchor, the view leaves out every message newer than it: the read wants the older ones only, and
        // with only its anchor left in the view a gap right under it shows as `isLoadingEarlier` (Postbox reports a
        // gap under all the messages of a view only so), which tells a gap being fetched from the channel's start.
        var hiddenIds = read.hiddenIds
        var hiddenTimestamps: ClosedRange<Int32>?
        if let anchor = read.anchor {
            if anchor.timestamp < Int32.max {
                hiddenTimestamps = (anchor.timestamp + 1) ... Int32.max
            }
            // The rest of its second: an album's other messages, usually.
            for post in cursor.posts {
                for message in post where message.index.timestamp == anchor.timestamp && message.index > anchor {
                    hiddenIds.insert(message.id)
                }
            }
        }
        let signal = self.context.account.viewTracker.aroundMessageHistoryViewForLocation(
            .peer(peerId: read.peerId, threadId: nil),
            ignoreMessagesInTimestampRange: hiddenTimestamps,
            ignoreMessageIds: hiddenIds,
            index: read.anchor.map { .message($0) } ?? .upperBound,
            anchorIndex: read.anchor.map { .message($0) } ?? .upperBound,
            count: NewsFeed2k17Limits.historyWindow,
            fixedCombinedReadStates: nil
        )
        |> map { history -> NewsFeedHistoryPage2k17 in
            let view = history.0
            return NewsFeedHistoryPage2k17(
                messages: view.entries.map { EngineMessage($0.message) },
                isLoading: view.isLoading || view.isLoadingEarlier,
                hasGapBelow: view.holeEarlier,
                hasEarlier: view.earlierId != nil
            )
        }
        |> deliverOnMainQueue
        read.disposable.set(signal.start(next: { [weak self, weak read] page in
            guard let self, let read, self.reads[read.peerId] === read else {
                return
            }
            self.readUpdated(read, page: page)
        }))
    }

    /// The read's view changed: its page is in once nothing older is awaited from the server.
    private func readUpdated(_ read: NewsFeedRead2k17, page: NewsFeedHistoryPage2k17) {
        guard let cursor = self.cursors[read.peerId], let frontier = cursor.frontier else {
            self.finish(read, older: [], reachedStart: false)
            return
        }
        if page.isLoading {
            return
        }
        let older = page.messages.filter { message in
            return message.index < frontier && message.id.namespace == Namespaces.Message.Cloud
        }
        if page.hasGapBelow {
            // The view holds back what is under a gap until the gap is fetched; what is above it is read already.
            read.olderAboveGap = older
            return
        }
        if let oldest = older.first {
            // A channel's message ids start at 1. Short of that, what lies under these is learnt by the next read.
            self.finish(read, older: older, reachedStart: !page.hasEarlier && oldest.id.id == 1)
            return
        }
        if let anchor = read.anchor {
            // Nothing older. Any other message in the view (one of the anchor's second the feed did not read, as a
            // service message; one between the frontier and an anchor moved up) would hide a gap under the anchor
            // being fetched: the view is taken again without them.
            let others = page.messages.filter { $0.index != anchor }
            if !others.isEmpty {
                if read.restarts < NewsFeed2k17Limits.maxReadRestarts {
                    read.restarts += 1
                    read.hiddenIds.formUnion(others.map { $0.id })
                    self.subscribeHistory(read)
                } else {
                    self.stall(read)
                }
                return
            }
            // Only the anchor, and no gap under it: the channel's first message.
            self.finish(read, older: [], reachedStart: true)
        } else if let oldest = page.messages.first(where: { $0.id.namespace == Namespaces.Message.Cloud }) {
            // From the newest, only messages newer than the frontier (posted since the feed was built): the next read
            // starts from the oldest of them.
            cursor.anchor = oldest.index
            self.finish(read, older: [], reachedStart: false)
        } else {
            // Nothing stored and no gap: the channel has no messages.
            self.finish(read, older: [], reachedStart: true)
        }
    }

    /// The read's server fetch outlasted it: it keeps what it read above the gap, or the channel waits for the next
    /// loadMore() (the fetch itself goes on and is stored).
    private func readTimedOut(_ read: NewsFeedRead2k17) {
        guard self.reads[read.peerId] === read else {
            return
        }
        if !read.olderAboveGap.isEmpty {
            self.finish(read, older: read.olderAboveGap, reachedStart: false)
        } else {
            self.stall(read)
        }
    }

    private func stall(_ read: NewsFeedRead2k17) {
        self.endRead(read)
        self.cursors[read.peerId]?.isStalled = true
        self.pump()
        self.setNeedsUpdate()
    }

    /// Adds a read's page to its channel: `older` are the messages under the frontier the view gave (oldest first,
    /// contiguous from the frontier down), service ones included, since they move the frontier too.
    private func finish(_ read: NewsFeedRead2k17, older: [EngineMessage], reachedStart: Bool) {
        self.endRead(read)
        guard let cursor = self.cursors[read.peerId] else {
            self.pump()
            self.setNeedsUpdate()
            return
        }
        cursor.isStalled = false
        var groups = newsFeed2k17Groups(older)
        if !reachedStart, groups.count > 1, groups[0][0].groupingKey != nil {
            // The oldest album may go on under the page: it is left to the next read, which takes it whole.
            groups.removeFirst()
        }
        if let oldest = groups.first?.first {
            cursor.frontier = oldest.index
            cursor.anchor = oldest.index
        }
        for group in groups.reversed() {
            let messages = group.filter(newsFeed2k17IsPost)
            guard let first = messages.first else {
                continue
            }
            if let groupingKey = first.groupingKey, let lastIndex = cursor.posts.indices.last, cursor.posts[lastIndex].first?.groupingKey == groupingKey {
                // The rest of an album the previous page ended in (an album cut by a gap).
                let knownIds = Set(cursor.posts[lastIndex].map { $0.id })
                cursor.posts[lastIndex] = messages.filter { !knownIds.contains($0.id) } + cursor.posts[lastIndex]
            } else {
                cursor.posts.append(messages)
            }
        }
        if reachedStart {
            cursor.frontier = nil
            cursor.anchor = nil
        }
        self.pump()
        self.setNeedsUpdate()
    }

    private func endRead(_ read: NewsFeedRead2k17) {
        read.disposable.dispose()
        read.timer?.invalidate()
        read.timer = nil
        if self.reads[read.peerId] === read {
            self.reads.removeValue(forKey: read.peerId)
            self.cursors[read.peerId]?.isReading = false
        }
    }

    private func cancelReads() {
        for read in Array(self.reads.values) {
            self.endRead(read)
        }
    }

    // MARK: Watching the posts on screen

    private func subscribeWatchedMessages() {
        let ids = self.watchedIds
        if ids.isEmpty {
            self.watchDisposable.set(nil)
            return
        }
        self.watchDisposable.set((self.context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.Messages(ids: ids))
        |> deliverOnMainQueue).start(next: { [weak self] messages in
            self?.watchedMessagesUpdated(messages, ids: ids)
        }))
    }

    /// The stored state of the watched messages `ids`: each post takes its messages' new state, a message missing from
    /// `messages` was deleted and leaves its post, and a post with none left goes.
    private func watchedMessagesUpdated(_ messages: [EngineMessage.Id: EngineMessage], ids: Set<EngineMessage.Id>) {
        guard ids == self.watchedIds else {
            return
        }
        let peerIds = Set(ids.map { $0.peerId })
        var changed = false
        for peerId in peerIds {
            guard let cursor = self.cursors[peerId] else {
                continue
            }
            for i in cursor.posts.indices.reversed() {
                let post = cursor.posts[i]
                if !post.contains(where: { ids.contains($0.id) }) {
                    continue
                }
                var updated: [EngineMessage] = []
                var postChanged = false
                for message in post {
                    if !ids.contains(message.id) {
                        updated.append(message)
                    } else if let current = messages[message.id] {
                        if current != message {
                            postChanged = true
                        }
                        updated.append(current)
                    } else {
                        postChanged = true
                    }
                }
                if postChanged {
                    changed = true
                    if updated.isEmpty {
                        cursor.posts.remove(at: i)
                    } else {
                        cursor.posts[i] = updated
                    }
                }
            }
        }
        if changed {
            self.updateState()
        }
    }

    /// Watches the reaction settings of the channels near the screen; the posts take them, and a channel whose full info
    /// is not stored (it was never opened) has it asked of the server once, as its chat would on opening.
    private func subscribeReactionSettings() {
        let peerIds = self.reactionSettingsPeerIds
        if peerIds.isEmpty {
            self.reactionSettingsDisposable.set(nil)
            return
        }
        self.reactionSettingsDisposable.set((self.context.engine.data.subscribe(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.ReactionSettings(id: $0) }))
        |> deliverOnMainQueue).start(next: { [weak self] reactionSettings in
            guard let self else {
                return
            }
            var changed = false
            for (peerId, value) in reactionSettings {
                if self.reactionSettings[peerId]?.knownValue != value.knownValue {
                    changed = true
                }
                self.reactionSettings[peerId] = value
                if value.knownValue == nil && self.requestedFullInfoPeerIds.insert(peerId).inserted {
                    self.fullInfoDisposables.add(self.context.engine.peers.fetchAndUpdateCachedPeerData(peerId: peerId).start())
                }
            }
            if changed {
                // The heart of a channel that turns out to allow no reaction goes.
                self.setNeedsUpdate()
            }
        }))
    }

    // MARK: A channel's pinned post

    /// A channel's wall: follows the channel's pinned post (its full info's pinnedMessageId, Telegram's top pinned
    /// message) and its album as stored; the screen's data keeps the full info fresh.
    private func subscribePinnedPost(_ peerId: EnginePeer.Id) {
        let context = self.context
        let signal = context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.CachedData(id: peerId))
        |> map { cachedData -> EngineMessage.Id? in
            return (cachedData as? CachedChannelData)?.pinnedMessageId
        }
        |> distinctUntilChanged
        |> mapToSignal { id -> Signal<(id: EngineMessage.Id, messages: [EngineMessage])?, NoError> in
            guard let id else {
                return .single(nil)
            }
            return context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.MessageGroup(id: id))
            |> map { messages -> (id: EngineMessage.Id, messages: [EngineMessage])? in
                return (id, messages)
            }
        }
        |> deliverOnMainQueue
        self.pinnedDisposable.set(signal.start(next: { [weak self] pinned in
            self?.pinnedPostUpdated(id: pinned?.id, messages: pinned?.messages ?? [])
        }))
    }

    /// The pinned post `id` (nil: none) is stored as `messages` (empty while not stored).
    private func pinnedPostUpdated(id: EngineMessage.Id?, messages: [EngineMessage]) {
        if let id, messages.isEmpty, self.requestedPinnedIds.insert(id).inserted {
            // A pinned post older than anything read is not stored: it is asked of the server once, and the store then
            // brings it here.
            self.pinnedLoadDisposables.add(self.context.engine.messages.getMessagesLoadIfNecessary([id]).start())
        }
        let pinnedMessages = messages.filter { $0.id.namespace == Namespaces.Message.Cloud }.sorted(by: { $0.index < $1.index })
        if pinnedMessages == self.pinnedMessages {
            return
        }
        self.pinnedMessages = pinnedMessages
        self.setNeedsUpdate()
    }

    /// The pinned post as the wall lists it, first and marked, with the reactions of the channel's posts; nil when the
    /// channel has none, before the feed is built, and when the pinned message is no post (a service message).
    private func pinnedPost() -> NewsFeedPost2k17? {
        var messages = self.pinnedMessages.filter(newsFeed2k17IsPost)
        guard let pinnedNewest = messages.last, let cursor = self.cursors[pinnedNewest.id.peerId] else {
            return nil
        }
        // The album as the wall read it, when it has more of it: a pinned message fetched alone is stored without the
        // rest of its album, and the store's group of it does not grow as the wall reads the others.
        let pinnedIds = Set(messages.map { $0.id })
        if let read = cursor.posts.first(where: { post in post.contains(where: { pinnedIds.contains($0.id) }) }), read.count > messages.count {
            messages = read
        }
        guard let newest = messages.last else {
            return nil
        }
        let settings = self.reactionSettings[cursor.peer.id]?.knownValue
        return NewsFeedPost2k17(key: newest.index, messages: messages, channel: cursor.peer, allowedReactions: settings?.allowedReactions, maxReactionCount: settings?.maxReactionCount.map { Int($0) }, isPinned: true)
    }

    // MARK: The state

    /// The posts at or above the bound, newest first, up to the cap, without `pinned`'s (a channel's wall lists it
    /// first); and whether more may come.
    private func mergedPosts(excluding pinned: NewsFeedPost2k17?) -> (posts: [NewsFeedPost2k17], canLoadMore: Bool) {
        let bound = self.emissionBound()
        let pinnedIds = Set(pinned?.messages.map { $0.id } ?? [])
        var posts: [NewsFeedPost2k17] = []
        for cursor in self.cursors.values {
            let settings = self.reactionSettings[cursor.peer.id]?.knownValue
            for messages in cursor.posts {
                guard let newest = messages.last else {
                    continue
                }
                if let bound, newest.index < bound {
                    break
                }
                if !pinnedIds.isEmpty && messages.contains(where: { pinnedIds.contains($0.id) }) {
                    continue
                }
                posts.append(NewsFeedPost2k17(key: newest.index, messages: messages, channel: cursor.peer, allowedReactions: settings?.allowedReactions, maxReactionCount: settings?.maxReactionCount.map { Int($0) }))
            }
        }
        posts.sort(by: { $0.key > $1.key })
        var canLoadMore = bound != nil
        if posts.count >= self.maxPosts {
            posts.removeLast(posts.count - self.maxPosts)
            canLoadMore = false
        }
        return (posts, canLoadMore)
    }

    /// Publishes soon: reads that end close together make one change.
    private func setNeedsUpdate() {
        if self.isUpdateScheduled {
            return
        }
        self.isUpdateScheduled = true
        Queue.mainQueue().after(NewsFeed2k17Limits.publishDelay, { [weak self] in
            guard let self, self.isUpdateScheduled else {
                return
            }
            self.updateState()
        })
    }

    /// Publishes now.
    private func updateState() {
        self.isUpdateScheduled = false
        let pinned = self.pinnedPost()
        let merged = self.mergedPosts(excluding: pinned)
        if self.refreshingPosts != nil && (merged.posts.count >= NewsFeed2k17Limits.pageSize || self.reads.isEmpty) {
            self.refreshingPosts = nil
        }
        if self.hasSeeded && (!merged.posts.isEmpty || self.reads.isEmpty) {
            self.hasLoaded = true
        }
        var state = NewsFeedState2k17()
        if let refreshingPosts = self.refreshingPosts {
            state.posts = refreshingPosts
        } else {
            state.posts = merged.posts
            if self.hasLoaded, let pinned {
                state.posts.insert(pinned, at: 0)
            }
        }
        state.hasLoaded = self.hasLoaded
        state.isRefreshing = self.refreshingPosts != nil
        state.isLoadingMore = self.refreshingPosts == nil && !self.reads.isEmpty
        state.canLoadMore = merged.canLoadMore
        state.newPostsCount = self.newPostIdentities.count
        if case .chatList = self.source {
            state.hasNoChannels = self.hasSeeded && self.cursors.isEmpty
        }
        self.currentState = state
        self.statePromise.set(state)
    }
}
