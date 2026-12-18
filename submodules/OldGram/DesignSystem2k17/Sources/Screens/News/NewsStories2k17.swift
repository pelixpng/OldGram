import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the stories at the head of the News tab (NewsScreen2k17), for the title menu's two feeds. «Новости»: the
// account's own, if it has any up, then the stories of the people and channels it follows, in Telegram's order (the
// unseen first), without the ones Telegram keeps in its archive (hidden) and without those of a peer whose chat is in
// the archive. «Архив»: those two, Telegram's hidden ones and the archived chats' peers', in Telegram's order. The list
// follows Telegram's story subscriptions and the chats' places as they change: a story seen in the viewer loses its
// ring when the viewer closes, a chat archived takes its stories to the archive's row.

/// One column of the stories row after the camera.
struct NewsStory2k17: Equatable {
    let peer: EnginePeer
    /// Whether the account's own stories (named «Вы» rather than by the account's name).
    let isAccount: Bool
    /// Whether one of the peer's stories has not been seen: the ring and the blue name.
    let hasUnseen: Bool
    /// Whether Telegram keeps the peer's stories in its archive (its hidden story subscriptions): the story viewer reads
    /// them from that list (NewsStoriesViewerContent2k17).
    let isHidden: Bool
}

/// Telegram's story subscriptions for the stories row of one of the News tab's feeds. Main thread only.
final class NewsStories2k17 {
    /// The columns after the camera, nil before Telegram's first answer.
    private(set) var stories: [NewsStory2k17]?
    /// How many stories the account has up, against Telegram's limit when the camera is pressed.
    private(set) var accountStoryCount: Int = 0
    /// Called on the main thread when `stories` change.
    var updated: (() -> Void)?

    /// The archive's row rather than the news'.
    let isArchive: Bool
    private let accountPeerId: EnginePeer.Id
    private var disposable: Disposable?

    /// `archived`: the archive's row (Telegram's hidden story subscriptions and the archived chats' peers').
    init(context: AccountContext, archived: Bool) {
        self.isArchive = archived
        let accountPeerId = context.account.peerId
        self.accountPeerId = accountPeerId
        let engine = context.engine

        // The stories not hidden, and which of their peers have their chats in the archive.
        let visible = engine.messages.storySubscriptions(isHidden: false)
        |> mapToSignal { subscriptions -> Signal<(EngineStorySubscriptions, Set<EnginePeer.Id>), NoError> in
            let peerIds = subscriptions.items.map { $0.peer.id }.filter { $0 != accountPeerId }
            if peerIds.isEmpty {
                return .single((subscriptions, Set()))
            }
            return engine.data.subscribe(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Messages.ChatListGroup(id: $0) }))
            |> map { groups -> Set<EnginePeer.Id> in
                var archivedIds = Set<EnginePeer.Id>()
                for (peerId, group) in groups {
                    if group == .archive {
                        archivedIds.insert(peerId)
                    }
                }
                return archivedIds
            }
            |> distinctUntilChanged
            |> map { archivedIds -> (EngineStorySubscriptions, Set<EnginePeer.Id>) in
                return (subscriptions, archivedIds)
            }
        }

        if archived {
            self.disposable = (combineLatest(visible, engine.messages.storySubscriptions(isHidden: true))
            |> deliverOnMainQueue).start(next: { [weak self] visible, hidden in
                self?.applyArchive(visible: visible.0, archivedIds: visible.1, hidden: hidden)
            })
        } else {
            self.disposable = (visible
            |> deliverOnMainQueue).start(next: { [weak self] visible in
                self?.applyNews(subscriptions: visible.0, archivedIds: visible.1)
            })
        }
    }

    deinit {
        self.disposable?.dispose()
    }

    /// The news' row: the account's column, then the peers not hidden whose chats are not in the archive.
    private func applyNews(subscriptions: EngineStorySubscriptions, archivedIds: Set<EnginePeer.Id>) {
        var stories: [NewsStory2k17] = []
        if let accountItem = subscriptions.accountItem {
            self.accountStoryCount = accountItem.storyCount
            // The account's own column only while it has a story up (or one being posted): the camera is always first.
            if accountItem.storyCount != 0 || accountItem.hasPending {
                stories.append(NewsStory2k17(peer: accountItem.peer, isAccount: true, hasUnseen: false, isHidden: false))
            }
        } else {
            self.accountStoryCount = 0
        }
        for item in subscriptions.items {
            if item.peer.id == self.accountPeerId || archivedIds.contains(item.peer.id) {
                continue
            }
            stories.append(NewsStory2k17(peer: item.peer, isAccount: false, hasUnseen: item.hasUnseen, isHidden: false))
        }
        self.set(stories)
    }

    /// The archive's row: Telegram's hidden peers and the peers not hidden whose chats are in the archive, together in
    /// Telegram's order (the one its subscriptions are sorted in). No account column: the account's stories are the
    /// news'.
    private func applyArchive(visible: EngineStorySubscriptions, archivedIds: Set<EnginePeer.Id>, hidden: EngineStorySubscriptions) {
        var items: [(item: EngineStorySubscriptions.Item, isHidden: Bool)] = []
        var seenIds = Set<EnginePeer.Id>()
        for item in hidden.items where item.peer.id != self.accountPeerId {
            if seenIds.insert(item.peer.id).inserted {
                items.append((item, true))
            }
        }
        for item in visible.items where item.peer.id != self.accountPeerId && archivedIds.contains(item.peer.id) {
            if seenIds.insert(item.peer.id).inserted {
                items.append((item, false))
            }
        }
        items.sort(by: { lhs, rhs in
            return newsStories2k17IsOrderedBefore(lhs.item, rhs.item)
        })
        self.set(items.map { NewsStory2k17(peer: $0.item.peer, isAccount: false, hasUnseen: $0.item.hasUnseen, isHidden: $0.isHidden) })
    }

    private func set(_ stories: [NewsStory2k17]) {
        if self.stories != stories {
            self.stories = stories
            self.updated?()
        }
    }
}

/// Telegram's order of story subscriptions (TelegramEngine.Messages.storySubscriptions): unseen, live or pending first,
/// then service peers, then Premium ones, then the newest story first, then by peer id.
private func newsStories2k17IsOrderedBefore(_ lhs: EngineStorySubscriptions.Item, _ rhs: EngineStorySubscriptions.Item) -> Bool {
    let lhsUnseenOrPending = lhs.hasUnseen || lhs.hasLiveItems || lhs.hasPending
    let rhsUnseenOrPending = rhs.hasUnseen || rhs.hasLiveItems || rhs.hasPending
    if lhsUnseenOrPending != rhsUnseenOrPending {
        return lhsUnseenOrPending
    }
    if lhs.peer.isService != rhs.peer.isService {
        return lhs.peer.isService
    }
    if lhs.peer.isPremium != rhs.peer.isPremium {
        return lhs.peer.isPremium
    }
    if lhs.lastTimestamp != rhs.lastTimestamp {
        return lhs.lastTimestamp > rhs.lastTimestamp
    }
    return lhs.peer.id < rhs.peer.id
}
