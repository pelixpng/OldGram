import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import SwiftSignalKit
import TelegramPresentationData
import AccountContext
import ProfileScreen
import ContactListUI
import CallListUI
import ChatListUI
import SettingsUI
import AppBundle
import DatePickerNode
import DebugSettingsUI
import TabBarUI
import WallpaperBackgroundNode
import ChatPresentationInterfaceState
import CameraScreen
import MediaEditorScreen
import LegacyComponents
import LegacyMediaPickerUI
import LegacyCamera
import ChatMediaSend
import AvatarNode
import LocalMediaResources
import ImageCompression
import TextFormat
import MediaEditor
import MediaEditorBottomControls
import PeerInfoScreen
import PeerInfoStoryGridScreen
import ShareWithPeersScreen
import ChatEmptyNode
import NewsScreen
// OldGram: the chosen design system's own tabs.
import OldGramDesignSystemCore

private class DetailsChatPlaceholderNode: ASDisplayNode, NavigationDetailsPlaceholderNode {
    private var presentationData: PresentationData
    private var presentationInterfaceState: ChatPresentationInterfaceState
    
    let wallpaperBackgroundNode: WallpaperBackgroundNode
    let emptyNode: ChatEmptyNode
    
    init(context: AccountContext) {
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationInterfaceState = ChatPresentationInterfaceState(chatWallpaper: self.presentationData.chatWallpaper, theme: self.presentationData.theme, preferredGlassType: .default, strings: self.presentationData.strings, dateTimeFormat: self.presentationData.dateTimeFormat, nameDisplayOrder: self.presentationData.nameDisplayOrder, limitsConfiguration: context.currentLimitsConfiguration.with { $0 }, fontSize: self.presentationData.chatFontSize, bubbleCorners: self.presentationData.chatBubbleCorners, accountPeerId: context.account.peerId, mode: .standard(.default), chatLocation: .peer(id: context.account.peerId), subject: nil, greetingData: nil, pendingUnpinnedAllMessages: false, activeGroupCallInfo: nil, hasActiveGroupCall: false, threadData: nil, isGeneralThreadClosed: nil, replyMessage: nil, accountPeerColor: nil, businessIntro: nil)
        
        self.wallpaperBackgroundNode = createWallpaperBackgroundNode(context: context, forChatDisplay: true, useSharedAnimationPhase: true)
        self.emptyNode = ChatEmptyNode(context: context, interaction: nil)
        
        super.init()
        
        self.addSubnode(self.wallpaperBackgroundNode)
        self.addSubnode(self.emptyNode)
    }
    
    func updatePresentationData(_ presentationData: PresentationData) {
        self.presentationData = presentationData
        let preferredGlassType = self.presentationInterfaceState.preferredGlassType
        self.presentationInterfaceState = ChatPresentationInterfaceState(chatWallpaper: self.presentationData.chatWallpaper, theme: self.presentationData.theme, preferredGlassType: preferredGlassType, strings: self.presentationData.strings, dateTimeFormat: self.presentationData.dateTimeFormat, nameDisplayOrder: self.presentationData.nameDisplayOrder, limitsConfiguration: self.presentationInterfaceState.limitsConfiguration, fontSize: self.presentationData.chatFontSize, bubbleCorners: self.presentationData.chatBubbleCorners, accountPeerId: self.presentationInterfaceState.accountPeerId, mode: .standard(.default), chatLocation: self.presentationInterfaceState.chatLocation, subject: nil, greetingData: nil, pendingUnpinnedAllMessages: false, activeGroupCallInfo: nil, hasActiveGroupCall: false, threadData: nil, isGeneralThreadClosed: nil, replyMessage: nil, accountPeerColor: nil, businessIntro: nil)
        
        self.wallpaperBackgroundNode.update(wallpaper: presentationData.chatWallpaper, animated: false)
    }
    
    func updateLayout(size: CGSize, needsTiling: Bool, transition: ContainedViewLayoutTransition) {
        let contentBounds = CGRect(origin: .zero, size: size)
        self.wallpaperBackgroundNode.updateLayout(size: size, displayMode: needsTiling ? .aspectFit : .aspectFill, transition: transition)
        transition.updateFrame(node: self.wallpaperBackgroundNode, frame: contentBounds)
        
        self.emptyNode.updateLayout(interfaceState: self.presentationInterfaceState, subject: .detailsPlaceholder, loadingNode: nil, backgroundNode: self.wallpaperBackgroundNode, size: contentBounds.size, insets: .zero, leftInset: 0.0, rightInset: 0.0, transition: transition)
        transition.updateFrame(node: self.emptyNode, frame: CGRect(origin: .zero, size: size))
        self.emptyNode.update(rect: contentBounds, within: contentBounds.size, transition: transition)
    }
}

public final class TelegramRootController: NavigationController, TelegramRootControllerInterface {
    private let context: AccountContext
    
    public var rootTabController: TabBarController?
    
    public var contactsController: ContactsController?
    private weak var pushedContactsController: ContactsController?
    public var callListController: CallListController?
    public var chatListController: ChatListController?
    public var accountSettingsController: PeerInfoScreen?
    public var newsController: NewsScreen?
    
    // OldGram: the design system's own tabs (`oldGramApplyDesignSystem`) while they are on the root tab bar.
    private var oldGramRootTabs: OldGramRootTabs?
    
    /// OldGram: whether Telegram's chat list is kept off screen while a design system's tab stands in for it
    /// (`OldGramRootTabs.chatListHostIndex`: 2к17's Messages). It is then no tab: it has no window and no navigation
    /// controller, so nothing it would present or push is seen, and what would show it goes to that tab instead.
    public var oldGramChatListIsHosted: Bool {
        return self.oldGramRootTabs?.chatListHostIndex != nil
    }
    
    private var permissionsDisposable: Disposable?
    private var presentationDataDisposable: Disposable?
    private var presentationData: PresentationData
    
    private var detailsPlaceholderNode: DetailsChatPlaceholderNode?
    
    private var applicationInFocusDisposable: Disposable?
    private var storyUploadEventsDisposable: Disposable?
    
    override public var minimizedContainer: MinimizedContainer? {
        didSet {
            self.minimizedContainer?.navigationController = self
            self.minimizedContainerUpdated(self.minimizedContainer)
        }
    }
    
    public var minimizedContainerUpdated: (MinimizedContainer?) -> Void = { _ in }
        
    public init(context: AccountContext) {
        self.context = context
        
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        
        super.init(mode: .automaticMasterDetail, theme: NavigationControllerTheme(presentationTheme: self.presentationData.theme))
        
        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).startStrict(next: { [weak self] presentationData in
            if let strongSelf = self {
                strongSelf.detailsPlaceholderNode?.updatePresentationData(presentationData)
                
                let previousTheme = strongSelf.presentationData.theme
                strongSelf.presentationData = presentationData
                if previousTheme !== presentationData.theme {
                    (strongSelf.rootTabController as? TabBarControllerImpl)?.updateTheme(theme: presentationData.theme)
                    strongSelf.rootTabController?.statusBar.statusBarStyle = presentationData.theme.rootController.statusBarStyle.style
                }
            }
        })
        
        if context.sharedContext.applicationBindings.isMainApp {
            self.applicationInFocusDisposable = (context.sharedContext.applicationBindings.applicationIsActive
            |> distinctUntilChanged
            |> deliverOn(Queue.mainQueue())).startStrict(next: { value in
                context.sharedContext.mainWindow?.setForceBadgeHidden(!value)
            })
            
            self.storyUploadEventsDisposable = (context.engine.messages.allStoriesUploadEvents()
            |> deliverOnMainQueue).startStrict(next: { [weak self] event in
                guard let self else {
                    return
                }
                let (stableId, id) = event
                moveStorySource(engine: self.context.engine, peerId: self.context.account.peerId, from: Int64(stableId), to: Int64(id))
            })
        }
    }
    
    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        self.permissionsDisposable?.dispose()
        self.presentationDataDisposable?.dispose()
        self.applicationInFocusDisposable?.dispose()
        self.storyUploadEventsDisposable?.dispose()
    }
    
    public func getContactsController() -> ViewController? {
        if let contactsController = self.contactsController, let rootTabController = self.rootTabController, rootTabController.controllers.contains(where: { $0 === contactsController }) {
            return contactsController
        }
        return self.pushedContactsController
    }
    
    public func getChatsController() -> ViewController? {
        // OldGram: while a design system's tab stands in for the chat list (2к17's Messages), that tab is the chats'
        // screen: a link's search (`tabBarActivateSearch`) reaches it, and callers that need Telegram's list itself
        // (`as? ChatListController`) find none, as they would find no list on screen.
        if let hostIndex = self.oldGramRootTabs?.chatListHostIndex, let rootTabController = self.rootTabController, hostIndex < rootTabController.controllers.count {
            return rootTabController.controllers[hostIndex]
        }
        return self.chatListController
    }
    
    public func getSettingsController() -> ViewController? {
        return self.accountSettingsController
    }
    
    public func getPrivacySettings() -> Promise<AccountPrivacySettings?>? {
        return self.accountSettingsController?.privacySettings
    }
    
    public func getNotificationExceptions() -> Promise<NotificationExceptionsList?>? {
        return self.accountSettingsController?.notificationExceptions
    }
    
    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        let needsRootWallpaperBackgroundNode: Bool
        if case .regular = layout.metrics.widthClass {
            needsRootWallpaperBackgroundNode = true
        } else {
            needsRootWallpaperBackgroundNode = false
        }
        
        if needsRootWallpaperBackgroundNode {
            let detailsPlaceholderNode: DetailsChatPlaceholderNode
            if let current = self.detailsPlaceholderNode {
                detailsPlaceholderNode = current
            } else {
                detailsPlaceholderNode = DetailsChatPlaceholderNode(context: self.context)
                detailsPlaceholderNode.wallpaperBackgroundNode.update(wallpaper: self.presentationData.chatWallpaper, animated: false)
                self.detailsPlaceholderNode = detailsPlaceholderNode
            }
            self.updateDetailsPlaceholderNode(detailsPlaceholderNode)
        } else if let _ = self.detailsPlaceholderNode {
            self.detailsPlaceholderNode = nil
            self.updateDetailsPlaceholderNode(nil)
        }
    
        super.containerLayoutUpdated(layout, transition: transition)
        
        // OldGram: the legacy chat list (v1) kept off screen (`oldGramChatListIsHosted`) is laid out with the root, as a
        // tab in the background is: a list never laid out queues every update without bound (ChatListNode's first
        // transition waits for a layout). The v2 list keeps only its latest update and needs none.
        if self.oldGramChatListIsHosted, let chatListController = self.chatListController as? ChatListControllerImpl {
            chatListController.containerLayoutUpdated(layout, transition: .immediate)
        }
    }
    
    public func addRootControllers(showCallsTab: Bool, showNewsTab: Bool) {
        let tabBarController = TabBarControllerImpl(theme: self.presentationData.theme, strings: self.presentationData.strings)
        tabBarController.navigationPresentation = .master
        // The server's killswitch for swipes between tabs: any value turns them off, from the next swipe on.
        tabBarController.swipesBetweenTabsDisabled = { [weak self] in
            guard let self else {
                return false
            }
            return self.context.getAppConfigValue("ios_killswitch_disable_tab_swipe") != nil
        }
        let chatListController = self.context.sharedContext.makeChatListController(context: self.context, location: .chatList(groupId: .root), controlsHistoryPreload: true, hideNetworkActivityStatus: false, previewing: false, enableDebugActions: !GlobalExperimentalSettings.isAppStoreBuild, isSideList: false)
        if let sharedContext = self.context.sharedContext as? SharedAccountContextImpl {
            chatListController.tabBarItem.badgeValue = sharedContext.switchingData.chatListBadge
            chatListController.tabBarItem.accessibilityValue = sharedContext.switchingData.chatListBadgeAccessibilityValue
        }
        let callListController = CallListController(context: self.context, mode: .tab)
        // Created even when hidden, like the calls tab: `updateRootControllers` shows and hides it.
        let newsController = NewsScreen(context: self.context)
        
        var controllers: [ViewController] = []
        
        let contactsController = ContactsController(context: self.context)
        contactsController.switchToChatsController = {  [weak self] in
            self?.openChatsController(activateSearch: false)
        }
        if !showNewsTab {
            controllers.append(contactsController)
        }
        
        if showCallsTab {
            controllers.append(callListController)
        }
        if showNewsTab {
            controllers.append(newsController)
        }
        controllers.append(chatListController)
        
        var restoreSettignsController: (ViewController & SettingsController)?
        if let sharedContext = self.context.sharedContext as? SharedAccountContextImpl {
            restoreSettignsController = sharedContext.switchingData.settingsController
        }
        restoreSettignsController?.updateContext(context: self.context)
        if let sharedContext = self.context.sharedContext as? SharedAccountContextImpl {
            sharedContext.switchingData = (nil, nil, nil, nil)
        }
        
        // Settings v2 (`SettingsScreen`) when the process latched it (`SharedAccountContextImpl.latchSettingsV2`), else
        // today's tab.
        let accountSettingsController: PeerInfoScreen
        if (self.context.sharedContext as? SharedAccountContextImpl)?.settingsV2Enabled == true {
            let settingsScreen = SettingsScreen(context: self.context)
            settingsScreen.parentController = self
            accountSettingsController = settingsScreen
        } else {
            let peerInfoScreen = PeerInfoScreenImpl(context: self.context, updatedPresentationData: nil, peerId: self.context.account.peerId, avatarInitiallyExpanded: false, isOpenedFromChat: false, reactionSourceMessageId: nil, callMessages: [], isSettings: true)
            peerInfoScreen.parentController = self
            accountSettingsController = peerInfoScreen
        }
        accountSettingsController.tabBarItemDebugTapAction = { [weak self] in
            guard let strongSelf = self else {
                return
            }
            strongSelf.pushViewController(debugController(sharedContext: strongSelf.context.sharedContext, context: strongSelf.context))
        }
        controllers.append(accountSettingsController)
                
        let chatsIndex = controllers.firstIndex(where: { $0 === chatListController }) ?? 0
        tabBarController.setControllers(controllers, selectedIndex: restoreSettignsController != nil ? (controllers.count - 1) : chatsIndex)
        
        self.contactsController = contactsController
        self.callListController = callListController
        self.newsController = newsController
        self.chatListController = chatListController
        self.accountSettingsController = accountSettingsController
        self.rootTabController = tabBarController
        self.pushViewController(tabBarController, animated: false)
    }
        
    public func updateRootControllers(showCallsTab: Bool, showNewsTab: Bool) {
        // OldGram: the design system's own tabs stay as they are: they have no calls, contacts or news tab.
        if self.oldGramRootTabs != nil {
            return
        }
        guard let rootTabController = self.rootTabController as? TabBarControllerImpl else {
            return
        }
        var controllers: [ViewController] = []
        if !showNewsTab {
            controllers.append(self.contactsController!)
        }
        if showCallsTab {
            controllers.append(self.callListController!)
        }
        if showNewsTab, let newsController = self.newsController {
            controllers.append(newsController)
        }
        controllers.append(self.chatListController!)
        controllers.append(self.accountSettingsController!)

        // A removed selected tab would otherwise fall back to index 0 (Contacts): select Chats instead.
        var selectedIndex: Int?
        if let currentController = rootTabController.currentController, !controllers.contains(where: { $0 === currentController }) {
            selectedIndex = controllers.firstIndex(where: { $0 === self.chatListController })
        }
        rootTabController.setControllers(controllers, selectedIndex: selectedIndex)
    }
    
    /// OldGram: puts the design system's own tabs and bar (`OldGramDesignSystemEntry.makeRootTabs`), around Telegram's
    /// chat list and settings (each a tab, or kept behind the tab that hosts it: `chatListHostIndex`,
    /// `settingsHostIndex`), on the root tab bar in place of Telegram's tabs, which `updateRootControllers` then leaves
    /// alone. Telegram's tabs stay if the system has no tabs of its own.
    public func oldGramApplyDesignSystem(_ designSystem: OldGramDesignSystem) {
        // OldGram: Telegram's settings-style lists look like the reference's (iOS 11 grouped tables under 2к17's blue
        // bar) while 2к17 is on, whatever tabs the system puts up. Here at launch, before any list is laid out, and
        // when the system is picked, when no list is on the stack (AppDelegate shows the picker only then).
        OldGramClassicLists.isEnabled = designSystem == .y2k17
        // OldGram: and a person's profile opens as the system's own page where it has one (2к17's reference-style page)
        // from now on.
        (self.context.sharedContext as? SharedAccountContextImpl)?.oldGramDesignSystem = designSystem
        guard let rootTabController = self.rootTabController as? TabBarControllerImpl, let chatListController = self.chatListController, let accountSettingsController = self.accountSettingsController else {
            return
        }
        guard let tabs = oldGramDesignSystemEntry(designSystem).makeRootTabs(context: self.context, chatListController: chatListController, settingsController: accountSettingsController) else {
            return
        }
        // The tab on screen stays selected if the system has it too (the settings, restored after an account switch).
        var selectedIndex = tabs.selectedIndex
        if let currentController = rootTabController.currentController, let index = tabs.controllers.firstIndex(where: { $0 === currentController }) {
            selectedIndex = index
        }
        // OldGram: the settings on screen as Telegram's tab, which the system hosts rather than has as a tab (2к17's
        // More pushes them, `OldGramRootTabs.settingsHostIndex`), stay on screen: the host tab selected, the settings
        // pushed on it at once.
        var showsHostedSettings = false
        if let hostIndex = tabs.settingsHostIndex, rootTabController.currentController === accountSettingsController, !tabs.controllers.contains(where: { $0 === accountSettingsController }) {
            selectedIndex = hostIndex
            showsHostedSettings = true
        }
        // OldGram: ten taps on the settings' tab item open the debug settings (`addRootControllers`); with the settings
        // hosted, ten taps on the host tab's item do, unless the system gave it a debug action of its own.
        if let hostIndex = tabs.settingsHostIndex, hostIndex < tabs.controllers.count {
            let hostController = tabs.controllers[hostIndex]
            if hostController.tabBarItemDebugTapAction == nil {
                hostController.tabBarItemDebugTapAction = accountSettingsController.tabBarItemDebugTapAction
            }
        }
        // OldGram: Telegram's chat list leaving the tabs for a tab that stands in for it (`chatListHostIndex`) ends its
        // search and its edit mode first. Both hide or disable the tab bar through the list, and off screen nothing
        // would bring the bar back.
        if tabs.chatListHostIndex != nil, rootTabController.currentController === chatListController {
            chatListController.deactivateSearch(animated: false)
            chatListController.tabBarDisabledAction()
            rootTabController.updateIsTabBarHidden(false, transition: .immediate)
            rootTabController.updateIsTabBarEnabled(true, transition: .immediate)
        }
        rootTabController.customBar = tabs.bar
        // OldGram: settings on screen as Telegram's tab leave the tab bar at once, not in a tab switch's fade. With the
        // tab bar on screen (the design system picker over it) a switch fades, and the fade's end takes the tab it left
        // out of the tab bar's view (`TabBarControllerNode.setCurrentController`): by then the settings' view is on the
        // root's stack, where they are pushed below, and would vanish from it. At the same index, the tab bar puts the
        // tab that comes there in their place without a fade; the switch from it to the host tab, next, fades as before.
        if showsHostedSettings {
            rootTabController.setControllers(tabs.controllers, selectedIndex: rootTabController.selectedIndex)
        }
        rootTabController.setControllers(tabs.controllers, selectedIndex: selectedIndex)
        self.oldGramRootTabs = tabs
        if showsHostedSettings {
            // OldGram: settings left in search or edit mode hid the bar through their tab bar (`parent`), which they no
            // longer have once pushed, so ending either would not show it again: it comes back now, under them.
            rootTabController.updateIsTabBarHidden(false, transition: .immediate)
            let _ = self.oldGramShowHostedSettings(animated: false)
        }
    }
    
    /// OldGram: Telegram's settings where the design system's tabs host them rather than have them as a tab
    /// (`OldGramRootTabs.settingsHostIndex`: 2к17's More pushes them): the host tab selected and the settings on top of
    /// the root's stack. Already on the stack, the screens over them go (`animated`); else the stack goes back to the
    /// root without animation and the settings are pushed on it (`animated`). Every entry point that needs Telegram's
    /// settings controller goes through here; those that only show the settings try `oldGramShowHostedSettingsHome`
    /// first. With settings of the system's own (`OldGramRootTabs.settingsHomeController`: 2к17's reference-style
    /// list), Telegram's go over them, so that back from Telegram's comes to them, as to the screen they are opened
    /// from. False, with nothing done, while the root has no such tabs (Telegram's own, 2к14): the caller then runs
    /// Telegram's code as it is.
    private func oldGramShowHostedSettings(animated: Bool) -> Bool {
        guard let hostIndex = self.oldGramRootTabs?.settingsHostIndex, let rootTabController = self.rootTabController, let accountSettingsController = self.accountSettingsController else {
            return false
        }
        rootTabController.selectedIndex = hostIndex
        let settingsHomeController = self.oldGramRootTabs?.settingsHomeController
        if self.viewControllers.contains(where: { $0 === accountSettingsController }) {
            var controllers: [UIViewController] = Array(self.viewControllers.prefix(1))
            if let settingsHomeController {
                controllers.append(settingsHomeController)
            }
            controllers.append(accountSettingsController)
            self.setViewControllers(controllers, animated: animated)
        } else if let settingsHomeController {
            // OldGram: the system's settings under them, as they are (kept, not pushed again, if on the stack already).
            var controllers: [UIViewController] = Array(self.viewControllers.prefix(1))
            controllers.append(settingsHomeController)
            self.setViewControllers(controllers, animated: false)
            self.pushViewController(accountSettingsController, animated: animated)
        } else {
            self.popToRoot(animated: false)
            self.pushViewController(accountSettingsController, animated: animated)
        }
        return true
    }

    /// OldGram: the system's own settings (`OldGramRootTabs.settingsHomeController`: 2к17's reference-style list) where
    /// the system has them: the host tab selected and they on top of the root's stack, as `oldGramShowHostedSettings`
    /// shows Telegram's. For what shows the settings without needing Telegram's settings controller itself (a
    /// `tg://settings` link, the app icon, the contacts). False, with nothing done, without them: the caller then shows
    /// Telegram's.
    private func oldGramShowHostedSettingsHome(animated: Bool) -> Bool {
        guard let hostIndex = self.oldGramRootTabs?.settingsHostIndex, let settingsHomeController = self.oldGramRootTabs?.settingsHomeController, let rootTabController = self.rootTabController else {
            return false
        }
        rootTabController.selectedIndex = hostIndex
        if self.viewControllers.contains(where: { $0 === settingsHomeController }) {
            var controllers: [UIViewController] = Array(self.viewControllers.prefix(1))
            controllers.append(settingsHomeController)
            self.setViewControllers(controllers, animated: animated)
        } else {
            self.popToRoot(animated: false)
            self.pushViewController(settingsHomeController, animated: animated)
        }
        return true
    }

    /// OldGram: the system's own settings, which a stack rebuilt to open a chat keeps as it keeps Telegram's
    /// (`NavigateToChatController`). Nil without them.
    var oldGramSettingsHomeController: ViewController? {
        return self.oldGramRootTabs?.settingsHomeController
    }

    /// OldGram: a `tg://settings` link (`OpenResolvedUrl`): the system's own settings, else Telegram's as before.
    func oldGramOpenSettings() {
        if !self.oldGramShowHostedSettingsHome(animated: false) {
            self.openSettings(edit: false)
        }
    }
    
    /// OldGram: the tab that shows the chats: Telegram's chat list while it is a tab, else the design system's tab that
    /// stands in for it (`OldGramRootTabs.chatListHostIndex`); nil for neither.
    private func oldGramChatsTabIndex(_ rootTabController: TabBarController) -> Int? {
        if let index = rootTabController.controllers.firstIndex(where: { $0 is ChatListController }) {
            return index
        }
        if let hostIndex = self.oldGramRootTabs?.chatListHostIndex, hostIndex < rootTabController.controllers.count {
            return hostIndex
        }
        return nil
    }
    
    public func openChatsController(activateSearch: Bool, filter: ChatListSearchFilter = .chats, query: String? = nil) {
        guard let rootTabController = self.rootTabController else {
            return
        }
        
        if activateSearch {
            self.popToRoot(animated: false)
        }
        
        // OldGram: the tab that shows the chats, Telegram's list or the tab standing in for it.
        if let index = self.oldGramChatsTabIndex(rootTabController) {
            rootTabController.selectedIndex = index
        }
        
        if activateSearch {
            // OldGram: the tab standing in for the chat list (2к17's Messages) searches in its own field, with the
            // query; Telegram's search filters have no place there.
            if let hostIndex = self.oldGramRootTabs?.chatListHostIndex, hostIndex < rootTabController.controllers.count {
                (rootTabController.controllers[hostIndex] as? OldGramChatsSearchHost)?.oldGramActivateSearch(query: query)
            } else {
                self.chatListController?.activateSearch(filter: filter, query: query)
            }
        }
    }
    
    public func openRootCompose() {
        // OldGram: with the chat list off screen (`chatListHostIndex`) it cannot push. The root selects the tab
        // standing in for it and pushes the compose screen, as `ChatListControllerImpl.composePressed` does.
        if let hostIndex = self.oldGramRootTabs?.chatListHostIndex, let rootTabController = self.rootTabController, hostIndex < rootTabController.controllers.count {
            rootTabController.selectedIndex = hostIndex
            if self.context.isFrozen {
                self.pushViewController(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            } else if !self.viewControllers.contains(where: { $0 is ComposeController }) {
                self.pushViewController(self.context.sharedContext.makeComposeController(context: self.context))
            }
            return
        }
        self.chatListController?.activateCompose()
    }
    
    public func openRootCamera() {
        guard let controller = self.viewControllers.last as? ViewController else {
            return
        }
        controller.view.endEditing(true)
        if self.context.routesToChatMediaEditorV2(.shortcutCamera) {
            self.openRootChatCamera(parentController: controller)
            return
        }
        presentedLegacyShortcutCamera(context: self.context, saveCapturedMedia: false, saveEditedPhotos: false, mediaGrouping: true, parentController: controller)
    }

    private func openRootChatCamera(parentController: ViewController) {
        let context = self.context
        var hasActiveCall = false
        if let callManager = context.sharedContext.callManager, callManager.hasActiveCall {
            hasActiveCall = true
        }
        guard let modes = chatCameraModes(isPhotoBanned: false, isVideoBanned: false, hasActiveCall: hasActiveCall) else {
            return
        }
        let options = chatCameraSessionOptions(entry: .shortcut, isEditingMessage: false)
        let parameters = ChatCameraFlowParameters(
            camera: ChatCameraParams(
                allowPhoto: modes.allowPhoto,
                allowVideo: modes.allowVideo,
                isSingleShot: options.isSingleShot,
                hasAudio: modes.hasAudio,
                saveCapturedMedia: false,
                recognizedQRCode: { _ in
                    return false
                }
            ),
            peer: nil,
            isEditingMessage: false,
            mediaGrouping: options.mediaGrouping,
            initialCaption: NSAttributedString(),
            hasSchedule: false,
            getCaptionPanelView: {
                return nil
            },
            presentSchedulePicker: { _ in
            },
            presentTimerPicker: { _ in
            }
        )
        let camera = makeChatCameraScreen(context: context, parameters: parameters, completion: { [weak parentController] _, messages, _, _, _, _, _, completion in
            if let parentController {
                parentController.present(context.sharedContext.makeShareScreen(context: context, params: ShareControllerParams(subject: .fromExternal(1, { peerIds, _, _, _, account, _ in
                    guard let account = account as? ShareControllerAppAccountContext else {
                        return .single(.done)
                    }
                    return messages
                    |> `catch` { _ -> Signal<[LegacyAssetPickerEnqueueMessage], ShareControllerError> in
                        return .single([])
                    }
                    |> mapToSignal { messages -> Signal<ShareControllerExternalStatus, ShareControllerError> in
                        let resultSignals = peerIds.map({ peerId in
                            return enqueueMessages(account: account.context.account, peerId: peerId, messages: messages.map { $0.message })
                            |> castError(ShareControllerError.self)
                            |> mapToSignal { _ -> Signal<ShareControllerExternalStatus, ShareControllerError> in
                                return .complete()
                            }
                        })
                        return combineLatest(resultSignals)
                        |> mapToSignal { _ -> Signal<ShareControllerExternalStatus, ShareControllerError> in
                            return .complete()
                        }
                        |> then(.single(ShareControllerExternalStatus.done))
                    }
                }), showInChat: nil, externalShare: false)), in: .window(.root))
            }
            completion()
        })
        parentController.push(camera)
    }
    
    public func openAppIcon() {
        guard let rootTabController = self.rootTabController else {
            return
        }
        
        // OldGram: with the settings hosted (2к17's More pushes them), the host tab, the settings pushed on it and the
        // icon screen over them, as Telegram shows its settings tab and the icon screen over it. The system's own
        // settings when it has them (2к17's reference-style list), the icon screen needs nothing of Telegram's.
        if self.oldGramShowHostedSettingsHome(animated: false) || self.oldGramShowHostedSettings(animated: false) {
            self.pushViewController(themeSettingsController(context: self.context, focusOnItemTag: .icon), animated: true)
            return
        }
        
        self.popToRoot(animated: false)
        
        if let index = rootTabController.controllers.firstIndex(where: { $0 === self.accountSettingsController }) {
            rootTabController.selectedIndex = index
        }
        
        let themeController = themeSettingsController(context: self.context, focusOnItemTag: .icon)
        var controllers: [UIViewController] = Array(self.viewControllers.prefix(1))
        controllers.append(themeController)
        self.setViewControllers(controllers, animated: true)
    }
    
    @discardableResult
    public func openStoryCamera(mode: StoryCameraMode, customTarget: Stories.PendingTarget?, resumeLiveStream: Bool, transitionIn: StoryCameraTransitionIn?, transitionedIn: @escaping () -> Void, transitionOut: @escaping (Stories.PendingTarget?, Bool) -> StoryCameraTransitionOut?) -> StoryCameraTransitionInCoordinator? {
        guard let controller = self.viewControllers.last as? ViewController else {
            return nil
        }
        controller.view.endEditing(true)
        
        let context = self.context
        
        let externalState = MediaEditorTransitionOutExternalState(
            storyTarget: nil,
            isForcedTarget: customTarget != nil,
            isPeerArchived: false,
            transitionOut: nil
        )
        
        let mediaEditorCustomTarget = customTarget.flatMap { value -> EnginePeer.Id? in
            switch value {
            case .myStories:
                return nil
            case let .peer(id):
                return id
            case let .botPreview(id, _):
                return id
            }
        }
        
        let cameraMode: CameraScreenImpl.CameraMode
        switch mode {
        case .photo:
            cameraMode = .photo
        case .video:
            cameraMode = .video
        case .live:
            cameraMode = .live
        }
        
        var presentImpl: ((ViewController) -> Void)?
        var returnToCameraImpl: (() -> Void)?
        var makeEditorBottomHandoffImpl: (() -> CameraScreenEditorBottomHandoff?)?
        var editorReturnTargetsImpl: (() -> CameraScreenEditorReturnTargets?)?
        var resetCollageImpl: (() -> Void)?
        var dismissCameraImpl: (() -> Void)?
        var showDraftTooltipImpl: (() -> Void)?
        let cameraController = CameraScreenImpl(
            context: context,
            mode: .story,
            cameraMode: cameraMode,
            customTarget: mediaEditorCustomTarget,
            resumeLiveStream: resumeLiveStream,
            transitionIn: transitionIn.flatMap {
                if let sourceView = $0.sourceView {
                    return CameraScreenImpl.TransitionIn(
                        sourceView: sourceView,
                        sourceRect: $0.sourceRect,
                        sourceCornerRadius: $0.sourceCornerRadius,
                        useFillAnimation: $0.useFillAnimation
                    )
                } else {
                    return nil
                }
            },
            transitionOut: { finished in
                if let transitionOut = (externalState.transitionOut ?? transitionOut)(finished ? externalState.storyTarget : nil, externalState.isPeerArchived), let destinationView = transitionOut.destinationView {
                    return CameraScreenImpl.TransitionOut(
                        destinationView: destinationView,
                        destinationRect: transitionOut.destinationRect,
                        destinationCornerRadius: transitionOut.destinationCornerRadius,
                        completion: transitionOut.completion
                    )
                } else {
                    return nil
                }
            },
            completion: { [weak self] result, resultTransition, storyRemainingCount, dismissed in
                let subject: Signal<MediaEditorScreenImpl.Subject?, NoError> = result
                |> map { value -> MediaEditorScreenImpl.Subject? in
                    func editorPIPPosition(_ position: CameraScreenImpl.PIPPosition) -> MediaEditorScreenImpl.PIPPosition {
                        switch position {
                        case .topLeft:
                            return .topLeft
                        case .topRight:
                            return .topRight
                        case .bottomLeft:
                            return .bottomLeft
                        case .bottomRight:
                            return .bottomRight
                        }
                    }
                    switch value {
                    case .pendingImage:
                        return nil
                    case let .image(image):
                        return .image(image: image.image, dimensions: PixelDimensions(image.image.size), additionalImage: image.additionalImage, additionalImagePosition: editorPIPPosition(image.additionalImagePosition), fromCamera: true)
                    case let .video(video):
                        return .video(videoPath: video.videoPath, thumbnail: video.coverImage, mirror: video.mirror, additionalVideoPath: video.additionalVideoPath, additionalThumbnail: video.additionalCoverImage, dimensions: video.dimensions, duration: video.duration, videoPositionChanges: video.positionChangeTimestamps, additionalVideoPosition: editorPIPPosition(video.additionalVideoPosition), fromCamera: true)
                    case let .videoCollage(collage):
                        func editorCollageItem(_ item: CameraScreenImpl.Result.VideoCollage.Item) -> MediaEditorScreenImpl.Subject.VideoCollageItem {
                            let content: MediaEditorScreenImpl.Subject.VideoCollageItem.Content
                            switch item.content {
                            case let .image(image):
                                content = .image(image)
                            case let .video(path, duration):
                                content = .video(path, duration)
                            case let .asset(asset):
                                content = .asset(asset)
                            }
                            return MediaEditorScreenImpl.Subject.VideoCollageItem(
                                content: content,
                                frame: item.frame,
                                contentScale: item.contentScale,
                                contentOffset: item.contentOffset
                            )
                        }
                        return .videoCollage(items: collage.items.map { editorCollageItem($0) })
                    case let .collage(collage):
                        return .collage(collage)
                    case let .asset(asset):
                        return .asset(asset)
                    case let .draft(draft):
                        return .draft(draft, nil)
                    case let .assets(assets):
                        return .multiple(assets.map { .asset($0) })
                    }
                }
                
                var transitionIn: MediaEditorScreenImpl.TransitionIn?
                if let resultTransition, let sourceView = resultTransition.sourceView {
                    transitionIn = .gallery(
                        MediaEditorScreenImpl.TransitionIn.GalleryTransitionIn(
                            sourceView: sourceView,
                            sourceRect: resultTransition.sourceRect,
                            sourceImage: resultTransition.sourceImage
                        )
                    )
                } else {
                    transitionIn = .camera
                }
                let cameraBottomHandoff = transitionIn.flatMap { transitionIn -> CameraScreenEditorBottomHandoff? in
                    if case .camera = transitionIn {
                        return makeEditorBottomHandoffImpl?()
                    }
                    return nil
                }
                
                let controller = MediaEditorScreenImpl(
                    context: context,
                    mode: .storyEditor(remainingCount: storyRemainingCount ?? 1),
                    subject: subject,
                    customTarget: mediaEditorCustomTarget,
                    transitionIn: transitionIn,
                    transitionOut: { finished, isNew in
                        if finished, let transitionOut = (externalState.transitionOut ?? transitionOut)(externalState.storyTarget, false), let destinationView = transitionOut.destinationView {
                            return MediaEditorScreenImpl.TransitionOut(
                                destinationView: destinationView,
                                destinationRect: transitionOut.destinationRect,
                                destinationCornerRadius: transitionOut.destinationCornerRadius,
                                completion: transitionOut.completion
                            )
                        } else if !finished, let resultTransition, let (destinationView, destinationRect) = resultTransition.transitionOut(isNew) {
                            return MediaEditorScreenImpl.TransitionOut(
                                destinationView: destinationView,
                                destinationRect: destinationRect,
                                destinationCornerRadius: 0.0,
                                completion: nil
                            )
                        } else {
                            return nil
                        }
                    }, completion: { [weak self] results, commit in
                        guard let self else {
                            dismissCameraImpl?()
                            commit({})
                            return
                        }
                        
                        if let customTarget, case .botPreview = customTarget {
                            externalState.storyTarget = customTarget
                            self.proceedWithStoryUpload(target: customTarget, results: results, existingMedia: nil, forwardInfo: nil, externalState: externalState, commit: commit)
                            
                            dismissCameraImpl?()
                            return
                         } else {
                             let target: Stories.PendingTarget
                             let targetPeerId: EnginePeer.Id
                             if let customTarget, case let .peer(id) = customTarget {
                                 target = .peer(id)
                                 targetPeerId = id
                             } else {
                                 if let sendAsPeerId = results.first?.options.sendAsPeerId {
                                     target = .peer(sendAsPeerId)
                                     targetPeerId = sendAsPeerId
                                 } else {
                                     target = .myStories
                                     targetPeerId = context.account.peerId
                                 }
                             }
                             externalState.storyTarget = target
                             
                             let _ = (self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: targetPeerId))
                             |> deliverOnMainQueue).startStandalone(next: { [weak self] peer in
                                guard let self, let peer else {
                                    return
                                }
                                 
                                if case let .user(user) = peer {
                                    externalState.isPeerArchived = user.storiesHidden ?? false
                                } else if case let .channel(channel) = peer {
                                    externalState.isPeerArchived = channel.storiesHidden ?? false
                                }
                                 
                                 self.proceedWithStoryUpload(target: target, results: results, existingMedia: nil, forwardInfo: nil, externalState: externalState, commit: commit)
                                
                                dismissCameraImpl?()
                            })
                        }
                    } as ([MediaEditorScreenImpl.Result], @escaping (@escaping () -> Void) -> Void) -> Void
                )
                controller.collageDraftSaved = {
                    resetCollageImpl?()
                }
                if let cameraBottomHandoff {
                    controller.cameraBottomHandoff = mediaEditorBottomControlsHandoff(cameraBottomHandoff)
                    controller.cameraBottomHandBack = {
                        return editorReturnTargetsImpl?().flatMap(mediaEditorBottomControlsHandBack)
                    }
                    controller.cameraPreviewFrame = cameraBottomHandoff.previewFrame
                    controller.cameraReturnPreviewFrame = {
                        return editorReturnTargetsImpl?()?.previewFrame
                    }
                }
                controller.cancelled = { showDraftTooltip in
                    if showDraftTooltip {
                        showDraftTooltipImpl?()
                    }
                    returnToCameraImpl?()
                }
                controller.dismissed = {
                    dismissed()
                }
                presentImpl?(controller)
            }
        )
        cameraController.transitionedIn = transitionedIn
        controller.push(cameraController)
        presentImpl = { [weak cameraController] c in
            if let navigationController = cameraController?.navigationController as? NavigationController {
                var controllers = navigationController.viewControllers
                controllers.append(c)
                navigationController.setViewControllers(controllers, animated: false)
            }
        }
        dismissCameraImpl = { [weak cameraController] in
            cameraController?.dismiss(animated: false)
        }
        makeEditorBottomHandoffImpl = { [weak cameraController] in
            return cameraController?.makeEditorBottomHandoff()
        }
        editorReturnTargetsImpl = { [weak cameraController] in
            return cameraController?.editorReturnTargets()
        }
        returnToCameraImpl = { [weak cameraController] in
            if let cameraController {
                cameraController.returnFromEditor()
            }
        }
        resetCollageImpl = { [weak cameraController] in
            cameraController?.resetCollage()
        }
        showDraftTooltipImpl = { [weak cameraController] in
            if let cameraController {
                cameraController.presentDraftTooltip()
            }
        }
        return StoryCameraTransitionInCoordinator(
            animateIn: { [weak cameraController] in
                if let cameraController {
                    if transitionIn?.useFillAnimation == true {
                        cameraController.animateIn()
                    } else {
                        cameraController.updateTransitionProgress(0.0, transition: .immediate)
                        cameraController.completeWithTransitionProgress(1.0, velocity: 0.0, dismissing: false)
                    }
                }
            },
            updateTransitionProgress: { [weak cameraController] transitionFraction in
                if let cameraController {
                    cameraController.updateTransitionProgress(transitionFraction, transition: .immediate)
                }
            },
            completeWithTransitionProgressAndVelocity: { [weak cameraController] transitionFraction, velocity in
                if let cameraController {
                    cameraController.completeWithTransitionProgress(transitionFraction, velocity: velocity, dismissing: false)
                }
            })
    }
    
    public func proceedWithStoryUpload(target: Stories.PendingTarget, results: [MediaEditorScreenResult], existingMedia: EngineMedia?, forwardInfo: Stories.PendingForwardInfo?, externalState: MediaEditorTransitionOutExternalState, commit: @escaping (@escaping () -> Void) -> Void) {
        guard let results = results as? [MediaEditorScreenImpl.Result] else {
            return
        }
        let context = self.context
        let targetPeerId: EnginePeer.Id?
        switch target {
        case let .peer(peerId):
            targetPeerId = peerId
        case .myStories:
            targetPeerId = context.account.peerId
        case .botPreview:
            targetPeerId = nil
        }
        
        let folders: [Int64] = results.first?.options.folderIds ?? []

        if let rootTabController = self.rootTabController {
            // OldGram: the chats' tab, Telegram's list or the tab standing in for it.
            if let index = self.oldGramChatsTabIndex(rootTabController) {
                rootTabController.selectedIndex = index
            }
            if forwardInfo != nil {
                var viewControllers = self.viewControllers
                var dismissNext = false
                var range: Range<Int>?
                for i in (0 ..< viewControllers.count).reversed() {
                    let controller = viewControllers[i]
                    if controller is MediaEditorScreen {
                        dismissNext = true
                    }
                    if dismissNext {
                        if controller !== self.rootTabController {
                            if let current = range {
                                range = current.lowerBound - 1 ..< current.upperBound
                            } else {
                                range = i ..< i
                            }
                        } else {
                            break
                        }
                    }
                }
                if let range {
                    viewControllers.removeSubrange(range)
                    self.setViewControllers(viewControllers, animated: false)
                }
            } else if self.viewControllers.contains(where: { $0 is PeerInfoStoryGridScreen }) {
                var viewControllers: [UIViewController] = []
                for i in (0 ..< self.viewControllers.count) {
                    let controller = self.viewControllers[i]
                    if i == 0 {
                        viewControllers.append(controller)
                    } else if controller is MediaEditorScreen {
                        viewControllers.append(controller)
                    } else if controller is ShareWithPeersScreen {
                        viewControllers.append(controller)
                    }
                }
                self.setViewControllers(viewControllers, animated: false)
            }
        }
        
        let completionImpl: () -> Void = { [weak self] in
            guard let self else {
                return
            }
            
            var chatListController: ChatListController?
            
            if externalState.isPeerArchived {
                var viewControllers = self.viewControllers
                
                let archiveController = context.sharedContext.makeChatListController(context: context, location: .chatList(groupId: .archive), controlsHistoryPreload: false, hideNetworkActivityStatus: false, previewing: false, enableDebugActions: false, isSideList: false)
                // OldGram: the archive opened over the root chat list that hides channels (the list behind 2к17's Messages
                // tab) hides them too, as the chat list's own archive openings do.
                if self.chatListController?.oldGramHidesChannels == true {
                    archiveController.oldGramHidesChannels = true
                }
                if !externalState.isForcedTarget {
                    externalState.transitionOut = archiveController.storyCameraTransitionOut()
                }
                chatListController = archiveController
                viewControllers.insert(archiveController, at: 1)
                self.setViewControllers(viewControllers, animated: false)
            } else {
                chatListController = self.chatListController
                // OldGram: the chat list kept off screen (`oldGramChatListIsHosted`, 2к17's Messages) has no stories row
                // on screen to fly into: the camera closes without that flight rather than towards a view in no window.
                if !externalState.isForcedTarget && !self.oldGramChatListIsHosted {
                    externalState.transitionOut = chatListController?.storyCameraTransitionOut()
                }
            }
             
            if let chatListController {
                let _ = (chatListController.hasPendingStories
                |> filter { $0 }
                |> take(1)
                |> timeout(externalState.isPeerArchived ? 0.5 : 0.25, queue: .mainQueue(), alternate: .single(true))
                |> deliverOnMainQueue).startStandalone(completed: { [weak chatListController] in
                    guard let chatListController else {
                        return
                    }
                    
                    if let targetPeerId {
                        chatListController.scrollToStories(peerId: targetPeerId)
                    }
                    Queue.mainQueue().justDispatch {
                        commit({})
                    }
                })
            } else {
                Queue.mainQueue().justDispatch {
                    commit({})
                }
            }
        }
        
        if self.chatListController != nil {
            var index: Int32 = 0
            let groupingId = Int32.random(in: 2000000 ..< Int32.max)
            for result in results {
                var media: EngineStoryInputMedia?
                
                if let mediaResult = result.media {
                    switch mediaResult {
                    case let .image(image, dimensions):
                        let tempFile = EngineTempBox.shared.tempFile(fileName: "file")
                        defer {
                            EngineTempBox.shared.dispose(tempFile)
                        }
                        if let imageData = compressImageToJPEG(image, quality: 0.7, tempFilePath: tempFile.path) {
                            media = .image(dimensions: dimensions, data: imageData, stickers: result.stickers)
                        }
                    case let .video(content, firstFrameImage, values, duration, dimensions):
                        let adjustments: VideoMediaResourceAdjustments
                        if let valuesData = try? JSONEncoder().encode(values) {
                            let data = EngineMemoryBuffer(data: valuesData)
                            let digest = EngineMemoryBuffer(data: data.md5Digest())
                            adjustments = VideoMediaResourceAdjustments(data: data, digest: digest, isStory: true)
                            
                            let resource: TelegramMediaResource
                            switch content {
                            case let .imageFile(path):
                                resource = LocalFileVideoMediaResource(randomId: Int64.random(in: .min ... .max), path: path, adjustments: adjustments)
                            case let .videoFile(path):
                                resource = LocalFileVideoMediaResource(randomId: Int64.random(in: .min ... .max), path: path, adjustments: adjustments)
                            case let .asset(localIdentifier):
                                resource = VideoLibraryMediaResource(localIdentifier: localIdentifier, conversion: .compress(adjustments))
                            }
                            let tempFile = EngineTempBox.shared.tempFile(fileName: "file")
                            defer {
                                EngineTempBox.shared.dispose(tempFile)
                            }
                            let imageData = firstFrameImage.flatMap { compressImageToJPEG($0, quality: 0.6, tempFilePath: tempFile.path) }
                            let firstFrameFile = imageData.flatMap { data -> EngineTempBoxFile? in
                                let file = EngineTempBox.shared.tempFile(fileName: "image.jpg")
                                if let _ = try? data.write(to: URL(fileURLWithPath: file.path)) {
                                    return file
                                } else {
                                    return nil
                                }
                            }
                            
                            var coverTime: Double?
                            if let coverImageTimestamp = values.coverImageTimestamp {
                                if let trimRange = values.videoTrimRange {
                                    coverTime = min(duration, coverImageTimestamp - trimRange.lowerBound)
                                } else {
                                    coverTime = min(duration, coverImageTimestamp)
                                }
                            }
                            
                            media = .video(dimensions: dimensions, duration: duration, resource: resource, firstFrameFile: firstFrameFile, stickers: result.stickers, coverTime: coverTime)
                        }
                    default:
                        break
                    }
                } else if let existingMedia {
                    media = .existing(media: existingMedia._asMedia())
                }
                
                if let media {
                    #if DEBUG
                    if !"".isEmpty {
                        let _ = context.engine.messages.beginStoryLivestream(peerId: context.account.peerId, rtmp: true, privacy: result.options.privacy, isForwardingDisabled: false, messagesEnabled: true, sendPaidMessageStars: 0).startStandalone()
                    }
                    #endif
                    
                    let _ = (context.engine.messages.uploadStory(
                        target: target,
                        media: media,
                        mediaAreas: result.mediaAreas,
                        text: result.caption.string,
                        entities: generateChatInputTextEntities(result.caption),
                        pin: result.options.pin,
                        privacy: result.options.privacy,
                        isForwardingDisabled: result.options.isForwardingDisabled,
                        period: result.options.timeout,
                        randomId: result.randomId,
                        forwardInfo: forwardInfo,
                        folders: folders,
                        music: result.music,
                        uploadInfo: results.count > 1 ? StoryUploadInfo(groupingId: groupingId, index: index, total: Int32(results.count)) : nil
                    )
                    |> deliverOnMainQueue).startStandalone(next: { stableId in
                        moveStorySource(engine: context.engine, peerId: context.account.peerId, from: result.randomId, to: Int64(stableId))
                    })
                }
                index += 1
            }
            completionImpl()
        }
    }
    
    public func openChats() {
        guard let rootTabController = self.rootTabController else {
            return
        }
        
        self.popToRoot(animated: false)
    
        // OldGram: the chats' tab, Telegram's list or the tab standing in for it.
        if let index = self.oldGramChatsTabIndex(rootTabController) {
            rootTabController.selectedIndex = index
        }
    }
    
    public func openContacts() {
        guard let rootTabController = self.rootTabController else {
            return
        }
        
        // OldGram: with the settings hosted (2к17's More pushes them) and no contacts tab, the contacts go over the
        // settings pushed on the host tab, as over Telegram's settings tab. Before the pop to the root below: settings
        // already pushed stay as they are (the helper drops only the screens over them), not popped and pushed again,
        // which would reset their search and edit mode as leaving the stack does. The system's own settings when it has
        // them (2к17's reference-style list), as for the app icon.
        if !rootTabController.controllers.contains(where: { $0 is ContactsController }), self.oldGramShowHostedSettingsHome(animated: false) || self.oldGramShowHostedSettings(animated: false) {
            let contactsController = ContactsController(context: self.context, mode: .navigation)
            self.pushedContactsController = contactsController
            self.pushViewController(contactsController)
            return
        }
        
        self.popToRoot(animated: false)
    
        if let index = rootTabController.controllers.firstIndex(where: { $0 is ContactsController }) {
            rootTabController.selectedIndex = index
            return
        }
        
        if let index = rootTabController.controllers.firstIndex(where: { $0 === self.accountSettingsController }) {
            rootTabController.selectedIndex = index
        }
        let contactsController = ContactsController(context: self.context, mode: .navigation)
        self.pushedContactsController = contactsController
        self.pushViewController(contactsController)
    }
        
    public func openSettings(edit: Bool) {
        guard let rootTabController = self.rootTabController else {
            return
        }
        
        // OldGram: with the settings hosted (2к17's More pushes them), they are pushed on the host tab, then edit mode.
        // At once, as Telegram switches to its settings tab: a caller's next step (the search, the status picker at the
        // header) finds them in place.
        if self.oldGramShowHostedSettings(animated: false) {
            if edit {
                self.accountSettingsController?.activateEdit()
            }
            return
        }
        
        self.popToRoot(animated: false)
    
        if let index = rootTabController.controllers.firstIndex(where: { $0 === self.accountSettingsController }) {
            rootTabController.selectedIndex = index
        }
        
        if edit {
            self.accountSettingsController?.activateEdit()
        }
    }
    
    public func openBirthdaySetup() {
        // OldGram: with the settings hosted (2к17's More pushes them), they come on screen first, the screens over them
        // going back as Telegram's caller goes back to its settings tab (`SelectivePrivacySettingsController`), then the
        // birthday's edit mode opens on them.
        let _ = self.oldGramShowHostedSettings(animated: true)
        self.accountSettingsController?.openBirthdaySetup()
    }
    
    public func openPhotoSetup(completedWithUploadingImage: @escaping (UIImage, Signal<PeerInfoAvatarUploadStatus, NoError>) -> UIView?) {
        self.accountSettingsController?.openAvatarSetup(completedWithUploadingImage: completedWithUploadingImage)
    }
    
    public func openAvatars() {
        if let accountSettingsController = self.accountSettingsController {
            // OldGram: with the settings hosted (2к17's More pushes them), they come on screen first: the gallery opens
            // from their header, which the tab bar lays out for a tab off the screen but not for settings never pushed.
            if !self.oldGramShowHostedSettings(animated: false) {
                self.rootTabController?.updateControllerLayout(controller: accountSettingsController)
            }
            accountSettingsController.openAvatars()
        }
    }
    
    public func startNewCall() {
        self.callListController?.tabBarActivateSearch()
    }
}

#if SWIFT_PACKAGE
extension MediaEditorScreenImpl.Result: MediaEditorScreenResult {
    public var target: Stories.PendingTarget {
        if let sendAsPeerId = self.options.sendAsPeerId {
            return .peer(sendAsPeerId)
        } else {
            return .myStories
        }
    }
}
#else
extension MediaEditorScreenImpl.Result: @retroactive MediaEditorScreenResult {
    public var target: Stories.PendingTarget {
        if let sendAsPeerId = self.options.sendAsPeerId {
            return .peer(sendAsPeerId)
        } else {
            return .myStories
        }
    }
}
#endif
