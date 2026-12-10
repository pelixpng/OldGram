import Foundation
import Display
import AccountContext

// OldGram: how a design system hands its interface to the app. Each system module has exactly one entry;
// TelegramUI (OldGramDesignSystems.swift) is the only place that knows both of them.
public protocol OldGramDesignSystemEntry: AnyObject {
    var designSystem: OldGramDesignSystem { get }

    /// The system's main screen, put up after sign-in in place of Telegram's.
    ///
    /// Return nil to show the standard Telegram interface: both systems do so until their own screens are
    /// ready. A controller returned here takes the place of Telegram's root (AuthorizedApplicationContext.rootController)
    /// in the window. Telegram's root is still created, and calls, alerts, the terms of service and chats opened
    /// from notifications and links are all presented through it: route them to the system's own screens
    /// before returning a controller, or they will not be seen.
    func makeRootController(context: AccountContext) -> ContainableController?

    // OldGram: the last paragraph is new: the settings need not be a tab (2к17 pushes them from its More tab).
    /// The system's own root tabs, around Telegram's chat list and settings tab controllers, or nil for Telegram's tabs.
    ///
    /// The tabs go into Telegram's root (TelegramRootController), so everything presented through it keeps working.
    /// They are asked for again for every account and every time the system is applied: return new controllers
    /// (apart from the two given) and a new bar each time.
    ///
    /// The settings controller is either one of the tabs or behind the tab at `OldGramRootTabs.settingsHostIndex`,
    /// which pushes it on its stack (the root's).
    func makeRootTabs(context: AccountContext, chatListController: ViewController, settingsController: ViewController) -> OldGramRootTabs?
}
