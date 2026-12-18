import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import DirectMediaImageCache

// OldGram: «Фотографии» of a person or a channel in 2к17, as the 2018 reference app's album list
// (PhotoAlbumsListController) showed them, opened by the person page's «N фотографий» row and «фото» counter and by the
// channel page's «фото» counter. More's blue bar with «Фотографии» and the back chevron (no «Править»: Telegram's
// profile albums cannot be edited here), then on white a row per album: its title, «24 фотографии» under it and a
// chevron (a tap opens the album's grid, PhotoAlbum2k17Screen), over a sideways strip of its newest photos (a tap opens
// Telegram's viewer at the photo, PhotoAlbumOpener2k17); «2 альбома» at the end. Telegram has two albums for the
// reference's system ones, in their order: the profile photos («Фото со страницы Алексея») and the wall's («Фото на
// стене Алексея»: a person's photo stories posted to the profile, a channel's posts' photos; no video, as the
// reference's albums had none). An album known to be empty is not listed, as the reference skipped its empty system
// albums. Metrics and colours are Tokens2k17.PhotoAlbums', the texts PhotoAlbums2k17Strings'.

/// An album of a «Фотографии» screen: what it is, whose, and the loader of its photos.
struct PhotoAlbums2k17Album {
    let kind: PhotoAlbum2k17Kind
    let owner: PhotoAlbumOwner2k17
    let loader: PhotoAlbumLoader2k17
}

final class PhotoAlbums2k17Screen: ViewController {
    private let context: AccountContext
    private let peer: EnginePeer
    private let albums: [PhotoAlbums2k17Album]
    private let opener: PhotoAlbumOpener2k17

    private var albumStates: [PhotoAlbum2k17State]
    private var presentationData: PresentationData
    private var strings: PhotoAlbums2k17Strings
    private var presentationDataDisposable: Disposable?
    private var albumDisposables: [Disposable] = []

    private var contentView: PhotoAlbums2k17ContentView?

    /// A person's «Фотографии»: their profile photos, and the photo stories posted to their profile, from the page's list
    /// of all its posts (`data`'s, which the page reads too).
    static func person(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, data: ProfileData2k17) -> PhotoAlbums2k17Screen {
        let owner: PhotoAlbumOwner2k17
        if isMyProfile {
            owner = .me
        } else if case let .user(user) = peer {
            owner = .person(firstName: user.firstName)
        } else {
            owner = .person(firstName: nil)
        }
        return PhotoAlbums2k17Screen(context: context, peer: peer, albums: [
            PhotoAlbums2k17Album(kind: .avatars, owner: owner, loader: PhotoAlbumAvatars2k17Loader(context: context, peer: peer)),
            PhotoAlbums2k17Album(kind: .wall, owner: owner, loader: PhotoAlbumStories2k17Loader(listContext: data.allPostsListContext, peer: peer))
        ])
    }

    /// A channel's «Фотографии»: its profile photos, and its posts' photos.
    static func channel(context: AccountContext, peer: EnginePeer) -> PhotoAlbums2k17Screen {
        return PhotoAlbums2k17Screen(context: context, peer: peer, albums: [
            PhotoAlbums2k17Album(kind: .avatars, owner: .channel, loader: PhotoAlbumAvatars2k17Loader(context: context, peer: peer)),
            PhotoAlbums2k17Album(kind: .wall, owner: .channel, loader: PhotoAlbumChannelMedia2k17Loader(context: context, peerId: peer.id))
        ])
    }

    private init(context: AccountContext, peer: EnginePeer, albums: [PhotoAlbums2k17Album]) {
        self.context = context
        self.peer = peer
        self.albums = albums
        self.opener = PhotoAlbumOpener2k17(context: context, peer: peer)
        self.albumStates = albums.map { $0.loader.currentState }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = PhotoAlbums2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.opener.controller = self
        // The strips hold an album's few newest photos, all of them laid out: nothing to scroll to.
        self.opener.tileView = { [weak self] id, _ in
            return self?.contentView?.tileView(id: id)
        }
        self.opener.hiddenItemsChanged = { [weak self] ids in
            self?.contentView?.update(hiddenIds: ids)
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                self.strings = PhotoAlbums2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = photoAlbums2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData, strings: self.strings)
                self.updateContent()
            }
        })

        for (index, album) in albums.enumerated() {
            self.albumDisposables.append((album.loader.state
            |> deliverOnMainQueue).start(next: { [weak self] state in
                guard let self, index < self.albumStates.count else {
                    return
                }
                self.albumStates[index] = state
                self.updateContent()
            }))
        }
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        for disposable in self.albumDisposables {
            disposable.dispose()
        }
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = photoAlbums2k17Colors(theme: self.presentationData.theme).background

        let contentView = PhotoAlbums2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.albumPressed = { [weak self] index in
            self?.openAlbum(index: index)
        }
        contentView.itemPressed = { [weak self] index, item in
            guard let self, index < self.albums.count else {
                return
            }
            self.opener.open(item, loader: self.albums[index].loader)
        }
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        self.updateContent()
        contentView.update(hiddenIds: self.opener.hiddenItems)

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    /// The rows of the albums with photos, in the albums' order, and the end: «2 альбома», or the spinner while an album
    /// is not known to have photos or not.
    private func updateContent() {
        guard let contentView = self.contentView else {
            return
        }
        let strings = self.strings
        var rows: [PhotoAlbumRow2k17Model] = []
        var isPending = false
        for (index, album) in self.albums.enumerated() {
            let state = self.albumStates[index]
            if state.items.isEmpty {
                // Not listed: an empty album, and one still being read (the end spins meanwhile).
                if state.displayCount == nil {
                    isPending = true
                }
                continue
            }
            rows.append(PhotoAlbumRow2k17Model(
                albumIndex: index,
                title: strings.albumTitle(album.kind, owner: album.owner),
                count: state.displayCount.map { strings.photosCount($0) } ?? "",
                items: Array(state.items.prefix(Tokens2k17.PhotoAlbums.List.stripMaxItems))
            ))
        }
        let footer: PhotoAlbumsFooter2k17Model = isPending ? .loading : .text(strings.albumsCount(rows.count))
        contentView.update(rows: rows, footer: footer)
    }

    /// An album's row: its grid.
    private func openAlbum(index: Int) {
        guard index < self.albums.count else {
            return
        }
        self.push(PhotoAlbum2k17Screen(context: self.context, peer: self.peer, album: self.albums[index]))
    }
}

/// An album's row.
struct PhotoAlbumRow2k17Model {
    /// The album's place in the screen's albums.
    let albumIndex: Int
    let title: String
    /// «24 фотографии»; empty while the count is not known.
    let count: String
    /// The strip's photos: the album's newest.
    let items: [PhotoAlbumItem2k17]
}

/// The end of a list or a grid: its count, or the spinner while it is being read.
enum PhotoAlbumsFooter2k17Model: Equatable {
    case text(String)
    case loading
}

/// The screen under the controller: the bar, and below it the rows stacked on white in a vertical scroll view, the end
/// under the last one. The rows are kept by album (their strips' offsets and pictures stay as the albums are read again).
private final class PhotoAlbums2k17ContentView: UIView {
    private let context: AccountContext
    private let imageCache: DirectMediaImageCache
    private var presentationData: PresentationData
    private var colors: Tokens2k17.PhotoAlbums.Colors
    private var strings: PhotoAlbums2k17Strings
    private var rows: [PhotoAlbumRow2k17Model] = []
    private var footer: PhotoAlbumsFooter2k17Model = .loading
    private var hiddenIds = Set<PhotoAlbumItemId2k17>()
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let scrollView: PhotoAlbums2k17ScrollView
    private var rowViews: [Int: PhotoAlbumRow2k17View] = [:]
    private let footerView: PhotoAlbumsFooter2k17View

    var backPressed: (() -> Void)?
    /// An album's row was pressed, by the album's index.
    var albumPressed: ((Int) -> Void)?
    /// A photo of an album's strip was pressed.
    var itemPressed: ((Int, PhotoAlbumItem2k17) -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: PhotoAlbums2k17Strings) {
        self.context = context
        self.imageCache = profileHeader2k17ImageCache(context: context)
        self.presentationData = presentationData
        self.colors = photoAlbums2k17Colors(theme: presentationData.theme)
        self.strings = strings

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()

        self.scrollView = PhotoAlbums2k17ScrollView()
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.scrollView.scrollsToTop = false

        self.footerView = PhotoAlbumsFooter2k17View(font: Tokens2k17.PhotoAlbums.List.footerFont)

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.scrollView.addSubview(self.footerView)
        self.addSubview(self.barView)
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData, strings: PhotoAlbums2k17Strings) {
        self.presentationData = presentationData
        self.colors = photoAlbums2k17Colors(theme: presentationData.theme)
        self.strings = strings
        self.updateColors()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(rows: [PhotoAlbumRow2k17Model], footer: PhotoAlbumsFooter2k17Model) {
        self.rows = rows
        self.footer = footer
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    /// Hides the pictures of the items a viewer shows, and shows the others'.
    func update(hiddenIds: Set<PhotoAlbumItemId2k17>) {
        self.hiddenIds = hiddenIds
        for rowView in self.rowViews.values {
            rowView.update(hiddenIds: hiddenIds)
        }
    }

    /// The tile of `id` in a strip, if it is shown.
    func tileView(id: PhotoAlbumItemId2k17) -> PhotoAlbumTile2k17View? {
        for rowView in self.rowViews.values {
            if let tileView = rowView.tileView(id: id) {
                return tileView
            }
        }
        return nil
    }

    func scrollToTop() {
        self.scrollView.setContentOffset(CGPoint(x: 0.0, y: -self.scrollView.contentInset.top), animated: true)
    }

    private func updateColors() {
        let moreColors = moreScreen2k17Colors(theme: self.presentationData.theme)
        self.barView.backgroundColor = moreColors.barBackground
        self.titleLabel.textColor = moreColors.barForeground
        self.titleLabel.text = self.strings.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: moreColors.barForeground), accessibilityLabel: self.strings.back)
        // The white is drawn: a drag that starts below the last row scrolls the list too, since a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.scrollView.backgroundColor = self.colors.background
        self.scrollView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        // The bar, the status bar's area above it in the bar's colour: More's.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // The title, centred on the screen, as far from the right safe edge as the back button's right edge is from the
        // left one.
        let titleMinX = backFrame.maxX
        let titleMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset)
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The list, below the bar, its end clear of the home indicator.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.scrollView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.scrollView.contentInset != contentInset {
            self.scrollView.contentInset = contentInset
        }
        self.scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        // The rows, kept by album; the frame first, then the content.
        let rowHeight = Tokens2k17.PhotoAlbums.List.rowHeight
        var shownIndices = Set<Int>()
        var y: CGFloat = 0.0
        for row in self.rows {
            shownIndices.insert(row.albumIndex)
            let rowView: PhotoAlbumRow2k17View
            if let current = self.rowViews[row.albumIndex] {
                rowView = current
            } else {
                rowView = PhotoAlbumRow2k17View()
                let albumIndex = row.albumIndex
                rowView.headerPressed = { [weak self] in
                    self?.albumPressed?(albumIndex)
                }
                rowView.itemPressed = { [weak self] item in
                    self?.itemPressed?(albumIndex, item)
                }
                self.scrollView.addSubview(rowView)
                self.rowViews[row.albumIndex] = rowView
            }
            rowView.frame = CGRect(x: 0.0, y: y, width: size.width, height: rowHeight)
            rowView.update(model: row, context: self.context, imageCache: self.imageCache, colors: self.colors, strings: self.strings, leftInset: leftInset, rightInset: rightInset, hiddenIds: self.hiddenIds)
            y += rowHeight
        }
        for (albumIndex, rowView) in self.rowViews where !shownIndices.contains(albumIndex) {
            rowView.removeFromSuperview()
            self.rowViews.removeValue(forKey: albumIndex)
        }

        let footerHeight = Tokens2k17.PhotoAlbums.List.footerHeight
        self.footerView.frame = CGRect(x: 0.0, y: y, width: size.width, height: footerHeight)
        self.footerView.update(model: self.footer, color: self.colors.footerText, textInset: Tokens2k17.PhotoAlbums.List.footerTextInset, leftInset: leftInset, rightInset: rightInset)
        y += footerHeight

        let contentSize = CGSize(width: size.width, height: y)
        if self.scrollView.contentSize != contentSize {
            self.scrollView.contentSize = contentSize
        }
    }
}

/// The list's scroll view: a drag that starts on a row's button or a photo scrolls it too (the button's touch is
/// cancelled), whereas a plain UIScrollView leaves controls their touches.
private final class PhotoAlbums2k17ScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// An album's row (the reference's PhotoAlbumRowCell): the title block (the title, «24 фотографии», the chevron; a tap
/// opens the album), the strip of the album's newest photos under it, and white under the strip.
private final class PhotoAlbumRow2k17View: UIView {
    private let headerControl: PhotoAlbumRowHeader2k17Control
    private let stripScrollView: ProfileHeaderRow2k17ScrollView
    private var tiles: [PhotoAlbumTile2k17View] = []
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    var headerPressed: (() -> Void)?
    var itemPressed: ((PhotoAlbumItem2k17) -> Void)?

    override init(frame: CGRect) {
        self.headerControl = PhotoAlbumRowHeader2k17Control()
        self.stripScrollView = ProfileHeaderRow2k17ScrollView()
        self.stripScrollView.clipsToBounds = true

        super.init(frame: frame)

        self.addSubview(self.headerControl)
        self.addSubview(self.stripScrollView)

        self.headerControl.addTarget(self, action: #selector(self.headerTouchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func headerTouchUpInside() {
        self.headerPressed?()
    }

    func update(model: PhotoAlbumRow2k17Model, context: AccountContext, imageCache: DirectMediaImageCache, colors: Tokens2k17.PhotoAlbums.Colors, strings: PhotoAlbums2k17Strings, leftInset: CGFloat, rightInset: CGFloat, hiddenIds: Set<PhotoAlbumItemId2k17>) {
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.backgroundColor = colors.background
        self.stripScrollView.backgroundColor = colors.background
        self.headerControl.update(title: model.title, count: model.count, colors: colors)

        // The tiles, kept by place in the strip: one shows another photo only when the album's newest change.
        while self.tiles.count < model.items.count {
            let tile = PhotoAlbumTile2k17View()
            tile.pressed = { [weak self] item in
                self?.itemPressed?(item)
            }
            self.stripScrollView.addSubview(tile)
            self.tiles.append(tile)
        }
        while self.tiles.count > model.items.count {
            self.tiles.removeLast().removeFromSuperview()
        }
        for (tile, item) in zip(self.tiles, model.items) {
            tile.update(item: item, context: context, imageCache: imageCache, colors: colors, strings: strings)
            tile.isMediaHidden = hiddenIds.contains(item.id)
        }
        self.setNeedsLayout()
    }

    func update(hiddenIds: Set<PhotoAlbumItemId2k17>) {
        for tile in self.tiles {
            tile.isMediaHidden = tile.item.map { hiddenIds.contains($0.id) } ?? false
        }
    }

    func tileView(id: PhotoAlbumItemId2k17) -> PhotoAlbumTile2k17View? {
        return self.tiles.first(where: { $0.item?.id == id })
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.PhotoAlbums.List.self
        let size = self.bounds.size
        self.headerControl.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: tokens.headerHeight)
        self.headerControl.updateLayout(leftInset: self.leftInset, rightInset: self.rightInset)

        // The strip: the photos flush with the left safe edge, stripSpacing apart, each as wide as its aspect gives.
        self.stripScrollView.frame = CGRect(x: 0.0, y: tokens.stripTop, width: size.width, height: tokens.stripHeight)
        var x = self.leftInset
        for (index, tile) in self.tiles.enumerated() {
            if index != 0 {
                x += tokens.stripSpacing
            }
            let width = tile.item.map { photoAlbum2k17StripWidth(aspect: $0.aspect) } ?? tokens.stripHeight
            tile.frame = CGRect(x: x, y: 0.0, width: width, height: tokens.stripHeight)
            x += width
        }
        self.stripScrollView.updateContentWidth(x + self.rightInset)
    }
}

/// A row's title block: the title, the count under it, the chevron on the right; the whole block is a button, grey while
/// pressed, as a table cell of the time.
private final class PhotoAlbumRowHeader2k17Control: UIControl {
    private let titleLabel: UILabel
    private let countLabel: UILabel
    private let chevronView: UIImageView
    private var colors: Tokens2k17.PhotoAlbums.Colors?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.PhotoAlbums.List.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.countLabel = UILabel()
        self.countLabel.font = Tokens2k17.PhotoAlbums.List.countFont
        self.countLabel.numberOfLines = 1
        self.countLabel.lineBreakMode = .byTruncatingTail
        self.countLabel.isUserInteractionEnabled = false

        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.countLabel)
        self.addSubview(self.chevronView)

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
        // The block's colour is always drawn: all of it takes touches.
        let color = self.isHighlighted ? colors.highlightedBackground : colors.background
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    func update(title: String, count: String, colors: Tokens2k17.PhotoAlbums.Colors) {
        self.colors = colors
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.title
        self.countLabel.text = count
        self.countLabel.textColor = colors.count
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.accessibilityLabel = title
        self.accessibilityValue = count.isEmpty ? nil : count
        self.updateBackground(animated: false)
        self.setNeedsLayout()
    }

    /// Lays the block out in its bounds; the content keeps `leftInset` and `rightInset` from its edges.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let tokens = Tokens2k17.PhotoAlbums.List.self
        let size = self.bounds.size

        let chevronSize = Tokens2k17.More.chevronSize
        let chevronApex = Tokens2k17.More.chevronApex
        let apexX = size.width - rightInset - tokens.chevronApexRightInset
        self.chevronView.frame = CGRect(x: moreScreen2k17Round(apexX - chevronApex.x), y: moreScreen2k17Round(tokens.chevronCenterY - chevronApex.y), width: chevronSize.width, height: chevronSize.height)

        // The reference's labels by their frames: each as tall as its font's line, the text centred in it.
        let textX = leftInset + tokens.textLeft
        let textWidth = max(0.0, size.width - rightInset - tokens.textRightInset - textX)
        self.titleLabel.frame = CGRect(x: textX, y: tokens.titleTop, width: textWidth, height: tokens.titleFont.lineHeight)
        self.countLabel.frame = CGRect(x: textX, y: tokens.countTop, width: textWidth, height: tokens.countFont.lineHeight)
    }
}

/// The end of the list or of a grid (the reference's LoadingFooterView): the count centred in it, or a spinner in its
/// middle.
final class PhotoAlbumsFooter2k17View: UIView {
    private let label: UILabel
    private let spinner: UIActivityIndicatorView
    private var model: PhotoAlbumsFooter2k17Model?
    private var textInset: CGFloat = 0.0
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    init(font: UIFont) {
        self.label = UILabel()
        self.label.font = font
        self.label.textAlignment = .center
        self.label.numberOfLines = 1
        self.label.isUserInteractionEnabled = false

        self.spinner = UIActivityIndicatorView(style: .medium)
        self.spinner.hidesWhenStopped = true
        self.spinner.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.addSubview(self.label)
        self.addSubview(self.spinner)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(model: PhotoAlbumsFooter2k17Model, color: UIColor, textInset: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        self.textInset = textInset
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.label.textColor = color
        self.spinner.color = color
        if self.model != model {
            self.model = model
            switch model {
            case let .text(text):
                self.label.text = text
                self.label.isHidden = false
                self.spinner.stopAnimating()
            case .loading:
                self.label.text = nil
                self.label.isHidden = true
                self.spinner.startAnimating()
            }
        }
        self.setNeedsLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        // A spinner stops when its view leaves the window.
        if self.window != nil, self.model == .loading {
            self.spinner.startAnimating()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let font = self.label.font ?? UIFont.systemFont(ofSize: 14.0)
        let x = self.leftInset + self.textInset
        // The reference's label covers the footer: its line centred in it.
        self.label.frame = CGRect(x: x, y: floorToScreenPixels((size.height - font.lineHeight) / 2.0), width: max(0.0, size.width - self.rightInset - self.textInset - x), height: font.lineHeight)
        let spinnerSize = self.spinner.intrinsicContentSize
        self.spinner.frame = CGRect(x: floorToScreenPixels(self.leftInset + (size.width - self.leftInset - self.rightInset - spinnerSize.width) / 2.0), y: floorToScreenPixels((size.height - spinnerSize.height) / 2.0), width: spinnerSize.width, height: spinnerSize.height)
    }
}
