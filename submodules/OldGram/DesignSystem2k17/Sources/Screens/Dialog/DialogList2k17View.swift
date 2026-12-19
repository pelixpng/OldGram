import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext

// OldGram: the list of the 2к17 dialog (DialogScreen2k17): the reference app's dialog of 2018 (one-to-one, a group
// chat with its authors' avatars beside the incoming bubbles: `isGroup`, or a channel's posts, all incoming, with their
// views, signatures and comments rows: `isChannel`) on its pale blue, oldest at the top: day
// titles, service messages and message bubbles (DialogBubbles2k17Views) in a plain table, the newest at the bottom
// right above the input bar. It shows the dialog's state (Dialog2k17State, from
// DialogHistory2k17): asks for older messages near its top and newer ones near its bottom, keeps what is on screen in
// place when rows come in above it, opens at the first unread message (or the bottom), goes to the bottom when the
// account sends, keeps to the bottom while it is there as messages come in, and follows the keyboard. It goes to the
// message the dialog is asked to show (the state's `focus`, one jump at a time): its row in the middle of the screen,
// tinted for a moment once the screen is shown. Taps and long presses go to the screen as Dialog2k17MessageAction; the
// messages on screen as their ids, for reading. A round button at its bottom right (ours: the reference had none) goes
// down to the newest messages when the list is far from them or they are not loaded, with the chat's unread count; in a
// bot's chat (`showsInlineKeyboards`) the bots' inline keyboards are drawn under their bubbles.
final class DialogList2k17View: UIView, UITableViewDataSource, UITableViewDelegate {
    private struct Row {
        let key: Dialog2k17ItemKey
        let item: Dialog2k17Item
        let height: CGFloat
    }

    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: DialogBubbles2k17Strings
    private var colors: Tokens2k17.Dialog.Colors

    private let tableView: DialogList2k17TableView
    /// The room above the first row, with the spinner of older messages; under the last row, with newer ones'.
    private let headerView: UIView
    private let olderSpinner: UIActivityIndicatorView
    private let footerView: UIView
    private let newerSpinner: UIActivityIndicatorView
    /// While the first window loads.
    private let loadingSpinner: UIActivityIndicatorView
    private let emptyLabel: UILabel
    /// The round button that goes down to the newest messages, and the unread count on it.
    private let goDownButton: Dialog2k17GoDownButton
    private var unreadCount = 0

    private var state: Dialog2k17State?
    private var rows: [Row] = []
    /// Each row's top under the header, and all of them together.
    private var rowOffsets: [CGFloat] = []
    private var rowsHeight: CGFloat = 0.0
    private var params: Dialog2k17LayoutParams?
    private var topInset: CGFloat = 0.0
    private var bottomInset: CGFloat = 0.0
    private var hasInsets = false
    /// The list was put at its start (the first unread message or the bottom) once the first window came.
    private var didInitialScroll = false
    private var lastSentCount: Int?
    /// The list is at its bottom and keeps to it as messages come in (and after the account sends one).
    private var followsBottom = true
    private var hiddenMediaIds = Set<EngineMessage.Id>()
    private var reportedVisibleIds: [EngineMessage.Id] = []
    /// The last requests of older and newer messages: the row at that end then, and when.
    private var olderRequest: (key: Dialog2k17ItemKey?, time: Double)?
    private var newerRequest: (key: Dialog2k17ItemKey?, time: Double)?
    /// The last jump to a message the list did (Dialog2k17Focus.serial).
    private var appliedFocusSerial: Int?
    /// The row tinted for the message the dialog went to, and when its tint started (`CACurrentMediaTime()`); nil until
    /// the screen is shown.
    private var highlight: (key: Dialog2k17ItemKey, start: Double?)?
    /// The screen is shown (setOnScreen).
    private var isOnScreen = false

    var action: ((Dialog2k17MessageAction) -> Void)?
    var loadOlder: (() -> Void)?
    var loadNewer: (() -> Void)?
    /// The message ids now visible (each album's every message), whenever that set changes.
    var visibleMessagesChanged: (([EngineMessage.Id]) -> Void)?
    /// The go-down button was pressed: the screen takes the history to its newest messages (the list scrolls itself).
    var goDownPressed: (() -> Void)?

    /// The chat is a group: every incoming bubble leaves the avatars' column on its left, the rows whose messages show
    /// their author's avatar (`Dialog2k17Message.showsAuthorAvatar`) have it there, and service rows are the
    /// reference's group ones (names in Medium, a new chat photo under its row). False (a one-to-one dialog) until set;
    /// set it before the first state, or every row is laid out again.
    var isGroup: Bool = false {
        didSet {
            if self.isGroup != oldValue {
                self.params = nil
                self.setNeedsLayout()
                self.layoutIfNeeded()
            }
        }
    }

    /// The chat is a channel (broadcast): its posts, every one an incoming bubble (the account's own too) with no
    /// avatars' column whatever `isGroup` says, each one's view count over its time, a signed post's signature as a grey
    /// line under it and, when it has comments, a «12 комментариев» row at its bottom whose tap is `.openComments`;
    /// service rows as a group's. False until set; set it before the first state, or every row is laid out again.
    var isChannel: Bool = false {
        didSet {
            if self.isChannel != oldValue {
                self.params = nil
                self.setNeedsLayout()
                self.layoutIfNeeded()
            }
        }
    }

    /// A bot's chat: its messages' inline keyboards under their bubbles. False until set; set it before the first state,
    /// or every row is laid out again.
    var showsInlineKeyboards: Bool = false {
        didSet {
            if self.showsInlineKeyboards != oldValue {
                self.params = nil
                self.setNeedsLayout()
                self.layoutIfNeeded()
            }
        }
    }

    init(context: AccountContext, presentationData: PresentationData) {
        self.context = context
        self.presentationData = presentationData
        self.strings = DialogBubbles2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = dialog2k17Colors(theme: presentationData.theme)

        self.tableView = DialogList2k17TableView(frame: CGRect(), style: .plain)
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row's height is known from its content: the table asks for them all, and its offsets are exact.
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        self.tableView.allowsSelection = false
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A drag puts the keyboard away.
        self.tableView.keyboardDismissMode = .onDrag
        self.tableView.scrollsToTop = false
        self.tableView.register(DialogList2k17MessageCell.self, forCellReuseIdentifier: DialogList2k17MessageCell.reuseIdentifier)
        self.tableView.register(DialogList2k17DateCell.self, forCellReuseIdentifier: DialogList2k17DateCell.reuseIdentifier)
        self.tableView.register(DialogList2k17ServiceCell.self, forCellReuseIdentifier: DialogList2k17ServiceCell.reuseIdentifier)

        self.headerView = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 1.0, height: Tokens2k17.Dialog.List.topPadding))
        self.olderSpinner = UIActivityIndicatorView(style: .medium)
        self.olderSpinner.hidesWhenStopped = true
        self.footerView = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 1.0, height: Tokens2k17.Dialog.List.bottomPadding))
        self.newerSpinner = UIActivityIndicatorView(style: .medium)
        self.newerSpinner.hidesWhenStopped = true
        self.loadingSpinner = UIActivityIndicatorView(style: .medium)
        self.loadingSpinner.hidesWhenStopped = true
        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Dialog.List.emptyFont
        self.emptyLabel.textAlignment = .center
        self.emptyLabel.numberOfLines = 1
        self.emptyLabel.isHidden = true
        self.goDownButton = Dialog2k17GoDownButton()

        super.init(frame: CGRect())

        self.headerView.addSubview(self.olderSpinner)
        self.footerView.addSubview(self.newerSpinner)
        self.tableView.tableHeaderView = self.headerView
        self.tableView.tableFooterView = self.footerView
        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.addSubview(self.loadingSpinner)
        self.addSubview(self.emptyLabel)
        self.addSubview(self.goDownButton)

        self.goDownButton.pressed = { [weak self] in
            guard let self else {
                return
            }
            // To the newest rows loaded now; the history brings the newest ones if they are not (the list follows).
            self.scrollToBottom(animated: true)
            self.goDownPressed?()
        }

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(state: Dialog2k17State, animated: Bool) {
        self.state = state
        if self.lastSentCount == nil {
            self.lastSentCount = state.sentCount
        }
        self.applyState(animated: animated, reload: false)
    }

    /// The bar's height on top, the input bar (plus keyboard) at the bottom. When the bottom inset grows the newest
    /// rows stay where they were relative to the bottom (the keyboard pushes the list up).
    func setInsets(top: CGFloat, bottom: CGFloat, transition: ContainedViewLayoutTransition) {
        let hadInsets = self.hasInsets
        let previousBottom = self.bottomInset
        self.topInset = top
        self.bottomInset = bottom
        self.hasInsets = true

        let tableView = self.tableView
        tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: top, left: 0.0, bottom: bottom, right: 0.0)
        if !hadInsets || !self.didInitialScroll {
            self.updateContentInsets()
            self.applyState(animated: false, reload: false)
            self.layoutOverlays()
            return
        }

        let inset = self.contentInset(top: top, bottom: bottom)
        var offset = tableView.contentOffset
        if self.followsBottom, let state = self.state, !state.canLoadNewer {
            offset.y = self.maxOffsetY(inset: inset)
        } else {
            offset.y += bottom - previousBottom
        }
        offset.y = min(self.maxOffsetY(inset: inset), max(-inset.top, offset.y))
        if tableView.contentInset != inset || tableView.contentOffset != offset {
            transition.animateView {
                tableView.contentInset = inset
                if tableView.contentOffset != offset {
                    tableView.contentOffset = offset
                }
            }
        }
        self.layoutOverlays()
        self.reportVisibleMessages()
        self.updateGoDown(animated: true)
    }

    /// To the newest rows loaded; while newer messages are still to come (the screen asked the history for them), the
    /// list goes on to the bottom as they come.
    func scrollToBottom(animated: Bool) {
        self.followsBottom = true
        self.scrollToBottomOffset(animated: animated)
        self.updateGoDown(animated: true)
    }

    /// The chat's unread incoming messages: the go-down button's badge while there are any.
    func setUnreadCount(_ count: Int) {
        if self.unreadCount == count {
            return
        }
        self.unreadCount = count
        self.updateGoDownContent()
    }

    /// The screen is shown (between its viewDidAppear and viewDidDisappear): the tint of the message the dialog went to
    /// starts then, if it waits for that (a screen pushed at a message, one gone back to under others).
    func setOnScreen(_ isOnScreen: Bool) {
        self.isOnScreen = isOnScreen
        if isOnScreen, let highlight = self.highlight, highlight.start == nil {
            self.highlight = (highlight.key, CACurrentMediaTime())
            self.updateVisibleHighlights()
        }
    }

    func updatePresentationData(_ presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = DialogBubbles2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = dialog2k17Colors(theme: presentationData.theme)
        self.updateColors()
        self.params = nil
        self.setNeedsLayout()
        self.layoutIfNeeded()
    }

    /// Hides the photos and videos of the messages in `ids` in their rows (Telegram's media viewer shows them).
    func setHiddenMedia(_ ids: Set<EngineMessage.Id>) {
        if self.hiddenMediaIds == ids {
            return
        }
        self.hiddenMediaIds = ids
        for cell in self.tableView.visibleCells {
            (cell as? DialogList2k17MessageCell)?.rowView?.setHiddenMedia(ids)
        }
    }

    /// The node showing a message's photo or video in a row on screen, for Telegram's media viewer to fly from and back
    /// to.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        for cell in self.tableView.visibleCells {
            if let rowView = (cell as? DialogList2k17MessageCell)?.rowView, let transition = rowView.mediaTransition(messageId: messageId) {
                return transition
            }
        }
        return nil
    }

    private func updateColors() {
        let colors = self.colors
        self.backgroundColor = colors.background
        // The table's own background: a drag that starts below the last row scrolls it too, since a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.tableView.backgroundColor = colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
        self.headerView.backgroundColor = colors.background
        self.footerView.backgroundColor = colors.background
        self.olderSpinner.color = colors.spinner
        self.newerSpinner.color = colors.spinner
        self.loadingSpinner.color = colors.spinner
        self.emptyLabel.textColor = colors.emptyText
        self.emptyLabel.text = self.strings.empty
        self.updateGoDownContent()
    }

    /// The go-down button's colours, badge and words.
    private func updateGoDownContent() {
        let botStrings = DialogBots2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let count = self.unreadCount
        self.goDownButton.update(colors: dialogBots2k17Colors(theme: self.presentationData.theme), unreadCount: count, countText: self.strings.counter(count), accessibilityLabel: botStrings.goDown, unreadAccessibility: count > 0 ? botStrings.unread(count) : nil)
    }

    /// Shows the go-down button while the list is more than about a screen above its end, or the newest messages are not
    /// loaded; hides it at the end.
    private func updateGoDown(animated: Bool) {
        var isShown = false
        if let state = self.state, state.phase == .loaded, !self.rows.isEmpty, self.didInitialScroll, self.bounds.height > 0.0 {
            if state.canLoadNewer {
                isShown = true
            } else {
                let visibleHeight = max(0.0, self.bounds.height - self.topInset - self.bottomInset)
                let distance = self.maxOffsetY(inset: self.tableView.contentInset) - self.tableView.contentOffset.y
                isShown = distance > visibleHeight * Tokens2k17.DialogBots.GoDown.showDistanceScreens
            }
        }
        self.goDownButton.setShown(isShown, animated: animated && self.window != nil)
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        if self.tableView.frame.size != size {
            self.tableView.frame = CGRect(origin: CGPoint(), size: size)
        }
        let params = Dialog2k17LayoutParams(width: size.width, leftInset: self.safeAreaInsets.left, rightInset: self.safeAreaInsets.right, isDark: self.presentationData.theme.overallDarkAppearance, languageCode: self.presentationData.strings.baseLanguageCode, isGroup: self.isGroup, isChannel: self.isChannel, showsInlineKeyboards: self.showsInlineKeyboards)
        if self.params != params {
            self.params = params
            // Every row again, in the new width (or colours, or language, or kind of chat).
            self.applyState(animated: false, reload: true)
        }
        self.layoutOverlays()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()

        self.setNeedsLayout()
    }

    /// The spinners and «нет сообщений».
    private func layoutOverlays() {
        let size = self.bounds.size
        let list = Tokens2k17.Dialog.List.self
        self.headerView.frame.size.width = size.width
        self.olderSpinner.center = CGPoint(x: size.width / 2.0, y: list.olderSpinnerCenterY)
        self.footerView.frame.size.width = size.width
        self.newerSpinner.center = CGPoint(x: size.width / 2.0, y: self.footerView.bounds.height / 2.0)
        let visibleTop = self.topInset
        let visibleBottom = size.height - self.bottomInset
        self.loadingSpinner.center = CGPoint(x: size.width / 2.0, y: floorToScreenPixels((visibleTop + visibleBottom) / 2.0))
        self.emptyLabel.frame = moreScreen2k17TextFrame(font: list.emptyFont, x: 16.0, baseline: visibleBottom - list.emptyBaselineAboveBottom, maxX: max(16.0, size.width - 16.0))
        // The go-down button over the bottom right, above the input bar (it scales about its centre: placed by it).
        let goDown = Tokens2k17.DialogBots.GoDown.self
        self.goDownButton.bounds = CGRect(x: 0.0, y: 0.0, width: goDown.size, height: goDown.size)
        self.goDownButton.center = CGPoint(x: size.width - self.safeAreaInsets.right - goDown.rightInset - goDown.size / 2.0, y: visibleBottom - goDown.bottomSpacing - goDown.size / 2.0)
    }

    // MARK: The rows

    private func makeRows(items: [Dialog2k17Item], params: Dialog2k17LayoutParams) -> [Row] {
        var rows: [Row] = []
        rows.reserveCapacity(items.count)
        // A bubble shared by several rows (messages forwarded together) has one avatar, beside its bottom: its last row
        // shows it when any of its rows asks for one.
        var sharedBubbleHasAvatar = false
        for item in items {
            var item = item
            if params.hasAvatarColumn, case var .message(message) = item, message.bubblePart != .whole {
                if message.bubblePart == .top {
                    sharedBubbleHasAvatar = false
                }
                sharedBubbleHasAvatar = sharedBubbleHasAvatar || message.showsAuthorAvatar
                if message.bubblePart == .bottom && sharedBubbleHasAvatar && !message.showsAuthorAvatar {
                    message.showsAuthorAvatar = true
                    item = .message(message)
                }
            }
            let height: CGFloat
            switch item {
            case .date:
                height = Dialog2k17DateRowView.height
            case let .service(message):
                height = dialog2k17ServiceLayout(message: message, params: params, context: self.context, presentationData: self.presentationData).height
            case let .message(message):
                height = dialog2k17MessageLayout(message: message, params: params, context: self.context, presentationData: self.presentationData).height
            }
            rows.append(Row(key: item.key, item: item, height: height))
        }
        return rows
    }

    /// Shows the state's rows: the rows still shown keep their cells, the others are inserted and deleted; everything is
    /// reloaded when `reload`, when the rows were reordered, while the table is off screen or for a jump to a message
    /// whose row was not shown (a new window). Then the list is put where it belongs: at the message of a new jump
    /// (`focus`), at its start the first time, at its bottom while it keeps to it, else with the row at the top of the
    /// screen where it was.
    private func applyState(animated: Bool, reload: Bool) {
        guard let state = self.state, let params = self.params, params.width > 0.0, self.hasInsets else {
            return
        }
        let wasAtBottom = self.isAtBottom()
        let anchors = self.currentAnchors()
        // A jump not done yet, and whether its row is shown already: the list then scrolls to it among the rows it has.
        var focus: Dialog2k17Focus?
        if state.phase == .loaded, let stateFocus = state.focus, stateFocus.serial != self.appliedFocusSerial {
            focus = stateFocus
        }
        var focusRowWasShown = false
        if let focus {
            focusRowWasShown = self.rows.contains(where: { $0.key == .message(focus.stableId) })
        }

        let newRows = state.phase == .loaded || !state.items.isEmpty ? self.makeRows(items: state.items, params: params) : []
        let reloaded = self.apply(rows: newRows, reload: reload || (focus != nil && !focusRowWasShown), animated: animated && self.didInitialScroll && focus == nil)
        self.updateChrome(state: state)
        self.updateContentInsets()

        let sentCountGrew = state.sentCount > (self.lastSentCount ?? state.sentCount)
        self.lastSentCount = state.sentCount

        if !self.didInitialScroll {
            if state.phase == .loaded && self.bounds.height > 0.0 {
                self.didInitialScroll = true
                // A dialog opened at a message starts there.
                let wentToFocus = focus.map { self.scrollTo(focus: $0, state: state, animated: false) } ?? false
                if !wentToFocus {
                    self.scrollToStart(state: state)
                }
            }
        } else {
            let wentToFocus = focus.map { self.scrollTo(focus: $0, state: state, animated: focusRowWasShown && !reloaded) } ?? false
            if !wentToFocus {
                if sentCountGrew {
                    self.followsBottom = true
                }
                if self.followsBottom && !state.canLoadNewer {
                    self.scrollToBottomOffset(animated: animated && !reloaded && wasAtBottom)
                } else {
                    self.restore(anchors: anchors)
                }
            }
        }
        self.clampContentOffset()
        self.layoutOverlays()
        self.reportVisibleMessages()
        self.checkPaging(userInitiated: false)
        self.updateGoDown(animated: true)
    }

    /// Puts `newRows` in the table. Returns true if it was reloaded (the rows' cells are new).
    private func apply(rows newRows: [Row], reload: Bool, animated: Bool) -> Bool {
        let oldRows = self.rows
        // The rows the table has read (asked now, while the data source still gives the old ones): a batch must start
        // from them, or the table throws.
        let tableRowCount = self.tableView.window == nil ? -1 : self.tableView.numberOfRows(inSection: 0)
        self.rows = newRows
        var offsets: [CGFloat] = []
        offsets.reserveCapacity(newRows.count)
        var y: CGFloat = 0.0
        for row in newRows {
            offsets.append(y)
            y += row.height
        }
        self.rowOffsets = offsets
        self.rowsHeight = y

        let oldKeys = oldRows.map { $0.key }
        let newKeys = newRows.map { $0.key }
        if reload || oldRows.isEmpty || newRows.isEmpty || tableRowCount != oldRows.count {
            self.tableView.reloadData()
            if self.tableView.window != nil {
                self.tableView.layoutIfNeeded()
            }
            return true
        }
        if oldKeys == newKeys {
            var heightsChanged = false
            for (oldRow, newRow) in zip(oldRows, newRows) where oldRow.height != newRow.height {
                heightsChanged = true
                break
            }
            if heightsChanged {
                // An empty batch: the table asks for the heights again and moves the rows to them.
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates(nil, completion: nil)
                }
            }
            self.reconfigureVisibleCells()
            return false
        }
        if let changes = DialogList2k17View.rowChanges(from: oldKeys, to: newKeys) {
            // Rows that come in above (older messages) appear without moving anything; rows added below and removed
            // ones fade when the change is animated.
            let insertsAbove = changes.inserted.contains(where: { $0.row == 0 })
            if animated && !insertsAbove {
                self.tableView.performBatchUpdates({
                    self.tableView.deleteRows(at: changes.deleted, with: .fade)
                    self.tableView.insertRows(at: changes.inserted, with: .fade)
                }, completion: nil)
            } else {
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates({
                        self.tableView.deleteRows(at: changes.deleted, with: .none)
                        self.tableView.insertRows(at: changes.inserted, with: .none)
                    }, completion: nil)
                }
            }
            self.reconfigureVisibleCells()
            return false
        }
        self.tableView.reloadData()
        self.tableView.layoutIfNeeded()
        return true
    }

    /// The rows deleted from `oldKeys` and inserted into `newKeys`, if the rows in both keep their order; nil otherwise.
    private static func rowChanges(from oldKeys: [Dialog2k17ItemKey], to newKeys: [Dialog2k17ItemKey]) -> (deleted: [IndexPath], inserted: [IndexPath])? {
        let oldSet = Set(oldKeys)
        let newSet = Set(newKeys)
        if oldSet.count != oldKeys.count || newSet.count != newKeys.count {
            return nil
        }
        let keptOld = oldKeys.filter { newSet.contains($0) }
        let keptNew = newKeys.filter { oldSet.contains($0) }
        if keptOld != keptNew {
            return nil
        }
        var deleted: [IndexPath] = []
        for (index, key) in oldKeys.enumerated() where !newSet.contains(key) {
            deleted.append(IndexPath(row: index, section: 0))
        }
        var inserted: [IndexPath] = []
        for (index, key) in newKeys.enumerated() where !oldSet.contains(key) {
            inserted.append(IndexPath(row: index, section: 0))
        }
        return (deleted, inserted)
    }

    private func reconfigureVisibleCells() {
        guard let indexPaths = self.tableView.indexPathsForVisibleRows else {
            return
        }
        for indexPath in indexPaths {
            if indexPath.row < self.rows.count, let cell = self.tableView.cellForRow(at: indexPath) {
                self.configure(cell: cell, row: self.rows[indexPath.row])
            }
        }
    }

    /// The spinners, the footer's room for newer messages, «нет сообщений».
    private func updateChrome(state: Dialog2k17State) {
        let list = Tokens2k17.Dialog.List.self
        let isLoading = state.phase == .loading && self.rows.isEmpty
        if isLoading {
            self.loadingSpinner.startAnimating()
        } else {
            self.loadingSpinner.stopAnimating()
        }
        if !self.rows.isEmpty && (state.canLoadOlder || state.isLoadingOlder) {
            self.olderSpinner.startAnimating()
        } else {
            self.olderSpinner.stopAnimating()
        }
        let footerHeight = state.canLoadNewer && !self.rows.isEmpty ? list.newerPadding : list.bottomPadding
        if self.footerView.frame.height != footerHeight {
            self.footerView.frame = CGRect(x: 0.0, y: 0.0, width: self.bounds.width, height: footerHeight)
            // The table reads a footer's height when it is set.
            self.tableView.tableFooterView = self.footerView
        }
        if state.canLoadNewer && !self.rows.isEmpty {
            self.newerSpinner.startAnimating()
        } else {
            self.newerSpinner.stopAnimating()
        }
        self.emptyLabel.isHidden = !(state.phase == .loaded && state.items.isEmpty && !state.canLoadOlder && !state.canLoadNewer)
    }

    // MARK: Scrolling

    private var contentHeight: CGFloat {
        return Tokens2k17.Dialog.List.topPadding + self.rowsHeight + self.footerView.frame.height
    }

    /// The table's insets: the bar's and the input bar's, and more on top while the rows are shorter than the screen,
    /// so that they sit at the bottom, right above the input bar.
    private func contentInset(top: CGFloat, bottom: CGFloat) -> UIEdgeInsets {
        let visibleHeight = self.bounds.height - top - bottom
        let extra = max(0.0, visibleHeight - self.contentHeight)
        return UIEdgeInsets(top: top + extra, left: 0.0, bottom: bottom, right: 0.0)
    }

    private func updateContentInsets() {
        let inset = self.contentInset(top: self.topInset, bottom: self.bottomInset)
        if self.tableView.contentInset != inset {
            let offset = self.tableView.contentOffset
            self.tableView.contentInset = inset
            if self.tableView.contentOffset != offset {
                self.tableView.contentOffset = offset
            }
        }
    }

    private func maxOffsetY(inset: UIEdgeInsets) -> CGFloat {
        return max(-inset.top, self.contentHeight + inset.bottom - self.bounds.height)
    }

    private func isAtBottom() -> Bool {
        if self.rows.isEmpty {
            return true
        }
        let inset = self.tableView.contentInset
        return self.tableView.contentOffset.y >= self.maxOffsetY(inset: inset) - Tokens2k17.Dialog.List.bottomTolerance
    }

    private func scrollToBottomOffset(animated: Bool) {
        let inset = self.tableView.contentInset
        let offsetY = self.maxOffsetY(inset: inset)
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.setContentOffset(CGPoint(x: 0.0, y: offsetY), animated: animated)
        }
    }

    /// The first unread message under the bar (its day's title over it), or the bottom.
    private func scrollToStart(state: Dialog2k17State) {
        if let target = state.initialScrollTarget, let index = self.rows.firstIndex(where: { $0.key == .message(target) }) {
            var rowIndex = index
            if index > 0, case .date = self.rows[index - 1].item {
                rowIndex = index - 1
            }
            let rowTop = Tokens2k17.Dialog.List.topPadding + self.rowOffsets[rowIndex]
            let inset = self.tableView.contentInset
            let offsetY = min(self.maxOffsetY(inset: inset), max(-inset.top, rowTop - self.topInset - Tokens2k17.Dialog.List.unreadTargetTopMargin))
            self.tableView.contentOffset = CGPoint(x: 0.0, y: offsetY)
            self.followsBottom = !state.canLoadNewer && self.isAtBottom()
        } else {
            self.followsBottom = !state.canLoadNewer
            self.scrollToBottomOffset(animated: false)
        }
    }

    /// A jump to the message the dialog was asked to show: its row in the middle of the visible area (a row taller than
    /// that under the bar), keeping to the bottom afterwards only when that is where the row is, and its tint (from now,
    /// or once the screen is shown). False, the jump given up, when the row is not there.
    private func scrollTo(focus: Dialog2k17Focus, state: Dialog2k17State, animated: Bool) -> Bool {
        self.appliedFocusSerial = focus.serial
        let key = Dialog2k17ItemKey.message(focus.stableId)
        guard let index = self.rows.firstIndex(where: { $0.key == key }) else {
            return false
        }
        let list = Tokens2k17.Dialog.List.self
        let rowTop = list.topPadding + self.rowOffsets[index]
        let rowHeight = self.rows[index].height
        let visibleHeight = self.bounds.height - self.topInset - self.bottomInset
        var offsetY: CGFloat
        if rowHeight <= visibleHeight {
            offsetY = rowTop + rowHeight / 2.0 - self.topInset - visibleHeight / 2.0
        } else {
            offsetY = rowTop - self.topInset - list.unreadTargetTopMargin
        }
        let inset = self.tableView.contentInset
        let maxOffsetY = self.maxOffsetY(inset: inset)
        offsetY = floorToScreenPixels(min(maxOffsetY, max(-inset.top, offsetY)))
        self.followsBottom = !state.canLoadNewer && offsetY >= maxOffsetY - list.bottomTolerance
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.setContentOffset(CGPoint(x: 0.0, y: offsetY), animated: animated)
        }
        self.highlight = (key, self.isOnScreen ? CACurrentMediaTime() : nil)
        self.updateVisibleHighlights()
        return true
    }

    /// When the tint of `key`'s row started, while it runs; nil for any other row, and while the tint waits for the
    /// screen or is over.
    private func highlightStart(for key: Dialog2k17ItemKey) -> Double? {
        guard let highlight = self.highlight, highlight.key == key, let start = highlight.start else {
            return nil
        }
        if CACurrentMediaTime() - start >= Tokens2k17.Dialog.Highlight.duration {
            return nil
        }
        return start
    }

    /// The rows on screen show the tint as it is now (rows that come on screen get it as they are configured).
    private func updateVisibleHighlights() {
        guard let indexPaths = self.tableView.indexPathsForVisibleRows else {
            return
        }
        for indexPath in indexPaths {
            guard indexPath.row < self.rows.count, let cell = self.tableView.cellForRow(at: indexPath) else {
                continue
            }
            let start = self.highlightStart(for: self.rows[indexPath.row].key)
            if let cell = cell as? DialogList2k17MessageCell {
                cell.rowView?.setHighlight(start: start)
            } else if let cell = cell as? DialogList2k17ServiceCell {
                cell.rowView.setHighlight(start: start)
            }
        }
    }

    /// The rows in the visible area, top first, and how far each one's top is from the table's offset: the first of
    /// them still shown after a change keeps its place.
    private func currentAnchors() -> [(key: Dialog2k17ItemKey, delta: CGFloat)] {
        if self.rows.isEmpty {
            return []
        }
        let offsetY = self.tableView.contentOffset.y
        let visibleTop = offsetY + self.topInset
        let visibleBottom = offsetY + self.bounds.height - self.bottomInset
        let header = Tokens2k17.Dialog.List.topPadding
        var anchors: [(key: Dialog2k17ItemKey, delta: CGFloat)] = []
        for (index, row) in self.rows.enumerated() {
            let rowTop = header + self.rowOffsets[index]
            if rowTop >= visibleBottom && !anchors.isEmpty {
                break
            }
            if rowTop + row.height > visibleTop {
                anchors.append((row.key, rowTop - offsetY))
            }
        }
        return anchors
    }

    /// Scrolls the table so that the first anchor's row still shown is as far from its offset as it was.
    private func restore(anchors: [(key: Dialog2k17ItemKey, delta: CGFloat)]) {
        var indices: [Dialog2k17ItemKey: Int] = [:]
        for (index, row) in self.rows.enumerated() {
            indices[row.key] = index
        }
        for anchor in anchors {
            guard let index = indices[anchor.key] else {
                continue
            }
            let rowTop = Tokens2k17.Dialog.List.topPadding + self.rowOffsets[index]
            let inset = self.tableView.contentInset
            let offsetY = min(self.maxOffsetY(inset: inset), max(-inset.top, rowTop - anchor.delta))
            if self.tableView.contentOffset.y != offsetY {
                self.tableView.contentOffset = CGPoint(x: 0.0, y: offsetY)
            }
            return
        }
    }

    /// A table keeps its offset when its content gets shorter: it is put back in range then, unless a finger or a fling
    /// moves it.
    private func clampContentOffset() {
        if self.tableView.isTracking || self.tableView.isDecelerating {
            return
        }
        let inset = self.tableView.contentInset
        let maxOffsetY = self.maxOffsetY(inset: inset)
        let offsetY = self.tableView.contentOffset.y
        if offsetY > maxOffsetY {
            self.tableView.contentOffset = CGPoint(x: 0.0, y: maxOffsetY)
        } else if offsetY < -inset.top {
            self.tableView.contentOffset = CGPoint(x: 0.0, y: -inset.top)
        }
    }

    /// Asks for older messages near the top and newer ones near the bottom, once per row at that end (again after a
    /// second, when the reader scrolls there and nothing came).
    private func checkPaging(userInitiated: Bool) {
        guard let state = self.state, state.phase == .loaded, self.didInitialScroll, self.bounds.height > 0.0 else {
            return
        }
        let now = CACurrentMediaTime()
        let distance = self.bounds.height * Tokens2k17.Dialog.List.pagingDistanceScreens
        let inset = self.tableView.contentInset
        let offsetY = self.tableView.contentOffset.y
        if state.canLoadOlder && !state.isLoadingOlder && offsetY + inset.top < distance {
            let key = self.rows.first?.key
            if self.olderRequest == nil || self.olderRequest?.key != key || (userInitiated && now - (self.olderRequest?.time ?? 0.0) > 1.0) {
                self.olderRequest = (key, now)
                DispatchQueue.main.async { [weak self] in
                    self?.loadOlder?()
                }
            }
        }
        if state.canLoadNewer && self.maxOffsetY(inset: inset) - offsetY < distance {
            let key = self.rows.last?.key
            if self.newerRequest == nil || self.newerRequest?.key != key || (userInitiated && now - (self.newerRequest?.time ?? 0.0) > 1.0) {
                self.newerRequest = (key, now)
                DispatchQueue.main.async { [weak self] in
                    self?.loadNewer?()
                }
            }
        }
    }

    /// Reports the messages whose rows are in the visible area (between the bar and the input bar), in the list's
    /// order, when they changed.
    private func reportVisibleMessages() {
        var ids: [EngineMessage.Id] = []
        if let state = self.state, state.phase == .loaded, self.didInitialScroll {
            let offsetY = self.tableView.contentOffset.y
            let visibleTop = offsetY + self.topInset
            let visibleBottom = offsetY + self.bounds.height - self.bottomInset
            let header = Tokens2k17.Dialog.List.topPadding
            for (index, row) in self.rows.enumerated() {
                let rowTop = header + self.rowOffsets[index]
                if rowTop >= visibleBottom {
                    break
                }
                if rowTop + row.height <= visibleTop {
                    continue
                }
                switch row.item {
                case let .message(message), let .service(message):
                    for item in message.album {
                        ids.append(item.id)
                    }
                case .date:
                    break
                }
            }
        }
        if ids != self.reportedVisibleIds {
            self.reportedVisibleIds = ids
            self.visibleMessagesChanged?(ids)
        }
    }

    // MARK: UIScrollViewDelegate

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let userInitiated = scrollView.isTracking || scrollView.isDecelerating
        if userInitiated, let state = self.state {
            self.followsBottom = !state.canLoadNewer && self.isAtBottom()
        }
        self.reportVisibleMessages()
        self.checkPaging(userInitiated: userInitiated)
        self.updateGoDown(animated: true)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if let state = self.state {
            self.followsBottom = !state.canLoadNewer && self.isAtBottom()
        }
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate, let state = self.state {
            self.followsBottom = !state.canLoadNewer && self.isAtBottom()
        }
    }

    // MARK: UITableViewDataSource, UITableViewDelegate

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if indexPath.row < self.rows.count {
            return self.rows[indexPath.row].height
        }
        return 0.0
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard indexPath.row < self.rows.count else {
            return tableView.dequeueReusableCell(withIdentifier: DialogList2k17DateCell.reuseIdentifier, for: indexPath)
        }
        let row = self.rows[indexPath.row]
        let identifier: String
        switch row.item {
        case .date:
            identifier = DialogList2k17DateCell.reuseIdentifier
        case .service:
            identifier = DialogList2k17ServiceCell.reuseIdentifier
        case .message:
            identifier = DialogList2k17MessageCell.reuseIdentifier
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: identifier, for: indexPath)
        self.configure(cell: cell, row: row)
        return cell
    }

    private func configure(cell: UITableViewCell, row: Row) {
        guard let params = self.params else {
            return
        }
        let colors = self.colors
        cell.backgroundColor = colors.background
        cell.contentView.backgroundColor = colors.background
        let frame = CGRect(x: 0.0, y: 0.0, width: params.width, height: row.height)
        switch row.item {
        case let .date(dayStart):
            guard let cell = cell as? DialogList2k17DateCell else {
                return
            }
            cell.rowView.frame = frame
            cell.rowView.update(dayStart: dayStart, params: params, colors: colors, strings: self.strings)
        case let .service(message):
            guard let cell = cell as? DialogList2k17ServiceCell else {
                return
            }
            let layout = dialog2k17ServiceLayout(message: message, params: params, context: self.context, presentationData: self.presentationData)
            cell.rowView.action = { [weak self] action in
                self?.action?(action)
            }
            cell.rowView.frame = frame
            cell.rowView.update(message: message, layout: layout, context: self.context, colors: colors, strings: self.strings)
            cell.rowView.setHighlight(start: self.highlightStart(for: row.key))
        case let .message(message):
            guard let cell = cell as? DialogList2k17MessageCell else {
                return
            }
            let rowView: Dialog2k17MessageRowView
            if let current = cell.rowView {
                rowView = current
            } else {
                rowView = Dialog2k17MessageRowView(context: self.context)
                cell.contentView.addSubview(rowView)
                cell.rowView = rowView
            }
            rowView.action = { [weak self] action in
                self?.action?(action)
            }
            rowView.spoilersRevealed = { [weak self] in
                // The message's layout changes (its spoilers' text shows): its row again.
                self?.applyState(animated: false, reload: false)
            }
            let layout = dialog2k17MessageLayout(message: message, params: params, context: self.context, presentationData: self.presentationData)
            rowView.frame = frame
            rowView.update(message: message, layout: layout, presentationData: self.presentationData, strings: self.strings)
            rowView.setHiddenMedia(self.hiddenMediaIds)
            rowView.setHighlight(start: self.highlightStart(for: row.key))
        }
    }
}

/// The table: a drag that starts on a row's control (a file row, the failed mark) still scrolls it.
private final class DialogList2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// A message's row.
private final class DialogList2k17MessageCell: UITableViewCell {
    static let reuseIdentifier = "DialogList2k17MessageCell"

    /// Made with the first message the cell shows (it needs the account's context).
    var rowView: Dialog2k17MessageRowView?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.rowView?.prepareForReuse()
    }
}

/// A day's title row.
private final class DialogList2k17DateCell: UITableViewCell {
    static let reuseIdentifier = "DialogList2k17DateCell"

    let rowView: Dialog2k17DateRowView

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.rowView = Dialog2k17DateRowView()

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.rowView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// A service message's row.
private final class DialogList2k17ServiceCell: UITableViewCell {
    static let reuseIdentifier = "DialogList2k17ServiceCell"

    let rowView: Dialog2k17ServiceRowView

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.rowView = Dialog2k17ServiceRowView()

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.rowView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.rowView.prepareForReuse()
    }
}
