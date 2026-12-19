import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData

// OldGram: the list of the 2к17 Groups screen (GroupsScreen2k17) in a plain UITableView, which makes views only for the
// rows on screen and reuses them as the list scrolls (every row is Tokens2k17.Groups.rowHeight tall: the table needs no
// row's height to place the others). It shows the account's communities of the list chosen in the title's menu, filtered
// by the search; while something is searched, a second section with Friends' header style, «Глобальный поиск», lists the
// server's public channels and groups. The list reaches the screen's bottom, its end scrolling clear of the home
// indicator's area and the keyboard. A row's tap opens the community. A grey text in the middle of the list says why
// it is empty. Copied from Friends' list (FriendsList2k17View) without its section index, its letters' sections, its
// long press and its swipe.

/// A section of the list: the account's own communities (no header), or the global search's results (with a header).
struct GroupsSection2k17: Equatable {
    enum Kind: Equatable {
        case account
        case global
    }

    let kind: Kind
    let communities: [GroupsCommunity2k17]
}

final class GroupsList2k17View: UIView, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private let tableView: UITableView
    private let emptyLabel: UILabel

    private var theme: PresentationTheme
    private var colors: Tokens2k17.Groups.Colors
    private var strings: GroupsScreen2k17Strings
    private var sections: [GroupsSection2k17] = []
    /// The headers made, by section; each section's is made once per list shown and reused as it scrolls on and off.
    private var headerViews: [Int: FriendsSectionHeader2k17View] = [:]
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    /// What the home indicator's area or the keyboard covers of the list's bottom.
    private var bottomInset: CGFloat = 0.0

    /// A tap on a row: the community, and whether it is one of the global search's.
    var rowSelected: ((_ community: GroupsCommunity2k17, _ isGlobal: Bool) -> Void)?

    init(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Groups.Colors, strings: GroupsScreen2k17Strings) {
        self.context = context
        self.theme = theme
        self.colors = colors
        self.strings = strings

        self.tableView = UITableView(frame: CGRect(), style: .plain)
        // The rows draw their own hairlines, insets and pressed grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row is as tall: the table places them all without asking.
        self.tableView.rowHeight = Tokens2k17.Groups.rowHeight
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
        // A drag on the list puts the search's keyboard away, as on the Friends screen.
        self.tableView.keyboardDismissMode = .onDrag
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(GroupsRow2k17Cell.self, forCellReuseIdentifier: GroupsRow2k17Cell.reuseIdentifier)

        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Friends.emptyFont
        self.emptyLabel.textAlignment = .center
        self.emptyLabel.numberOfLines = 0
        self.emptyLabel.isUserInteractionEnabled = false
        self.emptyLabel.isHidden = true

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.addSubview(self.emptyLabel)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The theme, colours and texts: every row and header is shown again.
    func update(theme: PresentationTheme, colors: Tokens2k17.Groups.Colors, strings: GroupsScreen2k17Strings) {
        self.theme = theme
        self.colors = colors
        self.strings = strings
        self.updateColors()
        self.reload()
    }

    /// The sections to show. The list is shown again only if they changed (a community's title or photo included).
    func update(sections: [GroupsSection2k17]) {
        if self.sections == sections {
            return
        }
        self.sections = sections
        self.reload()
    }

    /// The grey text in the middle of the list; nil for none.
    func update(emptyText: String?) {
        if self.emptyLabel.text != emptyText {
            self.emptyLabel.text = emptyText
            self.setNeedsLayout()
        }
        self.emptyLabel.isHidden = emptyText == nil
    }

    /// Lays the list out in `size`, the rows' content keeping `leftInset` and `rightInset` from the sides, and the end
    /// of the list scrolling clear of `bottomInset` (the home indicator's area, or the keyboard while it is up).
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

    /// Scrolls to the top: animated for a tap on the status bar, at once as what is listed changes.
    func scrollToTop(animated: Bool) {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: animated)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The empty text in the middle of the list's visible part, above the home indicator's area or the keyboard.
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
        self.emptyLabel.textColor = self.colors.friends.emptyText
    }

    /// Shows the sections again, every row and header; the list stays where it was unless it is now shorter than that.
    private func reload() {
        self.headerViews.removeAll()
        self.tableView.reloadData()

        // A UITableView keeps its offset when its content gets shorter: scrolled far down, the list would stay past its
        // new end, empty until touched. It is put back at its end then, unless a finger or a fling is moving it.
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

    private func community(at indexPath: IndexPath) -> GroupsCommunity2k17? {
        guard indexPath.section >= 0, indexPath.section < self.sections.count else {
            return nil
        }
        let communities = self.sections[indexPath.section].communities
        guard indexPath.row >= 0, indexPath.row < communities.count else {
            return nil
        }
        return communities[indexPath.row]
    }

    /// Whether the section at `section` is the global search's, which has a header.
    private func isGlobal(_ section: Int) -> Bool {
        guard section >= 0, section < self.sections.count else {
            return false
        }
        return self.sections[section].kind == .global
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return self.sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard section >= 0, section < self.sections.count else {
            return 0
        }
        return self.sections[section].communities.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: GroupsRow2k17Cell.reuseIdentifier, for: indexPath)
        if let cell = cell as? GroupsRow2k17Cell, let community = self.community(at: indexPath) {
            // A section's last row has no hairline under it: the global search's header has one along its top, and the
            // list's end needs none.
            let hasSeparator = indexPath.row != self.sections[indexPath.section].communities.count - 1
            let subtitle = self.strings.subtitle(isChannel: community.isChannel, isPublic: community.isPublic, memberCount: community.memberCount)
            cell.update(context: self.context, theme: self.theme, colors: self.colors, community: community, subtitle: subtitle, hasSeparator: hasSeparator, leftInset: self.leftInset, rightInset: self.rightInset)
        }
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        // The account's own communities have no header (a plain table shows none for a zero height); the global
        // search's has Friends' header, with Friends' white above it when the account's section is above it.
        if !self.isGlobal(section) {
            return 0.0
        }
        return Tokens2k17.Friends.sectionHeaderHeight + (section == 0 ? 0.0 : Tokens2k17.Friends.sectionSpacing)
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        if !self.isGlobal(section) {
            return nil
        }
        let headerView: FriendsSectionHeader2k17View
        if let current = self.headerViews[section] {
            headerView = current
        } else {
            headerView = FriendsSectionHeader2k17View()
            self.headerViews[section] = headerView
        }
        headerView.update(title: self.strings.globalSearch, spacing: section == 0 ? 0.0 : Tokens2k17.Friends.sectionSpacing, leftInset: self.leftInset, rightInset: self.rightInset, colors: self.colors.friends)
        return headerView
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // A row is pressed, never left selected.
        tableView.deselectRow(at: indexPath, animated: false)
        guard let community = self.community(at: indexPath) else {
            return
        }
        self.rowSelected?(community, self.isGlobal(indexPath.section))
    }
}
