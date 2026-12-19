import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import DirectMediaImageCache
import PhotoResources

// OldGram: a photo's tile on the 2к17 «Фотографии» screens (the album list's strips, PhotoAlbums2k17Screen; the album's
// grid, PhotoAlbum2k17Screen), and the tiles' widths as the reference app laid them out (Tokens2k17.PhotoAlbums). A
// tile shows any of the three kinds of photo the same way: the picture aspect-filled and cropped to the tile, on the
// placeholder until it is in. A profile photo and a story are drawn from DirectMediaImageCache's pictures (the person
// page's strip and wall do the same); a channel post's photo from Telegram's media grid signal in a TransformImageNode,
// which Telegram's media viewer flies out of and back into; a chat's GIF (its «Вложения») likewise, its first frame.

/// The screens' colours for `theme`: night for a dark theme, day otherwise.
func photoAlbums2k17Colors(theme: PresentationTheme) -> Tokens2k17.PhotoAlbums.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.PhotoAlbums.night : Tokens2k17.PhotoAlbums.day
}

/// `aspect` within the grid's clamp (9:16 … 16:9): what a tile's width is made from.
func photoAlbum2k17ClampedAspect(_ aspect: CGFloat) -> CGFloat {
    let tokens = Tokens2k17.PhotoAlbums.Grid.self
    if !aspect.isFinite || aspect <= 0.0 {
        return 1.0
    }
    return min(max(aspect, tokens.minAspect), tokens.maxAspect)
}

/// The widths of a strip's tiles: each Tokens2k17.PhotoAlbums.List.stripHeight tall and as wide as its aspect gives,
/// truncated to a whole point, as the reference's album row cell sized them.
func photoAlbum2k17StripWidth(aspect: CGFloat) -> CGFloat {
    return max(1.0, floor(photoAlbum2k17ClampedAspect(aspect) * Tokens2k17.PhotoAlbums.List.stripHeight))
}

/// The widths of a grid row's tiles across `width`, as the reference's grid justified them (Tokens2k17.PhotoAlbums.Grid):
/// each tile's base width from its clamped aspect at the tile's height, all of them zoomed by one factor so that the row
/// fills the width with its gaps, a lone photo at most 3 times its base width.
func photoAlbum2k17RowWidths(aspects: [CGFloat], width: CGFloat) -> [CGFloat] {
    let tokens = Tokens2k17.PhotoAlbums.Grid.self
    if aspects.isEmpty {
        return []
    }
    let ratios = aspects.map(photoAlbum2k17ClampedAspect)
    let ratioSum = ratios.reduce(0.0, +) * tokens.tileHeight
    let available = width - CGFloat(ratios.count - 1) * tokens.tileSpacing
    var zoom = ratioSum > 0.0 ? available / ratioSum : 1.0
    if ratios.count == 1 {
        zoom = min(zoom, tokens.singleZoomMax)
    }
    return ratios.map { ratio in
        let base = (ratio * tokens.tileHeight).rounded()
        return max(1.0, (base * zoom).rounded())
    }
}

/// What a tile's picture is of: another one is loaded again, the same one is kept as the album is read again.
private enum PhotoAlbumPictureKey2k17: Equatable {
    case avatar(String)
    case story(id: Int32, mediaId: EngineMedia.Id?)
    case message(id: EngineMessage.Id, mediaId: EngineMedia.Id?, hasSpoiler: Bool)
}

/// A photo's tile: a button (it dims while pressed) showing the item's picture. The parent sets its frame; the picture is
/// asked for once the tile has a size, at that size in pixels.
final class PhotoAlbumTile2k17View: UIControl {
    /// The picture of a profile photo or a story.
    private let pictureView: UIView
    /// The picture of a channel post's photo (made for the first one).
    private var imageNode: TransformImageNode?
    private let loadDisposable = MetaDisposable()

    private var context: AccountContext?
    private var imageCache: DirectMediaImageCache?
    /// The item shown; nil before the first update.
    private(set) var item: PhotoAlbumItem2k17?
    private var pictureKey: PhotoAlbumPictureKey2k17?
    /// The picture is to be asked for at the next layout (a new item's).
    private var needsLoad = false
    /// The size and placeholder the image node was last laid out with.
    private var imageNodeLayout: (size: CGSize, placeholder: UIColor)?
    private var placeholderColor: UIColor = .clear

    var pressed: ((PhotoAlbumItem2k17) -> Void)?

    /// The viewer shows this item: its picture is hidden, the placeholder shows.
    var isMediaHidden = false {
        didSet {
            if self.isMediaHidden != oldValue {
                self.pictureView.isHidden = self.isMediaHidden
                self.imageNode?.isHidden = self.isMediaHidden
            }
        }
    }

    override init(frame: CGRect) {
        self.pictureView = UIView()
        self.pictureView.isUserInteractionEnabled = false
        self.pictureView.layer.contentsGravity = .resizeAspectFill
        self.pictureView.layer.masksToBounds = true

        super.init(frame: frame)

        self.clipsToBounds = true
        self.addSubview(self.pictureView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.loadDisposable.dispose()
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.News.storyHighlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        if let item = self.item {
            self.pressed?(item)
        }
    }

    /// Shows `item`: its placeholder at once, its picture loaded again only if it is another picture.
    func update(item: PhotoAlbumItem2k17, context: AccountContext, imageCache: DirectMediaImageCache, colors: Tokens2k17.PhotoAlbums.Colors, strings: PhotoAlbums2k17Strings) {
        self.item = item
        self.context = context
        self.imageCache = imageCache
        self.placeholderColor = colors.placeholder
        // The placeholder's colour shows until the picture is in; it also makes all of the tile take touches.
        self.backgroundColor = colors.placeholder
        if case let .message(_, media, _) = item.content, case let .file(file) = media, file.isAnimated {
            self.accessibilityLabel = "GIF"
        } else {
            self.accessibilityLabel = strings.photo
        }

        let pictureKey: PhotoAlbumPictureKey2k17
        switch item.content {
        case let .avatar(photo, _):
            pictureKey = .avatar(photo.id)
        case let .story(post):
            pictureKey = .story(id: post.item.id, mediaId: post.item.media.id)
        case let .message(message, media, hasSpoiler):
            pictureKey = .message(id: message.id, mediaId: media.id, hasSpoiler: hasSpoiler)
        }
        if self.pictureKey != pictureKey {
            self.pictureKey = pictureKey
            self.loadDisposable.set(nil)
            self.pictureView.layer.contents = nil
            self.imageNode?.reset()
            self.imageNodeLayout = nil
            self.needsLoad = true
        }
        self.setNeedsLayout()
    }

    /// Drops the picture and cancels its load (a reused row's tile, before another item).
    func reset() {
        self.loadDisposable.set(nil)
        self.pictureView.layer.contents = nil
        self.imageNode?.reset()
        self.imageNodeLayout = nil
        self.item = nil
        self.pictureKey = nil
        self.needsLoad = false
        self.isMediaHidden = false
    }

    /// The channel post's picture, for Telegram's media viewer to fly out of and back into; nil for another item.
    func mediaTransition() -> NewsPostMediaTransition2k17? {
        guard let item = self.item, case .message = item.content, let imageNode = self.imageNode else {
            return nil
        }
        return (node: imageNode, rect: imageNode.bounds, snapshot: { [weak imageNode] in
            return (imageNode?.view.snapshotContentTree(unhide: true), nil)
        })
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        self.pictureView.frame = CGRect(origin: CGPoint(), size: size)

        if let imageNode = self.imageNode, let item = self.item, case .message = item.content {
            imageNode.frame = CGRect(origin: CGPoint(), size: size)
            if size.width > 0.0 && size.height > 0.0 && (self.imageNodeLayout?.size != size || self.imageNodeLayout?.placeholder != self.placeholderColor) {
                self.imageNodeLayout = (size, self.placeholderColor)
                let imageSize = CGSize(width: item.aspect, height: 1.0).aspectFilled(size)
                let apply = imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: imageSize, boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: self.placeholderColor))
                apply()
            }
        }

        if self.needsLoad && size.width > 0.0 && size.height > 0.0 {
            self.needsLoad = false
            self.loadPicture(size: size)
        }
    }

    /// Asks for the item's picture at `size`: a profile photo as a square, a story at its own aspect, each at least as
    /// large in pixels as the tile filled by it (rounded up to 100 px, so that the strip's and the grid's tiles share the
    /// cached pictures); a channel post's through Telegram's media grid signals.
    private func loadPicture(size: CGSize) {
        guard let item = self.item, let context = self.context, let imageCache = self.imageCache else {
            return
        }
        let scale = UIScreenScale
        func pixels(_ points: CGFloat) -> Int {
            let value = Int(ceil(points * scale))
            return max(100, ((value + 99) / 100) * 100)
        }
        switch item.content {
        case let .avatar(photo, peerReference):
            let side = pixels(max(size.width, size.height))
            guard let result = imageCache.getAvatarImage(peer: peerReference, resource: photo.resource, immediateThumbnail: photo.immediateThumbnail, size: side, synchronous: false) else {
                return
            }
            self.setPicture(result)
        case let .story(post):
            // The story's own aspect, so that the strip's tall tile gets all of it.
            let aspect = min(max(item.aspect, 0.25), 4.0)
            let width = pixels(max(size.width, size.height * aspect))
            guard let result = imageCache.getImage(peer: post.peerReference, story: post.item, media: post.item.media._asMedia(), width: width, aspectRatio: aspect, possibleWidths: [width], includeBlurred: true, synchronous: false) else {
                return
            }
            self.setPicture(result)
        case let .message(message, media, hasSpoiler):
            let imageNode: TransformImageNode
            if let current = self.imageNode {
                imageNode = current
            } else {
                imageNode = TransformImageNode()
                imageNode.isUserInteractionEnabled = false
                imageNode.isHidden = self.isMediaHidden
                self.insertSubview(imageNode.view, aboveSubview: self.pictureView)
                self.imageNode = imageNode
                self.setNeedsLayout()
            }
            let reference = MessageReference(message._asMessage())
            let representationSide = CGFloat(pixels(max(size.width, size.height)))
            if case let .image(image) = media {
                imageNode.setSignal(mediaGridMessagePhoto(account: context.account, userLocation: .peer(message.id.peerId), photoReference: .message(message: reference, media: image), fullRepresentationSize: CGSize(width: representationSide, height: representationSide), blurred: hasSpoiler), attemptSynchronously: false)
            } else if case let .file(file) = media {
                // A GIF or a video of a chat's «Вложения» (ChatAttachments2k17Screen): its first frame, still.
                imageNode.setSignal(chatMessageVideoThumbnail(account: context.account, userLocation: .peer(message.id.peerId), fileReference: .message(message: reference, media: file), blurred: hasSpoiler), attemptSynchronously: false)
            } else {
                imageNode.reset()
            }
        }
    }

    /// The blurred stand-in at once, if there is one, then each picture the load gives (a stored or blurred one first).
    private func setPicture(_ result: DirectMediaImageCache.GetMediaResult) {
        if let image = result.image ?? result.blurredImage {
            self.pictureView.layer.contents = image.cgImage
        }
        guard let loadSignal = result.loadSignal else {
            self.loadDisposable.set(nil)
            return
        }
        self.loadDisposable.set((loadSignal
        |> deliverOnMainQueue).start(next: { [weak self] image in
            guard let self, let image else {
                return
            }
            self.pictureView.layer.contents = image.cgImage
        }))
    }
}
