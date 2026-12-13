import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: one list of the 2к17 Notifications tab (NotificationsScreen2k17), a segment's: its rows (NotificationsRow2k17)
// in a UITableView, which makes views only for the rows on screen and reuses them as the list scrolls, so that hundreds
// of replies stay cheap; VoiceOver still reaches every row through it. Each row is laid out once for the list's width
// (its lines and height, NotificationsRowLayout2k17) and kept while it does not change. When rows come in above the ones
// on screen (a new reply, the reactions loaded after the birthdays), the rows on screen stay where they are, unless the
// list is at its top. While nothing is known yet the list shows a spinner, and once it is known to be empty, a grey text
// in its middle; a spinner under the last row says more rows are coming.
final class NotificationsList2k17View: UIView, UITableViewDataSource, UITableViewDelegate {
    /// A row and its layout for the list's width.
    private struct Item {
        let row: NotificationsRow2k17
        let layout: NotificationsRowLayout2k17
    }

    /// What the rows are laid out for.
    private struct LayoutParams: Equatable {
        let width: CGFloat
        let leftInset: CGFloat
        let rightInset: CGFloat
    }

    private let context: AccountContext
    private let thumbnails: NotificationsThumbnails2k17
    private let tableView: UITableView
    private let footerView: UIView
    private let footerIndicator: UIActivityIndicatorView
    private let emptyLabel: UILabel
    private let loadingIndicator: UIActivityIndicatorView

    private var theme: PresentationTheme
    private var colors: Tokens2k17.Notifications.Colors
    /// The rows given, and the ones laid out (none before the first layout).
    private var rows: [NotificationsRow2k17] = []
    private var items: [Item] = []
    /// The rows' heights added up: the list's content without its footer, known as soon as the rows are (the table's
    /// contentSize follows only at its next layout, so right after a reload it is still the old rows').
    private var rowsHeight: CGFloat = 0.0
    private var isLoading = true
    private var isLoadingMore = false
    private var layoutParams: LayoutParams?
    private var bottomInset: CGFloat = 0.0
    /// The target whose row shows a spinner over its avatar.
    private var pendingTarget: NotificationsTarget2k17?
    /// The rows tinted as new (the replies seen unread with the Comments segment on screen).
    private var newRowIds = Set<NotificationsRow2k17.Id>()

    /// A tap on a row.
    var rowSelected: ((NotificationsRow2k17) -> Void)?
    /// A tap on a row's button (a birthday's "Отправить подарок").
    var buttonPressed: ((NotificationsRow2k17) -> Void)?
    /// The list was scrolled (or filled) to within a screen of its end.
    var nearEnd: (() -> Void)?

    init(context: AccountContext, thumbnails: NotificationsThumbnails2k17, theme: PresentationTheme, colors: Tokens2k17.Notifications.Colors) {
        self.context = context
        self.thumbnails = thumbnails
        self.theme = theme
        self.colors = colors

        self.tableView = UITableView(frame: CGRect(), style: .plain)
        // The rows draw their own hairlines, insets and pressed grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row's height is known from its layout: the table asks for them all, and its scroll indicator and offsets
        // are exact.
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(NotificationsRow2k17Cell.self, forCellReuseIdentifier: NotificationsRow2k17Cell.reuseIdentifier)

        self.footerView = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 320.0, height: Tokens2k17.Notifications.loadingFooterHeight))
        // The footer renders nothing but its spinner, and a view that renders nothing gets no real touches (root
        // CLAUDE.md, "iOS 26/27 windows and touch delivery"): it takes none, so that a drag on it reaches the table.
        self.footerView.isUserInteractionEnabled = false
        self.footerIndicator = UIActivityIndicatorView(style: .medium)
        self.footerIndicator.center = CGPoint(x: self.footerView.bounds.midX, y: self.footerView.bounds.midY)
        // The table sets the footer's width to its own; the spinner stays in its middle.
        self.footerIndicator.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        self.footerView.addSubview(self.footerIndicator)

        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Notifications.emptyFont
        self.emptyLabel.textAlignment = .center
        self.emptyLabel.numberOfLines = 0
        self.emptyLabel.isUserInteractionEnabled = false
        self.emptyLabel.isHidden = true

        self.loadingIndicator = UIActivityIndicatorView(style: .medium)
        self.loadingIndicator.hidesWhenStopped = true
        self.loadingIndicator.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.addSubview(self.emptyLabel)
        self.addSubview(self.loadingIndicator)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The theme's colours: every row is laid out again, its text's colours being in its lines.
    func update(theme: PresentationTheme, colors: Tokens2k17.Notifications.Colors) {
        self.theme = theme
        self.colors = colors
        self.updateColors()
        self.setItems(self.makeItems(rows: self.rows, reusing: []))
    }

    /// The rows, top to bottom; `isLoading` while it is not known whether there are any (or more are coming),
    /// `isLoadingMore` while older ones are being loaded; `emptyText` for a list known to be empty.
    func update(rows: [NotificationsRow2k17], isLoading: Bool, isLoadingMore: Bool, emptyText: String) {
        self.isLoading = isLoading
        self.isLoadingMore = isLoadingMore
        if self.emptyLabel.text != emptyText {
            self.emptyLabel.text = emptyText
            self.setNeedsLayout()
        }
        if self.rows != rows {
            self.rows = rows
            self.setItems(self.makeItems(rows: rows, reusing: self.items))
        } else {
            self.updateStatus()
        }
    }

    /// The target whose row shows a spinner over its avatar (its opening waits for the server); nil for none.
    func update(pendingTarget: NotificationsTarget2k17?) {
        if self.pendingTarget == pendingTarget {
            return
        }
        self.pendingTarget = pendingTarget
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard indexPath.row < self.items.count, let cell = self.tableView.cellForRow(at: indexPath) as? NotificationsRow2k17Cell else {
                continue
            }
            cell.update(isPending: self.isPending(self.items[indexPath.row].row))
        }
    }

    /// The rows tinted as new; the others are not. Only the rows' colour changes: they are not laid out again.
    func update(newRowIds: Set<NotificationsRow2k17.Id>) {
        if self.newRowIds == newRowIds {
            return
        }
        self.newRowIds = newRowIds
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard indexPath.row < self.items.count, let cell = self.tableView.cellForRow(at: indexPath) as? NotificationsRow2k17Cell else {
                continue
            }
            cell.update(isNew: self.newRowIds.contains(self.items[indexPath.row].row.id))
        }
    }

    /// Lays the list out in `size`, the rows' content keeping `leftInset` and `rightInset` from the sides, and the end
    /// of the list scrolling clear of `bottomInset` (the tab bar).
    func update(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.bottomInset = bottomInset
        self.tableView.frame = CGRect(origin: CGPoint(), size: size)
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        let layoutParams = LayoutParams(width: size.width, leftInset: leftInset, rightInset: rightInset)
        if self.layoutParams != layoutParams {
            self.layoutParams = layoutParams
            self.setItems(self.makeItems(rows: self.rows, reusing: self.items))
        }
        self.setNeedsLayout()
    }

    func scrollToTop() {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: true)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The empty text and the spinner in the middle of the list's visible part, above the tab bar.
        let size = self.bounds.size
        let leftInset = self.layoutParams?.leftInset ?? 0.0
        let rightInset = self.layoutParams?.rightInset ?? 0.0
        let visibleHeight = max(0.0, size.height - self.bottomInset)
        let textInset = Tokens2k17.Notifications.emptyTextInset
        let textWidth = max(0.0, size.width - leftInset - rightInset - textInset * 2.0)
        let textHeight = ceil(self.emptyLabel.sizeThatFits(CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)).height)
        self.emptyLabel.frame = CGRect(x: leftInset + textInset, y: floorToScreenPixels((visibleHeight - textHeight) / 2.0), width: textWidth, height: textHeight)
        self.loadingIndicator.center = CGPoint(x: floorToScreenPixels(leftInset + (size.width - leftInset - rightInset) / 2.0), y: floorToScreenPixels(visibleHeight / 2.0))
    }

    private func updateColors() {
        // The list's own colour, its rows': a drag that starts below the last row scrolls the list too, since a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.theme.overallDarkAppearance ? .white : .black
        self.emptyLabel.textColor = self.colors.date
        self.loadingIndicator.color = self.colors.date
        self.footerIndicator.color = self.colors.date
    }

    /// The items for `rows`, laid out for the list's width: a row that has not changed since `previous` keeps its layout.
    private func makeItems(rows: [NotificationsRow2k17], reusing previous: [Item]) -> [Item] {
        guard let layoutParams = self.layoutParams else {
            return []
        }
        var previousById: [NotificationsRow2k17.Id: Item] = [:]
        for item in previous {
            previousById[item.row.id] = item
        }
        return rows.map { row -> Item in
            if let item = previousById[row.id], item.row == row, item.layout.width == layoutParams.width, item.layout.leftInset == layoutParams.leftInset, item.layout.rightInset == layoutParams.rightInset {
                return item
            }
            let layout = notificationsRow2k17Layout(row: row, width: layoutParams.width, leftInset: layoutParams.leftInset, rightInset: layoutParams.rightInset, colors: self.colors)
            return Item(row: row, layout: layout)
        }
    }

    /// The row at the top of the screen and how far below the list's top edge it is, unless the list is at its top.
    private func currentAnchor() -> (id: NotificationsRow2k17.Id, offset: CGFloat)? {
        let minOffsetY = -self.tableView.adjustedContentInset.top
        guard self.tableView.contentOffset.y > minOffsetY, let indexPath = self.tableView.indexPathsForVisibleRows?.first, indexPath.row < self.items.count else {
            return nil
        }
        return (self.items[indexPath.row].row.id, self.tableView.rectForRow(at: indexPath).minY - self.tableView.contentOffset.y)
    }

    /// Shows `items`, the row at the top of the screen kept in its place.
    private func setItems(_ items: [Item]) {
        let anchor = self.currentAnchor()
        self.items = items
        var rowsHeight: CGFloat = 0.0
        for item in items {
            rowsHeight += item.layout.height
        }
        self.rowsHeight = rowsHeight
        self.tableView.reloadData()
        if let anchor, let index = items.firstIndex(where: { $0.row.id == anchor.id }) {
            self.tableView.layoutIfNeeded()
            let minOffsetY = -self.tableView.adjustedContentInset.top
            let maxOffsetY = max(minOffsetY, self.tableView.contentSize.height + self.tableView.adjustedContentInset.bottom - self.tableView.bounds.height)
            let rowMinY = self.tableView.rectForRow(at: IndexPath(row: index, section: 0)).minY
            let offsetY = min(maxOffsetY, max(minOffsetY, rowMinY - anchor.offset))
            if self.tableView.contentOffset.y != offsetY {
                self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: offsetY)
            }
        }
        self.updateStatus()
    }

    /// The spinners and the empty text for what is known, then more rows asked for if the end is near.
    private func updateStatus() {
        let isEmpty = self.rows.isEmpty
        if isEmpty && self.isLoading {
            self.loadingIndicator.startAnimating()
        } else {
            self.loadingIndicator.stopAnimating()
        }
        self.emptyLabel.isHidden = !(isEmpty && !self.isLoading)

        let showsFooter = !isEmpty && (self.isLoading || self.isLoadingMore)
        if showsFooter {
            if self.tableView.tableFooterView !== self.footerView {
                self.tableView.tableFooterView = self.footerView
            }
            self.footerIndicator.startAnimating()
        } else {
            if self.tableView.tableFooterView != nil {
                self.tableView.tableFooterView = nil
            }
            self.footerIndicator.stopAnimating()
        }

        self.checkNearEnd()
    }

    /// Asks for more rows when the end of the rows is less than a screen below the screen's bottom. Measured with the
    /// rows' own heights, not the table's contentSize: right after a reload that is still the old rows' (none, for the
    /// first page), which would ask for a second page before anything was scrolled.
    private func checkNearEnd() {
        let height = self.tableView.bounds.height
        guard !self.items.isEmpty, height > 0.0 else {
            return
        }
        let distanceToEnd = self.rowsHeight - (self.tableView.contentOffset.y + height)
        if distanceToEnd < height {
            self.nearEnd?()
        }
    }

    private func isPending(_ row: NotificationsRow2k17) -> Bool {
        return self.pendingTarget == row.target
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: NotificationsRow2k17Cell.reuseIdentifier, for: indexPath)
        if let cell = cell as? NotificationsRow2k17Cell, indexPath.row < self.items.count {
            let item = self.items[indexPath.row]
            let row = item.row
            cell.buttonPressed = { [weak self] in
                self?.buttonPressed?(row)
            }
            // The last row has no hairline under it.
            cell.update(context: self.context, theme: self.theme, colors: self.colors, row: item.row, layout: item.layout, hasSeparator: indexPath.row != self.items.count - 1, isPending: self.isPending(item.row), isNew: self.newRowIds.contains(item.row.id), thumbnails: self.thumbnails)
        }
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard indexPath.row < self.items.count else {
            return 0.0
        }
        return self.items[indexPath.row].layout.height
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // A row is pressed, never left selected.
        tableView.deselectRow(at: indexPath, animated: false)
        guard indexPath.row < self.items.count else {
            return
        }
        self.rowSelected?(self.items[indexPath.row].row)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.checkNearEnd()
    }
}
