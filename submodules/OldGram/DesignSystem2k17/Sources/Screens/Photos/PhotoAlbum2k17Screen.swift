import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: an album of a person's or a channel's «Фотографии» in 2к17 (PhotoAlbums2k17Screen's row), as the reference
// app's album (PhotoAlbumListController) showed it: More's blue bar with the album's title and the back chevron, then the
// grid (PhotoAlbumGrid2k17View): on white the photos in rows of four, newest first, each row's tiles 80 pt tall and as
// wide as the reference's rule justifies them by their aspects (photoAlbum2k17RowWidths), 2 pt apart; «24 фотографии»
// under the last row, a spinner there while more are read. More photos are read as the grid nears its end (a story
// list's next page, a channel's larger history window). A tap on a photo opens Telegram's viewer at it
// (PhotoAlbumOpener2k17). The reference's ↑↓ order button is not drawn: Telegram's lists come newest first only.
// Metrics and colours are Tokens2k17.PhotoAlbums', the texts PhotoAlbums2k17Strings'.
final class PhotoAlbum2k17Screen: ViewController {
    private let context: AccountContext
    private let album: PhotoAlbums2k17Album
    private let opener: PhotoAlbumOpener2k17

    private var state: PhotoAlbum2k17State
    private var presentationData: PresentationData
    private var strings: PhotoAlbums2k17Strings
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?

    private var contentView: PhotoAlbum2k17ContentView?

    init(context: AccountContext, peer: EnginePeer, album: PhotoAlbums2k17Album) {
        self.context = context
        self.album = album
        self.opener = PhotoAlbumOpener2k17(context: context, peer: peer)
        self.state = album.loader.currentState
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
        self.opener.tileView = { [weak self] id, scrollIntoView in
            return self?.contentView?.tileView(id: id, scrollIntoView: scrollIntoView)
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
                self.contentView?.update(presentationData: presentationData, strings: self.strings, title: self.title(strings: self.strings))
                self.updateContent()
            }
        })

        self.stateDisposable = (album.loader.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.state = state
            self.updateContent()
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = photoAlbums2k17Colors(theme: self.presentationData.theme).background

        let contentView = PhotoAlbum2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, title: self.title(strings: self.strings))
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.itemPressed = { [weak self] item in
            guard let self else {
                return
            }
            self.opener.open(item, loader: self.album.loader)
        }
        contentView.nearEnd = { [weak self] in
            self?.loadMoreIfNeeded()
        }
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        contentView.update(hiddenIds: self.opener.hiddenItems)
        self.updateContent()

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    private func title(strings: PhotoAlbums2k17Strings) -> String {
        return strings.albumTitle(self.album.kind, owner: self.album.owner)
    }

    /// The photos, and the end: the spinner while the album is being read or more can be read, else its count.
    private func updateContent() {
        guard let contentView = self.contentView else {
            return
        }
        let state = self.state
        let footer: PhotoAlbumsFooter2k17Model
        if state.isLoading || state.canLoadMore {
            footer = .loading
        } else {
            footer = .text(self.strings.photosCount(state.displayCount ?? state.items.count))
        }
        contentView.update(items: state.items, footer: footer)
    }

    private func loadMoreIfNeeded() {
        if self.state.canLoadMore {
            self.album.loader.loadMore()
        }
    }
}

/// The screen under the controller: the bar, and below it the grid (PhotoAlbumGrid2k17View) of the album's photos and
/// its end.
private final class PhotoAlbum2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: PhotoAlbums2k17Strings
    private var title: String
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let gridView: PhotoAlbumGrid2k17View

    var backPressed: (() -> Void)?
    var itemPressed: ((PhotoAlbumItem2k17) -> Void)? {
        get {
            return self.gridView.itemPressed
        }
        set {
            self.gridView.itemPressed = newValue
        }
    }
    /// The grid was scrolled (or filled) to near its end.
    var nearEnd: (() -> Void)? {
        get {
            return self.gridView.nearEnd
        }
        set {
            self.gridView.nearEnd = newValue
        }
    }

    init(context: AccountContext, presentationData: PresentationData, strings: PhotoAlbums2k17Strings, title: String) {
        self.presentationData = presentationData
        self.strings = strings
        self.title = title

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()

        self.gridView = PhotoAlbumGrid2k17View(context: context, presentationData: presentationData, strings: strings)

        super.init(frame: CGRect())

        self.addSubview(self.gridView)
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

    func update(presentationData: PresentationData, strings: PhotoAlbums2k17Strings, title: String) {
        self.presentationData = presentationData
        self.strings = strings
        self.title = title
        self.updateColors()
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
        self.gridView.update(presentationData: presentationData, strings: strings)
    }

    func update(items: [PhotoAlbumItem2k17], footer: PhotoAlbumsFooter2k17Model) {
        self.gridView.update(items: items, footer: footer)
    }

    /// Hides the pictures of the items a viewer shows, and shows the others'.
    func update(hiddenIds: Set<PhotoAlbumItemId2k17>) {
        self.gridView.update(hiddenIds: hiddenIds)
    }

    func scrollToTop() {
        self.gridView.scrollToTop()
    }

    /// The tile of `id`, if its row is on screen (scrolled onto it first if `scrollIntoView`): a viewer's transition
    /// source and destination.
    func tileView(id: PhotoAlbumItemId2k17, scrollIntoView: Bool) -> PhotoAlbumTile2k17View? {
        return self.gridView.tileView(id: id, scrollIntoView: scrollIntoView)
    }

    private func updateColors() {
        let moreColors = moreScreen2k17Colors(theme: self.presentationData.theme)
        self.barView.backgroundColor = moreColors.barBackground
        self.titleLabel.textColor = moreColors.barForeground
        self.titleLabel.text = self.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: moreColors.barForeground), accessibilityLabel: self.strings.back)
        self.backgroundColor = photoAlbums2k17Colors(theme: self.presentationData.theme).background
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout
        let size = layout.size
        self.layoutBar(layout: layout)

        // The grid, below the bar, its end clear of the home indicator.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let gridFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        if self.gridView.frame != gridFrame {
            self.gridView.frame = gridFrame
        }
        self.gridView.updateLayout(size: gridFrame.size, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: bottomInset)
    }

    /// The bar, the status bar's area above it in the bar's colour: More's, the album's title centred.
    private func layoutBar(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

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
    }
}
