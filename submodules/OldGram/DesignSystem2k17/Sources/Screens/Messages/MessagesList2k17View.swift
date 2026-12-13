import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData

// OldGram: a list of the 2к17 Messages tab (MessagesScreen2k17): the dialogs (one section without a header), or the
// search's results (up to three sections under Friends' headers), in a plain UITableView that makes views only for the
// rows on screen and reuses them as the list scrolls; every row is Tokens2k17.Messages.rowHeight tall, so the table needs
// no row's height to place the others. A row changed in place (a new counter, a time, someone typing) is shown again in
// its cell, so that a swipe left open stays open; when rows come, go or move (a chat with a new message goes to the top),
// the list is shown again with the rows on screen kept where they are, unless the list is at its top. Swiping a row
// offers what its row allows (MessagesRowActions2k17): to the left «Удалить» in red and «Выкл. звук» or «Вкл. звук» in
// grey, to the right «Прочитано» or «Не прочитано» in blue; VoiceOver offers the same as the row's actions. While nothing
// is known yet the list shows a spinner in its middle, once it is known to be empty a grey text there, and a spinner under
// the last row while more rows are coming; the list asks for them when its end is less than a screen away.
final class MessagesList2k17View: UIView, UITableViewDataSource, UITableViewDelegate {
    /// A row on screen and how far below the list's top edge it is: what keeps the rows on screen in place when the
    /// list changes.
    private struct Anchor {
        let id: MessagesRowId2k17
        let offset: CGFloat
    }

    private let context: AccountContext
    private let allowsSwipeActions: Bool
    private let tableView: UITableView
    private let footerView: UIView
    private let footerIndicator: UIActivityIndicatorView
    private let emptyLabel: UILabel
    private let loadingIndicator: UIActivityIndicatorView

    private var theme: PresentationTheme
    private var colors: Tokens2k17.Messages.Colors
    private var strings: MessagesScreen2k17Strings
    private var sections: [MessagesListSection2k17] = []
    private var isLoading = false
    private var isLoadingMore = false
    private var emptyText: String?
    /// The rows' and headers' heights added up: the list's content without its footer, known as soon as the sections are
    /// (the table's contentSize follows only at its next layout, so right after a reload it is still the old rows').
    private var rowsHeight: CGFloat = 0.0
    /// The headers made, by section; each section's is made once per list shown and reused as it scrolls on and off.
    private var headerViews: [Int: FriendsSectionHeader2k17View] = [:]
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    /// What the tab bar or the keyboard covers of the list's bottom.
    private var bottomInset: CGFloat = 0.0

    /// A tap on a row (after the table deselects it).
    var rowSelected: ((MessagesRow2k17) -> Void)?
    /// A swipe action, or its VoiceOver custom action, once the swipe has closed (dispatched async to main).
    var deleteSelected: ((MessagesRow2k17) -> Void)?
    var muteSelected: ((MessagesRow2k17) -> Void)?
    var readSelected: ((MessagesRow2k17) -> Void)?
    /// The rows' end is less than a screen below the visible part.
    var nearEnd: (() -> Void)?

    /// `allowsSwipeActions`: the dialogs list true, the search list false (its rows have none anyway).
    init(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Messages.Colors, strings: MessagesScreen2k17Strings, allowsSwipeActions: Bool) {
        self.context = context
        self.theme = theme
        self.colors = colors
        self.strings = strings
        self.allowsSwipeActions = allowsSwipeActions

        self.tableView = UITableView(frame: CGRect(), style: .plain)
        // The rows draw their own hairlines, insets and pressed grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row is as tall: the table places them all without asking.
        self.tableView.rowHeight = Tokens2k17.Messages.rowHeight
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.sectionHeaderHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.sectionFooterHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        // No padding above the headers (iOS 15's default adds some). The check is Display's own (ListView): it holds on
        // every system the app runs on.
        if #available(iOS 15.0, *) {
            self.tableView.sectionHeaderTopPadding = 0.0
        }
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A drag on the list puts the search's keyboard away, as the reference's did.
        self.tableView.keyboardDismissMode = .onDrag
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(MessagesRow2k17Cell.self, forCellReuseIdentifier: MessagesRow2k17Cell.reuseIdentifier)

        self.footerView = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 320.0, height: Tokens2k17.Messages.loadingFooterHeight))
        // The footer renders nothing but its spinner, and a view that renders nothing gets no real touches (root
        // CLAUDE.md, "iOS 26/27 windows and touch delivery"): it takes none, so that a drag on it reaches the table.
        self.footerView.isUserInteractionEnabled = false
        self.footerIndicator = UIActivityIndicatorView(style: .medium)
        self.footerIndicator.isUserInteractionEnabled = false
        self.footerIndicator.center = CGPoint(x: self.footerView.bounds.midX, y: self.footerView.bounds.midY)
        // The table sets the footer's width to its own; the spinner stays in its middle.
        self.footerIndicator.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        self.footerView.addSubview(self.footerIndicator)

        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Messages.emptyFont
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

    /// The theme, colours and texts: every row and header shown again.
    func update(theme: PresentationTheme, colors: Tokens2k17.Messages.Colors, strings: MessagesScreen2k17Strings) {
        self.theme = theme
        self.colors = colors
        self.strings = strings
        self.updateColors()
        self.reload()
    }

    /// The sections, and what to show when there are none. If nothing changed, nothing happens. If the sections, their
    /// titles and their rows' ids are the same, the visible cells are updated in place, so an open swipe stays open.
    /// Otherwise the table reloads, keeping the rows on screen in place by id unless the list is at its top.
    /// `isLoading` puts a spinner in the middle while there are no rows. `isLoadingMore` puts one under the rows.
    /// `emptyText` is shown centred while there are no rows and `isLoading` is false; nil means no text.
    func update(sections: [MessagesListSection2k17], isLoading: Bool, isLoadingMore: Bool, emptyText: String?) {
        let sectionsChanged = self.sections != sections
        if !sectionsChanged && self.isLoading == isLoading && self.isLoadingMore == isLoadingMore && self.emptyText == emptyText {
            return
        }
        self.isLoading = isLoading
        self.isLoadingMore = isLoadingMore
        if self.emptyText != emptyText {
            self.emptyText = emptyText
            self.emptyLabel.text = emptyText
            self.setNeedsLayout()
        }
        if sectionsChanged {
            if messagesList2k17SameRows(self.sections, sections) {
                self.sections = sections
                self.rowsHeight = self.computeRowsHeight()
                self.updateVisibleCells()
            } else {
                self.setSections(sections)
            }
        }
        self.updateStatus()
    }

    /// Lays the list out in `size`. Row content keeps `leftInset`/`rightInset` from the sides. The end scrolls clear of
    /// `bottomInset` (the tab bar or the keyboard, whichever covers more).
    func update(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        let insetsChanged = self.leftInset != leftInset || self.rightInset != rightInset
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.bottomInset = bottomInset

        self.tableView.frame = CGRect(origin: CGPoint(), size: size)
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)
        if insetsChanged {
            self.reload()
        }
        self.setNeedsLayout()
        self.checkNearEnd()
    }

    /// Scrolls to the top: animated for a tap on the status bar or the tab, at once for a new search.
    func scrollToTop(animated: Bool) {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: animated)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The empty text and the spinner in the middle of the list's visible part, above the tab bar or the keyboard.
        let size = self.bounds.size
        let visibleHeight = max(0.0, size.height - self.bottomInset)
        let textInset = Tokens2k17.Messages.emptyTextInset
        let textWidth = max(0.0, size.width - self.leftInset - self.rightInset - textInset * 2.0)
        let textHeight = ceil(self.emptyLabel.sizeThatFits(CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)).height)
        self.emptyLabel.frame = CGRect(x: self.leftInset + textInset, y: floorToScreenPixels((visibleHeight - textHeight) / 2.0), width: textWidth, height: textHeight)
        self.loadingIndicator.center = CGPoint(x: floorToScreenPixels(self.leftInset + (size.width - self.leftInset - self.rightInset) / 2.0), y: floorToScreenPixels(visibleHeight / 2.0))
    }

    private func updateColors() {
        // The list's own colour, its rows': a drag that starts below the last row scrolls the list too, since a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.theme.overallDarkAppearance ? .white : .black
        self.emptyLabel.textColor = self.colors.emptyText
        self.loadingIndicator.color = self.colors.emptyText
        self.footerIndicator.color = self.colors.emptyText
    }

    /// Shows the same sections again, every row and header; the list stays where it was unless it is now shorter than
    /// that.
    private func reload() {
        self.headerViews.removeAll()
        self.tableView.reloadData()
        self.clampOffset()
    }

    /// Shows `sections`, which differ from the ones shown in their rows or headers: the first row on screen that kept
    /// the row after it stays where it was. A row on screen that moved away (a chat whose new message took it to the
    /// top) is not followed, and neither is one that went away; the rows around them stay.
    private func setSections(_ sections: [MessagesListSection2k17]) {
        let anchors = self.currentAnchors()
        self.sections = sections
        self.rowsHeight = self.computeRowsHeight()
        self.headerViews.removeAll()
        self.tableView.reloadData()

        guard let (anchor, indexPath) = self.chooseAnchor(anchors) else {
            self.clampOffset()
            return
        }
        self.tableView.layoutIfNeeded()
        let minOffsetY = -self.tableView.adjustedContentInset.top
        let maxOffsetY = max(minOffsetY, self.tableView.contentSize.height + self.tableView.adjustedContentInset.bottom - self.tableView.bounds.height)
        let rowMinY = self.tableView.rectForRow(at: indexPath).minY
        let offsetY = min(maxOffsetY, max(minOffsetY, rowMinY - anchor.offset))
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: offsetY)
        }
    }

    /// The rows on screen, top to bottom, and where they are, unless the list is at its top (then new rows above them
    /// show, and none are kept in place).
    private func currentAnchors() -> [Anchor] {
        let minOffsetY = -self.tableView.adjustedContentInset.top
        guard self.tableView.contentOffset.y > minOffsetY else {
            return []
        }
        var anchors: [Anchor] = []
        for indexPath in (self.tableView.indexPathsForVisibleRows ?? []).sorted() {
            guard let row = self.row(at: indexPath) else {
                continue
            }
            anchors.append(Anchor(id: row.id, offset: self.tableView.rectForRow(at: indexPath).minY - self.tableView.contentOffset.y))
        }
        return anchors
    }

    /// Of `anchors` (the rows that were on screen), the first still shown whose next one still follows it, with its
    /// place now; the first still shown if none does; nil if none is.
    private func chooseAnchor(_ anchors: [Anchor]) -> (Anchor, IndexPath)? {
        if anchors.isEmpty {
            return nil
        }
        var places: [MessagesRowId2k17: (indexPath: IndexPath, ordinal: Int)] = [:]
        var ordinal = 0
        for (sectionIndex, section) in self.sections.enumerated() {
            for (rowIndex, row) in section.rows.enumerated() {
                places[row.id] = (IndexPath(row: rowIndex, section: sectionIndex), ordinal)
                ordinal += 1
            }
        }
        var firstShown: (Anchor, IndexPath)?
        for (index, anchor) in anchors.enumerated() {
            guard let place = places[anchor.id] else {
                continue
            }
            if firstShown == nil {
                firstShown = (anchor, place.indexPath)
            }
            if index + 1 == anchors.count {
                return (anchor, place.indexPath)
            }
            if let nextPlace = places[anchors[index + 1].id], nextPlace.ordinal == place.ordinal + 1 {
                return (anchor, place.indexPath)
            }
        }
        return firstShown
    }

    /// A UITableView keeps its offset when its content gets shorter: scrolled far down, the list would stay past its new
    /// end, empty until touched. It is put back at its end then, unless a finger or a fling is moving it.
    private func clampOffset() {
        if self.tableView.isTracking || self.tableView.isDecelerating {
            return
        }
        self.tableView.layoutIfNeeded()
        let minOffsetY = -self.tableView.adjustedContentInset.top
        let maxOffsetY = max(minOffsetY, self.tableView.contentSize.height + self.tableView.adjustedContentInset.bottom - self.tableView.bounds.height)
        if self.tableView.contentOffset.y > maxOffsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: maxOffsetY)
        }
    }

    /// The rows on screen shown again from the sections, in their cells: nothing moves, a swipe left open stays open.
    private func updateVisibleCells() {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard let cell = self.tableView.cellForRow(at: indexPath) as? MessagesRow2k17Cell else {
                continue
            }
            self.configure(cell, at: indexPath)
        }
    }

    private func computeRowsHeight() -> CGFloat {
        var height: CGFloat = 0.0
        for index in 0 ..< self.sections.count {
            height += self.headerHeight(section: index) + CGFloat(self.sections[index].rows.count) * Tokens2k17.Messages.rowHeight
        }
        return height
    }

    /// A section's header's height: none without a title, Friends' header with the space above it after the first.
    private func headerHeight(section: Int) -> CGFloat {
        guard section >= 0, section < self.sections.count, self.sections[section].title != nil else {
            return 0.0
        }
        return Tokens2k17.Friends.sectionHeaderHeight + (section == 0 ? 0.0 : Tokens2k17.Friends.sectionSpacing)
    }

    /// Whether any section has rows.
    private var hasRows: Bool {
        return self.sections.contains(where: { !$0.rows.isEmpty })
    }

    /// The spinners and the empty text for what is known, then more rows asked for if the end is near.
    private func updateStatus() {
        let hasRows = self.hasRows
        if !hasRows && self.isLoading {
            self.loadingIndicator.startAnimating()
        } else {
            self.loadingIndicator.stopAnimating()
        }
        self.emptyLabel.isHidden = hasRows || self.isLoading || self.emptyText == nil

        if hasRows && self.isLoadingMore {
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
        guard self.hasRows, height > 0.0 else {
            return
        }
        let distanceToEnd = self.rowsHeight - (self.tableView.contentOffset.y + height)
        if distanceToEnd < height {
            self.nearEnd?()
        }
    }

    private func row(at indexPath: IndexPath) -> MessagesRow2k17? {
        guard indexPath.section >= 0, indexPath.section < self.sections.count else {
            return nil
        }
        let rows = self.sections[indexPath.section].rows
        guard indexPath.row >= 0, indexPath.row < rows.count else {
            return nil
        }
        return rows[indexPath.row]
    }

    /// Shows the row at `indexPath` in `cell`, with its swipe actions as VoiceOver's actions.
    private func configure(_ cell: MessagesRow2k17Cell, at indexPath: IndexPath) {
        guard let row = self.row(at: indexPath) else {
            return
        }
        // A section's last row has no hairline under it when a header follows: the header has one along its top.
        let isLastInSection = indexPath.row == self.sections[indexPath.section].rows.count - 1
        let headerFollows = indexPath.section + 1 < self.sections.count && self.sections[indexPath.section + 1].title != nil
        cell.update(context: self.context, theme: self.theme, colors: self.colors, strings: self.strings, row: row, hasSeparator: !(isLastInSection && headerFollows), leftInset: self.leftInset, rightInset: self.rightInset)
        cell.accessibilityCustomActions = self.accessibilityActions(for: row)
    }

    /// The row's swipe actions for VoiceOver, which reads the row as one element: read or unread, mute or unmute, delete.
    private func accessibilityActions(for row: MessagesRow2k17) -> [UIAccessibilityCustomAction] {
        guard self.allowsSwipeActions else {
            return []
        }
        var actions: [UIAccessibilityCustomAction] = []
        if let isUnread = row.actions.isUnread {
            actions.append(UIAccessibilityCustomAction(name: isUnread ? self.strings.markRead : self.strings.markUnread, actionHandler: { [weak self] _ in
                self?.readSelected?(row)
                return true
            }))
        }
        if let isMuted = row.actions.isMuted {
            actions.append(UIAccessibilityCustomAction(name: isMuted ? self.strings.unmute : self.strings.mute, actionHandler: { [weak self] _ in
                self?.muteSelected?(row)
                return true
            }))
        }
        if row.actions.delete != nil {
            actions.append(UIAccessibilityCustomAction(name: self.strings.delete, actionHandler: { [weak self] _ in
                self?.deleteSelected?(row)
                return true
            }))
        }
        return actions
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return self.sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard section >= 0, section < self.sections.count else {
            return 0
        }
        return self.sections[section].rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: MessagesRow2k17Cell.reuseIdentifier, for: indexPath)
        if let cell = cell as? MessagesRow2k17Cell {
            self.configure(cell, at: indexPath)
        }
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return self.headerHeight(section: section)
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard section >= 0, section < self.sections.count, let title = self.sections[section].title else {
            return nil
        }
        let headerView: FriendsSectionHeader2k17View
        if let current = self.headerViews[section] {
            headerView = current
        } else {
            headerView = FriendsSectionHeader2k17View()
            self.headerViews[section] = headerView
        }
        headerView.update(title: title, spacing: section == 0 ? 0.0 : Tokens2k17.Friends.sectionSpacing, leftInset: self.leftInset, rightInset: self.rightInset, colors: self.colors.searchBand)
        return headerView
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        // A row changed in place is shown again only in the cells on screen (updateVisibleCells); a cell the table made
        // ahead of its row coming on screen still shows the row as it was then, and is brought up to date here.
        guard let cell = cell as? MessagesRow2k17Cell, let row = self.row(at: indexPath), cell.row != row else {
            return
        }
        self.configure(cell, at: indexPath)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // A row is pressed, never left selected.
        tableView.deselectRow(at: indexPath, animated: false)
        guard let row = self.row(at: indexPath) else {
            return
        }
        self.rowSelected?(row)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        // An empty configuration, not nil: nil would give UIKit's own delete action.
        var actions: [UIContextualAction] = []
        if self.allowsSwipeActions, let row = self.row(at: indexPath) {
            // The first action is the outermost: «Удалить» at the row's right edge, the sound's before it.
            if row.actions.delete != nil {
                let action = UIContextualAction(style: .normal, title: self.strings.delete, handler: { [weak self] _, _, completion in
                    completion(true)
                    // Once the action has closed: the delete sheet comes up over a row at rest.
                    DispatchQueue.main.async {
                        self?.deleteSelected?(row)
                    }
                })
                action.backgroundColor = self.colors.swipeDelete
                actions.append(action)
            }
            if let isMuted = row.actions.isMuted {
                let action = UIContextualAction(style: .normal, title: isMuted ? self.strings.unmute : self.strings.mute, handler: { [weak self] _, _, completion in
                    completion(true)
                    DispatchQueue.main.async {
                        self?.muteSelected?(row)
                    }
                })
                action.backgroundColor = self.colors.swipeMute
                actions.append(action)
            }
        }
        let configuration = UISwipeActionsConfiguration(actions: actions)
        // A full swipe does not delete: deleting asks first, in a sheet.
        configuration.performsFirstActionWithFullSwipe = false
        return configuration
    }

    func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        var actions: [UIContextualAction] = []
        if self.allowsSwipeActions, let row = self.row(at: indexPath), let isUnread = row.actions.isUnread {
            let action = UIContextualAction(style: .normal, title: isUnread ? self.strings.markRead : self.strings.markUnread, handler: { [weak self] _, _, completion in
                completion(true)
                DispatchQueue.main.async {
                    self?.readSelected?(row)
                }
            })
            action.backgroundColor = self.colors.swipeRead
            actions.append(action)
        }
        let configuration = UISwipeActionsConfiguration(actions: actions)
        configuration.performsFirstActionWithFullSwipe = true
        return configuration
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.checkNearEnd()
    }
}

/// Whether `lhs` and `rhs` show the same rows in the same places: the same sections, titled alike, with the same rows' ids
/// in the same order. What the rows show may differ.
private func messagesList2k17SameRows(_ lhs: [MessagesListSection2k17], _ rhs: [MessagesListSection2k17]) -> Bool {
    if lhs.count != rhs.count {
        return false
    }
    for (lhsSection, rhsSection) in zip(lhs, rhs) {
        if lhsSection.title != rhsSection.title || lhsSection.rows.count != rhsSection.rows.count {
            return false
        }
        for (lhsRow, rhsRow) in zip(lhsSection.rows, rhsSection.rows) where lhsRow.id != rhsRow.id {
            return false
        }
    }
    return true
}
