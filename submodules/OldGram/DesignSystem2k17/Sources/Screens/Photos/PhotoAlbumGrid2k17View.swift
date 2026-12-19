import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import DirectMediaImageCache

// OldGram: the 2к17 photo grid (PhotoAlbumGrid2k17View), as the reference app's album (PhotoAlbumListController) laid it
// out: on white the photos in rows of four, in the order given, each row's tiles 80 pt tall and as wide as the
// reference's rule justifies them by their aspects (photoAlbum2k17RowWidths), 2 pt apart; the end under the last row
// («24 фотографии», or a spinner while more are read). It asks for more as its end nears and hides the pictures of the
// photos a viewer shows. Embeddable: an album of «Фотографии» (PhotoAlbum2k17Screen) puts it under its bar, a chat's
// «Вложения» (ChatAttachments2k17Screen) its photos and GIFs. Metrics and colours are Tokens2k17.PhotoAlbums'.

/// A row of the grid: its photos and their tiles' widths.
private struct PhotoAlbumGridRow2k17 {
    let items: [PhotoAlbumItem2k17]
    let widths: [CGFloat]
}

/// The grid: a plain white table of its rows and its end, filling the view. Main thread only.
final class PhotoAlbumGrid2k17View: UIView, UITableViewDataSource, UITableViewDelegate {
    private static let footerReuseIdentifier = "PhotoAlbumGridFooter2k17Cell"

    private let context: AccountContext
    private let imageCache: DirectMediaImageCache
    private var presentationData: PresentationData
    private var colors: Tokens2k17.PhotoAlbums.Colors
    private var strings: PhotoAlbums2k17Strings
    private var items: [PhotoAlbumItem2k17] = []
    private var footer: PhotoAlbumsFooter2k17Model = .loading
    private var rows: [PhotoAlbumGridRow2k17] = []
    /// The width and insets the rows were made for.
    private var rowsLayout: (width: CGFloat, leftInset: CGFloat, rightInset: CGFloat)?
    private var hiddenIds = Set<PhotoAlbumItemId2k17>()
    /// The view's size and the safe insets the rows keep inside.
    private var currentLayout: (size: CGSize, leftInset: CGFloat, rightInset: CGFloat)?
    /// `nearEnd` is to be called on the next turn of the main queue.
    private var isNearEndScheduled = false
    private var longPressRecognizer: UILongPressGestureRecognizer?

    private let tableView: PhotoAlbum2k17TableView

    var itemPressed: ((PhotoAlbumItem2k17) -> Void)?
    /// A long press on a photo (its message's sheet); none while nil.
    var itemLongPressed: ((PhotoAlbumItem2k17) -> Void)? {
        didSet {
            self.updateLongPress()
        }
    }
    /// The grid was scrolled (or filled) to near its end.
    var nearEnd: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: PhotoAlbums2k17Strings) {
        self.context = context
        self.imageCache = profileHeader2k17ImageCache(context: context)
        self.presentationData = presentationData
        self.colors = photoAlbums2k17Colors(theme: presentationData.theme)
        self.strings = strings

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
        self.tableView.register(PhotoAlbumGridFooter2k17Cell.self, forCellReuseIdentifier: PhotoAlbumGrid2k17View.footerReuseIdentifier)

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.addSubview(self.tableView)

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
        // The white is drawn: a drag that starts below the last row scrolls the grid too, since a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    /// The table fills the view (`size`); its end scrolls clear of `bottomInset` (the home indicator), the rows start
    /// at `leftInset` and keep `rightInset` from the right side.
    func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.currentLayout = (size, leftInset, rightInset)
        let tableFrame = CGRect(origin: CGPoint(), size: size)
        if self.tableView.frame != tableFrame {
            self.tableView.frame = tableFrame
        }
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        self.applyContent(reload: false)
    }

    /// Makes the rows of four from the items at the current width: the rows on screen are updated in place when the rows
    /// are the same photos at the same width, or when the next page only adds photos after them (the last row filled up,
    /// new rows inserted below); the table is reloaded otherwise. A reload hands the cells on screen to other rows, whose
    /// pictures are then dropped and loaded again: the grid flickered at every page while scrolling.
    private func applyContent(reload: Bool) {
        guard let layout = self.currentLayout else {
            return
        }
        let leftInset = layout.leftInset
        let rightInset = layout.rightInset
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
        // The next page: every row the same but the last, which keeps its photos first and may get more after them.
        var appends = false
        if !isSame, !reload, let previousLayout, previousLayout.width == width, previousLayout.leftInset == leftInset, previousLayout.rightInset == rightInset, !previousRows.isEmpty, rows.count >= previousRows.count {
            appends = true
            for index in 0 ..< previousRows.count - 1 {
                if previousRows[index].items.map({ $0.id }) != rows[index].items.map({ $0.id }) || previousRows[index].widths != rows[index].widths {
                    appends = false
                    break
                }
            }
            if appends {
                let lastIds = previousRows[previousRows.count - 1].items.map { $0.id }
                if Array(rows[previousRows.count - 1].items.map({ $0.id }).prefix(lastIds.count)) != lastIds {
                    appends = false
                }
            }
        }
        if isSame || appends {
            if rows.count > previousRows.count {
                // The new rows go in before the end's row, without moving what is on screen.
                let inserted = (previousRows.count ..< rows.count).map { IndexPath(row: $0, section: 0) }
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates({
                        self.tableView.insertRows(at: inserted, with: .none)
                    }, completion: nil)
                }
            }
            // The rows on screen take the items' new values (a filled-up last row its photos), the end its new text.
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

    // MARK: Long press

    private func updateLongPress() {
        if self.itemLongPressed != nil, self.longPressRecognizer == nil {
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.longPressed(_:)))
            self.tableView.addGestureRecognizer(recognizer)
            self.longPressRecognizer = recognizer
        } else if self.itemLongPressed == nil, let recognizer = self.longPressRecognizer {
            self.tableView.removeGestureRecognizer(recognizer)
            self.longPressRecognizer = nil
        }
    }

    /// The photo under the finger: its tile's item (the recognizer cancels the tile's tap).
    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else {
            return
        }
        let location = recognizer.location(in: self.tableView)
        guard let indexPath = self.tableView.indexPathForRow(at: location), let cell = self.tableView.cellForRow(at: indexPath) as? PhotoAlbumGridRow2k17Cell else {
            return
        }
        if let item = cell.item(at: recognizer.location(in: cell.contentView)) {
            self.itemLongPressed?(item)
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
        let reuseIdentifier = indexPath.row < self.rows.count ? PhotoAlbumGridRow2k17Cell.reuseIdentifier : PhotoAlbumGrid2k17View.footerReuseIdentifier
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

    /// The item of the tile at `point` (in the content view), if any.
    func item(at point: CGPoint) -> PhotoAlbumItem2k17? {
        return self.tiles.first(where: { !$0.isHidden && $0.frame.contains(point) })?.item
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
