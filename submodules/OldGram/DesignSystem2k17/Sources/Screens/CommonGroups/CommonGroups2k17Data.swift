import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the data of the 2к17 «Общие группы» (CommonGroups2k17Screen): the groups the account and a person (or a bot)
// are both in, as Telegram's profile lists them (GroupsInCommonContext, `messages.getCommonChats`): the cache's list
// first, then the server's pages, read on to the end (up to `readLimit` groups) as soon as each one is in, since the
// list is short and the screen shows it all.

/// The groups in common, as the screen shows them.
struct CommonGroups2k17State: Equatable {
    var groups: [GroupsCommunity2k17] = []
    /// True until the server's first page is in (the cache's list may show meanwhile).
    var isLoading: Bool = true
}

/// The groups in common with a person. Main thread only.
final class CommonGroups2k17Data {
    /// The reading of the next pages stops past this many groups.
    private static let readLimit: Int = 1000

    private let groupsContext: GroupsInCommonContext
    private var disposable: Disposable?

    private(set) var state = CommonGroups2k17State()
    /// The state changed.
    var updated: (() -> Void)?

    init(context: AccountContext, peerId: EnginePeer.Id) {
        let groupsContext = GroupsInCommonContext(account: context.account, peerId: peerId)
        self.groupsContext = groupsContext

        self.disposable = (groupsContext.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            var groups: [GroupsCommunity2k17] = []
            var seenIds = Set<EnginePeer.Id>()
            for renderedPeer in state.peers {
                guard let peer = renderedPeer.peer.flatMap(EnginePeer.init), !seenIds.contains(peer.id), let community = groupsScreen2k17Community(peer: peer, memberCount: nil) else {
                    continue
                }
                seenIds.insert(peer.id)
                groups.append(community)
            }
            var isLoading = false
            switch state.dataState {
            case .loading:
                isLoading = true
            case let .ready(canLoadMore):
                if canLoadMore && groups.count < CommonGroups2k17Data.readLimit {
                    // The next page at once (on the next turn: the context sends its new state from inside loadMore):
                    // the screen shows the whole list, which is short. The context asks only while it is not reading.
                    DispatchQueue.main.async { [weak self] in
                        self?.groupsContext.loadMore()
                    }
                }
            }
            let updated = CommonGroups2k17State(groups: groups, isLoading: isLoading && groups.isEmpty)
            if updated != self.state {
                self.state = updated
                self.updated?()
            }
        })
    }

    deinit {
        self.disposable?.dispose()
    }
}
