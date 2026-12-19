import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PhotoResources
import UniversalMediaPlayer
import FileMediaResourceStatus

// OldGram: the kinds' views of a chat's «Вложения» in 2к17 (ChatAttachments2k17Screen), one per kind, under the bar:
// - the photos and the GIFs: Photos' grid (PhotoAlbumGrid2k17View), as a channel's album shows its posts' photos;
// - the videos and the music: the channel lists' rows (VideoList2k17ListView, MusicList2k17ListView), a video's grey line
//   its author's name;
// - the documents, the links, the voice messages and the polls: ours, the reference dialog's row template as a list row
//   (ChatAttachments2k17RowCell: the disc with the page, the arrow, the play ring or the poll's bars, or the link's
//   picture; the title; the grey line «PDF · 1,8 МБ», the address in blue, «Иван · 0:12», «12 голосов»; the date at the
//   right).
// Each asks for the next page as its end nears, its end spinning while a page is read (under the bar while the first one
// is: the reference's loading screen) and then saying how many there are; a tap asks the screen to open the message, a
// long press (a track's «•••» too) to show its sheet. Metrics and colours are Tokens2k17.Attachments' and the reused
// views' own.

/// The kinds' colours for `theme`: night for a dark theme, day otherwise.
func chatAttachments2k17Colors(theme: PresentationTheme) -> Tokens2k17.Attachments.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Attachments.night : Tokens2k17.Attachments.day
}

/// The view of one kind, filling the content under the bar: a base the kinds' views override. Main thread only.
class ChatAttachments2k17KindView: UIView {
    let kind: ChatAttachments2k17Kind

    /// A tap on a message's row or tile: the screen opens it (its viewer, its player, its document, its link).
    var openMessage: ((EngineMessage) -> Void)?
    /// A long press, or a track's «•••»: the message's sheet.
    var openMenu: ((EngineMessage) -> Void)?
    /// The view nears the end of what was read, and more can be read.
    var loadMore: (() -> Void)?
    /// A message's author's name (the rows' grey lines).
    var authorName: ((EngineMessage) -> String)?

    init(kind: ChatAttachments2k17Kind) {
        self.kind = kind

        super.init(frame: CGRect())
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
    }

    func update(state: MediaList2k17State) {
    }

    /// The messages Telegram's viewer shows now: their pictures are hidden.
    func update(hiddenMessageIds: Set<EngineMessage.Id>) {
    }

    /// Telegram's music player's track, if it is one of the chat's.
    func update(playback: MusicList2k17Playback?) {
    }

    /// `size` is the view's; the content keeps `leftInset` and `rightInset` from the sides and scrolls clear of
    /// `bottomInset` at the bottom.
    func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
    }

    func scrollToTop() {
    }

    /// The picture of `messageId` on screen, for Telegram's viewer to fly out of and back into.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        return nil
    }

    /// The kind's messages are all read and none of them gives a row: the screen says so instead.
    var isEmpty: Bool {
        return false
    }
}

/// Whether `state` is the whole of the kind and `count` rows came of it: an empty kind.
private func chatAttachments2k17IsEmpty(state: MediaList2k17State, count: Int) -> Bool {
    return !state.isLoading && !state.canLoadMore && count == 0
}

// MARK: - The photos and the GIFs

/// The photos or the GIFs: Photos' grid, newest first.
final class ChatAttachments2k17GridKindView: ChatAttachments2k17KindView {
    private let gridView: PhotoAlbumGrid2k17View
    private var presentationData: PresentationData
    private var albumStrings: PhotoAlbums2k17Strings
    private var strings: ChatAttachments2k17Strings
    private var state = MediaList2k17State()
    private var items: [PhotoAlbumItem2k17] = []

    init(kind: ChatAttachments2k17Kind, context: AccountContext, presentationData: PresentationData) {
        self.presentationData = presentationData
        self.albumStrings = PhotoAlbums2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.strings = ChatAttachments2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.gridView = PhotoAlbumGrid2k17View(context: context, presentationData: presentationData, strings: self.albumStrings)

        super.init(kind: kind)

        self.addSubview(self.gridView)

        self.gridView.itemPressed = { [weak self] item in
            if case let .message(message, _, _) = item.content {
                self?.openMessage?(message)
            }
        }
        self.gridView.itemLongPressed = { [weak self] item in
            if case let .message(message, _, _) = item.content {
                self?.openMenu?(message)
            }
        }
        self.gridView.nearEnd = { [weak self] in
            guard let self, self.state.canLoadMore else {
                return
            }
            self.loadMore?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.albumStrings = PhotoAlbums2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.strings = ChatAttachments2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.gridView.update(presentationData: presentationData, strings: self.albumStrings)
        self.updateContent()
    }

    override func update(state: MediaList2k17State) {
        self.state = state
        self.items = chatAttachments2k17GridItems(messages: state.messages, kind: self.kind)
        self.updateContent()
    }

    /// The tiles, and the end: the spinner while the first page or the next is read, then the count.
    private func updateContent() {
        let footer: PhotoAlbumsFooter2k17Model
        if (self.state.isLoading && self.items.isEmpty) || self.state.canLoadMore {
            footer = .loading
        } else {
            let count = max(self.state.totalCount ?? 0, self.items.count)
            footer = .text(self.kind == .gifs ? self.strings.gifsCount(count) : self.albumStrings.photosCount(count))
        }
        self.gridView.update(items: self.items, footer: footer)
    }

    override func update(hiddenMessageIds: Set<EngineMessage.Id>) {
        self.gridView.update(hiddenIds: Set(hiddenMessageIds.map { PhotoAlbumItemId2k17.message($0) }))
    }

    override func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.gridView.frame = CGRect(origin: CGPoint(), size: size)
        self.gridView.updateLayout(size: size, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)
    }

    override func scrollToTop() {
        self.gridView.scrollToTop()
    }

    override func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        return self.gridView.tileView(id: .message(messageId), scrollIntoView: false)?.mediaTransition()
    }

    override var isEmpty: Bool {
        return chatAttachments2k17IsEmpty(state: self.state, count: self.items.count)
    }
}

// MARK: - The videos

/// The videos: the channel list's rows, the author's name in each row's grey line.
final class ChatAttachments2k17VideoKindView: ChatAttachments2k17KindView {
    private let listView: VideoList2k17ListView
    private var state = MediaList2k17State()

    init(context: AccountContext, presentationData: PresentationData) {
        self.listView = VideoList2k17ListView(context: context, presentationData: presentationData)

        super.init(kind: .videos)

        self.addSubview(self.listView)

        self.listView.subtitle = { [weak self] item in
            return self?.authorName?(item.message) ?? ""
        }
        self.listView.itemSelected = { [weak self] item in
            self?.openMessage?(item.message)
        }
        self.listView.itemLongPressed = { [weak self] item in
            self?.openMenu?(item.message)
        }
        self.listView.loadMore = { [weak self] in
            self?.loadMore?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func update(presentationData: PresentationData) {
        self.listView.update(presentationData: presentationData)
    }

    override func update(state: MediaList2k17State) {
        self.state = state
        self.listView.update(state: state)
    }

    override func update(hiddenMessageIds: Set<EngineMessage.Id>) {
        self.listView.update(hiddenMessageIds: hiddenMessageIds)
    }

    override func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.listView.frame = CGRect(origin: CGPoint(), size: size)
        self.listView.updateLayout(size: size, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)
    }

    override func scrollToTop() {
        self.listView.scrollToTop()
    }

    override func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        return self.listView.cell(messageId: messageId)?.mediaTransition()
    }

    override var isEmpty: Bool {
        return chatAttachments2k17IsEmpty(state: self.state, count: self.listView.itemCount)
    }
}

// MARK: - The music

/// The music: the channel list's rows, the player's track marked, the «•••» opening the message's sheet.
final class ChatAttachments2k17MusicKindView: ChatAttachments2k17KindView {
    private let listView: MusicList2k17ListView
    private var state = MediaList2k17State()

    init(context: AccountContext, presentationData: PresentationData) {
        self.listView = MusicList2k17ListView(context: context, presentationData: presentationData)

        super.init(kind: .music)

        self.addSubview(self.listView)

        self.listView.itemSelected = { [weak self] item in
            self?.openMessage?(item.message)
        }
        self.listView.morePressed = { [weak self] item in
            self?.openMenu?(item.message)
        }
        self.listView.itemLongPressed = { [weak self] item in
            self?.openMenu?(item.message)
        }
        self.listView.loadMore = { [weak self] in
            self?.loadMore?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func update(presentationData: PresentationData) {
        self.listView.update(presentationData: presentationData)
    }

    override func update(state: MediaList2k17State) {
        self.state = state
        self.listView.update(state: state)
    }

    override func update(playback: MusicList2k17Playback?) {
        self.listView.update(playback: playback)
    }

    override func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.listView.frame = CGRect(origin: CGPoint(), size: size)
        self.listView.updateLayout(size: size, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)
    }

    override func scrollToTop() {
        self.listView.scrollToTop()
    }

    override var isEmpty: Bool {
        return chatAttachments2k17IsEmpty(state: self.state, count: self.listView.itemCount)
    }
}

// MARK: - The documents, the links, the voice messages, the polls

/// The documents, the links, the voice messages or the polls: a row per message in the reference's row template.
final class ChatAttachments2k17RowsKindView: ChatAttachments2k17KindView, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: ChatAttachments2k17Strings
    private var bubbleStrings: DialogBubbles2k17Strings
    private var dateFormatter: MessagesDateFormatter2k17
    private var colors: Tokens2k17.Attachments.Colors
    private var state = MediaList2k17State()
    private var rows: [ChatAttachments2k17Row] = []
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    private let tableView: MediaLists2k17TableView
    private let footerView: PhotoAlbumsFooter2k17View

    init(kind: ChatAttachments2k17Kind, context: AccountContext, presentationData: PresentationData) {
        self.context = context
        self.presentationData = presentationData
        self.strings = ChatAttachments2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.bubbleStrings = DialogBubbles2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateFormatter = MessagesDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, dateTimeFormat: presentationData.dateTimeFormat)
        self.colors = chatAttachments2k17Colors(theme: presentationData.theme)

        self.tableView = MediaLists2k17TableView(frame: CGRect(), style: .plain)
        // The rows draw their own hairlines, insets and pressed grey.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row is as tall: the table places them all without asking.
        self.tableView.rowHeight = Tokens2k17.Attachments.Row.rowHeight
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        self.tableView.sectionHeaderHeight = 0.0
        self.tableView.sectionFooterHeight = 0.0
        self.tableView.sectionHeaderTopPadding = 0.0
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(ChatAttachments2k17RowCell.self, forCellReuseIdentifier: ChatAttachments2k17RowCell.reuseIdentifier)

        self.footerView = PhotoAlbumsFooter2k17View(font: Tokens2k17.MediaLists.footerFont)
        self.footerView.frame = CGRect(x: 0.0, y: 0.0, width: 1.0, height: Tokens2k17.MediaLists.footerHeight)

        super.init(kind: kind)

        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.tableFooterView = self.footerView
        self.addSubview(self.tableView)

        let longPressRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.longPressed(_:)))
        self.tableView.addGestureRecognizer(longPressRecognizer)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = ChatAttachments2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.bubbleStrings = DialogBubbles2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateFormatter = MessagesDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, dateTimeFormat: presentationData.dateTimeFormat)
        self.colors = chatAttachments2k17Colors(theme: presentationData.theme)
        self.updateColors()
        self.tableView.reloadData()
        self.updateFooter()
    }

    override func update(state: MediaList2k17State) {
        self.state = state
        let oldIds = self.rows.map { $0.id }
        self.rows = chatAttachments2k17Rows(messages: state.messages, kind: self.kind)
        mediaLists2k17ApplyRows(tableView: self.tableView, oldIds: oldIds, newIds: self.rows.map { $0.id }, reconfigureVisible: { [weak self] in
            self?.reconfigureVisibleRows()
        })
        // The new content's size, for loadMoreIfNeeded.
        self.tableView.layoutIfNeeded()
        self.updateFooter()
        self.loadMoreIfNeeded()
    }

    private func updateColors() {
        // The list's own colour, its rows': a drag that starts below the last row scrolls the list too, since a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = self.colors.lists.background
        self.tableView.backgroundColor = self.colors.lists.background
        self.footerView.backgroundColor = self.colors.lists.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    /// The list's end: the spinner while the first rows or the next page are read, then the count.
    private func updateFooter() {
        let model: PhotoAlbumsFooter2k17Model
        if (self.state.isLoading && self.rows.isEmpty) || self.state.canLoadMore {
            model = .loading
        } else {
            let count = max(self.state.totalCount ?? 0, self.rows.count)
            switch self.kind {
            case .links:
                model = .text(self.strings.linksCount(count))
            case .voice:
                model = .text(self.strings.voiceCount(count))
            case .polls:
                model = .text(self.strings.pollsCount(count))
            default:
                model = .text(self.strings.documentsCount(count))
            }
        }
        self.footerView.update(model: model, color: self.colors.lists.footerText, textInset: Tokens2k17.MediaLists.footerTextInset, leftInset: self.leftInset, rightInset: self.rightInset)
    }

    /// Asks for the next page when the list's end is near (a short list's, at once).
    private func loadMoreIfNeeded() {
        if self.state.canLoadMore && mediaLists2k17IsNearEnd(self.tableView) {
            self.loadMore?()
        }
    }

    override func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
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

    override func scrollToTop() {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: true)
    }

    override var isEmpty: Bool {
        return chatAttachments2k17IsEmpty(state: self.state, count: self.rows.count)
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, let indexPath = self.tableView.indexPathForRow(at: recognizer.location(in: self.tableView)), indexPath.row >= 0, indexPath.row < self.rows.count else {
            return
        }
        self.openMenu?(self.rows[indexPath.row].message)
    }

    // MARK: UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ChatAttachments2k17RowCell.reuseIdentifier, for: indexPath)
        self.configure(cell: cell, at: indexPath)
        return cell
    }

    /// The rows on screen show their messages again (the list changed around them).
    private func reconfigureVisibleRows() {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            if let cell = self.tableView.cellForRow(at: indexPath) {
                self.configure(cell: cell, at: indexPath)
            }
        }
    }

    /// A row's cell shows its message: the texts of its kind, its date.
    private func configure(cell: UITableViewCell, at indexPath: IndexPath) {
        guard let cell = cell as? ChatAttachments2k17RowCell, indexPath.row >= 0, indexPath.row < self.rows.count else {
            return
        }
        let row = self.rows[indexPath.row]
        let title: String
        let subtitle: String
        switch row.content {
        case let .document(file):
            title = chatAttachments2k17Nonempty(file.fileName) ?? self.strings.document
            subtitle = chatAttachments2k17Nonempty(self.bubbleStrings.documentSubtitle(fileName: file.fileName, size: file.size)) ?? self.strings.document
        case let .link(url, webpage):
            var pageTitle: String?
            var address = url
            if let webpage, case let .Loaded(content) = webpage.content {
                pageTitle = chatAttachments2k17Nonempty(content.title) ?? chatAttachments2k17Nonempty(content.websiteName)
                if let displayUrl = chatAttachments2k17Nonempty(content.displayUrl) {
                    address = displayUrl
                }
            }
            subtitle = chatAttachments2k17StrippedScheme(address)
            title = pageTitle ?? chatAttachments2k17Host(url) ?? chatAttachments2k17Nonempty(subtitle) ?? self.strings.link
        case let .voice(file, isVideo):
            title = isVideo ? self.strings.videoMessage : self.strings.voiceMessage
            let author = self.authorName?(row.message) ?? ""
            let duration = self.bubbleStrings.duration(Int((file.duration ?? 0.0).rounded()))
            subtitle = author.isEmpty ? duration : "\(author) · \(duration)"
        case let .poll(poll):
            // The question on one line, its line breaks as spaces.
            let question = poll.text.components(separatedBy: .newlines).joined(separator: " ")
            title = chatAttachments2k17Nonempty(question) ?? self.strings.poll
            let isClosed = chatAttachments2k17PollIsClosed(poll, now: Int32(Date().timeIntervalSince1970))
            subtitle = self.strings.pollSubtitle(votes: Int(poll.results.totalVoters ?? 0), isClosed: isClosed)
        }
        cell.update(
            context: self.context,
            row: row,
            title: title,
            subtitle: subtitle,
            date: self.dateFormatter.string(timestamp: row.message.timestamp),
            colors: self.colors,
            hasSeparator: indexPath.row != self.rows.count - 1,
            leftInset: self.leftInset,
            rightInset: self.rightInset
        )
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        // A row is pressed, never left selected.
        tableView.deselectRow(at: indexPath, animated: false)
        guard indexPath.row >= 0, indexPath.row < self.rows.count else {
            return
        }
        // The voice message the player has pauses or plays on; another one starts through the screen.
        if let cell = tableView.cellForRow(at: indexPath) as? ChatAttachments2k17RowCell, cell.togglePlaybackIfCurrent(context: self.context) {
            return
        }
        self.openMessage?(self.rows[indexPath.row].message)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.loadMoreIfNeeded()
    }
}

/// `text` trimmed; nil when empty.
private func chatAttachments2k17Nonempty(_ text: String?) -> String? {
    guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
        return nil
    }
    return trimmed
}

/// An address without its "https://", "http://" or "mailto:", as Telegram shows a link.
private func chatAttachments2k17StrippedScheme(_ url: String) -> String {
    for scheme in ["https://", "http://", "mailto:"] {
        if url.lowercased().hasPrefix(scheme) {
            return String(url.dropFirst(scheme.count))
        }
    }
    return url
}

/// What Telegram's player has of a voice message: whether it is its item, and whether it plays.
private struct ChatAttachments2k17Playback: Equatable {
    var isCurrent = false
    var isPlaying = false

    init() {
    }

    init(status: MediaPlayerStatus) {
        self.isCurrent = status.generationTimestamp > 0.0
        switch status.status {
        case .playing:
            self.isPlaying = true
        case let .buffering(_, whilePlaying, _, _):
            self.isPlaying = whilePlaying
        case .paused:
            self.isPlaying = false
        }
    }
}

/// A document's, a link's, a voice message's or a poll's row, in a UITableView that reuses it as the list scrolls: the disc
/// on the left (a document's page, a link's arrow or Instant View lightning, a voice message's play or pause ring, a
/// poll's bars) or the link's picture, the title, the grey line under it (a link's address in blue), the date at the
/// right; the hairline under it from the text's left edge. Grey while pressed. VoiceOver reads it as one button.
final class ChatAttachments2k17RowCell: MediaLists2k17Cell {
    static let reuseIdentifier = "ChatAttachments2k17RowCell"

    private let iconView: UIImageView
    private let thumbnailNode: TransformImageNode
    private let titleLabel: UILabel
    private let subtitleLabel: UILabel
    private let dateLabel: UILabel
    private let separatorView: UIView

    private var attachmentColors: Tokens2k17.Attachments.Colors?
    /// The message shown; nil before the first update.
    private(set) var messageId: EngineMessage.Id?
    /// The picture the thumbnail shows: another one is loaded again.
    private var thumbnailId: EngineMedia.Id?
    private var thumbnailDimensions = CGSize(width: 1.0, height: 1.0)
    /// The voice message shown, whose playback the ring follows.
    private var voiceFile: TelegramMediaFile?
    private var playback = ChatAttachments2k17Playback()
    private let statusDisposable = MetaDisposable()
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        self.thumbnailNode = TransformImageNode()
        self.thumbnailNode.isUserInteractionEnabled = false

        let row = Tokens2k17.Attachments.Row.self
        self.titleLabel = UILabel()
        self.titleLabel.font = row.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = row.subtitleFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail
        self.subtitleLabel.isUserInteractionEnabled = false

        self.dateLabel = UILabel()
        self.dateLabel.font = row.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.isUserInteractionEnabled = false

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.contentView.addSubview(self.iconView)
        self.contentView.addSubview(self.thumbnailNode.view)
        self.contentView.addSubview(self.titleLabel)
        self.contentView.addSubview(self.subtitleLabel)
        self.contentView.addSubview(self.dateLabel)
        self.contentView.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.statusDisposable.dispose()
    }

    /// Shows `row` with its texts; `hasSeparator` is false for the list's last row. The content keeps `leftInset` and
    /// `rightInset` from the row's sides.
    func update(context: AccountContext, row: ChatAttachments2k17Row, title: String, subtitle: String, date: String, colors: Tokens2k17.Attachments.Colors, hasSeparator: Bool, leftInset: CGFloat, rightInset: CGFloat) {
        let isSameMessage = self.messageId == row.id
        self.colors = colors.lists
        self.attachmentColors = colors
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.messageId = row.id

        self.titleLabel.text = title
        self.titleLabel.textColor = colors.title
        self.subtitleLabel.text = subtitle
        self.dateLabel.text = date
        self.dateLabel.textColor = colors.date
        self.separatorView.backgroundColor = colors.lists.separator
        self.separatorView.isHidden = !hasSeparator

        var thumbnail: TelegramMediaImage?
        switch row.content {
        case .document:
            self.subtitleLabel.textColor = colors.subtitle
            self.iconView.image = NewsFeedIcon2k17.document.image(color: colors.iconGlyph, backgroundColor: colors.iconBackground)
            self.voiceFile = nil
        case let .link(_, webpage):
            self.subtitleLabel.textColor = colors.link
            var isArticle = false
            if let webpage, case let .Loaded(content) = webpage.content {
                isArticle = content.instantPage != nil
                if let image = content.image, largestImageRepresentation(image.representations) != nil {
                    thumbnail = image
                }
            }
            self.iconView.image = isArticle ? Dialog2k17Icon.article.image(color: colors.iconGlyph, backgroundColor: colors.iconBackground) : NewsFeedIcon2k17.link.image(color: colors.iconGlyph, backgroundColor: colors.iconBackground)
            self.voiceFile = nil
        case .poll:
            self.subtitleLabel.textColor = colors.subtitle
            self.iconView.image = chatAttachments2k17PollDisc(color: colors.iconGlyph, backgroundColor: colors.iconBackground)
            self.voiceFile = nil
        case let .voice(file, _):
            self.subtitleLabel.textColor = colors.subtitle
            if !isSameMessage || self.voiceFile?.fileId != file.fileId {
                self.voiceFile = file
                self.playback = ChatAttachments2k17Playback()
                self.statusDisposable.set((messageFileMediaPlaybackStatus(context: context, file: file, message: row.message, isRecentActions: false, isGlobalSearch: false, isDownloadList: false, isSavedMusic: false)
                |> map { ChatAttachments2k17Playback(status: $0) }
                |> distinctUntilChanged
                |> deliverOnMainQueue).start(next: { [weak self] playback in
                    guard let self else {
                        return
                    }
                    self.playback = playback
                    self.updateVoiceIcon()
                }))
            }
        }
        if self.voiceFile == nil {
            self.statusDisposable.set(nil)
            self.playback = ChatAttachments2k17Playback()
        }
        self.updateVoiceIcon()

        if let thumbnail {
            self.thumbnailNode.isHidden = false
            self.iconView.isHidden = true
            if self.thumbnailId != thumbnail.imageId {
                self.thumbnailId = thumbnail.imageId
                self.thumbnailDimensions = largestImageRepresentation(thumbnail.representations)?.dimensions.cgSize ?? CGSize(width: 1.0, height: 1.0)
                self.thumbnailNode.setSignal(chatWebpageSnippetPhoto(account: context.account, userLocation: .peer(row.message.id.peerId), photoReference: .message(message: MessageReference(row.message._asMessage()), media: thumbnail), placeholderColor: colors.thumbnailPlaceholder), attemptSynchronously: false)
            }
            let side = Tokens2k17.Attachments.Row.iconSize
            let size = CGSize(width: side, height: side)
            let apply = self.thumbnailNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(radius: Tokens2k17.Attachments.Row.thumbnailCornerRadius), imageSize: self.thumbnailDimensions.aspectFilled(size), boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: colors.thumbnailPlaceholder))
            apply()
        } else {
            self.thumbnailNode.isHidden = true
            if self.thumbnailId != nil {
                self.thumbnailNode.reset()
                self.thumbnailId = nil
            }
            self.iconView.isHidden = false
        }

        self.updateBackground(animated: false)

        self.accessibilityLabel = title
        self.accessibilityValue = [subtitle, date].filter { !$0.isEmpty }.joined(separator: ", ")

        self.setNeedsLayout()
    }

    /// A voice message's ring: the pause while it plays, the play otherwise.
    private func updateVoiceIcon() {
        guard self.voiceFile != nil, let colors = self.attachmentColors else {
            return
        }
        if self.playback.isPlaying {
            self.iconView.image = Dialog2k17Icon.pause.image(color: colors.audioAccent)
        } else {
            self.iconView.image = NewsFeedIcon2k17.audioPlay.image(color: colors.audioAccent)
        }
    }

    /// A voice message's tap while it is the player's: it pauses or plays on there. True if it did.
    func togglePlaybackIfCurrent(context: AccountContext) -> Bool {
        guard self.voiceFile != nil, self.playback.isCurrent else {
            return false
        }
        context.sharedContext.mediaManager.playlistControl(.playback(.togglePlayPause), type: .voice)
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let row = Tokens2k17.Attachments.Row.self
        let size = self.bounds.size
        let contentWidth = self.contentView.bounds.width
        let rightEdge = min(contentWidth, size.width - self.rightInset) - row.textRightInset

        // The disc (or the picture), centred in the row vertically.
        let iconFrame = CGRect(x: self.leftInset + row.iconLeft, y: floorToScreenPixels((size.height - row.iconSize) / 2.0), width: row.iconSize, height: row.iconSize)
        self.iconView.frame = iconFrame
        self.thumbnailNode.frame = iconFrame

        // The date at the right on the title's baseline; the title stops before it.
        let textX = self.leftInset + row.textLeft
        var titleMaxX = rightEdge
        if let date = self.dateLabel.text, !date.isEmpty {
            let dateWidth = ceil(self.dateLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
            self.dateLabel.frame = moreScreen2k17TextFrame(font: row.dateFont, x: rightEdge - dateWidth, baseline: row.titleBaseline, maxX: rightEdge)
            titleMaxX = rightEdge - dateWidth - row.dateSpacing
        } else {
            self.dateLabel.frame = CGRect()
        }
        self.titleLabel.frame = moreScreen2k17TextFrame(font: row.titleFont, x: textX, baseline: row.titleBaseline, maxX: max(textX, titleMaxX))
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: row.subtitleFont, x: textX, baseline: row.subtitleBaseline, maxX: max(textX, rightEdge))

        let separatorX = self.leftInset + row.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}

private struct ChatAttachments2k17PollDiscKey: Hashable {
    let color: UInt32
    let backgroundColor: UInt32
}

/// The poll rows' discs drawn so far, per colours (two at most: day and night). Main thread only.
private var chatAttachments2k17PollDiscCache: [ChatAttachments2k17PollDiscKey: UIImage] = [:]

/// A poll row's icon: the template's disc in `backgroundColor` with the title menu's poll glyph (TitleMenu2k17Icon.poll)
/// cut out of it and filled with `color`, as the document's and the link's discs are drawn (NewsFeedIcon2k17), so that
/// translucent colours do not add up. Cached; main thread only.
private func chatAttachments2k17PollDisc(color: UIColor, backgroundColor: UIColor) -> UIImage {
    let key = ChatAttachments2k17PollDiscKey(color: color.argb, backgroundColor: backgroundColor.argb)
    if let image = chatAttachments2k17PollDiscCache[key] {
        return image
    }
    let side = Tokens2k17.Attachments.Row.iconSize
    let glyphSide = Tokens2k17.TitleMenu.glyphSize
    let glyphRect = CGRect(x: (side - glyphSide) / 2.0, y: (side - glyphSide) / 2.0, width: glyphSide, height: glyphSide)
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.setFillColor(backgroundColor.cgColor)
        context.fillEllipse(in: CGRect(x: 0.0, y: 0.0, width: side, height: side))
        TitleMenu2k17Icon.poll.image(color: .black).draw(in: glyphRect, blendMode: .destinationOut, alpha: 1.0)
        TitleMenu2k17Icon.poll.image(color: color).draw(in: glyphRect)
    }
    chatAttachments2k17PollDiscCache[key] = image
    return image
}

/// An empty kind's line, grey, centred in the content under the bar.
final class ChatAttachments2k17EmptyView: UIView {
    private let label: UILabel

    override init(frame: CGRect) {
        self.label = UILabel()
        self.label.font = Tokens2k17.Attachments.emptyFont
        self.label.textAlignment = .center
        self.label.numberOfLines = 0
        self.label.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, colors: Tokens2k17.Attachments.Colors) {
        self.label.text = text
        self.label.textColor = colors.empty
        // The list's white, drawn: the empty screen is the kind's.
        self.backgroundColor = colors.lists.background
        self.setNeedsLayout()
    }

    /// The safe insets the line keeps inside.
    var sideInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0) {
        didSet {
            if self.sideInsets != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let x = self.sideInsets.left + Tokens2k17.Attachments.emptySideInset
        let width = max(0.0, size.width - self.sideInsets.right - Tokens2k17.Attachments.emptySideInset - x)
        let height = ceil(self.label.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)).height)
        self.label.frame = CGRect(x: x, y: floorToScreenPixels((size.height - height) / 2.0), width: width, height: height)
    }
}
