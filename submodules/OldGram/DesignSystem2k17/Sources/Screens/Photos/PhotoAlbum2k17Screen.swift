import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import DirectMediaImageCache

// OldGram: an album of a person's or a channel's «Фотографии» in 2к17 (PhotoAlbums2k17Screen's row), as the reference
// app's album (PhotoAlbumListController) showed it: More's blue bar with the album's title and the back chevron, then on
// white the photos in rows of four, newest first, each row's tiles 80 pt tall and as wide as the reference's rule
// justifies them by their aspects (photoAlbum2k17RowWidths), 2 pt apart; «24 фотографии» under the last row, a spinner
// there while more are read. More photos are read as the grid nears its end (a story list's next page, a channel's
// larger history window). A tap on a photo opens Telegram's viewer at it (PhotoAlbumOpener2k17). The reference's ↑↓
// order button is not drawn: Telegram's lists come newest first only. Metrics and colours are Tokens2k17.PhotoAlbums',
// the texts PhotoAlbums2k17Strings'.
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

/// A row of the grid: its photos and their tiles' widths.
private struct PhotoAlbumGridRow2k17 {
    let items: [PhotoAlbumItem2k17]
    let widths: [CGFloat]
}

/// The screen under the controller: the bar, and below it a plain white table of the grid's rows and the end.
private final class PhotoAlbum2k17ContentView: UIView, UITableViewDataSource, UITableViewDelegate {
    private static let footerReuseIdentifier = "PhotoAlbumGridFooter2k17Cell"

    private let context: AccountContext
    private let imageCache: DirectMediaImageCache
    private var presentationData: PresentationData
    private var colors: Tokens2k17.PhotoAlbums.Colors
    private var strings: PhotoAlbums2k17Strings
    private var title: String
    private var items: [PhotoAlbumItem2k17] = []
    private var footer: PhotoAlbumsFooter2k17Model = .loading
    private var rows: [PhotoAlbumGridRow2k17] = []
    /// The width and insets the rows were made for.
    private var rowsLayout: (width: CGFloat, leftInset: CGFloat, rightInset: CGFloat)?
    private var hiddenIds = Set<PhotoAlbumItemId2k17>()
    private var currentLayout: ContainerViewLayout?
    /// `nearEnd` is to be called on the next turn of the main queue.
    private var isNearEndScheduled = false

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let tableView: PhotoAlbum2k17TableView

    var backPressed: (() -> Void)?
    var itemPressed: ((PhotoAlbumItem2k17) -> Void)?
    /// The grid was scrolled (or filled) to near its end.
    var nearEnd: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: PhotoAlbums2k17Strings, title: String) {
        self.context = context
        self.imageCache = profileHeader2k17ImageCache(context: context)
        self.presentationData = presentationData
        self.colors = photoAlbums2k17Colors(theme: presentationData.theme)
        self.strings = strings
        self.title = title

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()

        self.tableView = PhotoAlbum2k17TableView(frame: CGRect(), style: .plain)
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        self.tableView.sectionHeaderTopPadding = 0.0
        // The tiles take the taps; a row is never selected.
        self.tableView.allowsSelection = false
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(PhotoAlbumGridRow2k17Cell.self, forCellReuseIdentifier: PhotoAlbumGridRow2k17Cell.reuseIdentifier)
        self.tableView.register(PhotoAlbumGridFooter2k17Cell.self, forCellReuseIdentifier: PhotoAlbum2k17ContentView.footerReuseIdentifier)

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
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
        self.colors = photoAlbums2k17Colors(theme: presentationData.theme)
        self.strings = strings
        self.title = title
        self.updateColors()
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
        self.tableView.reloadData()
    }

    func update(items: [PhotoAlbumItem2k17], footer: PhotoAlbumsFooter2k17Model) {
        self.items = items
        self.footer = footer
        self.applyContent(reload: false)
    }

    /// Hides the pictures of the items a viewer shows, and shows the others'.
    func update(hiddenIds: Set<PhotoAlbumItemId2k17>) {
        self.hiddenIds = hiddenIds
        for cell in self.tableView.visibleCells {
            (cell as? PhotoAlbumGridRow2k17Cell)?.update(hiddenIds: hiddenIds)
        }
    }

    func scrollToTop() {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: true)
    }

    /// The tile of `id`, if its row is on screen (scrolled onto it first if `scrollIntoView`): a viewer's transition
    /// source and destination.
    func tileView(id: PhotoAlbumItemId2k17, scrollIntoView: Bool) -> PhotoAlbumTile2k17View? {
        guard let rowIndex = self.rows.firstIndex(where: { row in row.items.contains(where: { $0.id == id }) }) else {
            return nil
        }
        let indexPath = IndexPath(row: rowIndex, section: 0)
        if scrollIntoView && !(self.tableView.indexPathsForVisibleRows ?? []).contains(indexPath) {
            self.tableView.scrollToRow(at: indexPath, at: .none, animated: false)
            self.tableView.layoutIfNeeded()
        }
        guard let cell = self.tableView.cellForRow(at: indexPath) as? PhotoAlbumGridRow2k17Cell else {
            return nil
        }
        return cell.tileView(id: id)
    }

    private func updateColors() {
        let moreColors = moreScreen2k17Colors(theme: self.presentationData.theme)
        self.barView.backgroundColor = moreColors.barBackground
        self.titleLabel.textColor = moreColors.barForeground
        self.titleLabel.text = self.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: moreColors.barForeground), accessibilityLabel: self.strings.back)
        // The white is drawn: a drag that starts below the last row scrolls the grid too, since a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout
        let size = layout.size
        self.layoutBar(layout: layout)

        // The grid, below the bar, its end clear of the home indicator.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let tableFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        if self.tableView.frame != tableFrame {
            self.tableView.frame = tableFrame
        }
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: layout.safeInsets.right)

        self.applyContent(reload: false)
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

    /// Makes the rows of four from the items at the current width: the rows on screen are updated in place when the rows
    /// are the same photos at the same width, the table is reloaded otherwise.
    private func applyContent(reload: Bool) {
        guard let layout = self.currentLayout else {
            return
        }
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right
        let width = max(0.0, layout.size.width - leftInset - rightInset)
        let perRow = Tokens2k17.PhotoAlbums.Grid.itemsPerRow

        var rows: [PhotoAlbumGridRow2k17] = []
        var index = 0
        while index < self.items.count {
            let rowItems = Array(self.items[index ..< min(index + perRow, self.items.count)])
            rows.append(PhotoAlbumGridRow2k17(items: rowItems, widths: photoAlbum2k17RowWidths(aspects: rowItems.map { $0.aspect }, width: width)))
            index += perRow
        }

        let previousRows = self.rows
        let previousLayout = self.rowsLayout
        self.rows = rows
        self.rowsLayout = (width, leftInset, rightInset)

        var isSame = !reload && previousRows.count == rows.count
        if isSame, let previousLayout, previousLayout.width == width, previousLayout.leftInset == leftInset, previousLayout.rightInset == rightInset {
            for (previous, row) in zip(previousRows, rows) {
                if previous.items.map({ $0.id }) != row.items.map({ $0.id }) || previous.widths != row.widths {
                    isSame = false
                    break
                }
            }
        } else {
            isSame = false
        }
        if isSame {
            // The same photos in the same places: the rows on screen take the items' new values, the end its new text.
            for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
                if let cell = self.tableView.cellForRow(at: indexPath) {
                    self.configure(cell: cell, at: indexPath)
                }
            }
        } else {
            self.tableView.reloadData()
        }
        self.checkNearEnd()
    }

    /// The content's height: the rows and the end.
    private var contentHeight: CGFloat {
        return CGFloat(self.rows.count) * Tokens2k17.PhotoAlbums.Grid.rowHeight + Tokens2k17.PhotoAlbums.Grid.footerHeight
    }

    /// Asks for more photos when the end is less than a screen (and a few rows) below the screen's bottom. Measured with
    /// the rows' own heights, which are right before the table's next layout.
    private func checkNearEnd() {
        let height = self.tableView.bounds.height
        guard height > 0.0, !self.isNearEndScheduled else {
            return
        }
        let ahead = CGFloat(Tokens2k17.PhotoAlbums.Grid.loadMoreRowsAhead) * Tokens2k17.PhotoAlbums.Grid.rowHeight
        let distanceToEnd = self.contentHeight - (self.tableView.contentOffset.y + height)
        if distanceToEnd < height + ahead {
            // On the next turn of the main queue: the table may be in the middle of its update, and the photos asked for
            // may come back at once, with new rows.
            self.isNearEndScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }
                self.isNearEndScheduled = false
                self.nearEnd?()
            }
        }
    }

    private func configure(cell: UITableViewCell, at indexPath: IndexPath) {
        guard let rowsLayout = self.rowsLayout else {
            return
        }
        if indexPath.row < self.rows.count {
            guard let cell = cell as? PhotoAlbumGridRow2k17Cell else {
                return
            }
            cell.itemPressed = { [weak self] item in
                self?.itemPressed?(item)
            }
            cell.update(row: self.rows[indexPath.row], context: self.context, imageCache: self.imageCache, colors: self.colors, strings: self.strings, leftInset: rowsLayout.leftInset, hiddenIds: self.hiddenIds)
        } else if let cell = cell as? PhotoAlbumGridFooter2k17Cell {
            cell.update(model: self.footer, colors: self.colors, leftInset: rowsLayout.leftInset, rightInset: rowsLayout.rightInset)
        }
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count + 1
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let reuseIdentifier = indexPath.row < self.rows.count ? PhotoAlbumGridRow2k17Cell.reuseIdentifier : PhotoAlbum2k17ContentView.footerReuseIdentifier
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseIdentifier, for: indexPath)
        self.configure(cell: cell, at: indexPath)
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return indexPath.row < self.rows.count ? Tokens2k17.PhotoAlbums.Grid.rowHeight : Tokens2k17.PhotoAlbums.Grid.footerHeight
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.checkNearEnd()
    }
}

/// The grid's table. A drag that starts on a photo scrolls the table too: the photo's touch is cancelled, whereas a plain
/// UITableView leaves controls their touches.
private final class PhotoAlbum2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// A row of the grid: the white gap on top, then up to four tiles from the left safe edge, each as wide as the row's
/// widths say, Grid.tileSpacing apart.
private final class PhotoAlbumGridRow2k17Cell: UITableViewCell {
    static let reuseIdentifier = "PhotoAlbumGridRow2k17Cell"

    private var tiles: [PhotoAlbumTile2k17View] = []
    /// The tiles' frames, set with the row and again at each layout.
    private var tileFrames: [CGRect] = []

    var itemPressed: ((PhotoAlbumItem2k17) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        for tile in self.tiles {
            tile.reset()
        }
    }

    func update(row: PhotoAlbumGridRow2k17, context: AccountContext, imageCache: DirectMediaImageCache, colors: Tokens2k17.PhotoAlbums.Colors, strings: PhotoAlbums2k17Strings, leftInset: CGFloat, hiddenIds: Set<PhotoAlbumItemId2k17>) {
        // The white of the gaps is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = colors.background
        self.contentView.backgroundColor = colors.background

        while self.tiles.count < row.items.count {
            let tile = PhotoAlbumTile2k17View()
            tile.pressed = { [weak self] item in
                self?.itemPressed?(item)
            }
            self.contentView.addSubview(tile)
            self.tiles.append(tile)
        }

        let grid = Tokens2k17.PhotoAlbums.Grid.self
        var frames: [CGRect] = []
        var x = leftInset
        for (index, tile) in self.tiles.enumerated() {
            guard index < row.items.count, index < row.widths.count else {
                tile.isHidden = true
                tile.reset()
                continue
            }
            if index != 0 {
                x += grid.tileSpacing
            }
            let item = row.items[index]
            let frame = CGRect(x: x, y: grid.rowGap, width: row.widths[index], height: grid.tileHeight)
            frames.append(frame)
            x += row.widths[index]
            tile.isHidden = false
            // The frame first, then the content.
            tile.frame = frame
            tile.update(item: item, context: context, imageCache: imageCache, colors: colors, strings: strings)
            tile.isMediaHidden = hiddenIds.contains(item.id)
        }
        self.tileFrames = frames
    }

    func update(hiddenIds: Set<PhotoAlbumItemId2k17>) {
        for tile in self.tiles where !tile.isHidden {
            tile.isMediaHidden = tile.item.map { hiddenIds.contains($0.id) } ?? false
        }
    }

    func tileView(id: PhotoAlbumItemId2k17) -> PhotoAlbumTile2k17View? {
        return self.tiles.first(where: { !$0.isHidden && $0.item?.id == id })
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        for (tile, frame) in zip(self.tiles, self.tileFrames) {
            tile.frame = frame
        }
    }
}

/// The grid's last row: its end, «24 фотографии» or the spinner.
private final class PhotoAlbumGridFooter2k17Cell: UITableViewCell {
    private let footerView: PhotoAlbumsFooter2k17View

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.footerView = PhotoAlbumsFooter2k17View(font: Tokens2k17.PhotoAlbums.Grid.footerFont)

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.footerView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(model: PhotoAlbumsFooter2k17Model, colors: Tokens2k17.PhotoAlbums.Colors, leftInset: CGFloat, rightInset: CGFloat) {
        // The white is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = colors.background
        self.contentView.backgroundColor = colors.background
        self.footerView.frame = self.contentView.bounds
        // The reference's grid end has the list's label, (7, 0) 361 x 64.
        self.footerView.update(model: model, color: colors.footerText, textInset: Tokens2k17.PhotoAlbums.List.footerTextInset, leftInset: leftInset, rightInset: rightInset)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.footerView.frame = self.contentView.bounds
    }
}
