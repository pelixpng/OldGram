import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramUIPreferences
import UIKitRuntimeUtils
import OldGramDesignSystemCore

// OldGram: the 2к17 Messages tab (Сообщения), the middle one, as the reference's dialogs of 2017: the More tab's blue bar with the
// title and a compose glyph on the right (Telegram's New Message screen), Friends' grey band with the round search field,
// then the chats, one 71 pt row each (MessagesRow2k17Cell): the archive first if Telegram's archive has chats, then the
// pinned chats, then the others, newest first, without channels and the Replies chat, as the tab had them while it was
// Telegram's own list. The rows are MessagesFeed2k17's, the search's MessagesSearchFeed2k17's, laid out by the content
// view (MessagesScreen2k17ContentView). Telegram's root chat list stays alive off screen behind this tab
// (OldGramRootTabs.chatListHostIndex): this tab shows its tab bar item's badge, the unread count without channels and
// Replies, and searches where the root would have searched in it (OldGramChatsSearchHost). Since that list is never on
// screen, this tab gives Telegram's history preload its top chats itself. A row opens its chat as Telegram's list opens
// one (a forum's topics, Saved Messages, a community's screen and the archive's own chat list included); a found message
// opens its chat at it. The swipes read or mark unread, mute or unmute, and delete or leave (after an action sheet). A tap
// on the selected tab's item, or on the status bar, ends a search and scrolls the dialogs to their top. Metrics and
// colours are in Tokens2k17.Messages, the glyphs in MessagesIcon2k17, the texts in MessagesScreen2k17Strings.
// OldGram: the title «Сообщения ⌄» opens a menu with two switches, both off at first (MessagesSettings2k17): "Папки",
// Telegram's chat folders as tabs under the band (MessagesFolders2k17; a tab shows that folder's chats, "Настроить папки"
// and "Создать папку" open Telegram's folder settings), and "Каналы", channels among the dialogs, in the folders and in
// the archive. The tab's badge stays without channels.
public final class MessagesScreen2k17: ViewController, OldGramChatsSearchHost {
    private let context: AccountContext
    /// Telegram's root chat list's tab bar item, whose badge this tab shows.
    private let chatListTabBarItem: UITabBarItem
    private var badgeListenerKey: Int?

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    /// The dialogs, and the search behind the band's field.
    private let feed: MessagesFeed2k17
    private let searchFeed: MessagesSearchFeed2k17
    /// The top chats given for Telegram's history preload, as Telegram's list gives them while it is on screen.
    private let preloadItems = ValuePromise<Set<ChatHistoryPreloadItem>>(Set(), ignoreRepeated: true)
    /// A search the root asked for (oldGramActivateSearch) before the tab could show it: the field needs a window for
    /// the keyboard to come up. It is started as the tab appears.
    private var pendingSearchQuery: String?

    private var contentView: MessagesScreen2k17ContentView?

    /// OldGram: the account's folders while the menu's "Папки" is on, and the one shown (nil: All Chats).
    private var folders: MessagesFolders2k17?
    private var selectedFolderId: Int32?
    private var isMenuOpen: Bool = false

    /// `chatListController` is Telegram's root chat list, kept off screen by the root. This tab shows its tab bar item's
    /// badge (the unread count without channels and Replies, `oldGramHidesChannels`).
    public init(context: AccountContext, chatListController: ViewController) {
        self.context = context
        self.chatListTabBarItem = chatListController.tabBarItem
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.feed = MessagesFeed2k17(context: context, showsChannels: MessagesSettings2k17.showsChannels, folder: nil)
        self.searchFeed = MessagesSearchFeed2k17(context: context)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White
        // The tab bar controller is ready only once every tab's item has an image. TabBar2k17 draws its own icons;
        // this one is for Telegram's bar.
        self.tabBarItem.image = TabBar2k17Icon.messages.image(color: UIColor.black).withRenderingMode(.alwaysTemplate)
        self.updateTabBarItemTitle()

        // The chat list's badge (its unread count, without channels and Replies) shows on this tab, the list being
        // behind it, as the More tab shows the settings' badge.
        self.tabBarItem.badgeValue = self.chatListTabBarItem.badgeValue
        self.tabBarItem.accessibilityValue = self.chatListTabBarItem.accessibilityValue
        self.badgeListenerKey = UITabBarItem_addSetBadgeListener(self.chatListTabBarItem, { [weak self] value in
            guard let self else {
                return
            }
            self.tabBarItem.badgeValue = value
            // The list sets the badge's description for VoiceOver right after the badge, in the same turn of the main
            // queue.
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }
                self.tabBarItem.accessibilityValue = self.chatListTabBarItem.accessibilityValue
            }
        })

        // A tap on the selected tab's item, or on the status bar: the title's menu closes, a search ends, and the dialogs
        // scroll to their top.
        self.scrollToTop = { [weak self] in
            guard let self else {
                return
            }
            if self.isMenuOpen {
                self.setMenuOpen(false)
            }
            self.contentView?.scrollToTop()
        }

        // Telegram's list gives the history preload its top chats only while it is on screen, which it never is behind
        // this tab: the dialogs' top chats are given instead, under the same conditions (preloads enabled, background
        // downloads allowed by the energy settings), as ChatListControllerNode does.
        let enablePreload = context.sharedContext.automaticMediaDownloadSettings
        |> map { settings -> Bool in
            return settings.energyUsageSettings.autodownloadInBackground
        }
        |> distinctUntilChanged
        context.account.viewTracker.chatListPreloadItems.set(combineLatest(queue: .mainQueue(), context.sharedContext.enablePreloads.get(), self.preloadItems.get(), enablePreload)
        |> map { enablePreloads, preloadItems, enablePreload -> Set<ChatHistoryPreloadItem> in
            if !enablePreloads || !enablePreload {
                return Set()
            }
            return preloadItems
        })

        self.feed.stateUpdated = { [weak self] state in
            self?.feedStateUpdated(state)
        }
        self.searchFeed.stateUpdated = { [weak self] state in
            self?.contentView?.update(searchState: state)
        }
        // A list that came before the closure was set.
        self.preloadItems.set(self.feed.state.preloadItems)

        if MessagesSettings2k17.showsFolders {
            self.startFolders()
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                self.presentationDataUpdated()
            }
        })
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        if let badgeListenerKey = self.badgeListenerKey {
            self.chatListTabBarItem.removeSetBadgeListener(badgeListenerKey)
        }
    }

    override public func displayNodeDidLoad() {
        self.displayNode.backgroundColor = messagesScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = MessagesScreen2k17ContentView(context: self.context, presentationData: self.presentationData, feedState: self.feed.state, searchState: self.searchFeed.state, composePressed: { [weak self] in
            self?.openCompose()
        }, titlePressed: { [weak self] in
            guard let self else {
                return
            }
            self.setMenuOpen(!self.isMenuOpen)
        }, menuFoldersChanged: { [weak self] value in
            self?.setShowsFolders(value)
        }, menuChannelsChanged: { [weak self] value in
            self?.setShowsChannels(value)
        }, editFoldersPressed: { [weak self] in
            self?.openFolderSettings()
        }, menuDismissRequested: { [weak self] in
            self?.setMenuOpen(false)
        }, folderSelected: { [weak self] index in
            self?.selectFolder(index: index)
        }, queryChanged: { [weak self] query in
            self?.searchQueryChanged(query)
        }, rowSelected: { [weak self] row in
            self?.open(row: row)
        }, deleteSelected: { [weak self] row in
            self?.delete(row: row)
        }, muteSelected: { [weak self] row in
            self?.toggleMuted(row: row)
        }, readSelected: { [weak self] row in
            self?.toggleRead(row: row)
        }, dialogsNearEnd: { [weak self] in
            self?.feed.loadMore()
        }, searchNearEnd: { [weak self] in
            self?.searchFeed.loadMore()
        })
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        self.updateFolderTabs()

        super.displayNodeDidLoad()
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // As the tab is selected, or the screens over it are popped: who is online and the times («вчера», a date) are
        // counted from now.
        self.feed.refresh()
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // A search the root asked for while the tab was not on screen yet.
        self.applyPendingSearch()
    }

    override public func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // Another tab is selected, or a screen is pushed over this one: the search's keyboard goes, its text stays for
        // the return; the title's menu closes.
        self.contentView?.endSearchEditing()
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
    }

    /// The root's search (the "Search" quick action, a music artist's search, a `tg://` link), sent here in place of
    /// Telegram's chat list, which is off screen: the band's field with `query` in it and the keyboard up.
    public func oldGramActivateSearch(query: String?) {
        self.pendingSearchQuery = query ?? ""
        self.applyPendingSearch()
    }

    /// The tab bar asks the tab to search (Display's ViewController), as it asks Telegram's chat list.
    override public func tabBarActivateSearch() {
        self.oldGramActivateSearch(query: nil)
    }

    /// Starts the search the root asked for, once the field is in a window; until then it waits for viewDidAppear.
    private func applyPendingSearch() {
        guard let query = self.pendingSearchQuery, let contentView = self.contentView, contentView.window != nil else {
            return
        }
        self.pendingSearchQuery = nil
        contentView.beginSearch(query: query)
    }

    private func feedStateUpdated(_ state: MessagesFeedState2k17) {
        self.preloadItems.set(state.preloadItems)
        guard let contentView = self.contentView else {
            return
        }
        contentView.update(feedState: state)
        // «Диалоги» are the loaded dialogs that match: they follow the dialogs while a search is shown.
        let query = contentView.searchQuery
        if !query.isEmpty {
            self.searchFeed.update(query: query, dialogs: state.rows)
        }
    }

    /// The band's text changed (trimmed): the search follows it, "" ending it.
    private func searchQueryChanged(_ query: String) {
        self.searchFeed.update(query: query, dialogs: self.feed.state.rows)
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the tab bar the theme's status bar (TelegramRootController),
        // dark by day, whatever the tab: this tab's bar is blue by day too, so while it is the current tab the white one
        // goes back on the tab bar, as the More tab does. The root's subscription to the presentation data is older than
        // this one, so it has run by now.
        self.setStatusBarStyle(.White, animated: false)
        self.updateTabBarItemTitle()
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = messagesScreen2k17Colors(theme: self.presentationData.theme).background
        }
        self.contentView?.update(presentationData: self.presentationData)
    }

    /// OldGram: the title's menu opens or closes.
    private func setMenuOpen(_ isOpen: Bool) {
        self.isMenuOpen = isOpen
        self.contentView?.setMenu(isOpen: isOpen, showsFolders: MessagesSettings2k17.showsFolders, showsChannels: MessagesSettings2k17.showsChannels)
    }

    /// OldGram: the menu's "Папки": the folder tabs come (All Chats shown first) or go (back to all chats).
    private func setShowsFolders(_ showsFolders: Bool) {
        MessagesSettings2k17.showsFolders = showsFolders
        self.selectedFolderId = nil
        if showsFolders {
            self.startFolders()
        } else {
            self.folders = nil
        }
        self.feed.update(showsChannels: MessagesSettings2k17.showsChannels, folder: nil)
        self.updateFolderTabs()
        if self.isMenuOpen {
            // "Настроить папки" comes or goes.
            self.contentView?.setMenu(isOpen: true, showsFolders: showsFolders, showsChannels: MessagesSettings2k17.showsChannels)
        }
    }

    /// OldGram: the menu's "Каналы": the dialogs (and the folder shown) with or without channels.
    private func setShowsChannels(_ showsChannels: Bool) {
        MessagesSettings2k17.showsChannels = showsChannels
        self.feed.update(showsChannels: showsChannels, folder: self.selectedFolder?.data)
    }

    private func startFolders() {
        let folders = MessagesFolders2k17(context: self.context)
        folders.updated = { [weak self] in
            self?.foldersUpdated()
        }
        self.folders = folders
    }

    /// The folder shown, nil for All Chats.
    private var selectedFolder: MessagesFolder2k17? {
        guard let selectedFolderId = self.selectedFolderId, let folders = self.folders?.folders else {
            return nil
        }
        return folders.first(where: { $0.id == selectedFolderId })
    }

    /// The folders changed (added, removed, renamed, their chats or rules edited, their unread counts): the folder shown
    /// is shown as it is now, or All Chats if it is gone.
    private func foldersUpdated() {
        if self.selectedFolderId != nil && self.selectedFolder == nil {
            self.selectedFolderId = nil
        }
        self.feed.update(showsChannels: MessagesSettings2k17.showsChannels, folder: self.selectedFolder?.data)
        self.updateFolderTabs()
    }

    /// A folder tab: its chats.
    private func selectFolder(index: Int) {
        guard let folders = self.folders?.folders, index < folders.count else {
            return
        }
        let folder = folders[index]
        if folder.id == self.selectedFolderId {
            self.contentView?.scrollToTop()
            return
        }
        self.selectedFolderId = folder.id
        self.feed.update(showsChannels: MessagesSettings2k17.showsChannels, folder: folder.data)
        self.updateFolderTabs()
    }

    private func updateFolderTabs() {
        guard let contentView = self.contentView else {
            return
        }
        guard let folders = self.folders?.folders else {
            contentView.update(folders: nil, selectedIndex: 0)
            return
        }
        let selectedIndex = folders.firstIndex(where: { $0.id == self.selectedFolderId }) ?? 0
        contentView.update(folders: folders, selectedIndex: selectedIndex)
    }

    /// OldGram: Telegram's folder settings (create, edit, order, recommended folders), pushed over the tabs.
    private func openFolderSettings() {
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        navigationController.pushViewController(self.context.sharedContext.makeFilterSettingsController(context: self.context, modal: false, scrollToTags: false, dismissed: nil))
    }

    /// The tab's name, which is what VoiceOver says for it.
    private func updateTabBarItemTitle() {
        let title = TabBar2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).name(of: .messages)
        if self.tabBarItem.title != title {
            self.tabBarItem.title = title
        }
    }

    /// The compose glyph: Telegram's New Message screen (new group, secret chat, contact, channel, then the contacts),
    /// pushed over the tabs as Telegram's list pushes it (ChatListControllerImpl.composePressed); a frozen account's
    /// explanation in its place. Nothing is pushed while a New Message screen is on the stack already.
    private func openCompose() {
        self.contentView?.endSearchEditing()
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        if self.context.isFrozen {
            navigationController.pushViewController(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        if navigationController.viewControllers.contains(where: { $0 is ComposeController }) {
            return
        }
        navigationController.pushViewController(self.context.sharedContext.makeComposeController(context: self.context))
    }

    /// A row: what it opens, on the root's stack, as Telegram's list opens it. A chat replaces whatever is pushed over the
    /// tabs (`keepStack` .default), and on a wide layout shows in the detail pane without animation; a forum's topics,
    /// Saved Messages' chats and a monoforum are NavigateToChatController's to open. The archive is Telegram's own chat
    /// list for it, without channels as this tab is. A found message opens its chat (or its forum topic) at it.
    private func open(row: MessagesRow2k17) {
        self.contentView?.endSearchEditing()
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        var isRegular = false
        if let layout = self.currentlyAppliedLayout, case .regular = layout.metrics.widthClass {
            isRegular = true
        }
        switch row.target {
        case let .chat(peer, activateInput):
            self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), activateInput: activateInput ? .text : nil, scrollToEndIfExists: isRegular, animated: !isRegular, options: .removeOnMasterDetails, parentGroupId: EngineChatList.Group.root._asGroup()))
        case .archive:
            let controller = self.context.sharedContext.makeChatListController(context: self.context, location: .chatList(groupId: .archive), controlsHistoryPreload: false, hideNetworkActivityStatus: false, previewing: false, enableDebugActions: false, isSideList: false)
            // The archive's chats as this tab's: no Replies chat, and no channels unless the menu shows them (the screens
            // it opens follow it).
            controller.oldGramHidesChannels = !MessagesSettings2k17.showsChannels
            controller.navigationPresentation = .master
            navigationController.pushViewController(controller)
        case let .message(peer, messageId, threadId):
            if case let .channel(channel) = peer, channel.flags.contains(.isForum), let threadId {
                let _ = self.context.sharedContext.navigateToForumThread(context: self.context, peerId: peer.id, threadId: threadId, messageId: messageId, navigationController: navigationController, activateInput: nil, scrollToEndIfExists: false, keepStack: .default, animated: true).startStandalone()
            } else {
                // As a reply opens from the Notifications tab (NotificationsOpener2k17), the message highlighted.
                self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), subject: .message(id: .id(messageId), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false)))
            }
        case let .community(communityId):
            let controller = self.context.sharedContext.makeCommunityViewScreen(context: self.context, communityId: communityId, mode: .fullscreen)
            controller.navigationPresentation = .master
            navigationController.pushViewController(controller)
        }
    }

    /// The trailing «Удалить»: Telegram's action sheet with the chat's title, «Удалить диалог» (a private chat, a bot, a
    /// secret chat) or «Покинуть группу» (a group: its creator is offered nothing more than leaving it), and Cancel.
    /// The chat is removed for the account only (a secret chat ends without its history being removed for the other
    /// side), at once, without Telegram's undo toast.
    private func delete(row: MessagesRow2k17) {
        guard case let .peer(peerId) = row.id, let kind = row.actions.delete else {
            return
        }
        self.contentView?.endSearchEditing()
        let strings = MessagesScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let title: String
        switch kind {
        case .deleteChat:
            title = strings.deleteChat
        case .leaveGroup:
            title = strings.leaveGroup
        }
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: row.title, parseMarkdown: false),
                ActionSheetButtonItem(title: title, color: .destructive, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    guard let self else {
                        return
                    }
                    let _ = self.context.engine.peers.removePeerChat(peerId: peerId, reportChatSpam: false, deleteGloballyIfPossible: false).startStandalone()
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// The trailing «Выкл. звук» / «Вкл. звук»: Telegram's toggle (a secret chat's is its user's), as its list's swipe.
    private func toggleMuted(row: MessagesRow2k17) {
        guard case let .peer(peerId) = row.id, row.actions.isMuted != nil else {
            return
        }
        let _ = self.context.engine.peers.togglePeerMuted(peerId: peerId, threadId: nil).startStandalone()
    }

    /// The leading «Прочитано» / «Не прочитано»: an unread chat is read to its end (its unread mark and mentions too),
    /// a read one is marked unread.
    private func toggleRead(row: MessagesRow2k17) {
        guard case let .peer(peerId) = row.id, let isUnread = row.actions.isUnread else {
            return
        }
        let _ = self.context.engine.messages.togglePeersUnreadMarkInteractively(peerIds: [peerId], setToValue: !isUnread).startStandalone()
    }
}

/// The Messages tab's colours for `theme`: night for a dark theme, day otherwise.
func messagesScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Messages.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Messages.night : Tokens2k17.Messages.day
}
