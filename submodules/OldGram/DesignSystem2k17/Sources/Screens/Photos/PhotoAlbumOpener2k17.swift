import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import StoryContainerScreen
import PeerAvatarGalleryUI

// OldGram: what a photo's tile opens on the 2к17 «Фотографии» screens (the album list's strips, PhotoAlbums2k17Screen;
// the album's grid, PhotoAlbum2k17Screen), where the reference opened its photo viewer at the photo: Telegram's
// viewers, which page through the album's whole source.
// - A profile photo: Telegram's avatar gallery at it, on the album's list (the person page's photos open so too); it
//   fades in, as on the page.
// - A photo story posted to the profile: Telegram's story viewer at it, paging through all the person's posts (videos
//   too: the viewer's album actions need the page's own list), growing out of the tile and going back into the tile of
//   the story it shows last (the tile hidden meanwhile, the screen scrolled to it); near the end of the stories read,
//   the next page is read, so that the viewer can go on.
// - A channel post's photo: Telegram's media viewer at it, paging through the channel's media (its photos and videos,
//   as in a chat) older to the right as the grid is ordered (NewsPostOpener2k17.openMedia), flying out of the tile and
//   back into it, the tile hidden while it shows.

/// Opens an album's photos for one screen. Main thread only.
final class PhotoAlbumOpener2k17 {
    private let context: AccountContext
    private let peer: EnginePeer
    /// The channel media's viewer.
    private let newsOpener: NewsPostOpener2k17

    /// The screen showing the tiles: the viewers are pushed on its navigation controller or presented over it.
    weak var controller: ViewController? {
        didSet {
            self.newsOpener.controller = self.controller
        }
    }
    /// The tile showing an item on the screen now, scrolled into view first if asked (the second argument); nil if none.
    var tileView: ((PhotoAlbumItemId2k17, Bool) -> PhotoAlbumTile2k17View?)?
    /// The items a viewer shows now, whose tiles are hidden.
    var hiddenItemsChanged: ((Set<PhotoAlbumItemId2k17>) -> Void)?

    private var hiddenMessageIds = Set<EngineMessage.Id>()
    private var hiddenStoryId: Int32?
    private var hiddenMediaDisposable: Disposable?
    /// The story viewer's content being read, until it is pushed: one story opens at a time.
    private var pendingStoryContent: PeerStoryListContentContextImpl?
    private let storyOpenDisposable = MetaDisposable()
    private let storyFocusDisposable = MetaDisposable()

    init(context: AccountContext, peer: EnginePeer) {
        self.context = context
        self.peer = peer
        self.newsOpener = NewsPostOpener2k17(context: context)

        self.newsOpener.mediaTransition = { [weak self] messageId in
            return self?.tileView?(.message(messageId), false)?.mediaTransition()
        }

        // Telegram's media viewer hides the photo or video it shows in its source, as a chat does.
        self.hiddenMediaDisposable = (context.sharedContext.mediaManager.galleryHiddenMediaManager.hiddenIds()
        |> deliverOnMainQueue).start(next: { [weak self] ids in
            guard let self else {
                return
            }
            var messageIds = Set<EngineMessage.Id>()
            for id in ids {
                switch id {
                case let .chat(accountId, messageId, _):
                    if accountId == self.context.account.id {
                        messageIds.insert(messageId)
                    }
                }
            }
            if self.hiddenMessageIds != messageIds {
                self.hiddenMessageIds = messageIds
                self.notifyHiddenItems()
            }
        })
    }

    deinit {
        self.hiddenMediaDisposable?.dispose()
        self.storyOpenDisposable.dispose()
        self.storyFocusDisposable.dispose()
    }

    /// The items hidden now.
    var hiddenItems: Set<PhotoAlbumItemId2k17> {
        var ids = Set<PhotoAlbumItemId2k17>()
        for messageId in self.hiddenMessageIds {
            ids.insert(.message(messageId))
        }
        if let hiddenStoryId = self.hiddenStoryId {
            ids.insert(.story(hiddenStoryId))
        }
        return ids
    }

    private func notifyHiddenItems() {
        self.hiddenItemsChanged?(self.hiddenItems)
    }

    /// Opens `item` of `loader`'s album in its viewer.
    func open(_ item: PhotoAlbumItem2k17, loader: PhotoAlbumLoader2k17) {
        switch item.content {
        case let .avatar(photo, _):
            if let loader = loader as? PhotoAlbumAvatars2k17Loader {
                self.openAvatar(photo, entries: loader.galleryEntries)
            }
        case let .story(post):
            if let loader = loader as? PhotoAlbumStories2k17Loader {
                self.openStory(post, loader: loader)
            }
        case let .message(message, _, _):
            self.newsOpener.openMedia(message: message, reverseGalleryOrder: true)
        }
    }

    /// Telegram's avatar gallery at `photo`, on the album's entries, over everything; it fades in.
    private func openAvatar(_ photo: ProfilePhoto2k17, entries: [AvatarGalleryEntry]) {
        guard let controller = self.controller else {
            return
        }
        let centralEntryIndex: Int? = photo.index >= 0 && photo.index < entries.count ? photo.index : nil
        let gallery = AvatarGalleryController(context: self.context, peer: self.peer, remoteEntries: entries.isEmpty ? nil : Promise<[AvatarGalleryEntry]>(entries), skipInitial: !entries.isEmpty, centralEntryIndex: centralEntryIndex, replaceRootController: { _, _ in
        })
        controller.present(gallery, in: .window(.root), with: AvatarGalleryControllerPresentationArguments(transitionArguments: { _ in
            return nil
        }))
    }

    /// Telegram's story viewer at `post`, paging through the loader's list, as the person page's wall opens a post.
    private func openStory(_ post: ProfilePost2k17, loader: PhotoAlbumStories2k17Loader) {
        if self.pendingStoryContent != nil {
            return
        }
        let storyId = post.item.id
        let content = PeerStoryListContentContextImpl(context: self.context, listContext: loader.listContext, initialId: EngineStoryId(peerId: self.peer.id, id: storyId), splitIndexIntoDays: true)
        self.pendingStoryContent = content
        self.storyOpenDisposable.set((content.state
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self, weak loader] _ in
            guard let self, self.pendingStoryContent === content else {
                return
            }
            self.pendingStoryContent = nil
            guard let loader, let controller = self.controller else {
                return
            }

            var transitionIn: StoryContainerScreen.TransitionIn?
            if let tileView = self.tileView?(.story(storyId), false), tileView.window != nil {
                transitionIn = StoryContainerScreen.TransitionIn(sourceView: tileView, sourceRect: tileView.bounds, sourceCornerRadius: 0.0, sourceIsAvatar: false)
            }
            let storyContainerScreen = StoryContainerScreen(context: self.context, content: content, transitionIn: transitionIn, transitionOut: { [weak self] _, itemId in
                guard let storyId = itemId.base as? Int32, let tileView = self?.tileView?(.story(storyId), true), tileView.window != nil else {
                    return nil
                }
                return StoryContainerScreen.TransitionOut(destinationView: tileView, transitionView: nil, destinationRect: tileView.bounds, destinationCornerRadius: 0.0, destinationIsAvatar: false, completed: {})
            })
            self.storyFocusDisposable.set((storyContainerScreen.focusedItem
            |> deliverOnMainQueue).start(next: { [weak self, weak loader] storyId in
                guard let self, let loader else {
                    return
                }
                self.storyFocused(storyId?.id, loader: loader)
            }))
            controller.push(storyContainerScreen)
        }))
    }

    /// The viewer shows the story `storyId` (nil once it is closed): its tile is hidden and scrolled into view; near the
    /// end of the stories read, the next page is read.
    private func storyFocused(_ storyId: Int32?, loader: PhotoAlbumStories2k17Loader) {
        if self.hiddenStoryId != storyId {
            self.hiddenStoryId = storyId
            self.notifyHiddenItems()
        }
        guard let storyId else {
            return
        }
        let _ = self.tileView?(.story(storyId), true)
        let items = loader.currentState.items
        if let index = items.firstIndex(where: { $0.id == .story(storyId) }), index >= items.count - 3 {
            loader.loadMore()
        }
    }
}
