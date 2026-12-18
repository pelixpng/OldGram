import Foundation
import UIKit
import CoreImage
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode
import DirectMediaImageCache
import UIKitRuntimeUtils

// OldGram: the 2к17 page's header block (ProfileScreen2k17), as the reference app drew a person's page in March 2018:
// on white, the avatar with the name, the status (and the phone glyph) and the details line right of it and the (i)
// button on the right; under them the buttons ("Редактировать", or "Сообщение" and "У Вас в друзьях"), the counters
// row, the photos' header and their strip with the stories tile first, and the action row ("ЗАПИСЬ", "ФОТО";
// "ПОДАРОК"). Its top part (ProfileHeaderTop2k17View) is also the details screen's header (ProfileDetailsScreen2k17).
// Every number and colour is Tokens2k17.Profile's (Header, Buttons, Counters, Photos, Actions), measured from the
// reference's screens.

/// The page's image cache: the app's shared one (DirectMediaImageCache, AccountContextImpl.imageCache), or one of our own
/// if the context has none; either reads and writes the same files. The channel page's header (ChannelHeader2k17View)
/// uses it too.
func profileHeader2k17ImageCache(context: AccountContext) -> DirectMediaImageCache {
    if let imageCache = context.imageCache as? DirectMediaImageCache {
        return imageCache
    }
    return DirectMediaImageCache(account: context.account)
}

/// `text`'s width in `font`, rounded up to a whole point: how the reference sized its labels (the counters' items, the
/// phone glyph after the status, the actions' titles; the channel page's too).
func profileHeader2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

/// Transparent contents for a control that draws nothing itself (the avatar, the (i)), so that all of its frame gets
/// touches: a layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
/// The channel page's header uses it too.
let profileHeader2k17TransparentContents: CGImage? = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
    context.clear(CGRect(origin: CGPoint(), size: size))
})?.cgImage

/// The context the stories tile's blur is rendered with: one for the page's lifetime of the app, as Core Image wants.
private let profileHeader2k17BlurContext = CIContext(options: nil)

/// The stories tile's picture: `image` (a square preview of the latest story) blurred as the reference blurred it, by
/// Tokens2k17.Profile.Photos.storiesBlurRadius points of the tile, whatever the image's size in pixels (a blurred stand-in
/// is 32 px wide, the preview itself tileHeight). The edges are clamped, so the corners do not fade to clear. Runs off
/// the main queue.
private func profileHeader2k17BlurredStoryImage(_ image: UIImage) -> UIImage? {
    guard let cgImage = image.cgImage, cgImage.width > 0 else {
        return nil
    }
    let radius = Tokens2k17.Profile.Photos.storiesBlurRadius * CGFloat(cgImage.width) / Tokens2k17.Profile.Photos.tileHeight
    let input = CIImage(cgImage: cgImage)
    let output = input.clampedToExtent().applyingGaussianBlur(sigma: Double(radius)).cropped(to: input.extent)
    guard let result = profileHeader2k17BlurContext.createCGImage(output, from: input.extent) else {
        return nil
    }
    return UIImage(cgImage: result)
}

/// The avatar's initials, as the reference drew them: SF Regular, their capitals 23 pt tall in the 85 pt circle (the
/// screenshots' "АМ" and "МК", 3 pt stems). The tokens measure no font for them, Telegram's own (avatarPlaceholderFont)
/// is rounded and bold.
private let profileHeaderTop2k17InitialsFont = UIFont.systemFont(ofSize: 32.5)

/// The top of the header: the avatar, the name, the status (and the phone glyph of someone on a phone), the details line,
/// and the (i) button on the page. Lays out against its bounds' top; the parent gives it its height
/// (Tokens2k17.Profile.Buttons.top on the page, Details.headerHeight on the details screen). Its background is clear (the
/// parent's block, or the details screen's grey, shows through).
final class ProfileHeaderTop2k17View: UIView {
    private let context: AccountContext
    private let avatarButton: ProfileHeaderAvatar2k17Button
    private let nameLabel: UILabel
    private let statusLabel: UILabel
    private let deviceView: UIImageView
    private let detailsLabel: UILabel
    private let infoButton: MoreScreen2k17BarButton

    /// A tap on the avatar (the photo gallery).
    var avatarPressed: (() -> Void)?
    /// A tap on the (i) (the details screen).
    var infoPressed: (() -> Void)?

    /// The last update's model and options; nil before it.
    private var model: ProfileHeaderTop2k17Model?
    private var showsInfoButton: Bool = false
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    init(context: AccountContext) {
        self.context = context

        self.avatarButton = ProfileHeaderAvatar2k17Button(imageCache: profileHeader2k17ImageCache(context: context))

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Profile.Header.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail

        self.statusLabel = UILabel()
        self.statusLabel.font = Tokens2k17.Profile.Header.statusFont
        self.statusLabel.numberOfLines = 1
        self.statusLabel.lineBreakMode = .byTruncatingTail

        self.deviceView = UIImageView()
        self.deviceView.isUserInteractionEnabled = false
        self.deviceView.isAccessibilityElement = false

        self.detailsLabel = UILabel()
        self.detailsLabel.font = Tokens2k17.Profile.Header.detailFont
        self.detailsLabel.numberOfLines = 1
        self.detailsLabel.lineBreakMode = .byTruncatingTail

        self.infoButton = MoreScreen2k17BarButton(frame: CGRect())

        super.init(frame: CGRect())

        self.addSubview(self.avatarButton)
        self.addSubview(self.nameLabel)
        self.addSubview(self.statusLabel)
        self.addSubview(self.deviceView)
        self.addSubview(self.detailsLabel)
        self.addSubview(self.infoButton)

        self.avatarButton.pressed = { [weak self] in
            self?.avatarPressed?()
        }
        self.infoButton.pressed = { [weak self] in
            self?.infoPressed?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The avatar's circle (the gallery's transition source).
    var avatarView: UIView {
        return self.avatarButton
    }

    /// `leftInset` and `rightInset` are the safe insets: the content keeps them from the view's edges.
    func update(model: ProfileHeaderTop2k17Model, showsInfoButton: Bool, colors: Tokens2k17.Profile.Colors, theme: PresentationTheme, leftInset: CGFloat, rightInset: CGFloat) {
        self.model = model
        self.showsInfoButton = showsInfoButton
        self.leftInset = leftInset
        self.rightInset = rightInset

        let strings = ProfileScreen2k17Strings(languageCode: self.context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)

        self.avatarButton.update(context: self.context, theme: theme, peer: model.peer, accessibilityLabel: model.name)

        self.nameLabel.text = model.name
        self.nameLabel.textColor = colors.name
        self.statusLabel.text = model.status
        self.statusLabel.textColor = colors.secondaryText
        self.deviceView.image = ProfileIcon2k17.device.image(color: colors.device)
        self.deviceView.isHidden = !model.showsDevice
        self.detailsLabel.text = model.details
        self.detailsLabel.textColor = colors.secondaryText
        self.detailsLabel.isHidden = model.details == nil

        self.infoButton.update(image: ProfileIcon2k17.info.image(color: colors.accent), accessibilityLabel: strings.info)
        self.infoButton.isHidden = !showsInfoButton

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let model = self.model else {
            return
        }
        let width = self.bounds.width

        let avatarSize = Tokens2k17.Profile.Header.avatarSize
        self.avatarButton.frame = CGRect(x: self.leftInset + Tokens2k17.Profile.Header.avatarLeft, y: Tokens2k17.Profile.Header.avatarTop, width: avatarSize, height: avatarSize)

        // The (i): its tap target centred on the glyph's square, the square centred in it.
        let infoTapSize = Tokens2k17.Profile.Header.infoTapSize
        let infoCenterX = width - self.rightInset - Tokens2k17.Profile.Header.infoCenterRightInset
        self.infoButton.frame = CGRect(x: infoCenterX - infoTapSize / 2.0, y: Tokens2k17.Profile.Header.infoCenterY - infoTapSize / 2.0, width: infoTapSize, height: infoTapSize)

        // The texts stop 1 pt right of the (i)'s tap target's left edge, as the reference's labels do, or near the edge
        // without it.
        let textX = self.leftInset + Tokens2k17.Profile.Header.textLeft
        let textMaxX = max(textX, width - self.rightInset - (self.showsInfoButton ? Tokens2k17.Profile.Header.textRightInset : Tokens2k17.Profile.Header.textRightInsetWithoutInfo))
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Header.nameFont, x: textX, baseline: Tokens2k17.Profile.Header.nameBaseline, maxX: textMaxX)

        // The status is as wide as its text rounded up to a whole point, the phone deviceSpacing after it; a status too
        // long for the line is cut short so that the phone still fits.
        let deviceSize = Tokens2k17.Profile.Header.deviceSize
        let deviceSpace = model.showsDevice ? Tokens2k17.Profile.Header.deviceSpacing + deviceSize.width : 0.0
        let statusMaxWidth = max(0.0, textMaxX - textX - deviceSpace)
        let statusWidth = min(statusMaxWidth, profileHeader2k17TextWidth(model.status, font: Tokens2k17.Profile.Header.statusFont))
        self.statusLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Header.statusFont, x: textX, baseline: Tokens2k17.Profile.Header.statusBaseline, maxX: textX + statusWidth)
        self.deviceView.frame = CGRect(x: textX + statusWidth + Tokens2k17.Profile.Header.deviceSpacing, y: moreScreen2k17Round(Tokens2k17.Profile.Header.statusBaseline + Tokens2k17.Profile.Header.deviceBelowBaseline - deviceSize.height), width: deviceSize.width, height: deviceSize.height)

        self.detailsLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Header.detailFont, x: textX, baseline: Tokens2k17.Profile.Header.detailBaseline, maxX: textMaxX)
    }
}

/// The avatar's circle: Telegram's AvatarNode (the initials on their colour, or the small photo at once), and over it the
/// peer's large photo once it is loaded, so that the 85 pt circle is sharp (AvatarNode draws the 160 px small one). It
/// dims while pressed. Also the channel page's avatar (ChannelHeaderTop2k17View).
final class ProfileHeaderAvatar2k17Button: UIControl {
    private let imageCache: DirectMediaImageCache
    private let avatarNode: AvatarNode
    private let imageLayer: CALayer
    private let loadDisposable = MetaDisposable()

    /// The large photo shown or being loaded; nil for none.
    private var representation: TelegramMediaImageRepresentation?

    var pressed: (() -> Void)?

    init(imageCache: DirectMediaImageCache) {
        self.imageCache = imageCache

        self.avatarNode = AvatarNode(font: profileHeaderTop2k17InitialsFont)
        self.avatarNode.isUserInteractionEnabled = false

        self.imageLayer = CALayer()
        self.imageLayer.contentsGravity = .resizeAspectFill
        self.imageLayer.masksToBounds = true

        super.init(frame: CGRect())

        self.layer.contents = profileHeader2k17TransparentContents
        self.clipsToBounds = true

        self.addSubview(self.avatarNode.view)
        self.layer.addSublayer(self.imageLayer)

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
            // The picture dims at once and comes back when the finger lifts, as the News stories row's avatars do.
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
        self.pressed?()
    }

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, accessibilityLabel: String) {
        let avatarSize = Tokens2k17.Profile.Header.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
        self.accessibilityLabel = accessibilityLabel

        // The large photo, loaded again only when it is another one: the same photo keeps what is shown.
        let representation = peer.largeProfileImage
        if representation == self.representation {
            return
        }
        self.representation = representation
        self.imageLayer.contents = nil
        guard let representation, let peerReference = PeerReference(peer) else {
            self.loadDisposable.set(nil)
            return
        }
        let pixelSize = Int(ceil(avatarSize * UIScreenScale))
        guard let loadSignal = self.imageCache.getAvatarImage(peer: peerReference, resource: .avatar(peer: peerReference, resource: representation.resource), immediateThumbnail: representation.immediateThumbnailData, size: pixelSize, synchronous: false)?.loadSignal else {
            self.loadDisposable.set(nil)
            return
        }
        self.loadDisposable.set((loadSignal |> deliverOnMainQueue).start(next: { [weak self] image in
            // Only the photo itself, pixelSize wide: a blurred stand-in (the 32 px thumbnail) would hide AvatarNode's
            // sharper small photo under it.
            guard let self, let cgImage = image?.cgImage, cgImage.width >= pixelSize else {
                return
            }
            self.imageLayer.contents = cgImage
        }))
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        self.layer.cornerRadius = bounds.width / 2.0
        self.avatarNode.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.imageLayer.frame = bounds
        self.imageLayer.cornerRadius = bounds.width / 2.0
        CATransaction.commit()
    }
}

/// Where the header block's parts are, from its top, for a model. A part the model leaves out takes no room: the next one
/// moves up into its place, keeping the space the reference has under the part above it.
private struct ProfileHeader2k17Layout {
    /// The buttons' top.
    let buttonsTop: CGFloat?
    /// The counters row's top.
    let countersTop: CGFloat?
    /// The photos' header row's top (its hairline along it); the strip starts under the row.
    let photosHeaderTop: CGFloat?
    /// The actions' hairline's top and their buttons' top.
    let actionsHairlineTop: CGFloat?
    let actionsTop: CGFloat?
    /// The block's height, its bottom hairline in it.
    let height: CGFloat

    init(model: ProfileHeader2k17Model) {
        // The reference's spaces under the buttons and under the counters (6 pt each), read off the tokens' tops.
        let spaceUnderButtons = Tokens2k17.Profile.Counters.top - (Tokens2k17.Profile.Buttons.top + Tokens2k17.Profile.Buttons.height)
        let spaceUnderCounters = Tokens2k17.Profile.Photos.headerTop - (Tokens2k17.Profile.Counters.top + Tokens2k17.Profile.Counters.height)

        var y = Tokens2k17.Profile.Buttons.top
        if model.buttons.isEmpty {
            self.buttonsTop = nil
        } else {
            self.buttonsTop = y
            y += Tokens2k17.Profile.Buttons.height + spaceUnderButtons
        }
        if model.counters.isEmpty {
            self.countersTop = nil
        } else {
            self.countersTop = y
            y += Tokens2k17.Profile.Counters.height + spaceUnderCounters
        }
        if model.photosTitle == nil {
            self.photosHeaderTop = nil
        } else {
            self.photosHeaderTop = y
            y += Tokens2k17.Profile.Photos.headerHeight + Tokens2k17.Profile.Photos.tileHeight + Tokens2k17.Profile.Actions.hairlineTop
        }
        if model.actions.isEmpty {
            self.actionsHairlineTop = nil
            self.actionsTop = nil
            self.height = y
        } else {
            self.actionsHairlineTop = y
            // A lone button ("ПОДАРОК") sits 2 pt lower than the account's row of them.
            let actionsTop = y + (model.actions.count == 1 ? Tokens2k17.Profile.Actions.giftTop : Tokens2k17.Profile.Actions.ownTop)
            self.actionsTop = actionsTop
            self.height = actionsTop + Tokens2k17.Profile.Actions.height + Tokens2k17.Profile.Actions.bottomInset
        }
    }
}

/// The whole white header block of the page (its top part too, and its hairline along its bottom edge, inside it). The
/// counters and the photo strip scroll sideways when they do not fit; the photos load as they come into view.
final class ProfileHeader2k17View: UIView, UIScrollViewDelegate {
    private let imageCache: DirectMediaImageCache

    private let topView: ProfileHeaderTop2k17View
    private var buttonViews: [ProfileHeaderButton2k17View] = []
    private let countersScrollView: ProfileHeaderRow2k17ScrollView
    private var counterViews: [ProfileCounter2k17View] = []
    private let photosHeaderView: ProfilePhotosHeader2k17View
    private let stripScrollView: ProfileHeaderRow2k17ScrollView
    private var storiesTile: ProfileStoriesTile2k17View?
    private var photoTiles: [ProfilePhotoTile2k17View] = []
    private let actionsSeparatorView: UIView
    private var actionViews: [ProfileHeaderAction2k17View] = []
    private var actionDividerViews: [UIView] = []
    private let bottomSeparatorView: UIView

    var avatarPressed: (() -> Void)?
    var infoPressed: (() -> Void)?
    var buttonPressed: ((ProfileHeaderButton2k17Kind) -> Void)?
    var counterPressed: ((ProfileCounter2k17Kind) -> Void)?
    var photosHeaderPressed: (() -> Void)?
    var storiesPressed: (() -> Void)?
    var photoPressed: ((ProfilePhoto2k17) -> Void)?
    var actionPressed: ((ProfileAction2k17Kind) -> Void)?

    /// The last update's model and insets; nil before it.
    private var model: ProfileHeader2k17Model?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    /// The person, for the photos' fetch.
    private var peerReference: PeerReference?

    init(context: AccountContext) {
        self.imageCache = profileHeader2k17ImageCache(context: context)

        self.topView = ProfileHeaderTop2k17View(context: context)
        self.countersScrollView = ProfileHeaderRow2k17ScrollView()
        self.photosHeaderView = ProfilePhotosHeader2k17View()
        self.stripScrollView = ProfileHeaderRow2k17ScrollView()

        self.actionsSeparatorView = UIView()
        self.actionsSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.topView)
        self.addSubview(self.countersScrollView)
        self.addSubview(self.photosHeaderView)
        self.addSubview(self.stripScrollView)
        self.addSubview(self.actionsSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.stripScrollView.delegate = self

        self.topView.avatarPressed = { [weak self] in
            self?.avatarPressed?()
        }
        self.topView.infoPressed = { [weak self] in
            self?.infoPressed?()
        }
        self.photosHeaderView.addTarget(self, action: #selector(self.photosHeaderTouchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func photosHeaderTouchUpInside() {
        self.photosHeaderPressed?()
    }

    @objc private func buttonTouchUpInside(_ sender: ProfileHeaderButton2k17View) {
        if let kind = sender.button?.kind {
            self.buttonPressed?(kind)
        }
    }

    @objc private func counterTouchUpInside(_ sender: ProfileCounter2k17View) {
        if let kind = sender.counter?.kind {
            self.counterPressed?(kind)
        }
    }

    @objc private func storiesTouchUpInside() {
        self.storiesPressed?()
    }

    @objc private func photoTouchUpInside(_ sender: ProfilePhotoTile2k17View) {
        self.photoPressed?(sender.photo)
    }

    @objc private func actionTouchUpInside(_ sender: ProfileHeaderAction2k17View) {
        if let kind = sender.action?.kind {
            self.actionPressed?(kind)
        }
    }

    /// The block's height for `model` (no counters / no photos / no actions shrink it).
    static func height(model: ProfileHeader2k17Model) -> CGFloat {
        return ProfileHeader2k17Layout(model: model).height
    }

    /// The avatar's circle (the gallery's transition source).
    var avatarView: UIView {
        return self.topView.avatarView
    }

    /// The stories tile (the story viewer's transition source), nil when there is none.
    var storiesTileView: UIView? {
        return self.storiesTile
    }

    /// The tile of the photo `id` in the strip (the gallery's transition source), nil when it has none.
    func photoTileView(id: String) -> UIView? {
        return self.photoTiles.first(where: { $0.photo.id == id })
    }

    /// `leftInset` and `rightInset` are the safe insets: the content keeps them from the block's edges, the block's white
    /// and its scrolling rows reach the edges.
    func update(model: ProfileHeader2k17Model, presentationData: PresentationData, leftInset: CGFloat, rightInset: CGFloat) {
        let colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.model = model
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.peerReference = PeerReference(model.top.peer)

        // The block's white, also behind the scrolling rows, so that a drag that starts between two items scrolls them.
        self.backgroundColor = colors.blockBackground
        self.countersScrollView.backgroundColor = colors.blockBackground
        self.stripScrollView.backgroundColor = colors.blockBackground
        self.actionsSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator

        self.topView.update(model: model.top, showsInfoButton: true, colors: colors, theme: presentationData.theme, leftInset: leftInset, rightInset: rightInset)

        // The buttons, a view kept for each place in the row.
        while self.buttonViews.count > model.buttons.count {
            self.buttonViews.removeLast().removeFromSuperview()
        }
        while self.buttonViews.count < model.buttons.count {
            let buttonView = ProfileHeaderButton2k17View()
            buttonView.addTarget(self, action: #selector(self.buttonTouchUpInside(_:)), for: .touchUpInside)
            self.insertSubview(buttonView, belowSubview: self.actionsSeparatorView)
            self.buttonViews.append(buttonView)
        }
        for (index, button) in model.buttons.enumerated() {
            self.buttonViews[index].update(button: button, colors: colors)
        }

        // The counters, a view kept for each place in the row.
        while self.counterViews.count > model.counters.count {
            self.counterViews.removeLast().removeFromSuperview()
        }
        while self.counterViews.count < model.counters.count {
            let counterView = ProfileCounter2k17View()
            counterView.addTarget(self, action: #selector(self.counterTouchUpInside(_:)), for: .touchUpInside)
            self.countersScrollView.addSubview(counterView)
            self.counterViews.append(counterView)
        }
        for (index, counter) in model.counters.enumerated() {
            self.counterViews[index].update(counter: counter, colors: colors)
        }
        self.countersScrollView.isHidden = model.counters.isEmpty

        // The photos' header and strip.
        let hasPhotos = model.photosTitle != nil
        self.photosHeaderView.isHidden = !hasPhotos
        self.stripScrollView.isHidden = !hasPhotos
        self.photosHeaderView.update(title: model.photosTitle ?? "", colors: colors)

        if hasPhotos, let stories = model.stories {
            let storiesTile: ProfileStoriesTile2k17View
            if let current = self.storiesTile {
                storiesTile = current
            } else {
                storiesTile = ProfileStoriesTile2k17View()
                storiesTile.addTarget(self, action: #selector(self.storiesTouchUpInside), for: .touchUpInside)
                self.stripScrollView.addSubview(storiesTile)
                self.storiesTile = storiesTile
            }
            storiesTile.update(stories: stories, title: model.storiesTitle ?? "", colors: colors, imageCache: self.imageCache)
        } else if let storiesTile = self.storiesTile {
            self.storiesTile = nil
            storiesTile.removeFromSuperview()
        }

        // A photo keeps its tile, and the image the tile has loaded, while the list is read again.
        var reusableTiles: [String: ProfilePhotoTile2k17View] = [:]
        for tile in self.photoTiles where reusableTiles[tile.photo.id] == nil {
            reusableTiles[tile.photo.id] = tile
        }
        var photoTiles: [ProfilePhotoTile2k17View] = []
        for photo in hasPhotos ? model.photos : [] {
            let tile: ProfilePhotoTile2k17View
            if let current = reusableTiles.removeValue(forKey: photo.id) {
                tile = current
            } else {
                tile = ProfilePhotoTile2k17View(photo: photo)
                tile.addTarget(self, action: #selector(self.photoTouchUpInside(_:)), for: .touchUpInside)
                self.stripScrollView.addSubview(tile)
            }
            tile.update(photo: photo, colors: colors)
            photoTiles.append(tile)
        }
        for tile in self.photoTiles where !photoTiles.contains(where: { $0 === tile }) {
            tile.removeFromSuperview()
        }
        self.photoTiles = photoTiles

        // The actions, a view kept for each place in the row, a vertical hairline between two of them.
        while self.actionViews.count > model.actions.count {
            self.actionViews.removeLast().removeFromSuperview()
        }
        while self.actionViews.count < model.actions.count {
            let actionView = ProfileHeaderAction2k17View()
            actionView.addTarget(self, action: #selector(self.actionTouchUpInside(_:)), for: .touchUpInside)
            self.insertSubview(actionView, belowSubview: self.actionsSeparatorView)
            self.actionViews.append(actionView)
        }
        for (index, action) in model.actions.enumerated() {
            self.actionViews[index].update(action: action, colors: colors)
        }
        let dividerCount = max(0, model.actions.count - 1)
        while self.actionDividerViews.count > dividerCount {
            self.actionDividerViews.removeLast().removeFromSuperview()
        }
        while self.actionDividerViews.count < dividerCount {
            let dividerView = UIView()
            dividerView.isUserInteractionEnabled = false
            self.addSubview(dividerView)
            self.actionDividerViews.append(dividerView)
        }
        for dividerView in self.actionDividerViews {
            dividerView.backgroundColor = colors.separator
        }
        self.actionsSeparatorView.isHidden = model.actions.isEmpty

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let model = self.model else {
            return
        }
        let size = self.bounds.size
        let layout = ProfileHeader2k17Layout(model: model)
        let leftInset = self.leftInset
        let rightInset = self.rightInset

        self.topView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: Tokens2k17.Profile.Buttons.top)

        // The buttons share the row's width equally (the reference: 12, 171, 9, 171, 12).
        if let buttonsTop = layout.buttonsTop, !self.buttonViews.isEmpty {
            let count = CGFloat(self.buttonViews.count)
            let rowX = leftInset + Tokens2k17.Profile.Buttons.sideInset
            let rowWidth = max(0.0, size.width - leftInset - rightInset - Tokens2k17.Profile.Buttons.sideInset * 2.0)
            let buttonWidth = max(0.0, (rowWidth - Tokens2k17.Profile.Buttons.spacing * (count - 1.0)) / count)
            for (index, buttonView) in self.buttonViews.enumerated() {
                let minX = moreScreen2k17Round(rowX + CGFloat(index) * (buttonWidth + Tokens2k17.Profile.Buttons.spacing))
                let maxX = moreScreen2k17Round(rowX + CGFloat(index) * (buttonWidth + Tokens2k17.Profile.Buttons.spacing) + buttonWidth)
                buttonView.frame = CGRect(x: minX, y: buttonsTop, width: maxX - minX, height: Tokens2k17.Profile.Buttons.height)
            }
        }

        // The counters, each as wide as its wider text plus itemPadding on each side, the first contentInset in.
        if let countersTop = layout.countersTop {
            self.countersScrollView.frame = CGRect(x: 0.0, y: countersTop, width: size.width, height: Tokens2k17.Profile.Counters.height)
            var x = leftInset + Tokens2k17.Profile.Counters.contentInset
            for counterView in self.counterViews {
                let itemWidth = counterView.counter.map { ProfileCounter2k17View.width(counter: $0) } ?? 0.0
                counterView.frame = CGRect(x: x, y: 0.0, width: itemWidth, height: Tokens2k17.Profile.Counters.height)
                x += itemWidth
            }
            self.countersScrollView.updateContentWidth(x + Tokens2k17.Profile.Counters.contentInset + rightInset)
        }

        // The photos' header, then the strip: the stories tile and the photos as tileHeight squares, tileSpacing apart.
        if let photosHeaderTop = layout.photosHeaderTop {
            self.photosHeaderView.frame = CGRect(x: 0.0, y: photosHeaderTop, width: size.width, height: Tokens2k17.Profile.Photos.headerHeight)
            self.photosHeaderView.updateLayout(leftInset: leftInset, rightInset: rightInset)

            let tileSize = Tokens2k17.Profile.Photos.tileHeight
            self.stripScrollView.frame = CGRect(x: 0.0, y: photosHeaderTop + Tokens2k17.Profile.Photos.headerHeight, width: size.width, height: tileSize)
            var x = leftInset + Tokens2k17.Profile.Photos.stripInset
            var tiles: [UIView] = []
            if let storiesTile = self.storiesTile {
                tiles.append(storiesTile)
            }
            tiles.append(contentsOf: self.photoTiles as [UIView])
            for (index, tile) in tiles.enumerated() {
                if index != 0 {
                    x += Tokens2k17.Profile.Photos.tileSpacing
                }
                tile.frame = CGRect(x: x, y: 0.0, width: tileSize, height: tileSize)
                x += tileSize
            }
            self.stripScrollView.updateContentWidth(x + Tokens2k17.Profile.Photos.stripInset + rightInset)
            self.loadVisiblePhotos()
        }

        // The actions under their hairline: the account's buttons share the width from ownLeft to as far from the right
        // edge, a vertical hairline along the right edge of each but the last; a lone one ("ПОДАРОК") spans giftLeft to
        // giftRightInset short of the right edge, its hairline reaching the edge. Each button's control covers the row from
        // the hairline to the block's bottom hairline, so that all of it takes the tap; the glyph and title sit at the
        // button's place in it.
        if let hairlineTop = layout.actionsHairlineTop, let actionsTop = layout.actionsTop, !self.actionViews.isEmpty {
            let isLone = self.actionViews.count == 1
            let hairlineX = leftInset + Tokens2k17.Profile.Actions.hairlineLeft
            let hairlineMaxX = isLone ? size.width : size.width - rightInset - Tokens2k17.Profile.Actions.hairlineLeft
            self.actionsSeparatorView.frame = CGRect(x: hairlineX, y: hairlineTop, width: max(0.0, hairlineMaxX - hairlineX), height: UIScreenPixel)

            let rowX: CGFloat
            let rowMaxX: CGFloat
            if isLone {
                rowX = leftInset + Tokens2k17.Profile.Actions.giftLeft
                rowMaxX = size.width - rightInset - Tokens2k17.Profile.Actions.giftRightInset
            } else {
                rowX = leftInset + Tokens2k17.Profile.Actions.ownLeft
                rowMaxX = size.width - rightInset - Tokens2k17.Profile.Actions.ownLeft
            }
            let count = CGFloat(self.actionViews.count)
            let buttonWidth = max(0.0, (rowMaxX - rowX) / count)
            let controlTop = hairlineTop + UIScreenPixel
            let controlBottom = max(controlTop, size.height - UIScreenPixel)
            for (index, actionView) in self.actionViews.enumerated() {
                let minX = moreScreen2k17Round(rowX + CGFloat(index) * buttonWidth)
                let maxX = moreScreen2k17Round(rowX + CGFloat(index + 1) * buttonWidth)
                actionView.frame = CGRect(x: minX, y: controlTop, width: maxX - minX, height: controlBottom - controlTop)
                actionView.updateLayout(buttonTop: actionsTop - controlTop)
                if index < self.actionDividerViews.count {
                    self.actionDividerViews[index].frame = CGRect(x: maxX - UIScreenPixel, y: actionsTop, width: UIScreenPixel, height: Tokens2k17.Profile.Actions.height)
                }
            }
        }

        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }

    /// Starts loading the photos in the strip's visible part and the next screen of it.
    private func loadVisiblePhotos() {
        guard let peerReference = self.peerReference, !self.stripScrollView.isHidden else {
            return
        }
        let bounds = self.stripScrollView.bounds
        if bounds.width <= 0.0 {
            return
        }
        let loadRect = bounds.insetBy(dx: -bounds.width, dy: 0.0)
        for tile in self.photoTiles where tile.frame.intersects(loadRect) {
            tile.loadIfNeeded(imageCache: self.imageCache, peerReference: peerReference)
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView === self.stripScrollView {
            self.loadVisiblePhotos()
        }
    }
}

/// A row of the block that scrolls sideways (the counters, the photo strip). A drag that starts on an item scrolls the
/// row too: the item's touch is cancelled, whereas a plain UIScrollView leaves controls their touches. The channel page's
/// counters scroll in one too.
final class ProfileHeaderRow2k17ScrollView: UIScrollView {
    override init(frame: CGRect) {
        super.init(frame: frame)

        self.showsHorizontalScrollIndicator = false
        self.showsVerticalScrollIndicator = false
        self.alwaysBounceVertical = false
        self.contentInsetAdjustmentBehavior = .never
        self.scrollsToTop = false
        self.canCancelContentTouches = true
        self.delaysContentTouches = true

        // A drag to the right scrolls the row back to its start before the navigation's swipe back can begin.
        self.disablesInteractiveTransitionGestureRecognizerNow = { [weak self] in
            guard let self else {
                return false
            }
            return self.contentOffset.x > 0.0
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }

    /// Sets the content's width (at least the row's own), its frame being set already, and keeps the offset within it.
    func updateContentWidth(_ width: CGFloat) {
        let contentSize = CGSize(width: max(self.bounds.width, width), height: self.bounds.height)
        if self.contentSize == contentSize {
            return
        }
        self.contentSize = contentSize
        let maxOffsetX = max(0.0, contentSize.width - self.bounds.width)
        if self.contentOffset.x > maxOffsetX {
            self.contentOffset = CGPoint(x: maxOffsetX, y: 0.0)
        }
    }
}

/// A button under the header: a capsule with its title centred, filled with the bar's blue ("Сообщение") or light
/// ("Редактировать", "У Вас в друзьях"), its fill darker while pressed. The channel page's buttons are these too
/// (ChannelHeader2k17View: «Сообщение», «Подписаться», «Вы подписаны»), set by title.
final class ProfileHeaderButton2k17View: UIControl {
    private let titleLabel: UILabel

    /// The last update's button (nil before it, and for a button set by title alone), whether it is filled, and its
    /// colours (nil before the first update).
    private(set) var button: ProfileHeaderButton2k17?
    private var isPrimary: Bool = false
    private var colors: Tokens2k17.Profile.Colors?

    init() {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Buttons.titleFont
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.layer.cornerRadius = Tokens2k17.Profile.Buttons.cornerRadius
        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // Darker at once under the finger; the fill fades back when it lifts.
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color: UIColor
        if self.isPrimary {
            color = self.isHighlighted ? colors.primaryButtonHighlighted : colors.primaryButton
        } else {
            color = self.isHighlighted ? colors.secondaryButtonHighlighted : colors.secondaryButton
        }
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    func update(button: ProfileHeaderButton2k17, colors: Tokens2k17.Profile.Colors) {
        self.button = button
        self.update(title: button.title, isPrimary: button.isPrimary, colors: colors)
    }

    /// The title, filled (`isPrimary`) or light, and the colours: a button of another page than a person's.
    func update(title: String, isPrimary: Bool, colors: Tokens2k17.Profile.Colors) {
        self.isPrimary = isPrimary
        self.colors = colors
        self.titleLabel.text = title
        self.titleLabel.textColor = isPrimary ? colors.primaryButtonTitle : colors.secondaryButtonTitle
        self.accessibilityLabel = title
        self.updateBackground(animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The title is centred across, kept clear of the capsule's round ends.
        let inset = Tokens2k17.Profile.Buttons.sideInset
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Buttons.titleFont, x: inset, baseline: Tokens2k17.Profile.Buttons.titleBaseline, maxX: self.bounds.width - inset)
    }
}

/// A counter: the number over its caption, both centred; grey while pressed, as a table row of the time. The channel
/// page's counters are these too (ChannelHeader2k17View), set by number and caption.
final class ProfileCounter2k17View: UIControl {
    private let numberLabel: UILabel
    private let captionLabel: UILabel

    /// The last update's counter (nil before it, and for a counter set by number and caption alone) and colours (nil
    /// before the first update).
    private(set) var counter: ProfileCounter2k17?
    private var colors: Tokens2k17.Profile.Colors?

    init() {
        self.numberLabel = UILabel()
        self.numberLabel.font = Tokens2k17.Profile.Counters.numberFont
        self.numberLabel.textAlignment = .center
        self.numberLabel.numberOfLines = 1
        self.numberLabel.isUserInteractionEnabled = false

        self.captionLabel = UILabel()
        self.captionLabel.font = Tokens2k17.Profile.Counters.captionFont
        self.captionLabel.textAlignment = .center
        self.captionLabel.numberOfLines = 1
        self.captionLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.numberLabel)
        self.addSubview(self.captionLabel)

        // VoiceOver reads the counter as one button: "40 друзей".
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The item's width: its wider text rounded up to a whole point, plus itemPadding on each side.
    static func width(counter: ProfileCounter2k17) -> CGFloat {
        return ProfileCounter2k17View.width(number: counter.number, caption: counter.caption)
    }

    /// The width of an item showing `number` over `caption`.
    static func width(number: String, caption: String) -> CGFloat {
        let numberWidth = profileHeader2k17TextWidth(number, font: Tokens2k17.Profile.Counters.numberFont)
        let captionWidth = profileHeader2k17TextWidth(caption, font: Tokens2k17.Profile.Counters.captionFont)
        return max(numberWidth, captionWidth) + Tokens2k17.Profile.Counters.itemPadding * 2.0
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // Grey at once under the finger; the grey fades when it lifts.
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        // The block's white when not pressed: all of the item gets touches.
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.blockBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    func update(counter: ProfileCounter2k17, colors: Tokens2k17.Profile.Colors) {
        self.counter = counter
        self.update(number: counter.number, caption: counter.caption, colors: colors)
    }

    /// The number ("814,5K"), its caption ("подписчиков") and the colours: a counter of another page than a person's.
    func update(number: String, caption: String, colors: Tokens2k17.Profile.Colors) {
        self.colors = colors
        self.numberLabel.text = number
        self.numberLabel.textColor = colors.counterNumber
        self.captionLabel.text = caption
        self.captionLabel.textColor = colors.secondaryText
        self.accessibilityLabel = number + " " + caption
        self.updateBackground(animated: false)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.bounds.width
        self.numberLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Counters.numberFont, x: 0.0, baseline: Tokens2k17.Profile.Counters.numberBaseline, maxX: width)
        self.captionLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Counters.captionFont, x: 0.0, baseline: Tokens2k17.Profile.Counters.captionBaseline, maxX: width)
    }
}

/// The photos' header row: the hairline along its top, the title ("24 фотографии") and the chevron; grey while pressed.
private final class ProfilePhotosHeader2k17View: UIControl {
    private let separatorView: UIView
    private let titleLabel: UILabel
    private let chevronView: UIImageView

    private var colors: Tokens2k17.Profile.Colors?

    init() {
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Photos.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.titleLabel)
        self.addSubview(self.chevronView)
        self.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.blockBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    func update(title: String, colors: Tokens2k17.Profile.Colors) {
        self.colors = colors
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.secondaryText
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.separatorView.backgroundColor = colors.separator
        self.accessibilityLabel = title
        self.updateBackground(animated: false)
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the
    /// hairline runs to its right edge.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size

        let separatorX = leftInset + Tokens2k17.Profile.Photos.hairlineLeft
        self.separatorView.frame = CGRect(x: separatorX, y: 0.0, width: max(0.0, size.width - separatorX), height: UIScreenPixel)

        // More's chevron, its apex chevronApexRightInset from the right edge and chevronCenterY under the row's top.
        let chevronSize = Tokens2k17.More.chevronSize
        let chevronApex = Tokens2k17.More.chevronApex
        let apexX = size.width - rightInset - Tokens2k17.Profile.Photos.chevronApexRightInset
        let chevronFrame = CGRect(x: moreScreen2k17Round(apexX - chevronApex.x), y: moreScreen2k17Round(Tokens2k17.Profile.Photos.chevronCenterY - chevronApex.y), width: chevronSize.width, height: chevronSize.height)
        self.chevronView.frame = chevronFrame

        let textX = leftInset + Tokens2k17.Profile.Photos.titleLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Photos.titleFont, x: textX, baseline: Tokens2k17.Profile.Photos.titleBaseline, maxX: max(textX, chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing))
    }
}

/// What the stories tile's picture is of: the latest story and its media. Another story, or the same one with other
/// media, is loaded again; anything else about it (its views) keeps the picture shown.
private struct ProfileStoriesPicture2k17Id: Equatable {
    let storyId: Int32
    let mediaId: EngineMedia.Id?
}

/// The stories tile, first in the strip: a square of the latest story's picture, heavily blurred under storiesTint, the
/// story mark centred across over the count ("9 историй"). It dims while pressed.
private final class ProfileStoriesTile2k17View: UIControl {
    private let pictureView: UIView
    private let tintView: UIView
    private let markView: UIImageView
    private let titleLabel: UILabel
    private let loadDisposable = MetaDisposable()

    /// The picture shown or being loaded; nil before the first update.
    private var pictureId: ProfileStoriesPicture2k17Id?

    init() {
        self.pictureView = UIView()
        self.pictureView.isUserInteractionEnabled = false
        self.pictureView.layer.contentsGravity = .resizeAspectFill
        self.pictureView.layer.masksToBounds = true

        self.tintView = UIView()
        self.tintView.isUserInteractionEnabled = false

        self.markView = UIImageView()
        self.markView.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Photos.storiesTitleFont
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.clipsToBounds = true
        self.addSubview(self.pictureView)
        self.addSubview(self.tintView)
        self.addSubview(self.markView)
        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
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

    func update(stories: ProfileStories2k17, title: String, colors: Tokens2k17.Profile.Colors, imageCache: DirectMediaImageCache) {
        // The placeholder's grey until the picture is in (and behind the tint, which keeps the white mark readable).
        self.backgroundColor = colors.photoPlaceholder
        self.tintView.backgroundColor = colors.storiesTint
        self.markView.image = ProfileIcon2k17.storyTile.image(color: colors.storiesForeground)
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.storiesForeground
        self.accessibilityLabel = title

        let latest = stories.latest
        let pictureId = ProfileStoriesPicture2k17Id(storyId: latest.id, mediaId: latest.media.id)
        if self.pictureId == pictureId {
            return
        }
        self.pictureId = pictureId
        self.pictureView.layer.contents = nil

        switch latest.media {
        case .image, .file:
            break
        default:
            self.loadDisposable.set(nil)
            return
        }
        // The preview at scale 1, tileHeight pixels wide: it is blurred to smooth colour fields anyway.
        let width = Int(Tokens2k17.Profile.Photos.tileHeight)
        guard let loadSignal = imageCache.getImage(peer: stories.peerReference, story: latest, media: latest.media._asMedia(), width: width, aspectRatio: 1.0, possibleWidths: [width], includeBlurred: false, synchronous: false)?.loadSignal else {
            self.loadDisposable.set(nil)
            return
        }
        let blurredSignal = loadSignal
        |> deliverOn(Queue.concurrentDefaultQueue())
        |> map { image -> UIImage? in
            return image.flatMap(profileHeader2k17BlurredStoryImage)
        }
        |> deliverOnMainQueue
        self.loadDisposable.set(blurredSignal.start(next: { [weak self] image in
            guard let self, let image else {
                return
            }
            self.pictureView.layer.contents = image.cgImage
        }))
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        self.pictureView.frame = bounds
        self.tintView.frame = bounds

        let markSize = Tokens2k17.Profile.Photos.storiesMarkSize
        self.markView.frame = CGRect(x: floorToScreenPixels((bounds.width - markSize) / 2.0), y: Tokens2k17.Profile.Photos.storiesMarkTop, width: markSize, height: markSize)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Photos.storiesTitleFont, x: 0.0, baseline: Tokens2k17.Profile.Photos.storiesTitleBaseline, maxX: bounds.width)
    }
}

/// A profile photo's tile in the strip: the photo, aspect-filled, on the placeholder's grey until it is loaded (when the
/// strip first shows the tile). It dims while pressed.
private final class ProfilePhotoTile2k17View: UIControl {
    /// The photo; a list read again may bring a newer value of it (the same id).
    private(set) var photo: ProfilePhoto2k17
    private let loadDisposable = MetaDisposable()
    private var isLoading: Bool = false

    init(photo: ProfilePhoto2k17) {
        self.photo = photo

        super.init(frame: CGRect())

        self.layer.contentsGravity = .resizeAspectFill
        self.layer.masksToBounds = true

        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]
        self.isExclusiveTouch = true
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

    func update(photo: ProfilePhoto2k17, colors: Tokens2k17.Profile.Colors) {
        self.photo = photo
        // The placeholder's grey shows until the photo is in; it also makes all of the tile take touches.
        self.backgroundColor = colors.photoPlaceholder
    }

    /// Starts loading the photo, once: a stand-in first (its blurred thumbnail), then the photo itself as a square of
    /// the tile's size in pixels.
    func loadIfNeeded(imageCache: DirectMediaImageCache, peerReference: PeerReference) {
        if self.isLoading {
            return
        }
        self.isLoading = true
        let pixelSize = Int(ceil(Tokens2k17.Profile.Photos.tileHeight * UIScreenScale))
        guard let loadSignal = imageCache.getAvatarImage(peer: peerReference, resource: self.photo.resource, immediateThumbnail: self.photo.immediateThumbnail, size: pixelSize, synchronous: false)?.loadSignal else {
            return
        }
        self.loadDisposable.set((loadSignal |> deliverOnMainQueue).start(next: { [weak self] image in
            guard let self, let image else {
                return
            }
            self.layer.contents = image.cgImage
        }))
    }
}

/// A button of the action row: its glyph and title in the reference's blue, centred together at the button's place in
/// the control (which covers the row's height); they dim while pressed, as the bar's buttons do.
private final class ProfileHeaderAction2k17View: UIControl {
    private let glyphView: UIImageView
    private let titleLabel: UILabel

    /// The last update's action; nil before it.
    private(set) var action: ProfileAction2k17?
    /// The button's top in the control.
    private var buttonTop: CGFloat = 0.0

    init() {
        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Actions.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.glyphView)
        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            let views: [UIView] = [self.glyphView, self.titleLabel]
            if self.isHighlighted {
                for view in views {
                    view.layer.removeAllAnimations()
                    view.alpha = Tokens2k17.More.highlightedAlpha
                }
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    for view in views {
                        view.alpha = 1.0
                    }
                })
            }
        }
    }

    func update(action: ProfileAction2k17, colors: Tokens2k17.Profile.Colors) {
        self.action = action
        // The block's white: all of the control gets touches.
        self.backgroundColor = colors.blockBackground
        self.glyphView.image = action.kind.icon.image(color: colors.accent)
        self.titleLabel.text = action.title
        self.titleLabel.textColor = colors.accent
        self.accessibilityLabel = action.title
        self.setNeedsLayout()
    }

    /// The button's top in the control's bounds; the parent sets the frame first.
    func updateLayout(buttonTop: CGFloat) {
        self.buttonTop = buttonTop
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The glyph's square, glyphSpacing, then the title as wide as its text rounded up to a whole point; the three
        // centred across, the glyph centred on the button vertically.
        let width = self.bounds.width
        let glyphSize = Tokens2k17.Profile.Actions.glyphSize
        let spacing = Tokens2k17.Profile.Actions.glyphSpacing
        let titleWidth = min(max(0.0, width - glyphSize - spacing), profileHeader2k17TextWidth(self.action?.title ?? "", font: Tokens2k17.Profile.Actions.titleFont))
        let contentX = moreScreen2k17Round((width - glyphSize - spacing - titleWidth) / 2.0)
        self.glyphView.frame = CGRect(x: contentX, y: moreScreen2k17Round(self.buttonTop + (Tokens2k17.Profile.Actions.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
        let titleX = contentX + glyphSize + spacing
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Actions.titleFont, x: titleX, baseline: self.buttonTop + Tokens2k17.Profile.Actions.titleBaseline, maxX: titleX + titleWidth)
    }
}
