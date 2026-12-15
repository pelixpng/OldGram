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
        // News, Search, Messages, Notifications, More, under the 2к17 bar. Messages is the reference's dialogs
        // (MessagesScreen2k17), with Telegram's chat list off screen behind it; News shows the stories (its feed is not
        // written yet); Search is empty for now.
        // OldGram: Messages shows only chats with people and groups; channels and the Replies chat (which Notifications
        // shows) are left out of the chat list behind it too, so that its badge, which Messages shows, does not count
        // them, and the archive the root opens over it (after a story is posted) leaves them out.
        if let messagesController = chatListController as? ChatListController {
            messagesController.oldGramHidesChannels = true
        }
        let icons: [TabBar2k17Icon] = [.news, .search, .messages, .notifications, .menu]
        // OldGram: the contacts' birthdays, shared by Notifications (today's and tomorrow's) and More (its birthdays
        // block and the list of all of them), so that a read made as either tab appears serves both.
        let birthdays = ContactBirthdays2k17(context: context)
        let controllers: [ViewController] = [
            // OldGram: News: the stories of the people and channels the account follows, as the reference's 2017 news began.
            NewsScreen2k17(context: context),
            EmptyTabScreen2k17(context: context, icon: .search),
            // OldGram: Messages is the reference's dialogs (MessagesScreen2k17); Telegram's chat list stays alive off screen
            // behind it (`chatListHostIndex`), for its badge and for what the root still asks of it.
            MessagesScreen2k17(context: context, chatListController: chatListController),
            // OldGram: the bell is the reference's notifications: birthdays and reactions to the account's stories, and the replies
            // to its comments (Telegram's Replies chat).
            NotificationsScreen2k17(context: context, birthdays: birthdays),
            // OldGram: the menu tab is More, as in 2017: Telegram's settings are behind its gear rather than a tab of
            // their own, so the root shows them by selecting More and pushing them (`settingsHostIndex`).
            MoreScreen2k17(context: context, settingsController: settingsController, birthdays: birthdays)
        ]
        let bar: TabBarControllerCustomBar = TabBar2k17(context: context, icons: icons)
        // OldGram: the chat list is behind the Messages tab rather than a tab (`chatListHostIndex`).
        return OldGramRootTabs(controllers: controllers, selectedIndex: 2, bar: bar, settingsHostIndex: 4, chatListHostIndex: 2)
    }
}
