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
}
