import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import PeerAvatarGalleryUI

// OldGram: the data of a person's 2к17 page (ProfileScreen2k17, ProfileDetailsScreen2k17), read from TelegramEngine into
// one ProfilePage2k17State:
// - the person's full info is fetched again when the page opens and kept fresh while it is open
//   (TelegramEngine.Peers.keepPeerUpdated with forceUpdate, as Telegram's profile does); the values below come from the
//   cache at once and update as the fetch lands;
// - the peer, presence, contact and blocked states, notification settings, bio, birthday, business address, groups in
//   common, gifts and call availability: one engine data subscription (`CachedData` gives the calls, as Telegram's
//   profile header reads them from CachedUserData, and a bot's description);
// - on the account's own page, its number of contacts, counted as the Friends screen lists them;
// - the profile photos: Telegram's cached profile photo list (peerInfoProfilePhotosWithCache, the one its profile header
//   and its avatar gallery use), which first gives the current photo alone and then the whole list;
// - the active stories (the strip's first tile): PeerExpiringStoryListContext, which polls them every minute; a story
//   whose time is up leaves the tile when it expires, by a timer, not at the next poll;
// - the wall: the stories posted to the profile (PeerStoryListContext, not archived, no album), always kept, its albums
//   the pills; an album's own list is made when it is first shown and kept for the page's lifetime, so going back to it
//   shows its posts at once. A list reads its cached page and then the server's first page by itself as it is made; the
//   list of all the posts is then read on to its end in the background (up to allPostsReadLimit posts), page after page,
//   so that the photos among them are counted: the «фото» counter counts «Фотографии»'s two albums, the profile photos
//   and the wall's photos.
// The sources come on the main queue at their own pace (a list sends its state twice in one turn as it starts a read):
// each marks the state for an update, and the state is made and sent once, on the next main-queue turn.

/// A person's page's data. Main thread only.
final class ProfileData2k17 {
    /// The smallest side, in pixels, of the representation a photo tile is drawn from: a tile is Photos.tileHeight tall,
    /// on a 3x screen at most (300 pixels).
    private static let photoTileMinimumPixelSide = Int32(Tokens2k17.Profile.Photos.tileHeight * 3.0)
    /// The background reading of all the posts stops once the list has this many (ten pages of 100): past it the wall's
    /// photos are counted among those read.
    private static let allPostsReadLimit: Int = 1000
    /// The longest the timer for the next change of time-bound values (a story's expiry, a mute's end) waits: a mute
    /// "for a year" is checked again a day later instead of being timed a year ahead.
    private static let maximumRecheckInterval: Double = 24.0 * 60.0 * 60.0

    let peerId: EnginePeer.Id
    let isMyProfile: Bool

    private let context: AccountContext

    /// The latest state (main queue).
    private(set) var currentState = ProfilePage2k17State()
    private let statePromise = Promise<ProfilePage2k17State>(ProfilePage2k17State())

    /// Emits the current state at once on subscription, then every change, on the main queue.
    var state: Signal<ProfilePage2k17State, NoError> {
        return self.statePromise.get()
    }

    /// The list of all the posts, the source of the albums too, and of the «Фотографии» screen's wall album
    /// (PhotoAlbumStories2k17Loader), which reads it further and opens the story viewer on it.
    let allPostsListContext: PeerStoryListContext
    /// The albums' lists, made as they are first shown.
    private var albumListContexts: [Int64: PeerStoryListContext] = [:]
    /// The list the wall shows now (all posts, or the selected album's): the story viewer pages through it.
    private(set) var wallListContext: PeerStoryListContext
    /// The album the wall shows, nil for all the posts.
    private var selectedAlbumId: Int64?
    /// The lists with a page being read by loadMoreWall.
    private var listsLoadingMore = Set<ObjectIdentifier>()
    private let expiringStoriesContext: PeerExpiringStoryListContext

    /// The avatar gallery's entries the photo strip was made from (for AvatarGalleryController's remoteEntries).
    private(set) var galleryEntries: [AvatarGalleryEntry] = []

    /// The values read as they are: everything but the photos, the stories, the wall and `isMuted`, which are made from
    /// the sources below at each update.
    private var values = ProfilePage2k17State()
    /// When the person's chat is muted until by their own setting (seconds since 1970); nil when it is not muted so.
    private var mutedUntil: Int32?
    /// The latest photo list, and whether it is the whole list (not the current photo alone), for the next update.
    private var pendingGalleryEntries: [AvatarGalleryEntry] = []
    private var isGalleryComplete = false
    /// The active stories (the loaded ones, expired or not).
    private var expiringStories: [EngineStoryItem] = []
    /// The latest states of the list of all posts (for the albums) and of the list shown.
    private var allPostsState: StoryListContextState?
    private var wallState: StoryListContextState?
    /// The page of all the posts last asked for by the background reading (its token): a page whose read failed leaves
    /// the list's token at it and is not asked for again, until the list starts over.
    private var allPostsReadToken: AnyHashable?

    private var isUpdateScheduled = false
    /// Fires as the next time-bound value changes.
    private var recheckTimer: SwiftSignalKit.Timer?

    private var keepUpdatedDisposable: Disposable?
    private var peerDataDisposable: Disposable?
    private var contactsDisposable: Disposable?
    private var photosDisposable: Disposable?
    private var expiringStoriesDisposable: Disposable?
    private var allPostsDisposable: Disposable?
    private let wallDisposable = MetaDisposable()

    init(context: AccountContext, peerId: EnginePeer.Id, isMyProfile: Bool) {
        self.context = context
        self.peerId = peerId
        self.isMyProfile = isMyProfile

        let allPostsListContext = PeerStoryListContext(account: context.account, peerId: peerId, isArchived: false, folderId: nil)
        self.allPostsListContext = allPostsListContext
        self.wallListContext = allPostsListContext
        self.expiringStoriesContext = PeerExpiringStoryListContext(account: context.account, peerId: peerId)

        self.keepUpdatedDisposable = context.engine.peers.keepPeerUpdated(id: peerId, forceUpdate: true).start()

        self.peerDataDisposable = (context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
            TelegramEngine.EngineData.Item.Peer.Presence(id: peerId),
            TelegramEngine.EngineData.Item.Peer.IsContact(id: peerId),
            TelegramEngine.EngineData.Item.Peer.IsBlocked(id: peerId),
            TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
            TelegramEngine.EngineData.Item.Peer.AboutText(id: peerId),
            TelegramEngine.EngineData.Item.Peer.Birthday(id: peerId),
            TelegramEngine.EngineData.Item.Peer.BusinessLocation(id: peerId),
            TelegramEngine.EngineData.Item.Peer.CommonGroupCount(id: peerId),
            TelegramEngine.EngineData.Item.Peer.StarGiftsCount(id: peerId),
            TelegramEngine.EngineData.Item.Peer.CachedData(id: peerId)
        )
        |> deliverOnMainQueue).start(next: { [weak self] peer, presence, isContact, isBlocked, notificationSettings, aboutText, birthday, businessLocation, commonGroupCount, giftsCount, cachedData in
            guard let self else {
                return
            }
            self.values.peer = peer
            self.values.presence = presence
            self.values.isContact = isContact
            self.values.isBlocked = isBlocked.knownValue
            switch notificationSettings.muteState {
            case let .muted(until):
                self.mutedUntil = until
            case .default, .unmuted:
                self.mutedUntil = nil
            }
            self.values.about = profileData2k17NonEmpty(aboutText.knownValue ?? nil)
            self.values.botDescription = profileData2k17NonEmpty((cachedData as? CachedUserData)?.botInfo?.description)
            self.values.birthday = birthday
            self.values.businessAddress = profileData2k17NonEmpty(businessLocation?.address)
            self.values.commonGroupCount = commonGroupCount
            self.values.giftsCount = giftsCount
            let calls = profileData2k17CallsAvailability(peer: peer, cachedUserData: cachedData as? CachedUserData, isMyProfile: self.isMyProfile)
            self.values.voiceCallsAvailable = calls.voice
            self.values.videoCallsAvailable = calls.video
            self.setNeedsUpdate()
        })

        if isMyProfile {
            let accountPeerId = context.account.peerId
            self.contactsDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Contacts.List(includePresences: false))
            |> deliverOnMainQueue).start(next: { [weak self] contactList in
                guard let self else {
                    return
                }
                self.values.contactsCount = contactList.peers.reduce(0, { count, peer in
                    return profileData2k17IsListedContact(peer, accountPeerId: accountPeerId) ? count + 1 : count
                })
                self.setNeedsUpdate()
            })
        }

        self.photosDisposable = (peerInfoProfilePhotosWithCache(context: context, peerId: peerId)
        |> deliverOnMainQueue).start(next: { [weak self] completeAndEntries in
            guard let self else {
                return
            }
            let (complete, entries) = completeAndEntries
            // As Telegram's profile header does: a new read of the list starts with the current photo alone, which does
            // not replace the whole list already shown.
            if self.pendingGalleryEntries.count > 1 && entries.count == 1 && !complete {
                return
            }
            self.pendingGalleryEntries = entries
            self.isGalleryComplete = complete
            self.setNeedsUpdate()
        })

        self.expiringStoriesDisposable = (self.expiringStoriesContext.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            var stories: [EngineStoryItem] = []
            for item in state.items {
                if case let .item(story) = item {
                    stories.append(story)
                }
            }
            self.expiringStories = stories
            self.setNeedsUpdate()
        })

        self.allPostsDisposable = (allPostsListContext.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.allPostsState = state
            // A list read again from its start (a story changed: it shows its cache, then reads its first page again)
            // is read on to its end again.
            if state.isCached {
                self.allPostsReadToken = nil
            }
            self.setNeedsUpdate()
        })

        self.showList(albumId: nil)
    }

    deinit {
        self.keepUpdatedDisposable?.dispose()
        self.peerDataDisposable?.dispose()
        self.contactsDisposable?.dispose()
        self.photosDisposable?.dispose()
        self.expiringStoriesDisposable?.dispose()
        self.allPostsDisposable?.dispose()
        self.wallDisposable.dispose()
        self.recheckTimer?.invalidate()
    }

    /// Shows all posts (nil) or an album's.
    func selectAlbum(id: Int64?) {
        if id == self.selectedAlbumId {
            return
        }
        self.showList(albumId: id)
    }

    /// Reads the wall's next page, if there is one and none is being read.
    func loadMoreWall() {
        let listContext = self.wallListContext
        // A list still reading its first page (isLoading) or with nothing more (no token) is left alone; a cached list
        // whose first read failed is asked again.
        guard let wallState = self.wallState, wallState.loadMoreToken != nil, !wallState.isLoading else {
            return
        }
        let listId = ObjectIdentifier(listContext)
        if self.listsLoadingMore.contains(listId) {
            return
        }
        self.listsLoadingMore.insert(listId)
        // The completion runs on the main queue once the page is in (or its read failed), never inside this call.
        listContext.loadMore(completion: { [weak self] in
            self?.listsLoadingMore.remove(listId)
        })
    }

    /// Toggles the account's ❤ on the post (setStoryReaction; the list updates itself).
    func toggleLike(post: ProfilePost2k17) {
        let storyId = post.item.id
        // The list's item, if it has the post: the reaction as it is now, not as it was when the card was made.
        let item = self.wallState?.items.first(where: { $0.storyItem.id == storyId })?.storyItem ?? post.item
        let reaction: MessageReaction.Reaction? = item.myReaction == nil ? .builtin("❤") : nil
        let _ = self.context.engine.messages.setStoryReaction(peerId: self.peerId, id: storyId, reaction: reaction).startStandalone()
    }

    /// The account's own post: takes it off the profile (it stays in the archive).
    func removeFromProfile(post: ProfilePost2k17) {
        guard self.isMyProfile else {
            return
        }
        let _ = self.context.engine.messages.updateStoriesArePinned(peerId: self.peerId, ids: [post.item.id: post.item], isPinned: false).startStandalone()
    }

    /// Makes `albumId`'s list (nil: all posts) the wall's, made if it is new, and follows its state.
    private func showList(albumId: Int64?) {
        let listContext: PeerStoryListContext
        if let albumId {
            if let current = self.albumListContexts[albumId] {
                listContext = current
            } else {
                listContext = PeerStoryListContext(account: self.context.account, peerId: self.peerId, isArchived: false, folderId: albumId)
                self.albumListContexts[albumId] = listContext
            }
        } else {
            listContext = self.allPostsListContext
        }
        self.selectedAlbumId = albumId
        self.wallListContext = listContext
        self.wallState = nil
        // A list sends its state at once on subscription.
        self.wallDisposable.set((listContext.state
        |> deliverOnMainQueue).start(next: { [weak self, weak listContext] state in
            guard let self, let listContext, self.wallListContext === listContext else {
                return
            }
            self.wallState = state
            self.setNeedsUpdate()
        }))
        self.setNeedsUpdate()
    }

    /// Makes and sends the state on the next main-queue turn, once for all the changes of this one.
    private func setNeedsUpdate() {
        if self.isUpdateScheduled {
            return
        }
        self.isUpdateScheduled = true
        Queue.mainQueue().justDispatch { [weak self] in
            self?.update()
        }
    }

    private func update() {
        // Showing all posts instead of an album that is gone may change the wall's list, and asking for the next page of
        // all the posts changes its state: before the flag is cleared, so that the state is taken in this update and
        // does not schedule another.
        self.dropSelectedAlbumIfGone()
        self.readAllPostsIfNeeded()
        self.isUpdateScheduled = false

        let now = Int32(Date().timeIntervalSince1970)
        // The nearest time-bound change to come: a mute's end, an active story's expiry.
        var nextChange: Int32?

        var state = self.values

        if let mutedUntil = self.mutedUntil, mutedUntil > now {
            state.isMuted = true
            nextChange = mutedUntil
        } else {
            state.isMuted = false
        }

        // The photos.
        let galleryEntries = self.pendingGalleryEntries
        self.galleryEntries = galleryEntries
        state.photos = profileData2k17Photos(entries: galleryEntries, minimumPixelSide: ProfileData2k17.photoTileMinimumPixelSide)
        state.photosTotalCount = profileData2k17PhotosTotalCount(entries: galleryEntries, isComplete: self.isGalleryComplete, peer: state.peer)
        // The photos among all the posts read so far (the wall album of «Фотографии»), once a page of them is in.
        if let allPostsState = self.allPostsState, allPostsState.hasCache {
            state.wallPhotosCount = photoAlbum2k17PhotoStories(allPostsState.items).count
        } else {
            state.wallPhotosCount = nil
        }

        // The active stories.
        let peerReference = state.peer.flatMap { peer in
            return PeerReference(peer)
        }
        var activeStories: [EngineStoryItem] = []
        for story in self.expiringStories where story.expirationTimestamp > now {
            activeStories.append(story)
            nextChange = min(nextChange ?? story.expirationTimestamp, story.expirationTimestamp)
        }
        if let peerReference, let latest = activeStories.max(by: { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp < rhs.timestamp
            }
            return lhs.id < rhs.id
        }) {
            state.stories = ProfileStories2k17(count: activeStories.count, peerReference: peerReference, latest: latest)
        } else {
            state.stories = nil
        }

        // The wall.
        var wall = ProfileWall2k17()
        wall.albumId = self.selectedAlbumId
        if let wallState = self.wallState {
            if let postsPeerReference = wallState.peerReference ?? peerReference {
                wall.posts = wallState.items.map { item in
                    return ProfilePost2k17(peerReference: postsPeerReference, item: item.storyItem)
                }
            }
            wall.totalCount = max(wallState.totalCount, wall.posts.count)
            // A page is in once the cache had one or the server answered (which gives hasCache too).
            wall.isLoading = !wallState.hasCache
            // While the items are the cache's, the token is the first page's, which the list reads by itself.
            wall.canLoadMore = wallState.loadMoreToken != nil && !wallState.isCached
        }
        wall.albums = (self.allPostsState?.availableFolders ?? []).map { folder in
            return ProfileAlbum2k17(id: folder.id, title: folder.title)
        }
        state.wall = wall

        self.currentState = state
        self.statePromise.set(.single(state))

        self.updateRecheckTimer(nextChange: nextChange, now: now)
    }

    /// Asks for the next page of all the posts once the last one is in, until the list's end (or allPostsReadLimit
    /// posts): the photos among them are counted. The list's first page is its own (it reads it by itself, the cache's
    /// items meanwhile); a page whose read failed is not asked for again.
    private func readAllPostsIfNeeded() {
        guard let allPostsState = self.allPostsState, let token = allPostsState.loadMoreToken, !allPostsState.isLoading, !allPostsState.isCached, allPostsState.items.count < ProfileData2k17.allPostsReadLimit, token != self.allPostsReadToken else {
            return
        }
        self.allPostsReadToken = token
        // No completion: the page's state, with the next page's token, asks for the next one.
        self.allPostsListContext.loadMore(completion: nil)
    }

    /// Shows all posts again if the selected album is no longer among the person's albums by the server's answer (it
    /// was deleted meanwhile); its list is dropped.
    private func dropSelectedAlbumIfGone() {
        guard let selectedAlbumId = self.selectedAlbumId, let allPostsState = self.allPostsState, !allPostsState.isCached else {
            return
        }
        if allPostsState.availableFolders.contains(where: { $0.id == selectedAlbumId }) {
            return
        }
        self.showList(albumId: nil)
        self.albumListContexts.removeValue(forKey: selectedAlbumId)
    }

    /// One timer for the next time-bound change, a second after it (as MessagesFeed2k17's): the state is made again.
    private func updateRecheckTimer(nextChange: Int32?, now: Int32) {
        self.recheckTimer?.invalidate()
        self.recheckTimer = nil
        guard let nextChange else {
            return
        }
        let timeout = min(Double(nextChange - now) + 1.0, ProfileData2k17.maximumRecheckInterval)
        let timer = SwiftSignalKit.Timer(timeout: timeout, repeat: false, completion: { [weak self] in
            self?.setNeedsUpdate()
        }, queue: Queue.mainQueue())
        self.recheckTimer = timer
        timer.start()
    }
}

/// The whole number of `peer`'s profile photos by the avatar gallery's `entries` (nil while not known): the count the
/// server gave with them, else the whole list's length (`isComplete`: not the current photo alone). The «Фотографии»
/// screen's profile photo album and the channel page's «фото» counter count them so too.
func profileData2k17PhotosTotalCount(entries: [AvatarGalleryEntry], isComplete: Bool, peer: EnginePeer?) -> Int? {
    if let totalCount = entries.lazy.compactMap({ $0.indexData?.totalCount }).first {
        return Int(totalCount)
    }
    if isComplete && !entries.isEmpty {
        return entries.count
    }
    if isComplete, let peer, peer.profileImageRepresentations.isEmpty {
        // An empty "whole" list also comes before the first read (the cache's placeholder): it is believed only for a
        // peer with no photo.
        return 0
    }
    return nil
}

/// `string` trimmed, nil if nothing is left.
private func profileData2k17NonEmpty(_ string: String?) -> String? {
    guard let string else {
        return nil
    }
    let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

/// Whether the person can be called and video called, as Telegram's profile header decides it
/// (peerInfoHeaderButtons): not a deleted account, a bot or a support account, and by the person's full info once it is
/// known (voice until then, video only once known). Nobody calls themselves.
private func profileData2k17CallsAvailability(peer: EnginePeer?, cachedUserData: CachedUserData?, isMyProfile: Bool) -> (voice: Bool, video: Bool) {
    guard !isMyProfile, let peer, case let .user(user) = peer, !peer.isDeleted, user.botInfo == nil, !user.flags.contains(.isSupport) else {
        return (false, false)
    }
    guard let cachedUserData else {
        return (true, false)
    }
    return (cachedUserData.voiceCallsAvailable, cachedUserData.videoCallsAvailable)
}

/// Whether the Friends screen lists `peer` (FriendsContacts2k17): a person with a name, not the account itself, not a
/// deleted account. The own page's counter of friends counts the same contacts.
private func profileData2k17IsListedContact(_ peer: EnginePeer, accountPeerId: EnginePeer.Id) -> Bool {
    guard case let .user(user) = peer else {
        return false
    }
    if user.id == accountPeerId || peer.isDeleted {
        return false
    }
    let firstName = (user.firstName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let lastName = (user.lastName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return !firstName.isEmpty || !lastName.isEmpty
}

/// The photo strip's tiles from the avatar gallery's entries, in their order: each from the smallest representation at
/// least `minimumPixelSide` on its shorter side, else the largest. An entry with no picture has no tile but keeps its
/// place in the gallery (`index`). The «Фотографии» screen's profile photos are made so too (PhotoAlbumAvatars2k17Loader).
func profileData2k17Photos(entries: [AvatarGalleryEntry], minimumPixelSide: Int32) -> [ProfilePhoto2k17] {
    var photos: [ProfilePhoto2k17] = []
    var usedIds = Set<String>()
    for (index, entry) in entries.enumerated() {
        guard let representation = profileData2k17TileRepresentation(entry.representations, minimumPixelSide: minimumPixelSide) else {
            continue
        }
        // The gallery's own identity of the photo: its largest representation's resource. It stays as the list is read
        // again (the current photo keeps its representations when the whole list replaces it alone). A photo in the
        // list twice gets its place appended the second time.
        var id: String
        if case let .resource(resourceId) = entry.id {
            id = resourceId
        } else {
            id = "entry\(index)"
        }
        if usedIds.contains(id) {
            id += "#\(index)"
        }
        usedIds.insert(id)
        photos.append(ProfilePhoto2k17(id: id, resource: representation.reference, immediateThumbnail: entry.immediateThumbnailData, index: index))
    }
    return photos
}

/// The smallest of `representations` at least `minimumPixelSide` on its shorter side, else the largest; nil if there is
/// none.
private func profileData2k17TileRepresentation(_ representations: [ImageRepresentationWithReference], minimumPixelSide: Int32) -> ImageRepresentationWithReference? {
    var smallestLargeEnough: (representation: ImageRepresentationWithReference, side: Int32)?
    var largest: (representation: ImageRepresentationWithReference, side: Int32)?
    for representation in representations {
        let dimensions = representation.representation.dimensions
        let side = min(dimensions.width, dimensions.height)
        if side >= minimumPixelSide && side < (smallestLargeEnough?.side ?? Int32.max) {
            smallestLargeEnough = (representation, side)
        }
        if side > (largest?.side ?? -1) {
            largest = (representation, side)
        }
    }
    return smallestLargeEnough?.representation ?? largest?.representation
}
