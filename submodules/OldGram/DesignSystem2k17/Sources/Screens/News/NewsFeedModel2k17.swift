import Foundation
import UIKit
import AsyncDisplayKit
import TelegramCore

// OldGram: the values the 2к17 News feed passes between its parts: the feed's data (NewsFeed2k17), its list
// (NewsFeedList2k17View in NewsScreen2k17) and a post's card (NewsPostCard2k17View). The feed is every post of the
// broadcast channels the account is subscribed to in the main chat list (the muted ones included), or in the archive for
// the title menu's «Архив», newest first, merged on the device from each channel's stored history, as the reference's
// news «По времени публикации» was in 2018. The same feed with one channel as its source is a channel's wall
// (ChannelScreen2k17).

/// Which posts a feed (NewsFeed2k17) lists.
enum NewsFeedSource2k17: Equatable {
    /// The News tab: the broadcast channels the account is subscribed to in a chat list, the main one («Новости») or the
    /// archive («Архив»).
    case chatList(archived: Bool)
    /// A channel's wall (its 2к17 page): the channel's posts, whether the account is subscribed or not, its pinned post
    /// first, and no cap on how far back it reads.
    case channel(EnginePeer.Id)
}

/// A row of the feed: one channel post; an album is one post.
struct NewsFeedPost2k17: Equatable {
    /// Its place in the feed: the index of the album's newest message (EngineMessage.Index orders across chats).
    let key: EngineMessage.Index
    /// The post's messages, oldest first: one, or an album's (the same `groupingKey`).
    let messages: [EngineMessage]
    /// The channel.
    let channel: EnginePeer
    /// The reactions the channel allows, from its full info once that is stored (the feed asks for it when the post
    /// comes near the screen); nil while it is not known, which the card and the reaction picker take as any allowed,
    /// as Telegram's chat does.
    let allowedReactions: PeerAllowedReactions?
    /// The most different reactions a post of the channel may carry (its full info's limit); nil while not known.
    let maxReactionCount: Int?
    /// The channel's pinned post, which a channel's wall lists first, marked so in its card's date line; always false in
    /// the News tab's feeds.
    var isPinned: Bool = false

    /// The post's identity in the feed: its newest message's id.
    var id: EngineMessage.Id {
        return self.key.id
    }

    /// The message whose reactions the post shows and sets: the one that has any (an album's are on its first message,
    /// where Telegram's chat shows and puts them), else the first.
    var reactionsMessage: EngineMessage? {
        if let message = self.messages.first(where: { !($0.effectiveReactions(isTags: false) ?? []).isEmpty }) {
            return message
        }
        return self.messages.first
    }

    /// The channel is known to allow no reaction (paid ones aside): the post has no heart.
    var areReactionsDisabled: Bool {
        switch self.allowedReactions {
        case .empty:
            return true
        case let .limited(reactions):
            return !reactions.contains(where: { reaction in
                if case .stars = reaction {
                    return false
                }
                return true
            })
        case .all, .none:
            return false
        }
    }
}

/// What the feed shows.
struct NewsFeedState2k17: Equatable {
    /// Newest first.
    var posts: [NewsFeedPost2k17] = []
    /// True once the first posts are known (from the device's cache or the server); the list shows nothing before.
    var hasLoaded: Bool = false
    /// A next page is being read.
    var isLoadingMore: Bool = false
    /// Older posts remain (some channel's history is not read to its start, and the feed is under its cap).
    var canLoadMore: Bool = true
    /// Posts newer than the top of the feed that it does not show yet: the reference's «Свежие новости» pill shows
    /// while above 0, and a refresh brings them in.
    var newPostsCount: Int = 0
    /// A refresh (pull-to-refresh or the pill) is rebuilding the feed from the top.
    var isRefreshing: Bool = false
    /// The feed's chat list came in full with no channel in it (the archive's end then says so).
    var hasNoChannels: Bool = false
}

/// A link in a post's text the card reports when tapped.
enum NewsPostLink2k17: Equatable {
    /// A URL; `concealed` when the text shows something else than the URL (a text link), as Telegram asks before
    /// opening it.
    case url(String, concealed: Bool)
    /// A mention of a peer by id (a text mention).
    case peerMention(EnginePeer.Id)
    /// "@username".
    case mention(String)
    /// "#hashtag" (and "$cashtag"), with its sign.
    case hashtag(String)
    /// "/command".
    case botCommand(String)
}

/// What was pressed on a post's card.
enum NewsPostAction2k17 {
    /// The channel's avatar or name: the channel.
    case channel
    /// A repost's header: the original's author (a channel's post or a person).
    case forwardSource
    /// "•••": the post's menu.
    case more
    /// A photo or video of the post (an album's item): Telegram's gallery at it.
    case media(EngineMessage.Id)
    /// A link in the text.
    case link(NewsPostLink2k17)
    /// «Показать полностью…»: the whole text.
    case showMore
    /// The link preview card: its page (Instant View when it has one).
    case webpage
    /// A document, music or voice row, or a poll: the post in its channel.
    case openInChannel
    /// The footer's heart: the reactions popup (NewsReactionPicker2k17View).
    case like
    /// The footer's comments.
    case comments
    /// The footer's share.
    case share
}

/// A post's media, for Telegram's gallery to fly in from and back to: the node that shows it, its rect in the node, and
/// a snapshot of it (and of what covers it).
typealias NewsPostMediaTransition2k17 = (node: ASDisplayNode, rect: CGRect, snapshot: () -> (UIView?, UIView?))
