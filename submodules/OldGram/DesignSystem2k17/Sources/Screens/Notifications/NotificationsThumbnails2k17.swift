import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import DirectMediaImageCache

// OldGram: the square previews on the right of the 2к17 Notifications tab's rows (NotificationsScreen2k17): the story a
// reaction is to, and a reply's photo or video. Telegram's DirectMediaImageCache makes them, as for the profile's story
// grid: a square of the asked width in pixels, aspect-filled, read from its cache on a background queue or else fetched
// (a story's media through the story, a reply's through its message in the Replies chat) and then cached.

/// What a row's preview shows.
enum NotificationsThumbnail2k17: Equatable {
    /// A story of the account's, `peer` being the account's reference (StoryListContextState.peerReference).
    case story(peer: PeerReference, item: EngineStoryItem)
    /// A photo, or a video's or GIF's preview, of `message` (a message of the Replies chat).
    case message(EngineMessage, media: EngineMedia)

    /// What a preview is a picture of: the story or the message, and its media.
    enum Id: Hashable {
        case story(id: Int32, media: EngineMedia.Id?)
        case message(id: EngineMessage.Id, media: EngineMedia.Id?)
    }

    /// Two previews with one id show the same picture, though the rest may differ (a story's newer view counts, a
    /// message whose replied-to comment has come in): a row keeps the image it has rather than loading it again.
    var id: Id {
        switch self {
        case let .story(_, item):
            return .story(id: item.id, media: item.media.id)
        case let .message(message, media):
            return .message(id: message.id, media: media.id)
        }
    }
}

/// The preview of a reply's media: its first photo, or video or GIF with a preview, unless it is hidden (a spoiler,
/// secret media). Nil for any other message.
func notificationsThumbnail2k17(message: EngineMessage) -> NotificationsThumbnail2k17? {
    if message.containsSecretMedia {
        return nil
    }
    for attribute in message.attributes {
        if attribute is MediaSpoilerMessageAttribute {
            return nil
        }
    }
    for media in message.engineMedia {
        switch media {
        case let .image(image):
            if !image.representations.isEmpty {
                return .message(message, media: media)
            }
        case let .file(file):
            if (file.isVideo || file.isAnimated) && !file.isSticker && !file.isVideoSticker && !file.previewRepresentations.isEmpty {
                return .message(message, media: media)
            }
        default:
            break
        }
    }
    return nil
}

/// Makes the previews of the Notifications tab's rows. One per screen; main thread.
final class NotificationsThumbnails2k17 {
    private let cache: DirectMediaImageCache

    init(context: AccountContext) {
        self.cache = DirectMediaImageCache(account: context.account)
    }

    /// The preview of `thumbnail` as a square `size` points wide: a stand-in if one is cached (a blurred one, or the
    /// image at another size), then the image itself once it is loaded; nil if there is none. The images are drawn at
    /// scale 1 (`size` times the screen's scale pixels wide): show them aspect-filled, e.g. as a layer's contents with
    /// `.resizeAspectFill` gravity. Delivered on the main queue; dispose the subscription when the row is reused.
    func image(for thumbnail: NotificationsThumbnail2k17, size: CGFloat) -> Signal<UIImage?, NoError> {
        let width = max(1, Int(ceil(size * UIScreenScale)))
        let result: DirectMediaImageCache.GetMediaResult?
        switch thumbnail {
        case let .story(peer, item):
            let media: EngineMedia
            switch item.media {
            case .image, .file:
                media = item.media
            default:
                return .single(nil)
            }
            result = self.cache.getImage(peer: peer, story: item, media: media._asMedia(), width: width, aspectRatio: 1.0, possibleWidths: [width], includeBlurred: false, synchronous: false)
        case let .message(message, media):
            result = self.cache.getImage(message: message._asMessage(), media: media._asMedia(), width: width, possibleWidths: [width], includeBlurred: false, synchronous: false)
        }
        guard let loadSignal = result?.loadSignal else {
            return .single(nil)
        }
        return loadSignal
        |> deliverOnMainQueue
    }
}
