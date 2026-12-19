import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import UndoUI
import OldGramDesignSystemCore

// OldGram: the list of a forum's topics in the 2к17 look, which the app opens for an ordinary open of a forum (a
// supergroup with topics; DesignSystem2k17Entry.makeForum) in place of Telegram's list. The reference app of 2018 had
// no forums: the screen is its «беседа»'s bar over the Messages tab's rows. The dialog's blue bar: the back chevron,
// the forum's title ⌄ with «N участников» under it, the forum's round avatar at the right (its 2к17 settings «Беседа»,
// GroupSettings2k17Screen); a tap on the title opens the reference's title menu under the bar (TitleMenu2k17View):
// «Настройки беседы» (the same «Беседа»), nothing to Telegram. Under the bar the topics (ForumTopics2k17Data,
// ForumTopics2k17ListView) in the Messages tab's rows: the topic's icon (its custom emoji, Telegram's coloured bubble
// with the title's letter, General's «#») in the avatar's place, its title (a padlock before a closed topic's, a
// speaker after a muted one's), the time, the last message with its author's small avatar, or who is typing; the unread
// counter; pinned topics first, General among them. A tap on a topic opens it as the app opens a forum's topic
// (NavigateToChatController's forum thread open), which is the 2к17 dialog of the topic (DialogScreen2k17 with the
// topic's id) pushed over this list. While the account is not in the forum (a public forum seen from a link), a bar at
// the bottom offers to join it.
final class ForumTopics2k17Screen: ViewController, OldGramChatScreen {
    /// How often the status and the times are written again.
    private static let refreshInterval: Double = 30.0
    /// How long after a tap on a topic another tap is ignored (the topic opens once its thread's info is read).
    private static let topicOpenInterval: Double = 1.0

    let oldGramChatPeerId: EnginePeer.Id
    var oldGramChatThreadId: Int64? {
        return nil
    }

    private let context: AccountContext
    private let openTelegramForumImpl: OldGramOpenTelegramForum
    private let data: ForumTopics2k17Data

    private var peer: EnginePeer
    private var presentationData: PresentationData
    private var strings: ForumTopics2k17Strings
    private var networkState: AccountNetworkState = .online(proxy: nil)
    private var isMenuOpen = false
    private var isJoining = false
    /// When a topic was last tapped (CACurrentMediaTime).
    private var lastTopicOpenTime: Double?

    private var presentationDataDisposable: Disposable?
    private var networkStateDisposable: Disposable?
    private var refreshTimer: SwiftSignalKit.Timer?
    /// A topic being opened (its thread's info read first): a new tap takes its place.
    private let openTopicDisposable = MetaDisposable()
    private let joinDisposable = MetaDisposable()

    private var contentView: ForumTopics2k17ContentView?

    /// `peer` is a forum. `openTelegramForum` opens Telegram's own list of its topics (the hook's, bypassing this screen).
    init(context: AccountContext, peer: EnginePeer, openTelegramForum: @escaping OldGramOpenTelegramForum) {
        self.oldGramChatPeerId = peer.id
        self.context = context
        self.peer = peer
        self.openTelegramForumImpl = openTelegramForum
        self.data = ForumTopics2k17Data(context: context, peer: peer)
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ForumTopics2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder {
                self.presentationDataUpdated()
            }
        })
        self.networkStateDisposable = (context.account.networkState
        |> distinctUntilChanged
        |> deliverOnMainQueue).start(next: { [weak self] networkState in
            guard let self else {
                return
            }
            self.networkState = networkState
            self.updateBar()
        })

        self.data.listStateUpdated = { [weak self] state in
            self?.contentView?.listView.update(rows: state.rows, isLoading: state.isLoading)
        }
        self.data.headerUpdated = { [weak self] header in
            guard let self else {
                return
            }
            if let peer = header.peer {
                self.peer = peer
            }
            if !header.canJoin {
                self.isJoining = false
            }
            self.updateBar()
            self.updateJoinBar()
        }
        self.data.iconFilesUpdated = { [weak self] in
            guard let self else {
                return
            }
            self.contentView?.listView.update(iconFiles: self.data.iconFiles)
        }

        let refreshTimer = SwiftSignalKit.Timer(timeout: ForumTopics2k17Screen.refreshInterval, repeat: true, completion: { [weak self] in
            self?.data.refresh()
            self?.updateBar()
        }, queue: Queue.mainQueue())
        self.refreshTimer = refreshTimer
        refreshTimer.start()

        // A tap on the status bar scrolls the topics up.
        self.scrollToTop = { [weak self] in
            self?.contentView?.listView.scrollToTop(animated: true)
        }
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.networkStateDisposable?.dispose()
        self.refreshTimer?.invalidate()
        self.openTopicDisposable.dispose()
        self.joinDisposable.dispose()
    }

    override func displayNodeDidLoad() {
        let contentView = ForumTopics2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.titlePressed = { [weak self] in
            guard let self else {
                return
            }
            self.setMenuOpen(!self.isMenuOpen)
        }
        contentView.avatarPressed = { [weak self] in
            self?.openGroupSettings()
        }
        contentView.menuSelected = { [weak self] item in
            self?.menuItemSelected(item)
        }
        contentView.menuDismissRequested = { [weak self] in
            self?.setMenuOpen(false)
        }
        contentView.joinPressed = { [weak self] in
            self?.join()
        }
        contentView.listView.rowSelected = { [weak self] row in
            self?.openTopic(row.id)
        }
        contentView.listView.update(rows: self.data.listState.rows, isLoading: self.data.listState.isLoading)
        contentView.listView.update(iconFiles: self.data.iconFiles)

        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        self.updateBar()
        self.updateJoinBar()

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout, transition: transition)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // The times move on while a topic's dialog covers the list.
        self.data.refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        // A topic still being opened would come over another screen.
        self.openTopicDisposable.set(nil)
    }

    private func presentationDataUpdated() {
        // On a theme change Telegram's root gives the status bar the theme's style: this screen's bar is blue by day too.
        self.setStatusBarStyle(.White, animated: false)
        self.strings = ForumTopics2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        self.contentView?.update(presentationData: self.presentationData, strings: self.strings)
        self.updateBar()
        self.updateJoinBar()
        if self.isMenuOpen {
            self.contentView?.setMenu(isOpen: true, items: self.menuItems())
        }
    }

    // MARK: - The bar

    /// The forum's title, its member count (or the connection's state) and its avatar.
    private func updateBar() {
        guard let contentView = self.contentView else {
            return
        }
        let name = self.peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
        let status = self.strings.status(memberCount: self.data.header.memberCount, networkState: self.networkState)
        contentView.updateBar(peer: self.peer, name: name, status: status)
    }

    private func updateJoinBar() {
        self.contentView?.setJoinBar(isShown: self.data.header.canJoin, isBusy: self.isJoining)
    }

    // MARK: - The title's menu

    /// The title's menu (TitleMenu2k17View) opens under the bar, or closes.
    private func setMenuOpen(_ isOpen: Bool) {
        self.isMenuOpen = isOpen
        self.contentView?.setMenu(isOpen: isOpen, items: isOpen ? self.menuItems() : [])
    }

    /// The reference's group row only: the forum's attachments, notifications and history are its topics', in their
    /// dialogs.
    private func menuItems() -> [TitleMenu2k17Item] {
        return [
            TitleMenu2k17Item(id: ForumTopics2k17MenuItem.groupSettings.rawValue, title: self.strings.groupSettings, icon: .people, isChecked: false)
        ]
    }

    private func menuItemSelected(_ id: String) {
        guard let item = ForumTopics2k17MenuItem(rawValue: id) else {
            return
        }
        self.setMenuOpen(false)
        switch item {
        case .groupSettings:
            self.openGroupSettings()
        }
    }

    // MARK: - Opening

    /// The forum's «Беседа» (the avatar, the menu's «Настройки беседы»), pushed over the list, in place of Telegram's
    /// group info.
    private func openGroupSettings() {
        self.push(GroupSettings2k17Screen(context: self.context, peer: self.peer))
    }

    /// A topic, opened as the app opens a forum's topic: its thread's info is read, then the chat of the topic opens over
    /// this list (the app's open, which is the 2к17 dialog of the topic for an ordinary open).
    private func openTopic(_ threadId: Int64) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        // A second tap while the first one's topic is still being read would push a second dialog over the first.
        let now = CACurrentMediaTime()
        if let lastTopicOpenTime = self.lastTopicOpenTime, now - lastTopicOpenTime < ForumTopics2k17Screen.topicOpenInterval {
            return
        }
        self.lastTopicOpenTime = now
        self.openTopicDisposable.set(self.context.sharedContext.navigateToForumThread(context: self.context, peerId: self.peer.id, threadId: threadId, messageId: nil, navigationController: navigationController, activateInput: nil, scrollToEndIfExists: false, keepStack: .always, animated: true).start())
    }

    // MARK: - Joining

    /// Joins the forum; a forum whose admins approve members gets a request, said in a toast, and the bar stays.
    private func join() {
        if self.isJoining {
            return
        }
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        self.isJoining = true
        self.updateJoinBar()
        self.joinDisposable.set((self.context.engine.peers.joinChannel(peerId: self.peer.id, hash: nil)
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self else {
                return
            }
            if case .webView = result {
                // The forum asks for a step only Telegram's chat takes (a bot's check in a web view): its list, where
                // the join goes on.
                self.isJoining = false
                self.updateJoinBar()
                if let navigationController = self.navigationController as? NavigationController {
                    self.openTelegramForumImpl(navigationController)
                }
            }
        }, error: { [weak self] error in
            guard let self else {
                return
            }
            self.isJoining = false
            self.updateJoinBar()
            let text: String
            switch error {
            case .inviteRequestSent:
                text = self.strings.joinRequestSent
            case .tooMuchJoined:
                text = self.strings.tooManyChannels
            case .generic, .tooMuchUsers:
                text = self.strings.joinFailed
            }
            self.presentToast(text)
        }, completed: { [weak self] in
            guard let self else {
                return
            }
            // The bar goes once the membership is known (ForumTopics2k17Data's header).
            self.isJoining = false
            self.updateJoinBar()
        }))
    }

    private func presentToast(_ text: String) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }
}

// MARK: - The screen's view

/// The rows of the title's menu, their raw values the menu's item ids.
private enum ForumTopics2k17MenuItem: String {
    case groupSettings
}

/// The screen: the bar, the list under it, the join bar at the bottom while it is shown, the title's menu while it is
/// open.
private final class ForumTopics2k17ContentView: UIView {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: ForumTopics2k17Strings
    private var currentLayout: ContainerViewLayout?

    let listView: ForumTopics2k17ListView
    private let joinBar: ForumTopics2k17JoinBar
    private var showsJoinBar = false
    private let barView: UIView
    private let barSeparatorView: UIView
    private let backButton: MoreScreen2k17BarButton
    private let titleButton: ForumTopics2k17TitleButton
    private let avatarButton: ForumTopics2k17AvatarButton
    /// The title's menu, hidden while closed.
    private let menuView: TitleMenu2k17View
    /// The menu's rows while it is open (they stay on the panel while it closes).
    private var menuItems: [TitleMenu2k17Item] = []
    private var peer: EnginePeer?

    var backPressed: (() -> Void)?
    var titlePressed: (() -> Void)?
    var avatarPressed: (() -> Void)?
    /// A row of the menu was pressed: its id (ForumTopics2k17MenuItem's raw value).
    var menuSelected: ((String) -> Void)?
    var menuDismissRequested: (() -> Void)?
    var joinPressed: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: ForumTopics2k17Strings) {
        self.context = context
        self.presentationData = presentationData
        self.strings = strings

        self.listView = ForumTopics2k17ListView(context: context, theme: presentationData.theme, strings: MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode))
        self.joinBar = ForumTopics2k17JoinBar(frame: CGRect())
        self.joinBar.isHidden = true
        self.barView = UIView()
        self.barSeparatorView = UIView()
        self.barSeparatorView.isUserInteractionEnabled = false
        self.backButton = MoreScreen2k17BarButton()
        self.titleButton = ForumTopics2k17TitleButton()
        self.avatarButton = ForumTopics2k17AvatarButton()
        self.menuView = TitleMenu2k17View(frame: CGRect())

        super.init(frame: CGRect())

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.titleButton.pressed = { [weak self] in
            self?.titlePressed?()
        }
        self.avatarButton.pressed = { [weak self] in
            self?.avatarPressed?()
        }
        self.joinBar.pressed = { [weak self] in
            self?.joinPressed?()
        }
        self.menuView.itemSelected = { [weak self] id in
            self?.menuSelected?(id)
        }
        self.menuView.dimTapped = { [weak self] in
            self?.menuDismissRequested?()
        }

        self.addSubview(self.listView)
        self.addSubview(self.joinBar)
        // The title's menu over the list and the join bar, under the bar it slides out from under and the bar's hairline.
        self.addSubview(self.menuView)
        self.addSubview(self.barSeparatorView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, then the avatar, as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleButton)
        self.barView.addSubview(self.avatarButton)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData, strings: ForumTopics2k17Strings) {
        self.presentationData = presentationData
        self.strings = strings
        self.updateColors()
        self.menuView.update(items: self.menuItems, presentationData: presentationData)
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
    }

    func updateBar(peer: EnginePeer, name: String, status: String) {
        self.peer = peer
        let colors = moreScreen2k17Colors(theme: self.presentationData.theme)
        let barColors = forumTopics2k17BarColors(theme: self.presentationData.theme)
        self.titleButton.update(name: name, status: status, nameColor: colors.barForeground, statusColor: barColors.status, hint: self.strings.titleHint)
        self.avatarButton.update(context: self.context, theme: self.presentationData.theme, peer: peer, accessibilityLabel: self.strings.groupSettings)
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
    }

    /// The join bar at the bottom, or none; `isBusy` while a join is on its way.
    func setJoinBar(isShown: Bool, isBusy: Bool) {
        self.joinBar.isBusy = isBusy
        if self.showsJoinBar == isShown {
            return
        }
        self.showsJoinBar = isShown
        self.joinBar.isHidden = !isShown
        if let currentLayout = self.currentLayout {
            self.layoutList(layout: currentLayout, transition: .animated(duration: 0.2, curve: .easeInOut))
        }
    }

    // MARK: The title's menu

    /// The title's menu opens under the bar with `items`, or takes them while it is open; or it closes (`items` are not
    /// used then: the rows stay on the panel while it goes).
    func setMenu(isOpen: Bool, items: [TitleMenu2k17Item]) {
        self.titleButton.isOpen = isOpen
        if isOpen {
            self.menuItems = items
            self.menuView.update(items: items, presentationData: self.presentationData)
        }
        self.menuView.setOpen(isOpen, animated: true, completion: nil)
    }

    /// The menu over the whole screen, its panel from the bar's bottom edge.
    private func layoutMenu(layout: ContainerViewLayout) {
        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        self.menuView.frame = CGRect(origin: CGPoint(), size: layout.size)
        self.menuView.updateLayout(size: layout.size, top: barHeight, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
    }

    // MARK: Layout

    func update(layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        self.currentLayout = layout
        self.layoutBar(layout: layout)
        self.layoutList(layout: layout, transition: transition)
        self.layoutMenu(layout: layout)
    }

    /// The bar as the dialog's group bar: the back chevron, the title and the status centred right of the middle and cut
    /// short before the avatar, the avatar at the right, the hairline under it.
    private func layoutBar(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right
        let tokens = Tokens2k17.DialogBar.self

        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)
        self.barSeparatorView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: UIScreenPixel)

        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        let avatarCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - tokens.avatarRightInset - tokens.avatarSize / 2.0
        let avatarCenterY = statusBarHeight + tokens.avatarCenterY
        let avatarTapSize = tokens.avatarTapSize
        self.avatarButton.frame = CGRect(x: moreScreen2k17Round(avatarCenterX - avatarTapSize / 2.0), y: moreScreen2k17Round(avatarCenterY - avatarTapSize / 2.0), width: avatarTapSize, height: avatarTapSize)
        let avatarMinX = avatarCenterX - tokens.avatarSize / 2.0

        let titleMinX = backFrame.maxX + tokens.titleSideSpacing
        let titleMaxX = avatarMinX - tokens.titleSideSpacing
        let available = max(0.0, titleMaxX - titleMinX)
        let centerX = (leftInset + size.width - rightInset) / 2.0 + tokens.titleCenterOffset
        // Centred on the screen; a long title is cut short as far from the middle on both sides.
        let halfWidth = min(centerX - titleMinX, avatarMinX - tokens.groupTitleAvatarSpacing - centerX)
        self.titleButton.nameLineMaxWidth = max(0.0, halfWidth * 2.0)
        let titleWidth = min(self.titleButton.contentWidth, available)
        var titleX = centerX - titleWidth / 2.0
        titleX = min(titleX, titleMaxX - titleWidth)
        titleX = max(titleX, titleMinX)
        self.titleButton.frame = CGRect(x: moreScreen2k17Round(titleX), y: statusBarHeight, width: titleWidth, height: Tokens2k17.More.barHeight)
    }

    /// The list from the bar's bottom edge to the screen's bottom, its end clear of the home indicator's area and of the
    /// join bar, which spans the bottom edge's strip over that area.
    private func layoutList(layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        let size = layout.size
        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        let safeBottom = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        var listBottomInset = safeBottom
        if self.showsJoinBar {
            let joinHeight = Tokens2k17.Forum.joinBarHeight
            let sideInsets = layout.bottomEdgeSideInsets()
            let joinFrame = CGRect(x: sideInsets.left, y: size.height - safeBottom - joinHeight, width: max(0.0, size.width - sideInsets.left - sideInsets.right), height: joinHeight + safeBottom)
            transition.updateFrame(view: self.joinBar, frame: joinFrame)
            listBottomInset += joinHeight
        }
        let listFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        transition.updateFrame(view: self.listView, frame: listFrame)
        self.listView.update(size: listFrame.size, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: listBottomInset)
    }

    private func updateColors() {
        let theme = self.presentationData.theme
        let colors = moreScreen2k17Colors(theme: theme)
        let barColors = forumTopics2k17BarColors(theme: theme)
        self.barView.backgroundColor = colors.barBackground
        self.barSeparatorView.backgroundColor = barColors.separator
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.strings.back)
        self.listView.update(theme: theme, strings: MessagesScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode), emptyText: self.strings.noTopics)
        self.joinBar.update(title: self.strings.join, colors: postComments2k17Colors(theme: theme))
        if let peer = self.peer {
            self.avatarButton.update(context: self.context, theme: theme, peer: peer, accessibilityLabel: self.strings.groupSettings)
        }
    }
}

/// The dialog's bar colours (its status and hairline) for `theme`.
private func forumTopics2k17BarColors(theme: PresentationTheme) -> Tokens2k17.DialogBar.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.DialogBar.night : Tokens2k17.DialogBar.day
}
