import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import PeerAvatarGalleryUI

// OldGram: the photos of the 2к17 «Фотографии» screens (PhotoAlbums2k17Screen, PhotoAlbum2k17Screen), read from
// TelegramEngine by one small loader per album, each giving one PhotoAlbum2k17State on the main queue. The albums hold
// photos only, as the reference's did: no video, no live stream.
// - the profile photos, a person's or a channel's (PhotoAlbumAvatars2k17Loader): Telegram's cached profile photo list
//   (peerInfoProfilePhotosWithCache, the one the person page's strip and Telegram's avatar gallery read, shared with them),
//   which first gives the current photo alone and then the whole list: a person's last 100 photos
//   (`photos.getUserPhotos`), a channel's photo history (a search of its photo changes). There is no next page: Telegram's
//   gallery has the same list;
// - a person's wall (PhotoAlbumStories2k17Loader): the photos among the stories posted to the profile, the person page's
//   list of all of its posts (ProfileData2k17.allPostsListContext, PeerStoryListContext), read further in its pages of
//   100 (the page reads it to its end by itself, to count the photos). The server counts all the stories, videos too:
//   the album's count is known once all of them are read;
// - a channel's wall (PhotoAlbumChannelMedia2k17Loader): its posts' photos, a history view of the channel with
//   Telegram's `.photo` tag, which fetches what is not stored by itself; the window grows by a page as the grid nears its
//   end. Its count is the tag summary of `.photo`, which the channel page refreshes from the server as it opens
//   (ChannelData2k17).
// The «фото» counters of the person page and of the channel page count both albums (photoAlbums2k17PhotoCount).
// No Postbox type is named: the history view's entries are passed through as engine messages, as NewsFeed2k17 does.

/// The identity of an album's photo: a tile keeps its picture while the album is read again.
enum PhotoAlbumItemId2k17: Hashable {
    /// A profile photo (ProfilePhoto2k17.id).
    case avatar(String)
    /// A story posted to the profile.
    case story(Int32)
    /// A channel post's photo.
    case message(EngineMessage.Id)
}

/// A photo of an album.
struct PhotoAlbumItem2k17 {
    enum Content {
        /// A profile photo: Telegram's avatar gallery opens at it (its `index` into the loader's galleryEntries).
        case avatar(ProfilePhoto2k17, peerReference: PeerReference)
        /// A photo story: Telegram's story viewer opens at it, paging through the loader's list.
        case story(ProfilePost2k17)
        /// A channel post's photo: Telegram's media viewer opens at it, paging through the channel's media.
        case message(EngineMessage, media: EngineMedia, hasSpoiler: Bool)
    }

    let id: PhotoAlbumItemId2k17
    let content: Content
    /// The picture's width over its height (1 when not known).
    let aspect: CGFloat
}

/// An album as a loader reads it.
struct PhotoAlbum2k17State {
    /// The photos read so far, newest first.
    var items: [PhotoAlbumItem2k17] = []
    /// The album's whole count (the server's, or the photos once all are read), nil while not known.
    var totalCount: Int? = nil
    /// True until the first list is in.
    var isLoading: Bool = true
    /// More photos can be read (PhotoAlbumLoader2k17.loadMore).
    var canLoadMore: Bool = false

    /// The count to show («24 фотографии»): the whole count, or the photos' once all are read; nil while not known.
    var displayCount: Int? {
        if let totalCount {
            return max(totalCount, self.items.count)
        }
        if !self.isLoading && !self.canLoadMore {
            return self.items.count
        }
        return nil
    }
}

/// An album's photos: one subclass per source. Main thread only.
class PhotoAlbumLoader2k17 {
    let kind: PhotoAlbum2k17Kind

    /// The latest state.
    private(set) var currentState = PhotoAlbum2k17State()
    private let statePromise = Promise<PhotoAlbum2k17State>(PhotoAlbum2k17State())

    /// Emits the current state at once on subscription, then every change, on the main queue.
    var state: Signal<PhotoAlbum2k17State, NoError> {
        return self.statePromise.get()
    }

    init(kind: PhotoAlbum2k17Kind) {
        self.kind = kind
    }

    /// Reads the next page, if there is one and none is being read.
    func loadMore() {
    }

    fileprivate final func setState(_ state: PhotoAlbum2k17State) {
        self.currentState = state
        self.statePromise.set(.single(state))
    }
}

/// The aspect of `dimensions`, nil when it has no area.
private func photoAlbum2k17Aspect(_ dimensions: CGSize?) -> CGFloat? {
    guard let dimensions, dimensions.width > 0.0, dimensions.height > 0.0 else {
        return nil
    }
    return dimensions.width / dimensions.height
}

// MARK: - Profile photos

/// A person's or a channel's profile photos ("Фото со страницы"): Telegram's cached list, the whole of it at once.
final class PhotoAlbumAvatars2k17Loader: PhotoAlbumLoader2k17 {
    /// The smallest side, in pixels, of the representation a tile is drawn from: a strip's tile is 100 pt tall, on a 3x
    /// screen at most (the person page's strip asks for the same).
    private static let tileMinimumPixelSide = Int32(Tokens2k17.PhotoAlbums.List.stripHeight * 3.0)

    private let peer: EnginePeer
    /// The avatar gallery's entries the items were made from (AvatarGalleryController's remoteEntries; an item's `index`
    /// is into them).
    private(set) var galleryEntries: [AvatarGalleryEntry] = []
    private var disposable: Disposable?

    init(context: AccountContext, peer: EnginePeer) {
        self.peer = peer

        super.init(kind: .avatars)

        self.disposable = (peerInfoProfilePhotosWithCache(context: context, peerId: peer.id)
        |> deliverOnMainQueue).start(next: { [weak self] completeAndEntries in
            guard let self else {
                return
            }
            let (complete, entries) = completeAndEntries
            // As the person page does: a new read of the list starts with the current photo alone, which does not
            // replace the whole list already shown.
            if self.galleryEntries.count > 1 && entries.count == 1 && !complete {
                return
            }
            self.entriesUpdated(entries, complete: complete)
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    private func entriesUpdated(_ entries: [AvatarGalleryEntry], complete: Bool) {
        self.galleryEntries = entries

        var state = PhotoAlbum2k17State()
        if let peerReference = PeerReference(self.peer) {
            state.items = profileData2k17Photos(entries: entries, minimumPixelSide: PhotoAlbumAvatars2k17Loader.tileMinimumPixelSide).map { photo in
                // Telegram's profile photos are square; the largest representation says so.
                var aspect: CGFloat = 1.0
                if photo.index >= 0 && photo.index < entries.count, let largest = entries[photo.index].representations.last {
                    aspect = photoAlbum2k17Aspect(largest.representation.dimensions.cgSize) ?? 1.0
                }
                return PhotoAlbumItem2k17(id: .avatar(photo.id), content: .avatar(photo, peerReference: peerReference), aspect: aspect)
            }
        }
        // The count as the pages' counters make it.
        state.totalCount = profileData2k17PhotosTotalCount(entries: entries, isComplete: complete, peer: self.peer)
        state.isLoading = !complete || state.totalCount == nil
        state.canLoadMore = false
        self.setState(state)
    }
}

// MARK: - A person's wall

/// A person's wall ("Фото на стене"): the photos among the stories posted to the profile, the person page's list of all
/// of its posts.
final class PhotoAlbumStories2k17Loader: PhotoAlbumLoader2k17 {
    /// The list the story viewer pages through.
    let listContext: PeerStoryListContext
    private let peer: EnginePeer
    private var listState: StoryListContextState?
    /// A page is being read by loadMore.
    private var isLoadingMore = false
    private var disposable: Disposable?

    init(listContext: PeerStoryListContext, peer: EnginePeer) {
        self.listContext = listContext
        self.peer = peer

        super.init(kind: .wall)

        // A list sends its state at once on subscription, on the main queue.
        self.disposable = (listContext.state
        |> deliverOnMainQueue).start(next: { [weak self] listState in
            self?.listUpdated(listState)
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    override func loadMore() {
        // A list still reading its first page, with nothing more, or with only the cache's items (whose token is the
        // first page's, which the list reads by itself) is left alone.
        guard let listState = self.listState, listState.loadMoreToken != nil, !listState.isLoading, !listState.isCached, !self.isLoadingMore else {
            return
        }
        self.isLoadingMore = true
        // The completion runs on the main queue once the page is in (or its read failed), never inside this call.
        self.listContext.loadMore(completion: { [weak self] in
            self?.isLoadingMore = false
        })
    }

    private func listUpdated(_ listState: StoryListContextState) {
        self.listState = listState

        var state = PhotoAlbum2k17State()
        if let peerReference = listState.peerReference ?? PeerReference(self.peer) {
            for (story, image) in photoAlbum2k17PhotoStories(listState.items) {
                // A story is 9:16 when its size is not known.
                let aspect = photoAlbum2k17Aspect(largestImageRepresentation(image.representations)?.dimensions.cgSize) ?? (9.0 / 16.0)
                let post = ProfilePost2k17(peerReference: peerReference, item: story)
                state.items.append(PhotoAlbumItem2k17(id: .story(story.id), content: .story(post), aspect: aspect))
            }
        }
        // The server counts all the stories, videos too: the photos are counted once all the stories are read.
        let isComplete = photoAlbum2k17IsStoryListComplete(listState)
        if isComplete {
            state.totalCount = state.items.count
        }
        // A page is in once the cache had one or the server answered (which gives hasCache too); the cache's page alone,
        // short of all the stories, still waits for the server's.
        state.isLoading = !listState.hasCache || (listState.isCached && !isComplete)
        state.canLoadMore = listState.loadMoreToken != nil && !listState.isCached
        self.setState(state)
    }
}

/// The photos among a story list's items, in its order, each story once, with their images: a video, a live stream or
/// any other story is not a photo. The wall album shows them (PhotoAlbumStories2k17Loader); the person page's «фото»
/// counter counts them (ProfileData2k17).
func photoAlbum2k17PhotoStories(_ items: [StoryListContextState.Item]) -> [(story: EngineStoryItem, image: TelegramMediaImage)] {
    var result: [(story: EngineStoryItem, image: TelegramMediaImage)] = []
    var seenIds = Set<Int32>()
    for item in items {
        let story = item.storyItem
        guard case let .image(image) = story.media, !seenIds.contains(story.id) else {
            continue
        }
        seenIds.insert(story.id)
        result.append((story, image))
    }
    return result
}

/// The list holds all of its stories: read to its end from the server, or a cached page that has all of them.
func photoAlbum2k17IsStoryListComplete(_ listState: StoryListContextState) -> Bool {
    guard listState.hasCache else {
        return false
    }
    if listState.isCached {
        return listState.items.count >= listState.totalCount
    }
    return listState.loadMoreToken == nil
}

/// A «фото» counter's number: the photos of both albums of «Фотографии», what is known of them (an album not known yet
/// adds nothing); nil while neither is known.
func photoAlbums2k17PhotoCount(avatars: Int?, wall: Int?) -> Int? {
    if avatars == nil && wall == nil {
        return nil
    }
    return (avatars ?? 0) + (wall ?? 0)
}

// MARK: - A channel's wall

/// A channel's wall ("Фото на стене канала"): its posts' photos, newest first.
final class PhotoAlbumChannelMedia2k17Loader: PhotoAlbumLoader2k17 {
    /// The history view's first window, and how much it grows by for the next page: a multiple of the grid's four.
    private static let pageSize: Int = 60

    private let context: AccountContext
    private let peerId: EnginePeer.Id
    /// The history view's window: the newest `windowCount` photos.
    private var windowCount: Int = PhotoAlbumChannelMedia2k17Loader.pageSize
    /// The window the latest view came for (the next page is asked for only once the current window's view is in).
    private var viewWindowCount: Int?
    private var messages: [EngineMessage] = []
    private var isViewLoading = true
    private var hasEarlier = false
    /// How many messages the view had when the window last grew: a larger window that brings none more (a gap the
    /// server does not fill) ends the reading, rather than growing again and again.
    private var messageCountAtLastGrowth: Int?
    /// The posts' photos by the tag summary; nil while not counted.
    private var photoCount: Int?

    private let viewDisposable = MetaDisposable()
    private var countsDisposable: Disposable?

    init(context: AccountContext, peerId: EnginePeer.Id) {
        self.context = context
        self.peerId = peerId

        super.init(kind: .wall)

        self.countsDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.MessageCount(peerId: peerId, threadId: nil, tag: .photo))
        |> deliverOnMainQueue).start(next: { [weak self] photoCount in
            guard let self else {
                return
            }
            self.photoCount = photoCount
            self.update()
        })

        self.subscribeView()
    }

    deinit {
        self.viewDisposable.dispose()
        self.countsDisposable?.dispose()
    }

    override func loadMore() {
        // Once the current window's view is in, nothing is being fetched, and there is more.
        guard self.viewWindowCount == self.windowCount, !self.isViewLoading, self.hasEarlier, !self.isStalled else {
            return
        }
        self.messageCountAtLastGrowth = self.messages.count
        self.windowCount += PhotoAlbumChannelMedia2k17Loader.pageSize
        self.subscribeView()
    }

    /// The window's last growth brought no message, its view being in and nothing fetched.
    private var isStalled: Bool {
        guard let messageCountAtLastGrowth = self.messageCountAtLastGrowth, self.viewWindowCount == self.windowCount, !self.isViewLoading else {
            return false
        }
        return self.messages.count <= messageCountAtLastGrowth
    }

    /// Follows the channel's history view of photos with the current window, replacing the previous view: the messages
    /// shown so far stay until the new view comes.
    private func subscribeView() {
        let windowCount = self.windowCount
        let signal = self.context.account.viewTracker.aroundMessageHistoryViewForLocation(
            .peer(peerId: self.peerId, threadId: nil),
            index: .upperBound,
            anchorIndex: .upperBound,
            count: windowCount,
            fixedCombinedReadStates: nil,
            tag: .tag(EngineMessage.Tags.photo)
        )
        |> map { history -> (messages: [EngineMessage], isLoading: Bool, hasEarlier: Bool) in
            let view = history.0
            return (view.entries.map { EngineMessage($0.message) }, view.isLoading, view.earlierId != nil || view.holeEarlier)
        }
        |> deliverOnMainQueue
        self.viewDisposable.set(signal.start(next: { [weak self] page in
            guard let self, self.windowCount == windowCount else {
                return
            }
            self.viewWindowCount = windowCount
            self.messages = page.messages
            self.isViewLoading = page.isLoading
            self.hasEarlier = page.hasEarlier
            self.update()
        }))
    }

    private func update() {
        var state = PhotoAlbum2k17State()
        // The view's entries are oldest first.
        for message in self.messages.reversed() {
            if let item = photoAlbum2k17ChannelItem(message: message) {
                state.items.append(item)
            }
        }
        state.totalCount = self.photoCount
        let isFirstViewIn = self.viewWindowCount != nil
        // An empty channel is known as soon as its counts say so, whatever the view still fetches.
        state.isLoading = !isFirstViewIn || (self.isViewLoading && self.messages.isEmpty && state.totalCount != 0)
        state.canLoadMore = isFirstViewIn && (self.isViewLoading || self.hasEarlier) && !self.isStalled && state.totalCount != 0
        self.setState(state)
    }
}

/// A channel post's tile: its photo, and whether it is under a spoiler; nil for a message with none.
private func photoAlbum2k17ChannelItem(message: EngineMessage) -> PhotoAlbumItem2k17? {
    let hasSpoiler = message.attributes.contains(where: { $0 is MediaSpoilerMessageAttribute })
    for media in message.engineMedia {
        guard case let .image(image) = media, let aspect = photoAlbum2k17Aspect(largestImageRepresentation(image.representations)?.dimensions.cgSize) else {
            continue
        }
        return PhotoAlbumItem2k17(id: .message(message.id), content: .message(message, media: media, hasSpoiler: hasSpoiler), aspect: aspect)
    }
    return nil
}
