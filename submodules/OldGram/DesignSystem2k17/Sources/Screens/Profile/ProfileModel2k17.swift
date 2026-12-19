import Foundation
import UIKit
import TelegramCore
import TelegramPresentationData

// OldGram: the values the 2к17 page of a person (ProfileScreen2k17) passes between its parts: what ProfileData2k17 reads
// from TelegramEngine (ProfilePage2k17State), and what the page's views show (the *Model structs, with their texts
// already made). Telegram has no wall: the wall's posts are the stories the person posted to their profile
// (PeerStoryListContext, `stories.getPinnedStories`), its filter pills the story albums.

/// The bot `peer` is, if it is one: a bot's page differs from a person's (ProfileScreen2k17, ProfileDetailsScreen2k17).
func profileScreen2k17Bot(_ peer: EnginePeer?) -> TelegramUser? {
    if case let .user(user) = peer, user.botInfo != nil {
        return user
    }
    return nil
}

/// The page's colours for `theme`: night for a dark theme, day otherwise.
func profileScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Profile.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Profile.night : Tokens2k17.Profile.day
}

/// The details screen's colours for `theme`.
func profileDetailsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Profile.Details.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Profile.Details.night : Tokens2k17.Profile.Details.day
}

/// A profile photo in the header's strip.
struct ProfilePhoto2k17: Equatable {
    /// The photo's identity, for keeping a tile's image while the list is read again.
    let id: String
    /// The representation drawn in the tile, with its reference for the fetch (DirectMediaImageCache.getAvatarImage).
    let resource: MediaResourceReference
    /// The photo's tiny inline preview, drawn until the tile's image is in.
    let immediateThumbnail: Data?
    /// The photo's index in the avatar gallery's list (AvatarGalleryController opens at it).
    let index: Int
}

/// The person's active stories, the first tile of the photo strip ("9 историй").
struct ProfileStories2k17 {
    let count: Int
    let peerReference: PeerReference
    /// The newest story: the tile's blurred picture.
    let latest: EngineStoryItem
}

/// A post of the wall: a story posted to the profile.
struct ProfilePost2k17 {
    /// The list's reference to the person (StoryListContextState.peerReference), for the picture's fetch.
    let peerReference: PeerReference
    let item: EngineStoryItem
}

/// A story album: a filter pill of the wall.
struct ProfileAlbum2k17: Equatable {
    let id: Int64
    let title: String
}

/// The wall: the posts of the list now shown ("Все записи", or an album).
struct ProfileWall2k17 {
    /// The album shown, nil for all the posts.
    var albumId: Int64? = nil
    var posts: [ProfilePost2k17] = []
    /// The list's whole number of posts (the server's), not only those read so far.
    var totalCount: Int = 0
    /// True until the list's first page has been read (from the cache or the server).
    var isLoading: Bool = true
    /// More posts can be read (StoryListContextState.loadMoreToken).
    var canLoadMore: Bool = false
    /// The person's story albums (the full list's availableFolders).
    var albums: [ProfileAlbum2k17] = []
}

/// Everything the page shows, as ProfileData2k17 reads it. Unknown values are nil until Telegram has them (the full
/// profile is fetched when the page opens).
struct ProfilePage2k17State {
    var peer: EnginePeer? = nil
    var presence: EnginePeer.Presence? = nil
    var isContact: Bool = false
    var isBlocked: Bool? = nil
    /// The person's chat is muted (their own notification setting, not the default).
    var isMuted: Bool = false
    /// The bio: the reference's «Статус» on the details screen (a bot's short description, its «Описание»).
    var about: String? = nil
    /// A bot's description (what its empty chat shows): its «Описание» when it has no short one.
    var botDescription: String? = nil
    var birthday: TelegramBirthday? = nil
    /// A business account's address, the only city Telegram knows of.
    var businessAddress: String? = nil
    var commonGroupCount: Int32? = nil
    var giftsCount: Int32? = nil
    /// The account's own page: the number of its contacts ("друзей").
    var contactsCount: Int? = nil
    var voiceCallsAvailable: Bool = true
    var videoCallsAvailable: Bool = false
    /// The profile photos, newest first, and their whole number (nil until known).
    var photos: [ProfilePhoto2k17] = []
    var photosTotalCount: Int? = nil
    /// The photos among the stories posted to the profile read so far (ProfileData2k17 reads them all in the
    /// background), «Фото на стене» of «Фотографии»; nil until a page of them is in.
    var wallPhotosCount: Int? = nil
    /// Nil when the person has no active story.
    var stories: ProfileStories2k17? = nil
    var wall = ProfileWall2k17()
}

/// A button under the header.
enum ProfileHeaderButton2k17Kind {
    /// "Редактировать", the account's own page: Telegram's profile in its edit mode.
    case edit
    /// "Сообщение": the chat with the person.
    case message
    /// "У Вас в друзьях" (a contact; a tap offers to remove them) or "Добавить в друзья".
    case friend
    /// "Открыть": a bot's main mini app.
    case openApp
}

struct ProfileHeaderButton2k17: Equatable {
    let kind: ProfileHeaderButton2k17Kind
    let title: String
    /// Filled with the bar's blue ("Сообщение"); the others are light.
    let isPrimary: Bool
}

/// A counter under the buttons.
enum ProfileCounter2k17Kind {
    /// The account's contacts (its own page).
    case friends
    /// The groups the account and the person are both in.
    case commonGroups
    case photos
    /// The wall's posts.
    case posts
    case gifts
}

struct ProfileCounter2k17: Equatable {
    let kind: ProfileCounter2k17Kind
    let number: String
    let caption: String
}

/// A button of the header block's bottom row.
enum ProfileAction2k17Kind {
    /// "ЗАПИСЬ": a new story (the story camera), on the account's own page.
    case post
    /// "ФОТО": a new profile photo, on the account's own page.
    case photo
    /// "ПОДАРОК": a gift for the person.
    case gift

    var icon: ProfileIcon2k17 {
        switch self {
        case .post:
            return .post
        case .photo:
            return .photo
        case .gift:
            return .gift
        }
    }
}

struct ProfileAction2k17: Equatable {
    let kind: ProfileAction2k17Kind
    let title: String
}

/// The top of the header block, also the details screen's header: the avatar, the name, the status and the details line.
struct ProfileHeaderTop2k17Model {
    let peer: EnginePeer
    let name: String
    /// "online", "заходил(а) 13 дек в 19:08".
    let status: String
    /// The phone after the status.
    let showsDevice: Bool
    /// "31 год, @username"; nil when there is nothing to show.
    let details: String?
}

/// The header block of the page.
struct ProfileHeader2k17Model {
    let top: ProfileHeaderTop2k17Model
    let buttons: [ProfileHeaderButton2k17]
    let counters: [ProfileCounter2k17]
    /// "24 фотографии": the photos' header; nil when there are neither photos nor stories (no strip then).
    let photosTitle: String?
    let stories: ProfileStories2k17?
    /// "9 историй", under the stories tile's mark.
    let storiesTitle: String?
    let photos: [ProfilePhoto2k17]
    let actions: [ProfileAction2k17]
}

/// A filter pill of the wall.
struct ProfileWallPill2k17: Equatable {
    /// The album, nil for "Все записи".
    let albumId: Int64?
    let title: String
}

/// The wall's filter block.
struct ProfileWallFilter2k17Model: Equatable {
    /// The blue row on top (the reference's "3 отложенных записи"): the account's story archive, on its own page; nil
    /// hides it.
    let archiveTitle: String?
    let pills: [ProfileWallPill2k17]
    /// The selected pill's album, nil for "Все записи".
    let selectedAlbumId: Int64?
}

/// A post's card.
struct ProfilePostCard2k17Model {
    let post: ProfilePost2k17
    let author: EnginePeer
    let authorName: String
    /// "вчера в 16:45".
    let date: String
    /// The story's caption, empty for none.
    let text: String
    let isLiked: Bool
    /// The counts in the footer, nil to show the glyph alone: Telegram has them for the account's own stories only.
    let likeCount: Int?
    let showsShare: Bool
    let shareCount: Int?
    /// The views, on the right; nil hides the eye.
    let viewCount: Int?
    /// "0:15" for a video, nil for a photo.
    let videoDuration: String?
}
