import Foundation
import TelegramCore

// OldGram: the values the 2к17 page of a broadcast channel (ChannelScreen2k17, the reference app's community page of
// 2018) passes between its parts: what ChannelData2k17 reads from TelegramEngine (ChannelPage2k17State), what the
// header block shows (ChannelHeader2k17Model and its parts, their texts already made by the screen), and what the
// header reports when pressed (ChannelHeaderAction2k17). The page is the person's page (ProfileScreen2k17) mirrored:
// the avatar on the right, the name and the category («Открытый канал») on the left, then «Сообщение» and
// «Подписаться» / «Вы подписаны», the counters, the active stories block and the reference's «N предложенных новости»
// row; under it the channel's posts as the News feed's cards (NewsFeed2k17 with the `.channel` source).

/// The account's relation to the channel: which button stands beside «Сообщение».
enum ChannelMembership2k17: Equatable {
    /// A subscriber (Telegram's member): the light «Вы подписаны», which opens the subscription's sheet.
    case subscribed
    /// Not a subscriber, and the channel can be joined from here (a public channel the account is not banned from; a
    /// News-only subscription, `.left` with `.isInNews`, counts as not subscribed, as the 2к17 feed does not show it):
    /// the filled «Подписаться».
    case canSubscribe
    /// Neither: banned from the channel, or a private channel the account is not in (joining it needs an invite link),
    /// or not known yet: no second button.
    case cannotSubscribe
}

/// The counters' numbers as Telegram knows them; nil while not known (the full info and the media counts come from the
/// server after the page opens). A counter shows only when its number is known and above 0.
struct ChannelCounts2k17: Equatable {
    /// The channel's subscribers (its full info's member count).
    var subscribers: Int? = nil
    /// The photos of «Фотографии» (the «фото» counter): the channel's profile photos and its posts' photos (the `.photo`
    /// tag), what is known of them.
    var photos: Int? = nil
    /// The posts' videos and music, by Telegram's message tags (`.video`, `.music`), counted by the server
    /// (refreshMessageTagStats) and stored as the tags' summaries, as the posts' photos are.
    var videos: Int? = nil
    var audios: Int? = nil
    /// The gifts the channel received (its full info's star gifts count).
    var gifts: Int? = nil
}

/// The channel's discussion group (its posts' comments), the «в обсуждении» counter.
struct ChannelDiscussion2k17: Equatable {
    let peerId: EnginePeer.Id
    /// The group's members, nil until its full info is stored (ChannelData2k17 asks the server for it once).
    let memberCount: Int?
}

/// The channel's active stories: the stories block under the grey band («1 история •», «Смотреть», the thumbnails).
struct ChannelStories2k17: Equatable {
    /// The active stories, all of them (not only the previews).
    let count: Int
    /// Some story is not seen yet: the blue dot after the title.
    let hasUnseen: Bool
    /// Telegram hides the channel's stories (`TelegramChannel.storiesHidden`): the story viewer reads them from the hidden
    /// list.
    let isHidden: Bool
    /// The channel, for the thumbnails' fetch (DirectMediaImageCache.getImage(peer:story:…)).
    let peerReference: PeerReference
    /// The thumbnails' stories: up to three, newest first; the first is in front, the next ones peek out 16 pt to the
    /// right of it, behind it, as the reference's GroupProfileStoriesButton drew them.
    let previews: [EngineStoryItem]
}

/// The blue row under the header block, where the reference showed admins «N предложенных новости». ChannelData2k17
/// decides it, the first that applies: an admin's scheduled posts, an admin's pending join requests; nothing for anyone
/// else (the user had «Предложить новость», the channel's direct messages, taken off: «Сообщение» opens them already).
enum ChannelSuggestion2k17: Equatable {
    /// «Отложенные записи» (an admin; the channel has scheduled posts; Telegram keeps no count of them): the channel's
    /// scheduled messages.
    case scheduledPosts
    /// «N заявок на вступление» (an admin; requests are pending): Telegram's list of the requests.
    case joinRequests(count: Int)
}

/// Everything the page and its details screen show, as ChannelData2k17 reads it. Unknown values are nil (or false, or
/// empty) until Telegram has them: the full info is fetched when the page opens.
struct ChannelPage2k17State: Equatable {
    /// The channel (always `.channel`, a broadcast one), nil until read from the store.
    var peer: EnginePeer? = nil
    var membership: ChannelMembership2k17 = .cannotSubscribe
    /// The account created the channel: the subscription's sheet has no «Отписаться» (leaving would be Telegram's
    /// ownership transfer).
    var isCreator: Bool = false
    /// The account created the channel or is its admin: the scheduled posts' and join requests' row, the invite link on
    /// the details screen, no «Пожаловаться».
    var isAdmin: Bool = false
    /// The channel's notifications are off: its own setting muted until a time to come, or the default with the global
    /// setting of channels off (Telegram's rule).
    var isMuted: Bool = false
    /// The channel is in Telegram's archive: «Не показывать в новостях» was chosen (2к17's «Новости» lists the main chat
    /// list's channels, its «Архив» the archive's).
    var isArchived: Bool = false
    /// The server does not let the account see the channel (a private channel it left): no buttons, no wall, «Это закрытый
    /// канал» where the posts would be.
    var isNotAccessible: Bool = false
    /// The description (the full info's about), trimmed; nil when empty or not known.
    var about: String? = nil
    /// The channel's active usernames, the primary one first (its link t.me/<username>); empty for a private channel.
    var usernames: [String] = []
    /// An admin's primary invite link (the full info's exported invitation); nil for others or while not known.
    var inviteLink: String? = nil
    var counts = ChannelCounts2k17()
    /// The discussion group; nil when there is none or it is not known yet.
    var discussion: ChannelDiscussion2k17? = nil
    /// The active stories; nil when there are none (no stories block, no grey band above it).
    var stories: ChannelStories2k17? = nil
    /// The channel's direct messages chat (its monoforum, `linkedMonoforumId`), when the channel has them: «Сообщение» and
    /// «Предложить новость» open it.
    var directMessagesPeerId: EnginePeer.Id? = nil
    /// The row under the header block; nil for none.
    var suggestion: ChannelSuggestion2k17? = nil
}

/// How «Подписаться» ended (ChannelData2k17.join), for the page to say so as Telegram's chat does. Not Equatable:
/// JoinChatWebView is not.
enum ChannelJoinResult2k17 {
    /// Subscribed: the peer updates itself to a member, and the button follows.
    case joined
    /// The channel asks for its web view first (Telegram's join web view, opened by the page).
    case webView(JoinChatWebView)
    /// The channel takes requests: one was sent (Telegram's toast).
    case inviteRequestSent
    /// The account is in too many channels (Telegram's screen of old channels to leave).
    case tooMuchJoined
    /// The channel is full (Telegram's alert).
    case tooMuchUsers
    /// Anything else (Telegram's "access denied" alert).
    case failed
}

/// The top of the header block, also the details screen's header: the avatar on the right; the name (with the
/// reference's tick when the channel is verified) and the category on the left, up to the (i).
struct ChannelHeaderTop2k17Model: Equatable {
    let peer: EnginePeer
    /// The channel's title.
    let name: String
    /// «Открытый канал» (it has a username) or «Закрытый канал», where the reference showed a community's category.
    let category: String
    let isVerified: Bool
}

/// A button under the header.
enum ChannelHeaderButton2k17Kind: Equatable {
    /// «Сообщение»: the channel's direct messages when it has them, else the channel's chat.
    case message
    /// «Подписаться» (ChannelMembership2k17.canSubscribe).
    case subscribe
    /// «Вы подписаны» (ChannelMembership2k17.subscribed): the subscription's sheet.
    case subscribed
}

struct ChannelHeaderButton2k17: Equatable {
    let kind: ChannelHeaderButton2k17Kind
    let title: String
    /// Filled with the bar's blue («Сообщение», «Подписаться»); «Вы подписаны» is light.
    let isPrimary: Bool
}

/// A counter under the buttons, in the reference's order.
enum ChannelCounter2k17Kind: Equatable {
    case subscribers
    /// The discussion group's members («в обсуждении»): its chat.
    case discussion
    case photos
    case videos
    case audios
    /// The gifts: Telegram's profile of the channel on its gifts.
    case gifts
}

struct ChannelCounter2k17: Equatable {
    let kind: ChannelCounter2k17Kind
    /// "814,5K".
    let number: String
    /// "подписчиков".
    let caption: String
}

/// The stories block.
struct ChannelStoriesBlock2k17Model: Equatable {
    let stories: ChannelStories2k17
    /// «1 история».
    let title: String
    /// «Смотреть».
    let watchTitle: String
}

/// The blue row under the header block.
struct ChannelSuggestionRow2k17Model: Equatable {
    let kind: ChannelSuggestion2k17
    /// «Отложенные записи», «3 заявки на вступление», «Предложить новость».
    let title: String
}

/// The header block of the page: the white block (the top, the buttons, the counters, the grey band and the stories
/// block) and, under it after the grey gap, the blue row. A part the model leaves out takes no room.
struct ChannelHeader2k17Model: Equatable {
    let top: ChannelHeaderTop2k17Model
    /// «Сообщение» alone or with «Подписаться» / «Вы подписаны»; empty for a channel the account cannot see.
    let buttons: [ChannelHeaderButton2k17]
    /// Only the known ones above 0.
    let counters: [ChannelCounter2k17]
    /// Nil when the channel has no active story.
    let stories: ChannelStoriesBlock2k17Model?
    /// Nil when no row applies.
    let suggestion: ChannelSuggestionRow2k17Model?
}

/// What was pressed in the header block (ChannelHeader2k17View.action).
enum ChannelHeaderAction2k17: Equatable {
    /// The avatar: Telegram's gallery of the channel's photos.
    case avatar
    /// The (i): the details screen.
    case info
    case button(ChannelHeaderButton2k17Kind)
    case counter(ChannelCounter2k17Kind)
    /// The stories block (any part of it): Telegram's story viewer at the channel's active stories.
    case stories
    case suggestion(ChannelSuggestion2k17)
}
