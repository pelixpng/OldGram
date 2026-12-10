import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the reactions to the account's own stories, for the 2к17 Notifications tab (NotificationsEvents2k17): the reference's
// "liked your photo", one row for each person who reacted to a story (any reaction counts as a like).
//
// Telegram lists who viewed a story, and how they reacted, only while the server keeps the story's viewers list
// (EngineStoryItem.Views.hasList): for everyone while the story is active and for 24 hours after it expires, for Premium
// owners for their expired and saved stories too. The story viewer decides nothing itself; neither does this. So:
// 1. the account's stories, active and expired, newest first: the archive's first page (PeerStoryListContext with
//    isArchived, 100 stories), once the server's answer (or its failure, then the cached page) is in;
// 2. of those, the ones with a viewers list and at least one reaction, not pending and not live streams: the newest
//    `maxStories` only (a cap on the requests: a Premium owner has a list on every story);
// 3. for each, the first page of its viewers list sorted with the reactions first, as the story viewer asks for it
//    (EngineStoryViewListContext, .reactionsFirst): its viewers who reacted. The page has 50 viewers, so a story with
//    more than 50 reactions shows its first 50 (the cap on the rest).
// A row's date is the view's: Telegram's list has no date of its own for the reaction.
//
// Both contexts work on the main queue and are kept only while their request runs (their state subscriptions do not
// keep them, and releasing one cancels its request). A viewers list's first state is a placeholder, with no viewers
// and nothing more to load, which looks just like an answer with nobody in it: it is skipped. Offline, the requests
// wait rather than fail: then nothing is loaded until the network is back.

/// A reaction to one of the account's stories: who reacted, and when they viewed it.
struct StoryReaction2k17: Equatable {
    /// The story.
    let story: EngineStoryItem
    /// The account's reference, for the story's thumbnail (NotificationsThumbnail2k17.story); nil if unknown.
    let accountPeerReference: PeerReference?
    /// The person who reacted.
    let peer: EnginePeer
    /// When they viewed the story (seconds since 1970).
    let timestamp: Int32
}

/// The reactions to the account's stories, newest first, for one screen. Main thread only.
final class StoryReactions2k17 {
    /// What is known: the reactions, and whether a load has finished (false until the first one has).
    struct State: Equatable {
        let reactions: [StoryReaction2k17]
        let isLoaded: Bool
    }

    /// The most stories whose viewers are asked for at each load: the newest with a list and a reaction.
    static let maxStories: Int = 10
    /// A load is not made again within this many seconds of the last one: the tab may be shown again and again.
    static let minimumReloadInterval: Double = 30.0

    private let context: AccountContext
    /// The stories' list, while its request runs.
    private var storyList: PeerStoryListContext?
    private let storyListStateDisposable = MetaDisposable()
    /// The viewers lists, by story id, while their requests run.
    private var viewLists: [Int32: EngineStoryViewListContext] = [:]
    private var viewListDisposables: [Int32: Disposable] = [:]
    /// The reactions to each story, as last loaded. A story's stay while its list is loaded again.
    private var reactionsByStory: [Int32: [StoryReaction2k17]] = [:]
    private var isLoaded = false
    /// When the last load began (CFAbsoluteTimeGetCurrent(), which goes on while the device sleeps, unlike its uptime),
    /// nil before the first. A clock set back to before it does not hold the reloads off.
    private var lastLoadTime: Double?
    private let statePromise = ValuePromise<State>(State(reactions: [], isLoaded: false), ignoreRepeated: true)

    /// The reactions, newest first, and whether a load has finished. Delivered on the main queue.
    var state: Signal<State, NoError> {
        return self.statePromise.get()
    }

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        self.storyListStateDisposable.dispose()
        for (_, disposable) in self.viewListDisposables {
            disposable.dispose()
        }
    }

    /// Loads the reactions again: not while a load runs, nor within minimumReloadInterval of the last one. The
    /// reactions known stay until the new ones are in.
    func reload() {
        if self.storyList != nil || !self.viewLists.isEmpty {
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        if let lastLoadTime = self.lastLoadTime, now >= lastLoadTime, now - lastLoadTime < StoryReactions2k17.minimumReloadInterval {
            return
        }
        self.lastLoadTime = now

        let storyList = PeerStoryListContext(account: self.context.account, peerId: self.context.account.peerId, isArchived: true, folderId: nil)
        self.storyList = storyList
        // The completion runs once the server's first page is in, or its request failed (the cached page then stays),
        // on the list's queue, the main one, inside the list's own call: what follows is done on the next turn.
        storyList.loadMore(completion: { [weak self, weak storyList] in
            Queue.mainQueue().justDispatch {
                guard let self, let storyList, self.storyList === storyList else {
                    return
                }
                self.storyListLoaded(storyList)
            }
        })
    }

    /// The stories' list has its page (the server's, or the cached one if the request failed): reads it.
    private func storyListLoaded(_ storyList: PeerStoryListContext) {
        self.storyListStateDisposable.set((storyList.state
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self, weak storyList] state in
            guard let self, let storyList, self.storyList === storyList else {
                return
            }
            // The list is released on the next turn, not inside its own call.
            Queue.mainQueue().justDispatch {
                let _ = storyList
            }
            self.storyList = nil
            self.storiesLoaded(state)
        }))
    }

    /// The stories are in: asks for the viewers of the ones with reactions.
    private func storiesLoaded(_ listState: StoryListContextState) {
        let accountPeerReference = listState.peerReference
        var candidates: [(story: EngineStoryItem, views: EngineStoryItem.Views)] = []
        for item in listState.items {
            let story = item.storyItem
            guard !story.isPending, let views = story.views, views.hasList, views.reactedCount > 0 else {
                continue
            }
            if case .liveStream = story.media {
                continue
            }
            candidates.append((story: story, views: views))
        }
        candidates.sort(by: { $0.story.timestamp > $1.story.timestamp })
        if candidates.count > StoryReactions2k17.maxStories {
            candidates.removeLast(candidates.count - StoryReactions2k17.maxStories)
        }

        // The stories no longer asked for lose their reactions.
        let candidateIds = Set(candidates.map { $0.story.id })
        for storyId in Array(self.reactionsByStory.keys) where !candidateIds.contains(storyId) {
            self.reactionsByStory.removeValue(forKey: storyId)
        }
        if candidates.isEmpty {
            self.finishLoad()
            return
        }

        let accountPeerId = self.context.account.peerId
        for candidate in candidates {
            let storyId = candidate.story.id
            let story = candidate.story
            let viewList = self.context.engine.messages.storyViewList(peerId: accountPeerId, id: storyId, views: candidate.views, listMode: .everyone, sortMode: .reactionsFirst)
            self.viewLists[storyId] = viewList
            // The first state is the placeholder (see above); the second is the server's first page, or its failure.
            self.viewListDisposables[storyId] = (viewList.state
            |> take(2)
            |> takeLast).start(next: { [weak self, weak viewList] state in
                guard let self, let viewList, self.viewLists[storyId] === viewList else {
                    return
                }
                self.viewListLoaded(story: story, accountPeerReference: accountPeerReference, state: state)
            })
        }
    }

    /// A story's first page of viewers is in: its reactions replace the story's.
    private func viewListLoaded(story: EngineStoryItem, accountPeerReference: PeerReference?, state: EngineStoryViewListContext.State) {
        var reactions: [StoryReaction2k17] = []
        for item in state.items {
            if case let .view(view) = item, view.reaction != nil {
                reactions.append(StoryReaction2k17(story: story, accountPeerReference: accountPeerReference, peer: view.peer, timestamp: view.timestamp))
            }
        }
        // A page with no viewers at all, for a story that was viewed and reacted to, is a failed request: the reactions
        // known for the story stay.
        if !state.items.isEmpty || self.reactionsByStory[story.id] == nil {
            self.reactionsByStory[story.id] = reactions
        }

        // The list is released on the next turn, not inside its own call.
        let storyId = story.id
        if let viewList = self.viewLists[storyId] {
            Queue.mainQueue().justDispatch {
                let _ = viewList
            }
        }
        self.viewLists.removeValue(forKey: storyId)
        self.viewListDisposables.removeValue(forKey: storyId)?.dispose()

        if self.viewLists.isEmpty {
            self.finishLoad()
        } else {
            self.publish()
        }
    }

    /// The load is over.
    private func finishLoad() {
        self.isLoaded = true
        self.publish()
    }

    /// The reactions known, newest first (the same person on two stories is two rows).
    private func publish() {
        var reactions: [StoryReaction2k17] = []
        for (_, storyReactions) in self.reactionsByStory {
            reactions.append(contentsOf: storyReactions)
        }
        reactions.sort(by: { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp > rhs.timestamp
            }
            if lhs.story.id != rhs.story.id {
                return lhs.story.id > rhs.story.id
            }
            return lhs.peer.id < rhs.peer.id
        })
        self.statePromise.set(State(reactions: reactions, isLoaded: self.isLoaded))
    }
}
