import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the 2к17 News tab's feed (NewsScreen2k17), as the reference app's news of 2018 («По времени публикации»):
// under the bar a table on the reference's grey, its first row the stories block (NewsStoriesView2k17 in its white
// block, as the tab had it), then a card per channel post (NewsPostCard2k17View), 9 pt apart, then the reference's end
// of the feed: «N последних новостей», or a spinner while the next page is read. Pulling the table down refreshes the
// feed (UIKit's refresh control, untinted, as the reference left it); while posts newer than the feed's top wait, the
// reference's «Свежие новости» pill comes down from under the bar.
//
// The same list is a channel's wall (ChannelScreen2k17, kind `.wall`): its first row is the page's header block
// (ChannelHeader2k17View), whose height follows the page's data, the cards are the channel's posts, and its end reads as
// the reference's wall's («N записей», «Нет записей», or the page's notice in their place); the wall has no pill (the
// reference's community page had none), the page refreshes itself instead.
//
// Every row's height is known before the row shows (the card's static `height`), so the table's offsets are exact; a
// post that did not change keeps its height, and when rows above the screen change (a link preview loaded, a post
// deleted, the header block grown) the rows on screen stay where they are. The list tells which posts are on screen, with
// a margin, for the feed to keep them current, and asks for the next page while its end is less than two screens away.
// What the cards' buttons do is the controller's. The News screen has a feed for the news and one for the archive (its
// title menu): the list shows one at a time (switchFeed), from its top.

/// What a NewsFeedList2k17View lists: its end's words and whether the «Свежие новости» pill shows.
enum NewsFeedListKind2k17: Equatable {
    /// The News tab's feed (as today): «N последних новостей» or why there is none; the pill.
    case news
    /// A channel's wall: «N записей» / «Нет записей» (ProfileScreen2k17Strings.postsCount), no pill.
    case wall
}

final class NewsFeedList2k17View: UIView, UITableViewDataSource, UITableViewDelegate {
    /// A row, by what it shows: the rows are matched by it when the feed changes.
    private enum ItemId: Hashable {
        case header
        case post(EngineMessage.Id)
        case footer
    }

    private enum ItemKind {
        /// The first row: the block the screen keeps (the stories block, a channel page's header block).
        case header
        case post(NewsFeedPost2k17, isExpanded: Bool)
        case footer(NewsFeedFooter2k17)
    }

    private struct Item {
        let id: ItemId
        let kind: ItemKind
        /// The grey above the block.
        let topGap: CGFloat
        let blockHeight: CGFloat

        var height: CGFloat {
            return self.topGap + self.blockHeight
        }
    }

    /// What the rows' heights depend on besides their posts.
    private struct LayoutParams: Equatable {
        let width: CGFloat
        let leftInset: CGFloat
        let rightInset: CGFloat
    }

    private let context: AccountContext
    private let kind: NewsFeedListKind2k17
    private var presentationData: PresentationData
    private var colors: Tokens2k17.Profile.Colors
    private var strings: NewsScreen2k17Strings
    /// The wall's end («N записей», «Нет записей»).
    private var wallStrings: ProfileScreen2k17Strings
    /// The first row's block (the stories block, a channel page's header block), kept by the screen and moved into the
    /// first row's cell.
    private let headerView: UIView
    private var headerHeight: CGFloat
    /// Shown at the end in place of the spinner or the count while non-nil.
    private var footerNotice: String?

    private var state = NewsFeedState2k17()
    /// The feed shown is the archive's: its end says so when the archive has no channel.
    private var isArchive = false
    /// The posts of the feed shown whose whole text is shown («Показать полностью…» was pressed); the screen keeps them
    /// for the other feed while this one is shown.
    private(set) var expandedPostIds = Set<EngineMessage.Id>()
    /// The messages whose photo or video Telegram's media viewer shows, hidden in their cards.
    private var hiddenMediaIds = Set<EngineMessage.Id>()
    private var items: [Item] = []
    /// The rows' heights added up: the content's height, known as soon as the rows are (the table's contentSize follows
    /// only at its next layout).
    private var rowsHeight: CGFloat = 0.0
    private var layoutParams: LayoutParams?
    /// `nearEnd` is to be called on the next turn of the main queue.
    private var isNearEndScheduled = false
    /// Until then the table scrolls to its top by itself: the rows on screen are not held in place meanwhile.
    private var scrollToTopDeadline: Double = 0.0
    /// The messages last reported by `visiblePostsChanged`.
    private var reportedVisibleIds: [EngineMessage.Id] = []
    /// Whether the «Свежие новости» pill is down (or coming down).
    private var isFreshNewsShown = false
    /// The number of new posts the pill showed when it was pressed: it stays up until the number changes.
    private var dismissedNewPostsCount: Int?

    private let tableView: NewsFeedList2k17TableView
    private let feedRefreshControl: UIRefreshControl
    private let freshNewsButton: NewsFeedFreshNewsButton2k17

    /// A card's button, with the post as the feed has it now.
    var postAction: ((NewsPostAction2k17, NewsFeedPost2k17) -> Void)?
    /// The rows end less than two screens below the screen's bottom.
    var nearEnd: (() -> Void)?
    /// The table was pulled down.
    var refreshRequested: (() -> Void)?
    /// «Свежие новости» was pressed.
    var freshNewsPressed: (() -> Void)?
    /// The messages of the posts on screen and of a few rows around them changed (`visiblePostIds`).
    var visiblePostsChanged: (([EngineMessage.Id]) -> Void)?

    /// `headerView` is the first row's block, `headerHeight` its height (update(headerHeight:) when it changes); the
    /// screen keeps it and sets its content, the list its frame.
    init(context: AccountContext, presentationData: PresentationData, kind: NewsFeedListKind2k17, headerView: UIView, headerHeight: CGFloat) {
        self.context = context
        self.kind = kind
        self.presentationData = presentationData
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.wallStrings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.headerView = headerView
        self.headerHeight = headerHeight

        self.tableView = NewsFeedList2k17TableView(frame: CGRect(), style: .plain)
        // The cards and the stories block draw their own hairlines; the gaps between them are the cells' grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The cards keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row's height is known from its post: the table asks for them all, and its offsets are exact.
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        // The cards' own buttons take the taps; a row is never selected.
        self.tableView.allowsSelection = false
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(NewsFeedBlock2k17Cell.self, forCellReuseIdentifier: NewsFeedBlock2k17Cell.reuseIdentifier)
        self.tableView.register(NewsPostCard2k17Cell.self, forCellReuseIdentifier: NewsPostCard2k17Cell.reuseIdentifier)
        self.tableView.register(NewsFeedFooter2k17Cell.self, forCellReuseIdentifier: NewsFeedFooter2k17Cell.reuseIdentifier)

        // The reference's stock refresh control, its tint left unset.
        self.feedRefreshControl = UIRefreshControl()

        self.freshNewsButton = NewsFeedFreshNewsButton2k17()
        self.freshNewsButton.isHidden = true

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.feedRefreshControl.addTarget(self, action: #selector(self.refreshControlValueChanged), for: .valueChanged)
        self.tableView.refreshControl = self.feedRefreshControl
        self.freshNewsButton.pressed = { [weak self] in
            self?.freshNewsButtonPressed()
        }

        self.addSubview(self.tableView)
        // Over the table; it slides up under the screen's bar, which is above the list.
        self.addSubview(self.freshNewsButton)

        self.updateColors()
    }

    /// The News tab's list (NewsScreen2k17): its feed's end and pill, the stories block as the first row.
    convenience init(context: AccountContext, presentationData: PresentationData, storiesBlockView: UIView, storiesBlockHeight: CGFloat) {
        self.init(context: context, presentationData: presentationData, kind: .news, headerView: storiesBlockView, headerHeight: storiesBlockHeight)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.wallStrings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.updateColors()
        // Every card in the new colours and texts, and their heights again (the texts may differ in length).
        self.applyState(reuseHeights: false, reload: true)
    }

    /// The feed's posts and status: the rows follow, the pill shows while new posts wait, and a refresh pulled down ends
    /// with the feed's.
    func update(state: NewsFeedState2k17) {
        if self.state == state {
            return
        }
        self.state = state
        if state.newPostsCount == 0 {
            self.dismissedNewPostsCount = nil
        }
        self.applyState(reuseHeights: true, reload: false)
        if !state.isRefreshing {
            self.endRefreshing()
        }
        self.updateFreshNews(animated: true)
    }

    /// Shows another feed (the title menu's choice): its state and its posts whose whole text was shown, from the list's
    /// top, the pill as that feed has it, the refresh control stopped.
    func switchFeed(state: NewsFeedState2k17, expandedPostIds: Set<EngineMessage.Id>, isArchive: Bool) {
        self.state = state
        self.expandedPostIds = expandedPostIds
        self.isArchive = isArchive
        self.dismissedNewPostsCount = nil
        self.endRefreshing()
        // At the top, no row is held in place: the other feed's rows are not these.
        self.scrollToTopDeadline = 0.0
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: false)
        self.applyState(reuseHeights: false, reload: true)
        self.updateFreshNews(animated: false)
    }

    /// Lays the list out in `size`: the cards' content keeps `leftInset` and `rightInset` from the sides, and the end of
    /// the feed scrolls clear of `bottomInset` (the tab bar).
    func update(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.tableView.frame = CGRect(origin: CGPoint(), size: size)
        // Only the bottom: the refresh control sets the top while it spins.
        var contentInset = self.tableView.contentInset
        if contentInset.bottom != bottomInset {
            contentInset.bottom = bottomInset
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        let params = LayoutParams(width: size.width, leftInset: leftInset, rightInset: rightInset)
        if self.layoutParams != params {
            self.layoutParams = params
            // The cards' heights follow the width: all of them again.
            self.applyState(reuseHeights: false, reload: true)
        } else {
            self.checkNearEnd()
            self.reportVisiblePosts()
        }
        self.freshNewsButton.frame = self.freshNewsFrame(shown: self.isFreshNewsShown)
    }

    /// The first row's height changed (a channel page's header block grew or shrank): the row at the top of the screen
    /// stays where it is, unless the list is at its top.
    func update(headerHeight: CGFloat) {
        if self.headerHeight == headerHeight {
            return
        }
        self.headerHeight = headerHeight
        self.applyState(reuseHeights: true, reload: false)
    }

    /// A text in place of the end's spinner or count while non-nil (a private channel's page: «Это закрытый канал»).
    func update(footerNotice: String?) {
        if self.footerNotice == footerNotice {
            return
        }
        self.footerNotice = footerNotice
        self.applyState(reuseHeights: true, reload: false)
    }

    /// Shows the whole text of the post `id` (its «Показать полностью…»): its row grows in place.
    func expandPost(id: EngineMessage.Id) {
        if self.expandedPostIds.contains(id) {
            return
        }
        self.expandedPostIds.insert(id)
        self.applyState(reuseHeights: true, reload: false)
    }

    /// Hides the media of these messages in the cards (Telegram's media viewer shows them), and shows the others'.
    func update(hiddenMediaIds: Set<EngineMessage.Id>) {
        if self.hiddenMediaIds == hiddenMediaIds {
            return
        }
        self.hiddenMediaIds = hiddenMediaIds
        for cell in self.tableView.visibleCells {
            (cell as? NewsPostCard2k17Cell)?.update(hiddenMediaIds: hiddenMediaIds)
        }
    }

    /// The cards on screen again with the time now: their dates move on («только что», «сегодня в 14:20»).
    func updateDates() {
        self.reconfigureVisibleCells(force: true)
    }

    /// The refresh control stops spinning, if it does.
    func endRefreshing() {
        if self.feedRefreshControl.isRefreshing {
            self.feedRefreshControl.endRefreshing()
        }
    }

    func scrollToTop() {
        let offset = CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top)
        if self.tableView.contentOffset == offset {
            return
        }
        // The rows are not held in place while it scrolls up (the refresh that may follow replaces them).
        self.scrollToTopDeadline = CFAbsoluteTimeGetCurrent() + 0.6
        self.tableView.setContentOffset(offset, animated: true)
    }

    /// Whether the first row (the header block) is on screen: the story viewer and camera open from it and close into it
    /// only then, and a channel's wall takes in its new posts only then.
    var isHeaderVisible: Bool {
        guard let first = self.items.first, case .header = first.kind else {
            return false
        }
        return self.headerView.window != nil && self.tableView.contentOffset.y < first.height
    }

    /// The News tab's name for isHeaderVisible: whether the stories block's row is on screen.
    var isStoriesRowVisible: Bool {
        return self.isHeaderVisible
    }

    /// The node showing a message's photo or video in a card on screen, for Telegram's media viewer to fly from and back
    /// to; nil when the post's row is not on screen.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        for cell in self.tableView.visibleCells {
            guard let cell = cell as? NewsPostCard2k17Cell, let post = cell.post, post.messages.contains(where: { $0.id == messageId }) else {
                continue
            }
            return cell.cardView?.mediaTransition(messageId: messageId)
        }
        return nil
    }

    /// The heart of the post `id`'s card in `view`'s coordinates, for the reaction picker to come out of; nil when the
    /// post's row is not on screen or its card has no heart.
    func likeButtonFrame(postId: EngineMessage.Id, in view: UIView) -> CGRect? {
        for cell in self.tableView.visibleCells {
            guard let cell = cell as? NewsPostCard2k17Cell, let post = cell.post, post.id == postId else {
                continue
            }
            return cell.cardView?.likeButtonFrame(in: view)
        }
        return nil
    }

    /// The messages of the posts whose rows are on screen, and of `NewsFeedList2k17Metrics.visibleRowsMargin` rows above
    /// and below them (the post ids among them, an album's every message). Measured with the rows' own heights, which
    /// are right even before the table's next layout.
    func visiblePostIds() -> [EngineMessage.Id] {
        let top = self.tableView.contentOffset.y
        let bottom = top + self.tableView.bounds.height
        var firstIndex: Int?
        var lastIndex: Int?
        var y: CGFloat = 0.0
        for (index, item) in self.items.enumerated() {
            if y >= bottom {
                break
            }
            let maxY = y + item.height
            if maxY > top {
                if firstIndex == nil {
                    firstIndex = index
                }
                lastIndex = index
            }
            y = maxY
        }
        guard let firstIndex, let lastIndex else {
            return []
        }
        let margin = NewsFeedList2k17Metrics.visibleRowsMargin
        let lower = max(0, firstIndex - margin)
        let upper = min(self.items.count - 1, lastIndex + margin)
        var ids: [EngineMessage.Id] = []
        for index in lower ... upper {
            if case let .post(post, _) = self.items[index].kind {
                for message in post.messages {
                    ids.append(message.id)
                }
            }
        }
        return ids
    }

    // MARK: Colours

    private func updateColors() {
        // The table's own background, the feed's grey: a drag that starts below the last row scrolls it too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
        self.freshNewsButton.update(title: self.strings.freshNews, colors: newsFeedList2k17FreshNewsColors(theme: self.presentationData.theme))
        if self.layoutParams != nil {
            self.freshNewsButton.frame = self.freshNewsFrame(shown: self.isFreshNewsShown)
        }
    }

    // MARK: The rows

    /// Shows the feed's state as rows. `reuseHeights`: a post that did not change keeps its height (false when the width
    /// or the presentation data changed); `reload`: every row is shown again.
    private func applyState(reuseHeights: Bool, reload: Bool) {
        guard let params = self.layoutParams else {
            return
        }

        var previousPosts: [EngineMessage.Id: (post: NewsFeedPost2k17, isExpanded: Bool, height: CGFloat)] = [:]
        if reuseHeights {
            for item in self.items {
                if case let .post(post, isExpanded) = item.kind {
                    previousPosts[post.id] = (post, isExpanded, item.blockHeight)
                }
            }
        }

        var items: [Item] = []
        items.append(Item(id: .header, kind: .header, topGap: 0.0, blockHeight: self.headerHeight))
        for post in self.state.posts {
            let isExpanded = self.expandedPostIds.contains(post.id)
            let height: CGFloat
            if let previous = previousPosts[post.id], previous.isExpanded == isExpanded, previous.post == post {
                height = previous.height
            } else {
                height = NewsPostCard2k17View.height(post: post, isExpanded: isExpanded, width: params.width, leftInset: params.leftInset, rightInset: params.rightInset, presentationData: self.presentationData)
            }
            items.append(Item(id: .post(post.id), kind: .post(post, isExpanded: isExpanded), topGap: NewsFeedList2k17Metrics.cardGap, blockHeight: height))
        }
        items.append(Item(id: .footer, kind: .footer(self.makeFooter()), topGap: 0.0, blockHeight: NewsFeedList2k17Metrics.footerHeight))

        self.apply(items: items, reload: reload)
    }

    /// The end of the feed: the screen's notice if it has one; else a spinner while posts are being read or more may come,
    /// then «N последних новостей» (or «Новостей пока нет» for a feed known to be empty, «В архиве нет каналов» for an
    /// archive without channels), on a wall the reference's «N записей» (or «Нет записей»).
    private func makeFooter() -> NewsFeedFooter2k17 {
        if let footerNotice = self.footerNotice {
            return NewsFeedFooter2k17(text: footerNotice, isLoading: false)
        }
        let state = self.state
        if !state.hasLoaded || state.isLoadingMore || state.canLoadMore {
            return NewsFeedFooter2k17(text: nil, isLoading: true)
        }
        switch self.kind {
        case .news:
            if state.posts.isEmpty {
                return NewsFeedFooter2k17(text: (self.isArchive && state.hasNoChannels) ? self.strings.noArchivedChannels : self.strings.emptyFeed, isLoading: false)
            }
            return NewsFeedFooter2k17(text: self.strings.latestPosts(state.posts.count), isLoading: false)
        case .wall:
            return NewsFeedFooter2k17(text: self.wallStrings.postsCount(state.posts.count), isLoading: false)
        }
    }

    /// Puts `newItems` in the table: the rows still shown keep their cells (updated in place, their heights again if any
    /// changed), the others are inserted and deleted without animation; everything is reloaded when the rows were
    /// reordered, when `reload`, or while the table is off screen. The row at the top of the screen stays in its place.
    private func apply(items newItems: [Item], reload: Bool) {
        let anchor = self.currentAnchor()
        let oldItems = self.items
        self.items = newItems
        self.rowsHeight = newItems.reduce(0.0, { $0 + $1.height })

        let oldIds = oldItems.map { $0.id }
        let newIds = newItems.map { $0.id }
        var rowsMoved = true
        // A table that is not in a window may not have read its rows yet: a batch would then find the new count where it
        // expects the old one. For the same reason a reload on screen is laid out at once, so that a batch right after
        // it (another update in the same turn) starts from these rows.
        if reload || oldItems.isEmpty || self.tableView.window == nil {
            self.tableView.reloadData()
            if self.tableView.window != nil {
                self.tableView.layoutIfNeeded()
            }
        } else if oldIds == newIds {
            var heightsChanged = false
            for (oldItem, newItem) in zip(oldItems, newItems) where oldItem.height != newItem.height {
                heightsChanged = true
                break
            }
            if heightsChanged {
                // An empty batch: the table asks for the heights again and moves the rows to them.
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates(nil, completion: nil)
                }
            } else {
                rowsMoved = false
            }
            self.reconfigureVisibleCells(force: false)
        } else if let changes = NewsFeedList2k17View.rowChanges(from: oldIds, to: newIds) {
            UIView.performWithoutAnimation {
                self.tableView.performBatchUpdates({
                    self.tableView.deleteRows(at: changes.deleted, with: .none)
                    self.tableView.insertRows(at: changes.inserted, with: .none)
                }, completion: nil)
            }
            self.reconfigureVisibleCells(force: false)
        } else {
            self.tableView.reloadData()
            self.tableView.layoutIfNeeded()
        }

        if rowsMoved, let anchor {
            self.restore(anchor: anchor)
        }
        self.clampContentOffset()
        self.checkNearEnd()
        self.reportVisiblePosts()
    }

    /// The rows deleted from `oldIds` and inserted into `newIds`, if the rows in both keep their order; nil otherwise.
    private static func rowChanges(from oldIds: [ItemId], to newIds: [ItemId]) -> (deleted: [IndexPath], inserted: [IndexPath])? {
        let oldSet = Set(oldIds)
        let newSet = Set(newIds)
        if oldSet.count != oldIds.count || newSet.count != newIds.count {
            return nil
        }
        let keptOld = oldIds.filter { newSet.contains($0) }
        let keptNew = newIds.filter { oldSet.contains($0) }
        if keptOld != keptNew {
            return nil
        }
        var deleted: [IndexPath] = []
        for (index, id) in oldIds.enumerated() where !newSet.contains(id) {
            deleted.append(IndexPath(row: index, section: 0))
        }
        var inserted: [IndexPath] = []
        for (index, id) in newIds.enumerated() where !oldSet.contains(id) {
            inserted.append(IndexPath(row: index, section: 0))
        }
        return (deleted, inserted)
    }

    /// The row at the top of the screen and how far below the screen's top its top is, unless the table is at its top
    /// (new rows there show) or scrolling to it.
    private func currentAnchor() -> (id: ItemId, offset: CGFloat)? {
        if CFAbsoluteTimeGetCurrent() < self.scrollToTopDeadline {
            return nil
        }
        let offsetY = self.tableView.contentOffset.y
        if offsetY <= -self.tableView.adjustedContentInset.top {
            return nil
        }
        var y: CGFloat = 0.0
        for item in self.items {
            if y + item.height > offsetY {
                return (item.id, y - offsetY)
            }
            y += item.height
        }
        return nil
    }

    /// Scrolls the table so that the anchor's row is as far below the screen's top as it was, from the rows' own heights.
    private func restore(anchor: (id: ItemId, offset: CGFloat)) {
        var rowMinY: CGFloat = 0.0
        var found = false
        for item in self.items {
            if item.id == anchor.id {
                found = true
                break
            }
            rowMinY += item.height
        }
        if !found {
            return
        }
        let insets = self.tableView.adjustedContentInset
        let minOffsetY = -insets.top
        let maxOffsetY = max(minOffsetY, self.rowsHeight + insets.bottom - self.tableView.bounds.height)
        let offsetY = min(maxOffsetY, max(minOffsetY, rowMinY - anchor.offset))
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: offsetY)
        }
    }

    private func reconfigureVisibleCells(force: Bool) {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard indexPath.row < self.items.count, let cell = self.tableView.cellForRow(at: indexPath) else {
                continue
            }
            self.configure(cell: cell, item: self.items[indexPath.row], force: force)
        }
    }

    /// A table keeps its offset when its content gets shorter (posts deleted at the end): it is put back at its end then,
    /// unless a finger or a fling is moving it.
    private func clampContentOffset() {
        if self.tableView.isTracking || self.tableView.isDecelerating {
            return
        }
        let insets = self.tableView.adjustedContentInset
        let maxOffsetY = max(-insets.top, self.rowsHeight + insets.bottom - self.tableView.bounds.height)
        if self.tableView.contentOffset.y > maxOffsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: maxOffsetY)
        }
    }

    /// Asks for the next page when the end of the rows is less than NewsFeedList2k17Metrics.nearEndScreens screens below
    /// the screen's bottom (the reference read its next page as its footer came near). Measured with the rows' own
    /// heights, not the table's contentSize, which follows them only at the table's next layout.
    private func checkNearEnd() {
        let height = self.tableView.bounds.height
        guard !self.items.isEmpty, height > 0.0 else {
            return
        }
        let distanceToEnd = self.rowsHeight - (self.tableView.contentOffset.y + height)
        if distanceToEnd < height * NewsFeedList2k17Metrics.nearEndScreens && !self.isNearEndScheduled {
            // On the next turn of the main queue: the table may be in the middle of its updates (a batch scrolls it),
            // and the posts asked for may come back at once, with new rows.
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

    /// Tells `visiblePostsChanged` when the posts on screen (with the margin) changed.
    private func reportVisiblePosts() {
        let ids = self.visiblePostIds()
        if ids != self.reportedVisibleIds {
            self.reportedVisibleIds = ids
            self.visiblePostsChanged?(ids)
        }
    }

    private func configure(cell: UITableViewCell, item: Item, force: Bool) {
        guard let params = self.layoutParams else {
            return
        }
        let background = self.colors.background
        let blockFrame = CGRect(x: 0.0, y: item.topGap, width: params.width, height: item.blockHeight)
        switch item.kind {
        case .header:
            if let cell = cell as? NewsFeedBlock2k17Cell {
                self.headerView.frame = blockFrame
                cell.host(self.headerView, topGap: item.topGap, background: background)
            }
        case let .post(post, isExpanded):
            if let cell = cell as? NewsPostCard2k17Cell {
                let postId = post.id
                cell.actionPressed = { [weak self] action in
                    self?.cardActionPressed(action, postId: postId)
                }
                cell.update(context: self.context, post: post, isExpanded: isExpanded, presentationData: self.presentationData, background: background, blockFrame: blockFrame, leftInset: params.leftInset, rightInset: params.rightInset, hiddenMediaIds: self.hiddenMediaIds, force: force)
            }
        case let .footer(footer):
            if let cell = cell as? NewsFeedFooter2k17Cell {
                cell.update(footer: footer, colors: self.colors, frame: CGRect(x: 0.0, y: 0.0, width: params.width, height: item.height))
            }
        }
    }

    /// A card's button: with the post as the feed has it now (the cell's may be older).
    private func cardActionPressed(_ action: NewsPostAction2k17, postId: EngineMessage.Id) {
        guard let post = self.state.posts.first(where: { $0.id == postId }) else {
            return
        }
        self.postAction?(action, post)
    }

    // MARK: Refresh and «Свежие новости»

    @objc private func refreshControlValueChanged() {
        self.refreshRequested?()
    }

    private func freshNewsButtonPressed() {
        self.dismissedNewPostsCount = self.state.newPostsCount
        self.updateFreshNews(animated: true)
        self.freshNewsPressed?()
    }

    /// The pill comes down while new posts wait (and not while the feed is rebuilt), and goes up under the bar otherwise,
    /// as the reference's `setButtonHidden:animated:`. A wall has none.
    private func updateFreshNews(animated: Bool) {
        let state = self.state
        let shows = self.kind == .news && state.newPostsCount > 0 && !state.isRefreshing && state.newPostsCount != self.dismissedNewPostsCount
        if shows == self.isFreshNewsShown {
            return
        }
        self.isFreshNewsShown = shows
        guard self.layoutParams != nil else {
            self.freshNewsButton.isHidden = !shows
            return
        }
        if shows && self.freshNewsButton.isHidden {
            self.freshNewsButton.frame = self.freshNewsFrame(shown: false)
            self.freshNewsButton.isHidden = false
        }
        let frame = self.freshNewsFrame(shown: shows)
        if !animated {
            self.freshNewsButton.frame = frame
            self.freshNewsButton.isHidden = !shows
            return
        }
        UIView.animate(withDuration: NewsFeedList2k17Metrics.freshNewsAnimationDuration, delay: 0.0, options: [.beginFromCurrentState, .curveEaseInOut, .allowUserInteraction], animations: {
            self.freshNewsButton.frame = frame
        }, completion: { [weak self] _ in
            guard let self, !self.isFreshNewsShown else {
                return
            }
            self.freshNewsButton.isHidden = true
        })
    }

    /// The pill's frame: centred between the safe insets, as wide as its title needs; down, its top
    /// NewsFeedList2k17Metrics.freshNewsTop under the bar; up, just under the bar's bottom edge, behind the bar.
    private func freshNewsFrame(shown: Bool) -> CGRect {
        let width = self.bounds.width
        let leftInset = self.layoutParams?.leftInset ?? 0.0
        let rightInset = self.layoutParams?.rightInset ?? 0.0
        let height = NewsFeedList2k17Metrics.freshNewsHeight
        let buttonWidth = NewsFeedList2k17Metrics.freshNewsTitleLeft + self.freshNewsButton.titleWidth() + NewsFeedList2k17Metrics.freshNewsTitleRight
        let x = floorToScreenPixels(leftInset + (width - leftInset - rightInset - buttonWidth) / 2.0)
        let y = shown ? NewsFeedList2k17Metrics.freshNewsTop : -height
        return CGRect(x: x, y: y, width: buttonWidth, height: height)
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard indexPath.row < self.items.count else {
            return tableView.dequeueReusableCell(withIdentifier: NewsFeedFooter2k17Cell.reuseIdentifier, for: indexPath)
        }
        let item = self.items[indexPath.row]
        let reuseIdentifier: String
        switch item.kind {
        case .header:
            reuseIdentifier = NewsFeedBlock2k17Cell.reuseIdentifier
        case .post:
            reuseIdentifier = NewsPostCard2k17Cell.reuseIdentifier
        case .footer:
            reuseIdentifier = NewsFeedFooter2k17Cell.reuseIdentifier
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseIdentifier, for: indexPath)
        self.configure(cell: cell, item: item, force: false)
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard indexPath.row < self.items.count else {
            return 0.0
        }
        return self.items[indexPath.row].height
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.checkNearEnd()
        self.reportVisiblePosts()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        self.scrollToTopDeadline = 0.0
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        self.scrollToTopDeadline = 0.0
    }
}

/// The list's own measures, the reference app's news feed on a 375 pt iPhone SE (the scratchpad's reference notes on
/// the feed, §1 and §8: view trees of the feed and its LoadingFooterView and FreshNewsButton).
private enum NewsFeedList2k17Metrics {
    /// The grey between the stories block and the first card and between two cards: the reference's cells at 179, 554,
    /// 989…, 9 pt apart, as on the wall.
    static let cardGap: CGFloat = Tokens2k17.Profile.blockGap
    /// The end of the feed (LoadingFooterView, 375 x 64, the table's footer in the reference): «N последних новостей»
    /// Regular 14 (Tokens2k17.Profile.Wall.endFont) centred in a label (7, 0, 361 x 64), its baseline about 37 under
    /// the last card; while the next page loads, a 20 pt spinner in its middle ((177.5, 22) at 375).
    static let footerHeight: CGFloat = 64.0
    static let footerTextInset: CGFloat = 7.0
    /// «Свежие новости» (FreshNewsButton): a capsule 32 tall whose top is 8 under the 64 pt bar (y 72–104 on the screen),
    /// centred; the arrow 12 x 13 at (12, 9.5), the title Regular 15 at (32, 7) and 18 tall, 12 before the capsule's right
    /// end (162 wide with «Свежие новости», 118 of title). Up, it slides under the bar.
    static let freshNewsTop: CGFloat = 8.0
    static let freshNewsHeight: CGFloat = 32.0
    static let freshNewsArrowFrame = CGRect(x: 12.0, y: 9.5, width: 12.0, height: 13.0)
    static let freshNewsTitleLeft: CGFloat = 32.0
    static let freshNewsTitleTop: CGFloat = 7.0
    static let freshNewsTitleHeight: CGFloat = 18.0
    static let freshNewsTitleRight: CGFloat = 12.0
    static let freshNewsFont: UIFont = UIFont.systemFont(ofSize: 15.0)
    /// Not measured (the reference animates it): UIKit's usual.
    static let freshNewsAnimationDuration: Double = 0.25
    /// The rows above and below the screen whose posts the feed keeps current too, so that a post is fresh as it scrolls in.
    static let visibleRowsMargin: Int = 2
    /// The next page is read while the rows end less than this many screens below the screen's bottom (posts are tall).
    static let nearEndScreens: CGFloat = 2.0
}

/// The pill's colours.
private struct NewsFeedFreshNews2k17Colors {
    let background: UIColor
    let highlightedBackground: UIColor
    let foreground: UIColor
}

/// By day the reference's (`fresh_news_bar` #5885b8, `fresh_news_bar_pressed` #5078a6, white arrow and title); at night
/// the 2к17 pages' filled button (Tokens2k17.Profile.night), the reference having no night theme.
private func newsFeedList2k17FreshNewsColors(theme: PresentationTheme) -> NewsFeedFreshNews2k17Colors {
    if theme.overallDarkAppearance {
        let night = Tokens2k17.Profile.night
        return NewsFeedFreshNews2k17Colors(background: night.primaryButton, highlightedBackground: night.primaryButtonHighlighted, foreground: night.primaryButtonTitle)
    }
    return NewsFeedFreshNews2k17Colors(background: UIColor(rgb: 0x5885b8), highlightedBackground: UIColor(rgb: 0x5078a6), foreground: UIColor(rgb: 0xffffff))
}

/// The reference's `fresh_news_arrow`, 12 x 13: an arrow pointing up, its head a right-angled chevron with the arrow's
/// top at its corner, its shaft down to the bottom, all 1.7 pt strokes (traced from the asset's 3x mask: the shaft 5 px
/// wide, the head's arms ending 6.3 pt down at the sides).
private func newsFeedList2k17FreshNewsArrow(color: UIColor) -> UIImage {
    let size = NewsFeedList2k17Metrics.freshNewsArrowFrame.size
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(1.7)
        context.setLineCap(.butt)
        context.setLineJoin(.miter)
        // The head: its corner 1.2 below the top, so that the miter's point is the arrow's top.
        context.move(to: CGPoint(x: 0.9, y: 6.3))
        context.addLine(to: CGPoint(x: size.width / 2.0, y: 1.2))
        context.addLine(to: CGPoint(x: size.width - 0.9, y: 6.3))
        context.strokePath()
        // The shaft, from inside the head to the bottom.
        context.move(to: CGPoint(x: size.width / 2.0, y: 2.0))
        context.addLine(to: CGPoint(x: size.width / 2.0, y: size.height))
        context.strokePath()
    }
}

/// What the end of the feed shows: a spinner, or a text.
private struct NewsFeedFooter2k17: Equatable {
    let text: String?
    let isLoading: Bool
}

/// The feed's table. A drag that starts on a button (a card's) scrolls the table too: the button's touch is cancelled,
/// whereas a plain UITableView leaves controls their touches.
private final class NewsFeedList2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// The first row: the header block (the stories block, a channel page's header), which the list keeps and moves into the
/// cell that shows it.
private final class NewsFeedBlock2k17Cell: UITableViewCell {
    static let reuseIdentifier = "NewsFeedBlock2k17Cell"

    /// The block this cell shows, while it is in it (another cell may have taken it since).
    private weak var hostedView: UIView?
    private var topGap: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `view` under `topGap` of `background`; its frame is set already by the list.
    func host(_ view: UIView, topGap: CGFloat, background: UIColor) {
        self.hostedView = view
        self.topGap = topGap
        // The grey of the gap is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        if view.superview !== self.contentView {
            self.contentView.addSubview(view)
        }
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let hostedView = self.hostedView, hostedView.superview === self.contentView else {
            return
        }
        let bounds = self.contentView.bounds
        hostedView.frame = CGRect(x: 0.0, y: self.topGap, width: bounds.width, height: max(0.0, bounds.height - self.topGap))
    }
}

/// A post's row: the grey gap above, the card under it.
private final class NewsPostCard2k17Cell: UITableViewCell {
    static let reuseIdentifier = "NewsPostCard2k17Cell"

    /// Made with the first post the cell shows (it needs the account's context).
    private(set) var cardView: NewsPostCard2k17View?
    /// The post shown; nil once the cell is reused.
    private(set) var post: NewsFeedPost2k17?
    private var topGap: CGFloat = 0.0
    /// What the card was last updated with besides the post: the same again leaves it as it is.
    private var shownIsExpanded = false
    private var shownPresentationData: PresentationData?
    private var shownFrame = CGRect()
    private var shownInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0)

    /// A press on the card; the list sets it with each post the cell shows.
    var actionPressed: ((NewsPostAction2k17) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.cardView?.prepareForReuse()
        self.post = nil
        self.shownPresentationData = nil
    }

    /// Shows `post` in the card at `blockFrame` (under the gap); the card is left as it is when nothing it shows changed,
    /// unless `force` (its date moves on).
    func update(context: AccountContext, post: NewsFeedPost2k17, isExpanded: Bool, presentationData: PresentationData, background: UIColor, blockFrame: CGRect, leftInset: CGFloat, rightInset: CGFloat, hiddenMediaIds: Set<EngineMessage.Id>, force: Bool) {
        let cardView: NewsPostCard2k17View
        if let current = self.cardView {
            cardView = current
        } else {
            cardView = NewsPostCard2k17View(context: context)
            cardView.action = { [weak self] action in
                self?.actionPressed?(action)
            }
            self.contentView.addSubview(cardView)
            self.cardView = cardView
        }

        // The grey of the gap is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        self.topGap = blockFrame.minY

        var isSame = false
        if !force, let shownPost = self.post, shownPost == post, self.shownIsExpanded == isExpanded, self.shownPresentationData === presentationData, self.shownFrame == blockFrame, self.shownInsets.left == leftInset, self.shownInsets.right == rightInset {
            isSame = true
        }
        self.post = post

        // The frame first, then the content.
        cardView.frame = blockFrame
        if !isSame {
            cardView.update(post: post, isExpanded: isExpanded, presentationData: presentationData, leftInset: leftInset, rightInset: rightInset)
            self.shownIsExpanded = isExpanded
            self.shownPresentationData = presentationData
            self.shownFrame = blockFrame
            self.shownInsets = (leftInset, rightInset)
        }
        self.update(hiddenMediaIds: hiddenMediaIds)
    }

    /// Hides the media of the post's messages among `hiddenMediaIds`.
    func update(hiddenMediaIds: Set<EngineMessage.Id>) {
        guard let cardView = self.cardView, let post = self.post else {
            return
        }
        var ids = Set<EngineMessage.Id>()
        for message in post.messages where hiddenMediaIds.contains(message.id) {
            ids.insert(message.id)
        }
        cardView.setHiddenMedia(ids)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let cardView = self.cardView else {
            return
        }
        let bounds = self.contentView.bounds
        cardView.frame = CGRect(x: 0.0, y: self.topGap, width: bounds.width, height: max(0.0, bounds.height - self.topGap))
    }
}

/// The last row: the end of the feed on its grey, «N последних новостей» or a spinner.
private final class NewsFeedFooter2k17Cell: UITableViewCell {
    static let reuseIdentifier = "NewsFeedFooter2k17Cell"

    private let label: UILabel
    private let indicator: UIActivityIndicatorView

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.label = UILabel()
        self.label.font = Tokens2k17.Profile.Wall.endFont
        self.label.textAlignment = .center
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail

        self.indicator = UIActivityIndicatorView(style: .medium)
        self.indicator.hidesWhenStopped = true
        self.indicator.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.label)
        self.contentView.addSubview(self.indicator)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(footer: NewsFeedFooter2k17, colors: Tokens2k17.Profile.Colors, frame: CGRect) {
        // The grey is drawn: a layer that renders nothing gets no real touches.
        self.backgroundColor = colors.background
        self.contentView.backgroundColor = colors.background
        self.label.textColor = colors.endText
        self.label.text = footer.text
        self.label.isHidden = footer.isLoading
        self.indicator.color = colors.endText
        if footer.isLoading {
            self.indicator.startAnimating()
        } else {
            self.indicator.stopAnimating()
        }
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The text centred in the row, the spinner in its middle.
        let bounds = self.contentView.bounds
        let inset = NewsFeedList2k17Metrics.footerTextInset
        self.label.frame = CGRect(x: inset, y: 0.0, width: max(0.0, bounds.width - inset * 2.0), height: bounds.height)
        let indicatorSize = self.indicator.bounds.size
        self.indicator.frame = CGRect(x: floorToScreenPixels((bounds.width - indicatorSize.width) / 2.0), y: floorToScreenPixels((bounds.height - indicatorSize.height) / 2.0), width: indicatorSize.width, height: indicatorSize.height)
    }
}

/// «Свежие новости»: the reference's blue capsule with the white arrow and title, a little darker while pressed.
private final class NewsFeedFreshNewsButton2k17: UIControl {
    private let arrowView: UIImageView
    private let titleLabel: UILabel
    private var colors: NewsFeedFreshNews2k17Colors?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.arrowView = UIImageView()
        self.arrowView.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = NewsFeedList2k17Metrics.freshNewsFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.arrowView)
        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true

        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                self.updateBackground()
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, colors: NewsFeedFreshNews2k17Colors) {
        self.colors = colors
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.foreground
        self.arrowView.image = newsFeedList2k17FreshNewsArrow(color: colors.foreground)
        self.accessibilityLabel = title
        self.updateBackground()
        self.setNeedsLayout()
    }

    /// The title's width, rounded up.
    func titleWidth() -> CGFloat {
        return ceil(self.titleLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
    }

    /// The capsule's fill (drawn, so that all of it takes touches).
    private func updateBackground() {
        guard let colors = self.colors else {
            return
        }
        self.backgroundColor = self.isHighlighted ? colors.highlightedBackground : colors.background
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        self.layer.cornerRadius = bounds.height / 2.0
        self.arrowView.frame = NewsFeedList2k17Metrics.freshNewsArrowFrame
        let titleX = NewsFeedList2k17Metrics.freshNewsTitleLeft
        self.titleLabel.frame = CGRect(x: titleX, y: NewsFeedList2k17Metrics.freshNewsTitleTop, width: max(0.0, bounds.width - titleX - NewsFeedList2k17Metrics.freshNewsTitleRight), height: NewsFeedList2k17Metrics.freshNewsTitleHeight)
    }
}
