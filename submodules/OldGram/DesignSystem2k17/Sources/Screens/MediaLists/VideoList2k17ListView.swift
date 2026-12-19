import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the list of the 2к17 «Видео» (VideoList2k17ListView), a row per video (VideoList2k17Cell: the thumbnail with
// the duration, the title, a grey line, the view count), newest first, the list's end spinning while a page is read and
// then saying how many there are («12 видеозаписей», or what a search found). Embeddable: a channel's «Видео»
// (VideoList2k17Screen) puts it under its bar and search band, a chat's «Вложения» (ChatAttachments2k17Screen) under its
// bar. It filters the rows by the search's words it is given, hides the thumbnails of the videos a viewer shows, and
// asks for the next page as its end nears. Metrics and colours are Tokens2k17.MediaLists', the texts
// MediaLists2k17Strings'.

/// The video list: its table of rows and its end, filling its bounds. Main thread only.
final class VideoList2k17ListView: UIView, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: MediaLists2k17Strings
    private var colors: Tokens2k17.MediaLists.Colors

    /// The loader's latest state, and the rows it gives.
    private var state = MediaList2k17State()
    private var allItems: [VideoList2k17Item] = []
    /// The rows shown: those whose titles match the search.
    private var items: [VideoList2k17Item] = []
    /// The search's words; none while nothing (or only spaces) is typed.
    private var queryWords: [String] = []
    private var hiddenMessageIds = Set<EngineMessage.Id>()
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    private var longPressRecognizer: UILongPressGestureRecognizer?

    private let tableView: MediaLists2k17TableView
    private let footerView: PhotoAlbumsFooter2k17View

    /// The grey line under a video's title: the channel's name on a channel's list, the author's in a chat's attachments.
    var subtitle: ((VideoList2k17Item) -> String)?
    var itemSelected: ((VideoList2k17Item) -> Void)?
    /// A long press on a row (the message's sheet); none while nil.
    var itemLongPressed: ((VideoList2k17Item) -> Void)? {
        didSet {
            self.updateLongPress()
        }
    }
    /// The list nears the end of the rows read, and more can be read.
    var loadMore: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData) {
        self.context = context
        self.presentationData = presentationData
        self.strings = MediaLists2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = mediaLists2k17Colors(theme: presentationData.theme)

        self.tableView = MediaLists2k17TableView(frame: CGRect(), style: .plain)
        // The rows draw their own hairlines, insets and pressed grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row is as tall: the table places them all without asking.
        self.tableView.rowHeight = Tokens2k17.MediaLists.Video.rowHeight
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        self.tableView.sectionHeaderHeight = 0.0
        self.tableView.sectionFooterHeight = 0.0
        if #available(iOS 15.0, *) {
            self.tableView.sectionHeaderTopPadding = 0.0
        }
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A drag on the list puts the search's keyboard away, as on the Friends screen.
        self.tableView.keyboardDismissMode = .onDrag
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(VideoList2k17Cell.self, forCellReuseIdentifier: VideoList2k17Cell.reuseIdentifier)

        self.footerView = PhotoAlbumsFooter2k17View(font: Tokens2k17.MediaLists.footerFont)
        self.footerView.frame = CGRect(x: 0.0, y: 0.0, width: 1.0, height: Tokens2k17.MediaLists.footerHeight)

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.tableFooterView = self.footerView
        self.addSubview(self.tableView)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = MediaLists2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = mediaLists2k17Colors(theme: presentationData.theme)
        self.updateColors()
        // The titles of untitled videos and the counts' language.
        self.allItems = videoList2k17Items(messages: self.state.messages, strings: self.strings)
        self.updateItems()
    }

    func update(state: MediaList2k17State) {
        self.state = state
        self.allItems = videoList2k17Items(messages: state.messages, strings: self.strings)
        self.updateItems()
    }

    /// The search's words (friendsScreen2k17SearchWords): the rows whose titles match them, the list back at its top.
    func update(queryWords: [String]) {
        if self.queryWords == queryWords {
            return
        }
        self.queryWords = queryWords
        self.updateItems()
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: false)
    }

    func update(hiddenMessageIds: Set<EngineMessage.Id>) {
        self.hiddenMessageIds = hiddenMessageIds
        for cell in self.tableView.visibleCells {
            if let cell = cell as? VideoList2k17Cell {
                cell.isMediaHidden = cell.messageId.map { hiddenMessageIds.contains($0) } ?? false
            }
        }
    }

    /// The rows read so far (all of them, whatever the search), for their owner to tell an empty list.
    var itemCount: Int {
        return self.allItems.count
    }

    /// The row of `messageId`, if it is on screen.
    func cell(messageId: EngineMessage.Id) -> VideoList2k17Cell? {
        for cell in self.tableView.visibleCells {
            if let cell = cell as? VideoList2k17Cell, cell.messageId == messageId {
                return cell
            }
        }
        return nil
    }

    func scrollToTop() {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: true)
    }

    private func updateColors() {
        // The list's own colour, its rows': a drag that starts below the last row scrolls the list too, since a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.footerView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    /// The rows matching the search, shown again, and the list's end.
    private func updateItems() {
        let oldIds = self.items.map { $0.message.id }
        self.items = self.allItems.filter { videoList2k17Matches($0, queryWords: self.queryWords) }
        mediaLists2k17ApplyRows(tableView: self.tableView, oldIds: oldIds, newIds: self.items.map { $0.message.id }, reconfigureVisible: { [weak self] in
            self?.reconfigureVisibleRows()
        })
        // The new content's size, for loadMoreIfNeeded.
        self.tableView.layoutIfNeeded()
        self.updateFooter()
        self.loadMoreIfNeeded()
    }

    /// The list's end: the spinner while the first rows or the next page are read, then the count (the server's, or the
    /// rows' once all are read), or what the search found.
    private func updateFooter() {
        let model: PhotoAlbumsFooter2k17Model
        if (self.state.isLoading && self.allItems.isEmpty) || self.state.canLoadMore {
            model = .loading
        } else if !self.queryWords.isEmpty {
            model = .text(self.items.isEmpty ? self.strings.nothingFound : self.strings.videosCount(self.items.count))
        } else {
            model = .text(self.strings.videosCount(max(self.state.totalCount ?? 0, self.allItems.count)))
        }
        self.footerView.update(model: model, color: self.colors.footerText, textInset: Tokens2k17.MediaLists.footerTextInset, leftInset: self.leftInset, rightInset: self.rightInset)
    }

    /// Asks for the next page when the list's end is near (a short list's, at once).
    private func loadMoreIfNeeded() {
        if self.state.canLoadMore && mediaLists2k17IsNearEnd(self.tableView) {
            self.loadMore?()
        }
    }

    /// The table fills the view; `bottomInset` is what its end scrolls clear of (the home indicator, the keyboard), the
    /// rows keep `leftInset` and `rightInset` from the sides.
    func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        let insetsChanged = self.leftInset != leftInset || self.rightInset != rightInset
        self.leftInset = leftInset
        self.rightInset = rightInset

        self.tableView.frame = CGRect(origin: CGPoint(), size: size)
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        if self.footerView.frame.width != size.width {
            self.footerView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: Tokens2k17.MediaLists.footerHeight)
            self.tableView.tableFooterView = self.footerView
        }
        if insetsChanged {
            self.tableView.reloadData()
            self.updateFooter()
        }
        self.loadMoreIfNeeded()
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

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let indexPath = self.tableView.indexPathForRow(at: recognizer.location(in: self.tableView)), indexPath.row >= 0, indexPath.row < self.items.count else {
            return
        }
        self.itemLongPressed?(self.items[indexPath.row])
    }

    // MARK: UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: VideoList2k17Cell.reuseIdentifier, for: indexPath)
        self.configure(cell: cell, at: indexPath)
        return cell
    }

    /// The rows on screen show their items again (the list changed around them).
    private func reconfigureVisibleRows() {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            if let cell = self.tableView.cellForRow(at: indexPath) {
                self.configure(cell: cell, at: indexPath)
            }
        }
    }

    /// A row's cell shows its video.
    private func configure(cell: UITableViewCell, at indexPath: IndexPath) {
        if let cell = cell as? VideoList2k17Cell, indexPath.row >= 0, indexPath.row < self.items.count {
            let item = self.items[indexPath.row]
            cell.update(
                context: self.context,
                item: item,
                channelTitle: self.subtitle?(item) ?? "",
                views: item.viewCount.map { self.strings.views($0) },
                duration: item.duration.map { self.strings.duration($0) },
                colors: self.colors,
                hasSeparator: indexPath.row != self.items.count - 1,
                leftInset: self.leftInset,
                rightInset: self.rightInset
            )
            cell.isMediaHidden = self.hiddenMessageIds.contains(item.message.id)
        }
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // A row is pressed, never left selected.
        tableView.deselectRow(at: indexPath, animated: false)
        guard indexPath.row >= 0, indexPath.row < self.items.count else {
            return
        }
        self.itemSelected?(self.items[indexPath.row])
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.loadMoreIfNeeded()
    }
}
