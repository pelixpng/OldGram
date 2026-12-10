import Foundation

/// What a chat list's (or thread index's) entries carry beside their messages.
public struct ChatListEntrySummaryComponents: Equatable {
    /// The counter kinds each entry carries (`messageCounters`): the chat's keys in a chat list, the thread's in a thread
    /// index.
    public var counterKinds: MessageCounterKind

    public init(counterKinds: MessageCounterKind = []) {
        self.counterKinds = counterKinds
    }
}

public final class ChatListGroupReferencePeer: Equatable {
    public let peer: RenderedPeer
    public let isUnread: Bool
    
    init(peer: RenderedPeer, isUnread: Bool) {
        self.peer = peer
        self.isUnread = isUnread
    }
    
    public static func ==(lhs: ChatListGroupReferencePeer, rhs: ChatListGroupReferencePeer) -> Bool {
        if lhs.peer != rhs.peer {
            return false
        }
        if lhs.isUnread != rhs.isUnread {
            return false
        }
        return true
    }
}

public struct ChatListGroupReferenceEntry: Equatable {
    public let groupId: PeerGroupId
    public let message: Message?
    public let renderedPeers: [ChatListGroupReferencePeer]
    public let unreadState: PeerGroupUnreadCountersCombinedSummary
    
    public static func ==(lhs: ChatListGroupReferenceEntry, rhs: ChatListGroupReferenceEntry) -> Bool {
        if lhs.groupId != rhs.groupId {
            return false
        }
        if lhs.unreadState != rhs.unreadState {
            return false
        }
        if lhs.message?.stableVersion != rhs.message?.stableVersion {
            return false
        }
        if lhs.renderedPeers != rhs.renderedPeers {
            return false
        }
        return true
    }
}

public final class ChatListForumTopicData: Equatable {
    public let id: Int64
    public let info: StoredMessageHistoryThreadInfo
    public let threadPeer: Peer?
    
    public init(id: Int64, info: StoredMessageHistoryThreadInfo, threadPeer: Peer?) {
        self.id = id
        self.info = info
        self.threadPeer = threadPeer
    }
    
    public static func ==(lhs: ChatListForumTopicData, rhs: ChatListForumTopicData) -> Bool {
        if lhs.id != rhs.id {
            return false
        }
        if lhs.info != rhs.info {
            return false
        }
        if !arePeersEqual(lhs.threadPeer, rhs.threadPeer) {
            return false
        }
        return true
    }
}

public enum ChatListEntry: Comparable {
    public struct MessageEntryData: Equatable {
        public var index: ChatListIndex
        public var messages: [Message]
        public var readState: ChatListViewReadState?
        public var isRemovedFromTotalUnreadCount: Bool
        public var embeddedInterfaceState: StoredPeerChatInterfaceState?
        public var renderedPeer: RenderedPeer
        public var presence: PeerPresence?
        /// The chat's counter keys of the view's `counterKinds` that have stats.
        public var messageCounters: [MessageCounterKind: MessageCounterStats]
        public var forumTopicData: ChatListForumTopicData?
        public var topForumTopics: [ChatListForumTopicData]
        public var hasFailed: Bool
        public var isContact: Bool
        public var autoremoveTimeout: Int32?
        public var storyStats: PeerStoryStats?
        public var extractedCachedData: AnyHashable?
        
        public init(
            index: ChatListIndex,
            messages: [Message],
            readState: ChatListViewReadState?,
            isRemovedFromTotalUnreadCount: Bool,
            embeddedInterfaceState: StoredPeerChatInterfaceState?,
            renderedPeer: RenderedPeer,
            presence: PeerPresence?,
            messageCounters: [MessageCounterKind: MessageCounterStats],
            forumTopicData: ChatListForumTopicData?,
            topForumTopics: [ChatListForumTopicData],
            hasFailed: Bool,
            isContact: Bool,
            autoremoveTimeout: Int32?,
            storyStats: PeerStoryStats?,
            extractedCachedData: AnyHashable?
        ) {
            self.index = index
            self.messages = messages
            self.readState = readState
            self.isRemovedFromTotalUnreadCount = isRemovedFromTotalUnreadCount
            self.embeddedInterfaceState = embeddedInterfaceState
            self.renderedPeer = renderedPeer
            self.presence = presence
            self.messageCounters = messageCounters
            self.forumTopicData = forumTopicData
            self.topForumTopics = topForumTopics
            self.hasFailed = hasFailed
            self.isContact = isContact
            self.autoremoveTimeout = autoremoveTimeout
            self.storyStats = storyStats
            self.extractedCachedData = extractedCachedData
        }
        
        public static func ==(lhs: MessageEntryData, rhs: MessageEntryData) -> Bool {
            if lhs.index != rhs.index {
                return false
            }
            if lhs.readState != rhs.readState {
                return false
            }
            if lhs.messages.count != rhs.messages.count {
                return false
            }
            for i in 0 ..< lhs.messages.count {
                if lhs.messages[i].stableVersion != rhs.messages[i].stableVersion {
                    return false
                }
                if lhs.messages[i].associatedStories != rhs.messages[i].associatedStories {
                    return false
                }
            }
            if lhs.isRemovedFromTotalUnreadCount != rhs.isRemovedFromTotalUnreadCount {
                return false
            }
            if let lhsEmbeddedState = lhs.embeddedInterfaceState, let rhsEmbeddedState = rhs.embeddedInterfaceState {
                if lhsEmbeddedState != rhsEmbeddedState {
                    return false
                }
            } else if (lhs.embeddedInterfaceState != nil) != (rhs.embeddedInterfaceState != nil) {
                return false
            }
            if lhs.renderedPeer != rhs.renderedPeer {
                return false
            }
            if let lhsPresence = lhs.presence, let rhsPresence = rhs.presence {
                if !lhsPresence.isEqual(to: rhsPresence) {
                    return false
                }
            } else if (lhs.presence != nil) != (rhs.presence != nil) {
                return false
            }
            if lhs.messageCounters != rhs.messageCounters {
                return false
            }
            if lhs.forumTopicData != rhs.forumTopicData {
                return false
            }
            if lhs.topForumTopics != rhs.topForumTopics {
                return false
            }
            if lhs.hasFailed != rhs.hasFailed {
                return false
            }
            if lhs.isContact != rhs.isContact {
                return false
            }
            if lhs.autoremoveTimeout != rhs.autoremoveTimeout {
                return false
            }
            if lhs.storyStats != rhs.storyStats {
                return false
            }
            if lhs.extractedCachedData != rhs.extractedCachedData {
                return false
            }
            
            return true
        }
    }
    
    case MessageEntry(MessageEntryData)
    case HoleEntry(ChatListHole)
    
    public var index: ChatListIndex {
        switch self {
        case let .MessageEntry(entryData):
            return entryData.index
        case let .HoleEntry(hole):
            return ChatListIndex(pinningIndex: nil, messageIndex: hole.index)
        }
    }

    public static func ==(lhs: ChatListEntry, rhs: ChatListEntry) -> Bool {
        switch lhs {
        case let .MessageEntry(entryData):
            if case .MessageEntry(entryData) = rhs {
                return true
            } else {
                return false
            }
        case let .HoleEntry(hole):
            if case .HoleEntry(hole) = rhs {
                return true
            } else {
                return false
            }
        }
    }

    public static func <(lhs: ChatListEntry, rhs: ChatListEntry) -> Bool {
        return lhs.index < rhs.index
    }
}

public struct PeerStoryStats: Equatable {
    public var totalCount: Int
    public var unseenCount: Int
    public var hasUnseenCloseFriends: Bool
    public var hasLiveItems: Bool
    
    public init(totalCount: Int, unseenCount: Int, hasUnseenCloseFriends: Bool, hasLiveItems: Bool) {
        self.totalCount = totalCount
        self.unseenCount = unseenCount
        self.hasUnseenCloseFriends = hasUnseenCloseFriends
        self.hasLiveItems = hasLiveItems
    }
}

func fetchPeerStoryStats(postbox: PostboxImpl, peerId: PeerId) -> PeerStoryStats? {
    guard let topItems = postbox.storyTopItemsTable.get(peerId: peerId) else {
        return nil
    }
    if topItems.id == 0 {
        return nil
    }
    
    var maxSeenId: Int32 = 0
    if let state = postbox.storyPeerStatesTable.get(key: .peer(peerId)) {
        maxSeenId = state.maxSeenId
    }
    
    if topItems.isExact {
        let stats = postbox.storyItemsTable.getStats(peerId: peerId, maxSeenId: maxSeenId)
        return PeerStoryStats(totalCount: stats.total, unseenCount: stats.unseen, hasUnseenCloseFriends: stats.hasUnseenCloseFriends, hasLiveItems: stats.hasLiveItems)
    } else {
        return PeerStoryStats(totalCount: 1, unseenCount: topItems.id > maxSeenId ? 1 : 0, hasUnseenCloseFriends: false, hasLiveItems: topItems.hasLiveItems)
    }
}

enum MutableChatListEntry: Equatable {
    struct MessageEntryData {
        var index: ChatListIndex
        var messages: [Message]
        var readState: ChatListViewReadState?
        var notificationSettings: PeerNotificationSettings?
        var isRemovedFromTotalUnreadCount: Bool
        var displayAsRegularChat: Bool
        var embeddedInterfaceState: StoredPeerChatInterfaceState?
        var renderedPeer: RenderedPeer
        var presence: PeerPresence?
        var messageCounters: [MessageCounterKind: MessageCounterStats]
        var forumTopicData: ChatListForumTopicData?
        var topForumTopics: [ChatListForumTopicData]
        var hasFailedMessages: Bool
        var isContact: Bool
        var autoremoveTimeout: Int32?
        var storyStats: PeerStoryStats?
        var extractedCachedData: AnyHashable?
        
        init(
            index: ChatListIndex,
            messages: [Message],
            readState: ChatListViewReadState?,
            notificationSettings: PeerNotificationSettings?,
            isRemovedFromTotalUnreadCount: Bool,
            displayAsRegularChat: Bool,
            embeddedInterfaceState: StoredPeerChatInterfaceState?,
            renderedPeer: RenderedPeer,
            presence: PeerPresence?,
            messageCounters: [MessageCounterKind: MessageCounterStats],
            forumTopicData: ChatListForumTopicData?,
            topForumTopics: [ChatListForumTopicData],
            hasFailedMessages: Bool,
            isContact: Bool,
            autoremoveTimeout: Int32?,
            storyStats: PeerStoryStats?,
            extractedCachedData: AnyHashable?
        ) {
            self.index = index
            self.messages = messages
            self.readState = readState
            self.notificationSettings = notificationSettings
            self.isRemovedFromTotalUnreadCount = isRemovedFromTotalUnreadCount
            self.displayAsRegularChat = displayAsRegularChat
            self.embeddedInterfaceState = embeddedInterfaceState
            self.renderedPeer = renderedPeer
            self.presence = presence
            self.messageCounters = messageCounters
            self.forumTopicData = forumTopicData
            self.topForumTopics = topForumTopics
            self.hasFailedMessages = hasFailedMessages
            self.isContact = isContact
            self.autoremoveTimeout = autoremoveTimeout
            self.storyStats = storyStats
            self.extractedCachedData = extractedCachedData
        }
    }
    
    case IntermediateMessageEntry(index: ChatListIndex, messageIndex: MessageIndex?)
    case MessageEntry(MessageEntryData)
    case HoleEntry(ChatListHole)
    
    init(_ intermediateEntry: ChatListIntermediateEntry, cachedDataTable: CachedPeerDataTable, readStateTable: MessageHistoryReadStateTable, messageHistoryTable: MessageHistoryTable) {
        switch intermediateEntry {
        case let .message(index, messageIndex):
            self = .IntermediateMessageEntry(index: index, messageIndex: messageIndex)
        case let .hole(hole):
            self = .HoleEntry(hole)
        }
    }
    
    var index: ChatListIndex {
        switch self {
        case let .IntermediateMessageEntry(index, _):
            return index
        case let .MessageEntry(data):
            return data.index
        case let .HoleEntry(hole):
            return ChatListIndex(pinningIndex: nil, messageIndex: hole.index)
        }
    }

    static func ==(lhs: MutableChatListEntry, rhs: MutableChatListEntry) -> Bool {
        if lhs.index != rhs.index {
            return false
        }
        
        switch lhs {
            case .IntermediateMessageEntry:
                switch rhs {
                    case .IntermediateMessageEntry:
                        return true
                    default:
                        return false
                }
            case .MessageEntry:
                switch rhs {
                    case .MessageEntry:
                        return true
                    default:
                        return false
                }
            case .HoleEntry:
                switch rhs {
                    case .HoleEntry:
                        return true
                    default:
                        return false
                }
        }
    }
}

final class MutableChatListViewReplayContext {
    var invalidEarlier: Bool = false
    var invalidLater: Bool = false
    var removedEntries: Bool = false
    
    func empty() -> Bool {
        return !self.removedEntries && !invalidEarlier && !invalidLater
    }
}

private enum ChatListEntryType {
    case message
    case hole
    case groupReference
}

public struct ChatListFilterPredicate {
    public var includePeerIds: Set<PeerId>
    public var excludePeerIds: Set<PeerId>
    public var pinnedPeerIds: [PeerId]
    /// The counter `include`'s last argument tests: whether the chat's key of this kind counts any message (nil without
    /// a kind).
    public var messageCounterKind: MessageCounterKind?
    public var includeAdditionalPeerGroupIds: [PeerGroupId]
    /// OldGram: the predicate only narrows the group being viewed (the 2к17 Messages tab's list without channels), where
    /// a folder's (false) lays the list out as the folder. The view keeps the layout it has with no predicate: the
    /// group's spaces, pinned chats in their pinned places, and in the root list the archive row and the additional
    /// items, whose preview and items leave out the chats the predicate rejects. `includes` reads no group rule, as the
    /// group of every space is the one viewed. `pinnedPeerIds` and `includeAdditionalPeerGroupIds` add no spaces to such
    /// a view, so it is made with none.
    public var keepsGroupLayout: Bool
    public var include: (Peer, Bool, Bool, Bool, Bool?) -> Bool

    // OldGram: `keepsGroupLayout`, false by default, before `include` so that every call made before it compiles as is.
    public init(includePeerIds: Set<PeerId>, excludePeerIds: Set<PeerId>, pinnedPeerIds: [PeerId], messageCounterKind: MessageCounterKind?, includeAdditionalPeerGroupIds: [PeerGroupId], keepsGroupLayout: Bool = false, include: @escaping (Peer, Bool, Bool, Bool, Bool?) -> Bool) {
        self.includePeerIds = includePeerIds
        self.excludePeerIds = excludePeerIds
        self.pinnedPeerIds = pinnedPeerIds
        self.messageCounterKind = messageCounterKind
        self.includeAdditionalPeerGroupIds = includeAdditionalPeerGroupIds
        self.keepsGroupLayout = keepsGroupLayout
        self.include = include
    }
    
    public func includes(peer: Peer, groupId: PeerGroupId, isRemovedFromTotalUnreadCount: Bool, isUnread: Bool, isContact: Bool, messageCounterResult: Bool?) -> Bool {
        if self.pinnedPeerIds.contains(peer.id) {
            return false
        }
        let includePeerId: PeerId
        if let associatedPeerId = peer.associatedPeerId, peer.associatedPeerOverridesIdentity {
            includePeerId = associatedPeerId
        } else {
            includePeerId = peer.id
        }
        if self.excludePeerIds.contains(includePeerId) {
            return false
        }
        if self.includePeerIds.contains(includePeerId) {
            return true
        }
        // OldGram: a predicate that keeps the group's layout is read for the group viewed only, which needs no listing.
        if groupId != .root, !self.keepsGroupLayout {
            if !self.includeAdditionalPeerGroupIds.contains(groupId) {
                return false
            }
        }
        return self.include(peer, isRemovedFromTotalUnreadCount, isUnread, isContact, messageCounterResult)
    }
}

struct MutableChatListAdditionalItemEntry: Equatable {
    public var entry: MutableChatListEntry
    public var info: AdditionalChatListItem
    
    static func ==(lhs: MutableChatListAdditionalItemEntry, rhs: MutableChatListAdditionalItemEntry) -> Bool {
        if lhs.entry != rhs.entry {
            return false
        }
        if !lhs.info.isEqual(to: rhs.info) {
            return false
        }
        return true
    }
}

public struct ChatListAdditionalItemEntry: Equatable {
    public let entry: ChatListEntry
    public let info: AdditionalChatListItem
    
    public static func ==(lhs: ChatListAdditionalItemEntry, rhs: ChatListAdditionalItemEntry) -> Bool {
        if lhs.entry != rhs.entry {
            return false
        }
        if !lhs.info.isEqual(to: rhs.info) {
            return false
        }
        return true
    }
}

func renderAssociatedMediaForPeers(postbox: PostboxImpl, peers: SimpleDictionary<PeerId, Peer>) -> [MediaId: Media] {
    var result: [MediaId: Media] = [:]
    
    for (_, peer) in peers {
        if let associatedMediaIds = peer.associatedMediaIds {
            for id in associatedMediaIds {
                if result[id] == nil {
                    if let media = postbox.messageHistoryTable.getMedia(id) {
                        result[id] = media
                    }
                }
            }
        }
    }
    
    return result
}

func renderAssociatedMediaForPeers(postbox: PostboxImpl, peers: [Peer]) -> [MediaId: Media] {
    var result: [MediaId: Media] = [:]
    
    for peer in peers {
        if let associatedMediaIds = peer.associatedMediaIds {
            for id in associatedMediaIds {
                if result[id] == nil {
                    if let media = postbox.messageHistoryTable.getMedia(id) {
                        result[id] = media
                    }
                }
            }
        }
    }
    
    return result
}

func renderAssociatedMediaForPeers(postbox: PostboxImpl, peers: [PeerId: Peer]) -> [MediaId: Media] {
    var result: [MediaId: Media] = [:]
    
    for (_, peer) in peers {
        if let associatedMediaIds = peer.associatedMediaIds {
            for id in associatedMediaIds {
                if result[id] == nil {
                    if let media = postbox.messageHistoryTable.getMedia(id) {
                        result[id] = media
                    }
                }
            }
        }
    }
    
    return result
}

public struct ChatListViewReadState: Equatable {
    public var state: CombinedPeerReadState
    public var isMuted: Bool
    
    public init(state: CombinedPeerReadState, isMuted: Bool) {
        self.state = state
        self.isMuted = isMuted
    }
}

/// OldGram: the chats whose verdict under `predicate` `transaction` may have changed with no operation on their chat list
/// entries: those whose notification settings, thread summary, cached data or counter key of the predicate's kind
/// changed, the state the view's spaces test their chats on again (`ChatListViewSpaceState.replay`). For the root
/// list's archive row and additional items under a predicate that keeps the group's layout.
private func chatListFilterPredicateRetestedPeerIds(transaction: PostboxTransaction, predicate: ChatListFilterPredicate) -> Set<PeerId> {
    var result = transaction.updatedPeerThreadsSummaries
    result.formUnion(transaction.currentUpdatedPeerNotificationSettings.keys)
    result.formUnion(transaction.currentUpdatedCachedPeerData.keys)
    if let kind = predicate.messageCounterKind {
        for key in transaction.currentUpdatedMessageCounterStats.keys where key.threadId == nil && key.kind == kind {
            result.insert(key.peerId)
        }
    }
    return result
}

/// OldGram: whether `transaction` may have changed `predicate`'s verdict on a chat of a group (the archive) with no
/// operation on the group: the global notification settings changed, or a grouped chat's own state that the view's
/// spaces test their chats on again (`chatListFilterPredicateRetestedPeerIds`).
private func chatListGroupPreviewNeedsRetest(postbox: PostboxImpl, transaction: PostboxTransaction, predicate: ChatListFilterPredicate) -> Bool {
    if transaction.updatedGlobalNotificationSettings {
        return true
    }
    for peerId in chatListFilterPredicateRetestedPeerIds(transaction: transaction, predicate: predicate) {
        if let peerGroupId = postbox.chatListTable.getPeerChatListIndex(peerId: peerId)?.0, peerGroupId != .root {
            return true
        }
    }
    return false
}

final class MutableChatListView {
    let groupId: PeerGroupId
    let filterPredicate: ChatListFilterPredicate?
    private let aroundIndex: ChatListIndex
    private let summaryComponents: ChatListEntrySummaryComponents
    private let extractCachedData: ((CachedPeerData) -> AnyHashable?)?
    fileprivate var groupEntries: [ChatListGroupReferenceEntry]
    private var count: Int
    
    private let spaces: [ChatListViewSpace]
    fileprivate var state: ChatListViewState
    fileprivate var sampledState: ChatListViewSample
    
    private var additionalItemIds = Set<PeerId>()
    private var additionalItems: [AdditionalChatListItem] = []
    fileprivate var additionalItemEntries: [MutableChatListAdditionalItemEntry] = []
    
    private var currentHiddenPeerIds = Set<PeerId>()
    
    private let displaySavedMessagesAsTopicListPreferencesKey: ValueBoxKey
    private(set) var displaySavedMessagesAsTopicList: PreferencesEntry?
    
    private let accountPeerId: PeerId?
    private(set) var accountPeer: Peer?
    
    init(postbox: PostboxImpl, currentTransaction: Transaction, groupId: PeerGroupId, filterPredicate: ChatListFilterPredicate?, aroundIndex: ChatListIndex, count: Int, summaryComponents: ChatListEntrySummaryComponents, extractCachedData: ((CachedPeerData) -> AnyHashable?)?, accountPeerId: PeerId?) {
        self.groupId = groupId
        self.filterPredicate = filterPredicate
        self.aroundIndex = aroundIndex
        self.summaryComponents = summaryComponents
        self.extractCachedData = extractCachedData
        self.accountPeerId = accountPeerId
        
        self.currentHiddenPeerIds = postbox.hiddenChatIds
        
        self.displaySavedMessagesAsTopicListPreferencesKey = postbox.seedConfiguration.displaySavedMessagesAsTopicListPreferencesKey
        
        var spaces: [ChatListViewSpace] = [
            .group(groupId: self.groupId, pinned: .notPinned, predicate: filterPredicate)
        ]
        // OldGram: a predicate that keeps the group's layout reads the group's spaces of no predicate, pinned chats in
        // their pinned places (`ChatListFilterPredicate.keepsGroupLayout`); only a folder's lays out its own.
        if let filterPredicate = self.filterPredicate, !filterPredicate.keepsGroupLayout {
            spaces.append(.group(groupId: self.groupId, pinned: .includePinnedAsUnpinned, predicate: filterPredicate))
            for additionalGroupId in filterPredicate.includeAdditionalPeerGroupIds {
                spaces.append(.group(groupId: additionalGroupId, pinned: .notPinned, predicate: filterPredicate))
                spaces.append(.group(groupId: additionalGroupId, pinned: .includePinnedAsUnpinned, predicate: filterPredicate))
            }
            if !filterPredicate.pinnedPeerIds.isEmpty {
                spaces.append(.peers(peerIds: filterPredicate.pinnedPeerIds, asPinned: true))
            }
        } else {
            spaces.append(.group(groupId: self.groupId, pinned: .includePinned, predicate: filterPredicate))
        }
        self.spaces = spaces
        self.state = ChatListViewState(postbox: postbox, currentTransaction: currentTransaction, spaces: self.spaces, anchorIndex: aroundIndex, summaryComponents: self.summaryComponents, extractCachedData: self.extractCachedData, halfLimit: count)
        self.sampledState = self.state.sample(postbox: postbox, currentTransaction: currentTransaction)
        
        self.count = count
        
        // OldGram: the root list keeps its additional items and archive row with a predicate that keeps the group's
        // layout, as with none, each leaving out the chats the predicate rejects (`reloadAdditionalItemEntries`,
        // `reloadGroups`). The group entries are set first, as the additional items are read by a method now.
        self.groupEntries = []
        if case .root = groupId, self.filterPredicate?.keepsGroupLayout ?? true {
            let items = postbox.additionalChatListItemsTable.get()
            self.additionalItems = items
            self.additionalItemIds = Set(items.map { $0.peerId })
            self.reloadAdditionalItemEntries(postbox: postbox, currentTransaction: currentTransaction)
            self.reloadGroups(postbox: postbox, currentTransaction: currentTransaction)
        }
        
        self.displaySavedMessagesAsTopicList = postbox.preferencesTable.get(key: self.displaySavedMessagesAsTopicListPreferencesKey)
        
        self.accountPeer = self.accountPeerId.flatMap(postbox.peerTable.get)
    }
    
    /// OldGram: `currentTransaction` reads the global notification settings a predicate's test of the archived chats
    /// needs.
    private func reloadGroups(postbox: PostboxImpl, currentTransaction: Transaction) {
        self.groupEntries.removeAll()
        // OldGram: also with a predicate that keeps the group's layout (`ChatListFilterPredicate.keepsGroupLayout`).
        if case .root = self.groupId, self.filterPredicate?.keepsGroupLayout ?? true {
            for groupId in postbox.chatListTable.existingGroups() {
                var foundIndices: [(ChatListIndex, MessageIndex)] = []
                var unpinnedCount = 0
                let maxCount = 8
                // OldGram: with a predicate the preview shows the chats it takes, tested as the view's spaces test theirs,
                // and steps over the others. After `maxRejectedCount` of those it stops, so that a group of rejected chats
                // is not read whole on every reload. The row stays while the group has a chat (`rejectedCount`), as it
                // does with no predicate, its preview then empty.
                let predicate: ((ChatListIntermediateEntry) -> Bool)? = self.filterPredicate.map { mappedChatListFilterPredicate(postbox: postbox, currentTransaction: currentTransaction, groupId: groupId, predicate: $0) }
                let maxRejectedCount = 200
                var rejectedCount = 0
                
                var upperBound: (ChatListIndex, Bool)?
                inner: while true {
                    if let entry = postbox.chatListTable.earlierEntryInfos(groupId: groupId, index: upperBound, messageHistoryTable: postbox.messageHistoryTable, peerChatInterfaceStateTable: postbox.peerChatInterfaceStateTable, count: 1).first {
                        switch entry {
                            case let .message(index, messageIndex):
                                if let messageIndex = messageIndex, !postbox.isChatHidden(peerId: messageIndex.id.peerId) {
                                    // OldGram: a chat the predicate rejects is stepped over (see `maxRejectedCount`).
                                    if let predicate, !predicate(.message(index, messageIndex)) {
                                        rejectedCount += 1
                                        if rejectedCount >= maxRejectedCount {
                                            break inner
                                        }
                                        upperBound = (entry.index, true)
                                        continue inner
                                    }
                                    foundIndices.append((index, messageIndex))
                                    if index.pinningIndex == nil {
                                        unpinnedCount += 1
                                    }
                                    
                                    if unpinnedCount >= maxCount {
                                        break inner
                                    }
                                    
                                    upperBound = (entry.index, true)
                                } else {
                                    upperBound = (entry.index.predecessor, true)
                                }
                            case .hole:
                                upperBound = (entry.index, false)
                        }
                    } else {
                        break inner
                    }
                }
                
                foundIndices.sort(by: { $0.1 > $1.1 })
                if foundIndices.count > maxCount {
                    foundIndices.removeSubrange(maxCount...)
                }
                
                // OldGram: a group whose chats a predicate all rejected keeps its row (`rejectedCount`).
                if !foundIndices.isEmpty || rejectedCount > 0 {
                    var message: Message?
                    var renderedPeers: [ChatListGroupReferencePeer] = []
                    for (index, messageIndex) in foundIndices {
                        if let peer = postbox.peerTable.get(index.messageIndex.id.peerId) {
                            var peers = SimpleDictionary<PeerId, Peer>()
                            peers[peer.id] = peer
                            if let associatedPeerId = peer.associatedPeerId {
                                if let associatedPeer = postbox.peerTable.get(associatedPeerId) {
                                    peers[associatedPeer.id] = associatedPeer
                                }
                            }
                            
                            let renderedPeer = RenderedPeer(peerId: peer.id, peers: peers, associatedMedia: renderAssociatedMediaForPeers(postbox: postbox, peers: peers))
                            
                            let isUnread: Bool
                            if postbox.seedConfiguration.peerSummaryIsThreadBased(peer, peer.associatedPeerId.flatMap(postbox.peerTable.get)).value {
                                let hasUnmutedUnread = postbox.peerThreadsSummaryTable.get(peerId: peer.id)?.hasUnmutedUnread ?? false
                                isUnread = hasUnmutedUnread
                            } else {
                                isUnread = postbox.readStateTable.getCombinedState(peer.id)?.isUnread ?? false
                            }
                            
                            renderedPeers.append(ChatListGroupReferencePeer(peer: renderedPeer, isUnread: isUnread))
                            
                            if foundIndices.count == 1 && message == nil {
                                message = postbox.messageHistoryTable.getMessage(messageIndex).flatMap({ postbox.messageHistoryTable.renderMessage($0, peerTable: postbox.peerTable, threadIndexTable: postbox.messageHistoryThreadIndexTable, storyTable: postbox.storyTable) })
                            }
                        }
                    }
                    
                    self.groupEntries.append(ChatListGroupReferenceEntry(groupId: groupId, message: message, renderedPeers: renderedPeers, unreadState: postbox.groupMessageStatsTable.get(groupId: groupId)))
                }
            }
        }
        
        self.displaySavedMessagesAsTopicList = postbox.preferencesTable.get(key: self.displaySavedMessagesAsTopicListPreferencesKey)
        
        self.accountPeer = self.accountPeerId.flatMap(postbox.peerTable.get)
    }
    
    func refreshDueToExternalTransaction(postbox: PostboxImpl, currentTransaction: Transaction) -> Bool {
        var updated = false
        
        self.state = ChatListViewState(postbox: postbox, currentTransaction: currentTransaction, spaces: self.spaces, anchorIndex: self.aroundIndex, summaryComponents: self.summaryComponents, extractCachedData: self.extractCachedData, halfLimit: self.count)
        self.sampledState = self.state.sample(postbox: postbox, currentTransaction: currentTransaction)
        updated = true
        
        let currentGroupEntries = self.groupEntries
        let currentDisplaySavedMessagesAsTopicList = self.displaySavedMessagesAsTopicList
        let currentAccountPeer = self.accountPeer
        
        // OldGram: `reloadGroups` takes the transaction now.
        self.reloadGroups(postbox: postbox, currentTransaction: currentTransaction)
        
        if self.groupEntries != currentGroupEntries {
            updated = true
        }
        if self.displaySavedMessagesAsTopicList != currentDisplaySavedMessagesAsTopicList {
            updated = true
        }
        if !arePeersEqual(self.accountPeer, currentAccountPeer) {
            updated = true
        }
        
        return updated
    }
    
    func replay(postbox: PostboxImpl, currentTransaction: Transaction, operations: [PeerGroupId: [ChatListOperation]], updatedPeerNotificationSettings: [PeerId: (PeerNotificationSettings?, PeerNotificationSettings)], updatedPeers: [PeerId: Peer], updatedPeerPresences: [PeerId: PeerPresence], transaction: PostboxTransaction, context: MutableChatListViewReplayContext) -> Bool {
        var hasChanges = false
        
        let hiddenChatIds = postbox.hiddenChatIds
        var hasFilterChanges = false
        if hiddenChatIds != self.currentHiddenPeerIds {
            self.currentHiddenPeerIds = hiddenChatIds
            hasFilterChanges = true
        }
        
        if transaction.updatedGlobalNotificationSettings && self.filterPredicate != nil {
            self.state = ChatListViewState(postbox: postbox, currentTransaction: currentTransaction, spaces: self.spaces, anchorIndex: self.aroundIndex, summaryComponents: self.summaryComponents, extractCachedData: self.extractCachedData, halfLimit: self.count)
            self.sampledState = self.state.sample(postbox: postbox, currentTransaction: currentTransaction)
            hasChanges = true
        } else if hasFilterChanges {
            self.state = ChatListViewState(postbox: postbox, currentTransaction: currentTransaction, spaces: self.spaces, anchorIndex: self.aroundIndex, summaryComponents: self.summaryComponents, extractCachedData: self.extractCachedData, halfLimit: self.count)
            self.sampledState = self.state.sample(postbox: postbox, currentTransaction: currentTransaction)
            hasChanges = true
        } else {
            if self.state.replay(postbox: postbox, currentTransaction: currentTransaction, transaction: transaction) {
                self.sampledState = self.state.sample(postbox: postbox, currentTransaction: currentTransaction)
                hasChanges = true
            }
        }
        
        if !transaction.currentPreferencesOperations.isEmpty {
            for operation in transaction.currentPreferencesOperations {
                switch operation {
                case let .update(key, value):
                    if key == self.displaySavedMessagesAsTopicListPreferencesKey {
                        if self.displaySavedMessagesAsTopicList != value {
                            self.displaySavedMessagesAsTopicList = value
                            hasChanges = true
                        }
                    }
                }
            }
        }
        
        if let accountPeerId = self.accountPeerId, transaction.currentUpdatedPeers[accountPeerId] != nil {
            let accountPeer = self.accountPeerId.flatMap(postbox.peerTable.get)
            if !arePeersEqual(self.accountPeer, accountPeer) {
                self.accountPeer = accountPeer
                hasChanges = true
            }
        }
        
        // OldGram: also with a predicate that keeps the group's layout (`ChatListFilterPredicate.keepsGroupLayout`).
        if case .root = self.groupId, self.filterPredicate?.keepsGroupLayout ?? true {
            var invalidatedGroups = false
            for (groupId, groupOperations) in operations {
                if case .group = groupId, !groupOperations.isEmpty {
                    invalidatedGroups = true
                }
            }
            if hasFilterChanges {
                invalidatedGroups = true
            }
            
            if invalidatedGroups {
                // OldGram: `reloadGroups` takes the transaction now.
                self.reloadGroups(postbox: postbox, currentTransaction: currentTransaction)
                hasChanges = true
            } else if let filterPredicate = self.filterPredicate, chatListGroupPreviewNeedsRetest(postbox: postbox, transaction: transaction, predicate: filterPredicate) {
                // OldGram: a predicate's verdict on an archived chat can change with no operation on its group, and the
                // preview is read again then (the reload also reads the unread state the branch below updates). The
                // view reports a change only if the row did change.
                let previousGroupEntries = self.groupEntries
                self.reloadGroups(postbox: postbox, currentTransaction: currentTransaction)
                if self.groupEntries != previousGroupEntries {
                    hasChanges = true
                }
            } else {
                for i in 0 ..< self.groupEntries.count {
                    if let updatedState = transaction.currentUpdatedTotalUnreadSummaries[self.groupEntries[i].groupId] {
                        self.groupEntries[i] = ChatListGroupReferenceEntry(groupId: self.groupEntries[i].groupId, message: self.groupEntries[i].message, renderedPeers: self.groupEntries[i].renderedPeers, unreadState: updatedState)
                        hasChanges = true
                    }
                }
                
                if !transaction.alteredInitialPeerCombinedReadStates.isEmpty {
                    for i in 0 ..< self.groupEntries.count {
                        for j in 0 ..< groupEntries[i].renderedPeers.count {
                            if transaction.alteredInitialPeerCombinedReadStates[groupEntries[i].renderedPeers[j].peer.peerId] != nil {
                                
                                let isUnread: Bool
                                
                                var displayAsRegularChat: Bool = false
                                if let cachedData = postbox.cachedPeerDataTable.get(groupEntries[i].renderedPeers[j].peer.peerId) {
                                    displayAsRegularChat = postbox.seedConfiguration.decodeDisplayPeerAsRegularChat(cachedData)
                                }
                                
                                if let peer = groupEntries[i].renderedPeers[j].peer.peer, postbox.seedConfiguration.peerSummaryIsThreadBased(peer, peer.associatedPeerId.flatMap(postbox.peerTable.get)).value, !displayAsRegularChat {
                                    isUnread = postbox.peerThreadsSummaryTable.get(peerId: peer.id)?.hasUnmutedUnread ?? false
                                } else {
                                    isUnread = postbox.readStateTable.getCombinedState(groupEntries[i].renderedPeers[j].peer.peerId)?.isUnread ?? false
                                }
                                
                                if isUnread != groupEntries[i].renderedPeers[j].isUnread {
                                    var renderedPeers = self.groupEntries[i].renderedPeers
                                    renderedPeers[j] = ChatListGroupReferencePeer(peer: groupEntries[i].renderedPeers[j].peer, isUnread: isUnread)
                                    self.groupEntries[i] = ChatListGroupReferenceEntry(groupId: self.groupEntries[i].groupId, message: self.groupEntries[i].message, renderedPeers: renderedPeers, unreadState: self.groupEntries[i].unreadState)
                                }
                            }
                        }
                    }
                }
            }
        }
        
        var updateAdditionalItems = false
        // OldGram: also with a predicate that keeps the group's layout (`ChatListFilterPredicate.keepsGroupLayout`).
        if case .root = self.groupId, self.filterPredicate?.keepsGroupLayout ?? true, let items = transaction.replacedAdditionalChatListItems {
            self.additionalItems = items
            self.additionalItemIds = Set(items.map { $0.peerId })
            updateAdditionalItems = true
        }
        for peerId in self.additionalItemIds {
            if transaction.currentOperationsByPeerId[peerId] != nil {
                updateAdditionalItems = true
            }
            if transaction.currentUpdatedPeers[peerId] != nil {
                updateAdditionalItems = true
            }
            if transaction.currentUpdatedChatListInclusions[peerId] != nil {
                updateAdditionalItems = true
            }
        }
        // OldGram: with a predicate the items are tested again when its verdict on them may change, as the archive row's
        // preview is, and when the hidden chats change (its test leaves those out too).
        if let filterPredicate = self.filterPredicate, !self.additionalItemIds.isEmpty, transaction.updatedGlobalNotificationSettings || hasFilterChanges || !self.additionalItemIds.isDisjoint(with: chatListFilterPredicateRetestedPeerIds(transaction: transaction, predicate: filterPredicate)) {
            updateAdditionalItems = true
        }
        if updateAdditionalItems {
            // OldGram: read by `reloadAdditionalItemEntries`, which also serves the view's init.
            self.reloadAdditionalItemEntries(postbox: postbox, currentTransaction: currentTransaction)
            hasChanges = true
        }
        return hasChanges
    }
    
    /// OldGram: reads the additional items' entries (the root list's PSA and proxy promo chats) from the table, as the view
    /// did inline before. With a predicate (one that keeps the group's layout: a folder's view has no additional items)
    /// an item whose chat it rejects is left out, tested as the view's spaces test their chats; so is an item whose peer
    /// is not stored yet, which is read again once it is (`currentUpdatedPeers`).
    private func reloadAdditionalItemEntries(postbox: PostboxImpl, currentTransaction: Transaction) {
        let predicate: ((ChatListIntermediateEntry) -> Bool)? = self.filterPredicate.map { mappedChatListFilterPredicate(postbox: postbox, currentTransaction: currentTransaction, groupId: self.groupId, predicate: $0) }
        self.additionalItemEntries.removeAll()
        for item in self.additionalItems {
            if let entry = postbox.chatListTable.getStandalone(peerId: item.peerId, messageHistoryTable: postbox.messageHistoryTable, includeIfNoHistory: item.includeIfNoHistory) {
                if let predicate, !predicate(entry) {
                    continue
                }
                self.additionalItemEntries.append(MutableChatListAdditionalItemEntry(
                    entry: MutableChatListEntry(entry, cachedDataTable: postbox.cachedPeerDataTable, readStateTable: postbox.readStateTable, messageHistoryTable: postbox.messageHistoryTable),
                    info: item
                ))
            }
        }
    }
    
    func complete(postbox: PostboxImpl, context: MutableChatListViewReplayContext) {
        
    }
    
    func firstHole() -> (PeerGroupId, ChatListHole)? {
        return self.sampledState.hole
    }
    
    private func renderEntry(_ entry: MutableChatListEntry, postbox: PostboxImpl) -> MutableChatListEntry? {
        switch entry {
        case let .IntermediateMessageEntry(index, messageIndex):
            var renderedMessages: [Message] = []
            
            if let messageIndex = messageIndex {
                if let messageGroup = postbox.messageHistoryTable.getMessageGroup(at: messageIndex, limit: 10) {
                    renderedMessages.append(contentsOf: messageGroup.compactMap(postbox.renderIntermediateMessage))
                }
            }
            var peers = SimpleDictionary<PeerId, Peer>()
            var notificationSettings: PeerNotificationSettings?
            var presence: PeerPresence?
            var isContact: Bool = false
            if let peer = postbox.peerTable.get(index.messageIndex.id.peerId) {
                peers[peer.id] = peer
                if let associatedPeerId = peer.associatedPeerId {
                    if let associatedPeer = postbox.peerTable.get(associatedPeerId) {
                        peers[associatedPeer.id] = associatedPeer
                    }
                }
                    
                if let associatedPeerId = peer.associatedPeerId, peer.associatedPeerOverridesIdentity {
                    notificationSettings = postbox.peerNotificationSettingsTable.getEffective(associatedPeerId)
                    presence = postbox.peerPresenceTable.get(associatedPeerId)
                    isContact = postbox.contactsTable.isContact(peerId: associatedPeerId)
                } else {
                    notificationSettings = postbox.peerNotificationSettingsTable.getEffective(index.messageIndex.id.peerId)
                    presence = postbox.peerPresenceTable.get(index.messageIndex.id.peerId)
                    isContact = postbox.contactsTable.isContact(peerId: peer.id)
                }
            }
            
            let renderedPeer = RenderedPeer(peerId: index.messageIndex.id.peerId, peers: peers, associatedMedia: renderAssociatedMediaForPeers(postbox: postbox, peers: peers))
            
            var isThreadBased = false
            var threadsArePeers = false
            if let peer = renderedPeer.peer {
                let value = postbox.seedConfiguration.peerSummaryIsThreadBased(peer, peer.associatedPeerId.flatMap(postbox.peerTable.get))
                isThreadBased = value.value
                threadsArePeers = value.threadsArePeers
            }
            
            var forumTopicData: ChatListForumTopicData?
            if let message = renderedMessages.first, let threadId = message.threadId {
                if let info = postbox.messageHistoryThreadIndexTable.get(peerId: message.id.peerId, threadId: threadId) {
                    forumTopicData = ChatListForumTopicData(id: threadId, info: info, threadPeer: threadsArePeers ? postbox.peerTable.get(PeerId(threadId)) : nil)
                }
            }
            
            var topForumTopics: [ChatListForumTopicData] = []
            if let peer = renderedPeer.peer, isThreadBased {
                for item in postbox.messageHistoryThreadIndexTable.fetch(peerId: peer.id, namespace: 0, start: .upperBound, end: .lowerBound, limit: 5) {
                    topForumTopics.append(ChatListForumTopicData(id: item.threadId, info: item.info, threadPeer: threadsArePeers ? postbox.peerTable.get(PeerId(item.threadId)) : nil))
                }
            }
            
            let readState: ChatListViewReadState?
            var displayAsRegularChat: Bool = false
            var autoremoveTimeout: Int32?
            if let cachedData = postbox.cachedPeerDataTable.get(index.messageIndex.id.peerId) {
                autoremoveTimeout = postbox.seedConfiguration.decodeAutoremoveTimeout(cachedData)
                displayAsRegularChat = postbox.seedConfiguration.decodeDisplayPeerAsRegularChat(cachedData)
            }
            
            if isThreadBased, !displayAsRegularChat {
                let summary = postbox.peerThreadsSummaryTable.get(peerId: index.messageIndex.id.peerId)
                var count: Int32 = 0
                var isMuted: Bool = false
                if let summary = summary {
                    count = summary.totalUnreadCount
                    if count > 0 {
                        isMuted = !summary.hasUnmutedUnread
                    }
                }
                readState = ChatListViewReadState(state: CombinedPeerReadState(states: [(0, .idBased(maxIncomingReadId: 1, maxOutgoingReadId: 0, maxKnownId: 0, count: count, markedUnread: false))]), isMuted: isMuted)
            } else {
                readState = postbox.readStateTable.getCombinedState(index.messageIndex.id.peerId).flatMap { state -> ChatListViewReadState in
                    return ChatListViewReadState(state: state, isMuted: false)
                }
            }
            
            let storyStats = fetchPeerStoryStats(postbox: postbox, peerId: index.messageIndex.id.peerId)
            
            var extractedCachedData: AnyHashable?
            if let extractCachedData = self.extractCachedData {
                extractedCachedData = postbox.cachedPeerDataTable.get(index.messageIndex.id.peerId).flatMap(extractCachedData)
            }
            
            return .MessageEntry(MutableChatListEntry.MessageEntryData(
                index: index,
                messages: renderedMessages,
                readState: readState,
                notificationSettings: notificationSettings,
                isRemovedFromTotalUnreadCount: false,
                displayAsRegularChat: displayAsRegularChat,
                embeddedInterfaceState: postbox.peerChatInterfaceStateTable.get(index.messageIndex.id.peerId),
                renderedPeer: renderedPeer,
                presence: presence,
                messageCounters: [:],
                forumTopicData: forumTopicData,
                topForumTopics: topForumTopics,
                hasFailedMessages: postbox.messageHistoryFailedTable.contains(peerId: index.messageIndex.id.peerId),
                isContact: isContact,
                autoremoveTimeout: autoremoveTimeout,
                storyStats: storyStats,
                extractedCachedData: extractedCachedData
            ))
        default:
            return nil
        }
    }
    
    func render(postbox: PostboxImpl) {
        for i in 0 ..< self.additionalItemEntries.count {
            if let updatedEntry = self.renderEntry(self.additionalItemEntries[i].entry, postbox: postbox) {
                self.additionalItemEntries[i].entry = updatedEntry
            }
        }
    }
}

public final class ChatListView {
    public let groupId: PeerGroupId
    public let additionalItemEntries: [ChatListAdditionalItemEntry]
    public let entries: [ChatListEntry]
    public let groupEntries: [ChatListGroupReferenceEntry]
    public let earlierIndex: ChatListIndex?
    public let laterIndex: ChatListIndex?
    public let displaySavedMessagesAsTopicList: PreferencesEntry?
    public let accountPeer: Peer?
    
    init(_ mutableView: MutableChatListView) {
        self.groupId = mutableView.groupId
        
        var entries: [ChatListEntry] = []
        for entry in mutableView.sampledState.entries {
            switch entry {
            case let .MessageEntry(entryData):
                if let peer = entryData.renderedPeer.peer, peer.id.namespace._internalGetInt32Value() == 2, let associatedPeerId = peer.associatedPeerId, associatedPeerId.namespace._internalGetInt32Value() == 0 {
                    continue
                }
                
                let index = entryData.index
                let messages = entryData.messages
                let readState = entryData.readState
                let forumTopicData = entryData.displayAsRegularChat ? nil : entryData.forumTopicData
                
                entries.append(.MessageEntry(ChatListEntry.MessageEntryData(
                    index: index,
                    messages: messages,
                    readState: readState,
                    isRemovedFromTotalUnreadCount: entryData.isRemovedFromTotalUnreadCount,
                    embeddedInterfaceState: entryData.embeddedInterfaceState,
                    renderedPeer: entryData.renderedPeer,
                    presence: entryData.presence,
                    messageCounters: entryData.messageCounters,
                    forumTopicData: forumTopicData,
                    topForumTopics: entryData.displayAsRegularChat ? [] : entryData.topForumTopics,
                    hasFailed: entryData.hasFailedMessages,
                    isContact: entryData.isContact,
                    autoremoveTimeout: entryData.autoremoveTimeout,
                    storyStats: entryData.storyStats,
                    extractedCachedData: entryData.extractedCachedData
                )))
            case let .HoleEntry(hole):
                entries.removeAll()
                entries.append(.HoleEntry(hole))
            case .IntermediateMessageEntry:
                assertionFailure()
            }
        }
        
        self.entries = entries
        self.earlierIndex = mutableView.sampledState.lower?.index
        self.laterIndex = mutableView.sampledState.upper?.index
        
        self.groupEntries = mutableView.groupEntries
        
        var additionalItemEntries: [ChatListAdditionalItemEntry] = []
        for entry in mutableView.additionalItemEntries {
            switch entry.entry {
            case let .MessageEntry(entryData):
                additionalItemEntries.append(ChatListAdditionalItemEntry(
                    entry: .MessageEntry(ChatListEntry.MessageEntryData(
                        index: entryData.index,
                        messages: entryData.messages,
                        readState: entryData.readState,
                        isRemovedFromTotalUnreadCount: entryData.isRemovedFromTotalUnreadCount,
                        embeddedInterfaceState: entryData.embeddedInterfaceState,
                        renderedPeer: entryData.renderedPeer,
                        presence: entryData.presence,
                    messageCounters: entryData.messageCounters,
                        forumTopicData: entryData.displayAsRegularChat ? nil : entryData.forumTopicData,
                        topForumTopics: entryData.displayAsRegularChat ? [] : entryData.topForumTopics,
                        hasFailed: entryData.hasFailedMessages,
                        isContact: entryData.isContact,
                        autoremoveTimeout: entryData.autoremoveTimeout,
                        storyStats: entryData.storyStats,
                        extractedCachedData: entryData.extractedCachedData
                    )),
                    info: entry.info
                ))
            case .HoleEntry:
                assertionFailure()
            case .IntermediateMessageEntry:
                assertionFailure()
            }
        }
        
        self.additionalItemEntries = additionalItemEntries
        self.displaySavedMessagesAsTopicList = mutableView.displaySavedMessagesAsTopicList
        self.accountPeer = mutableView.accountPeer
    }
}
