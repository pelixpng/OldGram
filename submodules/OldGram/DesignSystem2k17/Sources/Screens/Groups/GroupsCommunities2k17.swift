import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the data of the 2к17 Groups screen (GroupsScreen2k17): the account's channels and groups, live, in two
// lists, and the global search's public channels and groups.
//
// - The lists come from the account's chat lists, the main one and the archive (TelegramEngine.messages.chatList; chats
//   in folders are in the main one), subscribed to for as long as the screen exists: an open chat list view is also
//   what makes Telegram fetch its missing pages from the server, so a fresh install fills in while the screen is open.
//   The window covers every kind of chat (private ones too), so it is large, and taken again twice as large while
//   either list says there is more beyond it. Every change of either chat list (a new message anywhere) brings both
//   again: the communities are picked out of them off the main thread, and the screen hears of it only when they
//   changed.
// - "Subscriptions" are the broadcast channels the account is a member of, its own included. "Managed" are the
//   broadcast channels, supergroups and basic groups the account created or is an admin of. A group where the account
//   is only a member is in neither: it lives in the Messages tab. Channels' direct-message chats (monoforums) and
//   communities are left out; so are the channels of a community the user collapsed, which Telegram keeps out of the
//   chat lists.
// - The order is the chat lists': the main list from its top (the pinned chats first), then the archive.
// - The global search (GroupsGlobalSearch2k17) is Telegram's server search of public chats (contacts.search), as
//   Telegram's own chat search runs it, 0.3 s after the query stops changing; only its public channels and groups are
//   kept, with the subscriber or member count the server sends.

/// A channel or a group as the Groups list shows and searches it.
struct GroupsCommunity2k17: Equatable {
    let peer: EnginePeer
    let title: String
    /// A broadcast channel; a supergroup or a basic group otherwise.
    let isChannel: Bool
    /// Whether it has a username, which makes it open to anyone.
    let isPublic: Bool
    /// How many subscribe to the channel or are in the group: known for the global search's results only (a chat's
    /// count is stored only once its full info was fetched, so the account's own lists would show it for a few rows
    /// only).
    let memberCount: Int?
    /// The words of the title and of the usernames, lowercased with ё as е: a search word matches their beginnings.
    let searchWords: [String]
}

/// The account's communities, as the two lists show them.
struct GroupsCommunityLists2k17: Equatable {
    /// The broadcast channels the account is a member of.
    let subscriptions: [GroupsCommunity2k17]
    /// The channels and groups the account created or is an admin of.
    let managed: [GroupsCommunity2k17]
    /// Whether either chat list has yet to load its top (a fresh store): an empty list may not be empty then.
    let isLoading: Bool
    /// Whether either chat list has more chats beyond the window taken.
    let hasMore: Bool
}

/// The community a list shows for `peer`, with its count if known; nil for a peer that is not a channel or a group, and
/// for a channel's direct-message chat.
func groupsScreen2k17Community(peer: EnginePeer, memberCount: Int?) -> GroupsCommunity2k17? {
    let title: String
    let isChannel: Bool
    switch peer {
    case let .channel(channel):
        if channel.flags.contains(.isMonoforum) {
            return nil
        }
        title = channel.title
        if case .broadcast = channel.info {
            isChannel = true
        } else {
            isChannel = false
        }
    case let .legacyGroup(group):
        title = group.title
        isChannel = false
    case .user, .community, .secretChat:
        return nil
    }
    var searchWords = friendsScreen2k17SearchWords(title)
    if case let .title(_, addressNames) = peer.indexName {
        for addressName in addressNames {
            searchWords.append(contentsOf: friendsScreen2k17SearchWords(addressName))
        }
    }
    return GroupsCommunity2k17(
        peer: peer,
        title: title,
        isChannel: isChannel,
        isPublic: peer.addressName != nil,
        memberCount: memberCount,
        searchWords: searchWords
    )
}

/// Whether every word of the query begins a word of the community's title or usernames (Friends' matching). An empty
/// query matches every community.
func groupsScreen2k17Matches(_ community: GroupsCommunity2k17, queryWords: [String]) -> Bool {
    for queryWord in queryWords {
        if !community.searchWords.contains(where: { word in
            return word.hasPrefix(queryWord)
        }) {
            return false
        }
    }
    return true
}

/// Which of the lists `peer` belongs in: the subscriptions (a broadcast channel the account is in), the managed ones (a
/// channel or group it created or administers); neither for anything else.
private func groupsScreen2k17Membership(_ peer: EnginePeer) -> (isSubscription: Bool, isManaged: Bool) {
    switch peer {
    case let .channel(channel):
        // A channel the account left or was removed from is not in the chat list; checked all the same.
        if channel.participationStatus != .member || channel.flags.contains(.isMonoforum) {
            return (false, false)
        }
        let isAdmin = channel.flags.contains(.isCreator) || channel.adminRights != nil
        if case .broadcast = channel.info {
            return (true, isAdmin)
        } else {
            return (false, isAdmin)
        }
    case let .legacyGroup(group):
        // A basic group left, or migrated to a supergroup (deactivated), is not one of the account's.
        if group.membership != .Member || group.flags.contains(.deactivated) {
            return (false, false)
        }
        switch group.role {
        case .creator, .admin:
            return (false, true)
        case .member:
            return (false, false)
        }
    case .user, .community, .secretChat:
        return (false, false)
    }
}

/// The lists for the main chat list and the archive: each from its top (EngineChatList's items are in ascending order,
/// the top last), the main one first. A peer is listed once.
private func groupsScreen2k17Lists(root: EngineChatList, archive: EngineChatList) -> GroupsCommunityLists2k17 {
    var subscriptions: [GroupsCommunity2k17] = []
    var managed: [GroupsCommunity2k17] = []
    var seenIds = Set<EnginePeer.Id>()
    for chatList in [root, archive] {
        for item in chatList.items.reversed() {
            guard let peer = item.renderedPeer.peer else {
                continue
            }
            let membership = groupsScreen2k17Membership(peer)
            if !membership.isSubscription && !membership.isManaged {
                continue
            }
            if !seenIds.insert(peer.id).inserted {
                continue
            }
            guard let community = groupsScreen2k17Community(peer: peer, memberCount: nil) else {
                continue
            }
            if membership.isSubscription {
                subscriptions.append(community)
            }
            if membership.isManaged {
                managed.append(community)
            }
        }
    }
    return GroupsCommunityLists2k17(
        subscriptions: subscriptions,
        managed: managed,
        isLoading: root.isLoading || archive.isLoading,
        hasMore: root.hasEarlier || archive.hasEarlier
    )
}

/// The account's channels and groups in the two lists, live. Main thread only.
final class GroupsCommunities2k17 {
    /// The chats taken from the top of each chat list at first; twice as many each time either list has more.
    private static let initialCount = 3000

    private let context: AccountContext
    private let disposable = MetaDisposable()
    /// The chats taken from each chat list now.
    private var count = GroupsCommunities2k17.initialCount

    /// The lists; nil before the chat lists first came.
    private(set) var lists: GroupsCommunityLists2k17?
    /// The lists changed.
    var updated: (() -> Void)?

    /// Whether both lists are known in full: they came, neither chat list is loading its top, and neither has more to
    /// take. An empty list says so only then.
    var isLoaded: Bool {
        guard let lists = self.lists else {
            return false
        }
        return !lists.isLoading && !lists.hasMore
    }

    init(context: AccountContext) {
        self.context = context
        self.subscribe()
    }

    deinit {
        self.disposable.dispose()
    }

    /// Subscribes to both chat lists with the current window, replacing the previous subscription; the lists shown stay
    /// until the new ones come.
    private func subscribe() {
        let messages = self.context.engine.messages
        let signal = combineLatest(
            messages.chatList(group: .root, count: self.count),
            messages.chatList(group: .archive, count: self.count)
        )
        |> map { root, archive -> GroupsCommunityLists2k17 in
            return groupsScreen2k17Lists(root: root, archive: archive)
        }
        |> distinctUntilChanged
        |> deliverOnMainQueue
        self.disposable.set(signal.start(next: { [weak self] lists in
            self?.update(lists: lists)
        }))
    }

    private func update(lists: GroupsCommunityLists2k17) {
        self.lists = lists
        if lists.hasMore {
            // Chats beyond the window: a larger one, which brings the lists again.
            self.count *= 2
            self.subscribe()
        }
        self.updated?()
    }
}

/// The global search's results for the query typed: Telegram's server search of public chats, the channels and groups
/// of it, live as the query changes. Main thread only.
final class GroupsGlobalSearch2k17 {
    /// How long the query has to stay as it is before it is sent: Telegram's own chat search waits as long.
    private static let searchDelay: Double = 0.3

    private let context: AccountContext
    private let disposable = MetaDisposable()
    /// The query searched, trimmed; empty for none.
    private var query = ""

    /// The results of the last search that answered, in the server's order; empty while there is no query. They stay
    /// while the next query is being searched.
    private(set) var results: [GroupsCommunity2k17] = []
    /// Whether a query is being searched and has not answered yet.
    private(set) var isSearching = false
    /// The results, or whether a search is running, changed.
    var updated: (() -> Void)?

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        self.disposable.dispose()
    }

    /// Searches `query` once it has stayed for a moment; an empty query clears the results at once.
    func update(query: String) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if self.query == query {
            return
        }
        self.query = query
        if query.isEmpty {
            self.disposable.set(nil)
            self.results = []
            self.isSearching = false
            self.updated?()
            return
        }
        self.isSearching = true
        // `delay` starts the request only after the wait: a query replaced before then is never sent.
        let signal = self.context.engine.contacts.searchRemotePeers(query: query)
        |> delay(GroupsGlobalSearch2k17.searchDelay, queue: Queue.mainQueue())
        |> map { _, globalPeers -> [GroupsCommunity2k17] in
            // The second list is the global one (the first is the account's own chats, which its lists show).
            return globalPeers.compactMap { foundPeer -> GroupsCommunity2k17? in
                let memberCount: Int?
                if case let .legacyGroup(group) = foundPeer.peer {
                    memberCount = group.participantCount
                } else {
                    memberCount = foundPeer.subscribers.map { Int($0) }
                }
                return groupsScreen2k17Community(peer: foundPeer.peer, memberCount: memberCount)
            }
        }
        |> deliverOnMainQueue
        self.disposable.set(signal.start(next: { [weak self] results in
            guard let self else {
                return
            }
            self.results = results
            self.isSearching = false
            self.updated?()
        }))
        self.updated?()
    }
}
