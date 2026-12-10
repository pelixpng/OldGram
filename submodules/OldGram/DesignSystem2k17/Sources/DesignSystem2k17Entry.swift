import Foundation
import Display
import AccountContext
import TabBarUI
import OldGramDesignSystemCore

// OldGram: the entry of the 2к17 design system. Nothing in this module may use DesignSystem2k14.
public final class DesignSystem2k17Entry: OldGramDesignSystemEntry {
    public init() {
    }

    public var designSystem: OldGramDesignSystem {
        return .y2k17
    }

    public func makeRootController(context: AccountContext) -> ContainableController? {
        // The 2к17 screens are not written yet: the standard Telegram interface is shown.
        return nil
    }

    public func makeRootTabs(context: AccountContext, chatListController: ViewController, settingsController: ViewController) -> OldGramRootTabs? {
        // News, Search, Messages, Notifications, More, under the 2к17 bar. Messages is Telegram's chat list; News,
        // Search and Notifications are empty for now.
        // OldGram: Messages shows only chats with people and groups; channels are left out of it (and of its archive).
        if let messagesController = chatListController as? ChatListController {
            messagesController.oldGramHidesChannels = true
        }
        let icons: [TabBar2k17Icon] = [.news, .search, .messages, .notifications, .menu]
        let controllers: [ViewController] = [
            EmptyTabScreen2k17(context: context, icon: .news),
            EmptyTabScreen2k17(context: context, icon: .search),
            chatListController,
            EmptyTabScreen2k17(context: context, icon: .notifications),
            // OldGram: the menu tab is More, as in 2017: Telegram's settings are behind its gear rather than a tab of
            // their own, so the root shows them by selecting More and pushing them (`settingsHostIndex`).
            MoreScreen2k17(context: context, settingsController: settingsController)
        ]
        let bar: TabBarControllerCustomBar = TabBar2k17(context: context, icons: icons)
        return OldGramRootTabs(controllers: controllers, selectedIndex: 2, bar: bar, settingsHostIndex: 4)
    }
}
