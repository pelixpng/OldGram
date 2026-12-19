import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import UIKitRuntimeUtils

// OldGram: the list of the 2к17 Friends screen (FriendsScreen2k17): its sections (the important contacts, then a section
// per letter) in a plain UITableView, which makes views only for the rows on screen and reuses them as the list scrolls,
// so that thousands of contacts stay cheap (every row is Tokens2k17.Friends.rowHeight tall: the table needs no row's
// height to place the others). The headers float as UIKit's did; the section index right of the rows is UIKit's, the
// magnifier on its top scrolling to the top, then the letters of the sections shown. A row's tap opens the contact's page,
// its long press the menu that adds it to the important contacts or takes it off, and its swipe to the left the same
// action. The list is shown again only when its rows change, not when only who is online changes while every contact is
// listed. A grey text in the middle of the list says why it is empty.
/// The list's table: its section index (the letters on the right) stays on top. The section headers are opaque (a
/// floating header hides the rows under it) and span the row's width, and the table adds them as they scroll in, so
/// without this a header sometimes covered the letters beside it.
private final class FriendsTable2k17View: UITableView {
    override func layoutSubviews() {
        super.layoutSubviews()

        // UIKit's index view (UITableViewIndex) has no public type: found by its class name; nothing is moved if that
        // ever changes.
        for view in self.subviews where NSStringFromClass(type(of: view)).hasSuffix("TableViewIndex") {
            if self.subviews.last !== view {
                self.bringSubviewToFront(view)
            }
        }
    }
}

final class FriendsList2k17View: UIView, UITableViewDataSource, UITableViewDelegate, UIGestureRecognizerDelegate {
    private let context: AccountContext
    private let tableView: UITableView
    private let emptyLabel: UILabel

    private var theme: PresentationTheme
    private var colors: Tokens2k17.Friends.Colors
    private var strings: FriendsScreen2k17Strings
    private var sections: [FriendsSection2k17] = []
    private var importantIds = Set<Int64>()
    private var onlineIds = Set<EnginePeer.Id>()
    /// The headers made, by section; each section's is made once per list shown and reused as it scrolls on and off.
    private var headerViews: [Int: FriendsSectionHeader2k17View] = [:]
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    /// What the keyboard covers of the list's bottom.
    private var bottomInset: CGFloat = 0.0
    /// Whether a row's swipe action is open: a drag to the right then closes it rather than going back.
    private var isSwipeOpen = false

    /// A tap on a row.
    var rowSelected: ((FriendsContact2k17) -> Void)?
    /// A long press on a row.
    var rowLongPressed: ((FriendsContact2k17) -> Void)?
    /// A row's swipe action or VoiceOver action: the contact added to the important ones or taken off.
    var importantToggled: ((FriendsContact2k17) -> Void)?

    init(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Friends.Colors, strings: FriendsScreen2k17Strings) {
        self.context = context
        self.theme = theme
        self.colors = colors
        self.strings = strings

        self.tableView = FriendsTable2k17View(frame: CGRect(), style: .plain)
        // The rows draw their own hairlines, insets and pressed grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row is as tall: the table places them all without asking.
        self.tableView.rowHeight = Tokens2k17.Friends.rowHeight
        self.tableView.estimatedRowHeight = 0.0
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
        // The index's background is the rows', and stays so while it is touched.
        self.tableView.sectionIndexBackgroundColor = UIColor.clear
        self.tableView.sectionIndexTrackingBackgroundColor = UIColor.clear
        self.tableView.register(FriendsRow2k17Cell.self, forCellReuseIdentifier: FriendsRow2k17Cell.reuseIdentifier)

        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Friends.emptyFont
        self.emptyLabel.textAlignment = .center
        self.emptyLabel.numberOfLines = 0
        self.emptyLabel.isUserInteractionEnabled = false
        self.emptyLabel.isHidden = true

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self

        // The navigation's swipe back waits while a row's swipe action is open: the drag to the right closes it.
        self.tableView.disablesInteractiveTransitionGestureRecognizerNow = { [weak self] in
            return self?.isSwipeOpen ?? false
        }

        let longPressRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.longPressGesture(_:)))
        longPressRecognizer.delegate = self
        self.tableView.addGestureRecognizer(longPressRecognizer)

        self.addSubview(self.tableView)
        self.addSubview(self.emptyLabel)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The theme, colours and texts: every row and header is shown again.
    func update(theme: PresentationTheme, colors: Tokens2k17.Friends.Colors, strings: FriendsScreen2k17Strings) {
        self.theme = theme
        self.colors = colors
        self.strings = strings
        self.updateColors()
        self.reload()
    }

    /// The sections to show, which of the contacts are important and which are online. The list is shown again if its
    /// rows changed or `forceReload` (a contact's name or the important ones may have); otherwise only what VoiceOver
    /// says for the rows on screen follows who is online.
    func update(sections: [FriendsSection2k17], importantIds: Set<Int64>, onlineIds: Set<EnginePeer.Id>, forceReload: Bool) {
        let rowsChanged = !friendsList2k17SameRows(self.sections, sections)
        self.sections = sections
        self.importantIds = importantIds
        self.onlineIds = onlineIds
        if rowsChanged || forceReload {
            self.reload()
        } else {
            for visibleCell in self.tableView.visibleCells {
                guard let cell = visibleCell as? FriendsRow2k17Cell, let indexPath = self.tableView.indexPath(for: cell), let contact = self.contact(at: indexPath) else {
                    continue
                }
                cell.update(isOnline: onlineIds.contains(contact.peer.id), strings: self.strings)
            }
        }
    }

    /// The grey text in the middle of the list; nil for none.
    func update(emptyText: String?) {
        if self.emptyLabel.text != emptyText {
            self.emptyLabel.text = emptyText
            self.setNeedsLayout()
        }
        self.emptyLabel.isHidden = emptyText == nil
    }

    /// Lays the list out in `size`, the rows' content keeping `leftInset` and `rightInset` from the sides, and the end of
    /// the list scrolling clear of `bottomInset` (the keyboard).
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
    }

    /// Scrolls to the top: animated for a tap on the status bar, at once as the list's rows change.
    func scrollToTop(animated: Bool) {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: animated)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The empty text in the middle of the list's visible part, above the keyboard.
        let size = self.bounds.size
        let visibleHeight = max(0.0, size.height - self.bottomInset)
        let textInset = Tokens2k17.Friends.emptyTextInset
        let textWidth = max(0.0, size.width - self.leftInset - self.rightInset - textInset * 2.0)
        let textHeight = ceil(self.emptyLabel.sizeThatFits(CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)).height)
        self.emptyLabel.frame = CGRect(x: self.leftInset + textInset, y: floorToScreenPixels((visibleHeight - textHeight) / 2.0), width: textWidth, height: textHeight)
    }

    private func updateColors() {
        // The list's own colour, its rows': a drag that starts below the last row scrolls the list too, since a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.theme.overallDarkAppearance ? .white : .black
        self.tableView.sectionIndexColor = self.colors.accent
        self.emptyLabel.textColor = self.colors.emptyText
    }

    /// Shows the sections again, every row and header; the list stays where it was unless it is now shorter than that.
    private func reload() {
        self.isSwipeOpen = false
        self.headerViews.removeAll()
        self.tableView.reloadData()

        // A UITableView keeps its offset when its content gets shorter: scrolled far down, the list would stay past its new
        // end, empty until touched. It is put back at its end then, unless a finger or a fling is moving it.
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

    private func contact(at indexPath: IndexPath) -> FriendsContact2k17? {
        guard indexPath.section >= 0, indexPath.section < self.sections.count else {
            return nil
        }
        let contacts = self.sections[indexPath.section].contacts
        guard indexPath.row >= 0, indexPath.row < contacts.count else {
            return nil
        }
        return contacts[indexPath.row]
    }

    /// The header's title: "Важные", or the letter.
    private func title(of section: FriendsSection2k17) -> String {
        switch section.kind {
        case .important:
            return self.strings.important
        case let .letter(letter):
            return letter.title
        }
    }

    /// Whether the list shows the important contacts' section (always the first one).
    private var hasImportantSection: Bool {
        if let first = self.sections.first, case .important = first.kind {
            return true
        }
        return false
    }

    /// The action that adds `contact` to the important ones or takes it off, by its title.
    private func importantActionTitle(_ contact: FriendsContact2k17) -> String {
        return self.importantIds.contains(contact.idValue) ? self.strings.removeFromImportant : self.strings.addToImportant
    }

    @objc private func longPressGesture(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else {
            return
        }
        let point = recognizer.location(in: self.tableView)
        guard let indexPath = self.tableView.indexPathForRow(at: point), let contact = self.contact(at: indexPath) else {
            return
        }
        self.rowLongPressed?(contact)
    }

    // MARK: UIGestureRecognizerDelegate

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // A row's touch only: not the section index's, nor a header's.
        var view = touch.view
        while let current = view, current !== self.tableView {
            if current is FriendsRow2k17Cell {
                return true
            }
            view = current.superview
        }
        return false
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return self.sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard section >= 0, section < self.sections.count else {
            return 0
        }
        return self.sections[section].contacts.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: FriendsRow2k17Cell.reuseIdentifier, for: indexPath)
        if let cell = cell as? FriendsRow2k17Cell, let contact = self.contact(at: indexPath) {
            let importantAction = UIAccessibilityCustomAction(name: self.importantActionTitle(contact), actionHandler: { [weak self] _ in
                self?.importantToggled?(contact)
                return true
            })
            // A section's last row has no hairline under it: the next header has one along its top.
            let hasSeparator = indexPath.row != self.sections[indexPath.section].contacts.count - 1
            cell.update(context: self.context, theme: self.theme, colors: self.colors, strings: self.strings, contact: contact, isOnline: self.onlineIds.contains(contact.peer.id), hasSeparator: hasSeparator, leftInset: self.leftInset, rightInset: self.rightInset, importantAction: importantAction)
        }
        return cell
    }

    func sectionIndexTitles(for tableView: UITableView) -> [String]? {
        // The magnifier, then the letters of the sections shown; no index while the list is empty.
        var titles: [String] = []
        for section in self.sections {
            if case let .letter(letter) = section.kind {
                titles.append(letter.title)
            }
        }
        if titles.isEmpty {
            return nil
        }
        return [UITableView.indexSearch] + titles
    }

    func tableView(_ tableView: UITableView, sectionForSectionIndexTitle title: String, at index: Int) -> Int {
        if index == 0 {
            // The magnifier: the top of the list, where the search field is just above (the first section's top).
            self.scrollToTop(animated: false)
            return 0
        }
        let section = index - 1 + (self.hasImportantSection ? 1 : 0)
        return min(max(0, section), max(0, self.sections.count - 1))
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return Tokens2k17.Friends.sectionHeaderHeight + (section == 0 ? 0.0 : Tokens2k17.Friends.sectionSpacing)
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard section >= 0, section < self.sections.count else {
            return nil
        }
        let headerView: FriendsSectionHeader2k17View
        if let current = self.headerViews[section] {
            headerView = current
        } else {
            headerView = FriendsSectionHeader2k17View()
            self.headerViews[section] = headerView
        }
        headerView.update(title: self.title(of: self.sections[section]), spacing: section == 0 ? 0.0 : Tokens2k17.Friends.sectionSpacing, leftInset: self.leftInset, rightInset: self.rightInset, colors: self.colors)
        return headerView
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // A row is pressed, never left selected.
        tableView.deselectRow(at: indexPath, animated: false)
        guard let contact = self.contact(at: indexPath) else {
            return
        }
        self.rowSelected?(contact)
    }

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard let contact = self.contact(at: indexPath) else {
            return nil
        }
        let action = UIContextualAction(style: .normal, title: self.importantActionTitle(contact), handler: { [weak self] _, _, completion in
            completion(true)
            // Once the action has closed: the list is shown again for the change.
            DispatchQueue.main.async {
                self?.importantToggled?(contact)
            }
        })
        action.backgroundColor = self.colors.swipeAction
        let configuration = UISwipeActionsConfiguration(actions: [action])
        configuration.performsFirstActionWithFullSwipe = true
        return configuration
    }

    func tableView(_ tableView: UITableView, willBeginEditingRowAt indexPath: IndexPath) {
        self.isSwipeOpen = true
    }

    func tableView(_ tableView: UITableView, didEndEditingRowAt indexPath: IndexPath?) {
        self.isSwipeOpen = false
    }
}

/// Whether `lhs` and `rhs` show the same rows: the same sections with the same contacts in the same order.
private func friendsList2k17SameRows(_ lhs: [FriendsSection2k17], _ rhs: [FriendsSection2k17]) -> Bool {
    if lhs.count != rhs.count {
        return false
    }
    for (lhsSection, rhsSection) in zip(lhs, rhs) {
        if lhsSection.kind != rhsSection.kind || lhsSection.contacts.count != rhsSection.contacts.count {
            return false
        }
        for (lhsContact, rhsContact) in zip(lhsSection.contacts, rhsSection.contacts) {
            if lhsContact.peer.id != rhsContact.peer.id {
                return false
            }
        }
    }
    return true
}
