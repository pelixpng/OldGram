import Display
import TabBarUI

// OldGram: the tabs a design system puts in Telegram's root tab bar controller (TelegramRootController), with its own
// bar shown in place of Telegram's. See OldGramDesignSystemEntry.makeRootTabs and submodules/OldGram/README.md.
public struct OldGramRootTabs {
    // OldGram: the chat list need not be a tab either (2к17's Messages stands in for it, `chatListHostIndex`).
    /// The tabs in order: Telegram's chat list is among them unless a tab stands in for it (`chatListHostIndex`), and
    /// Telegram's settings controller too unless a tab hosts it (`settingsHostIndex`). Every tab needs a tabBarItem
    /// with an image: the tab bar controller is not ready until all of them have one.
    public let controllers: [ViewController]
    /// The tab shown first, unless the tab bar controller's current tab is one of `controllers`.
    public let selectedIndex: Int
    /// The bar shown instead of Telegram's (TabBarControllerImpl.customBar).
    public let bar: TabBarControllerCustomBar
    // OldGram: a design system may have Telegram's settings behind one of its tabs rather than as a tab (2к17's More
    // pushes them from its gear), and the root has to know which tab that is (`controllers` above now says so too).
    /// The tab that hosts Telegram's settings, which are then not among `controllers`: Telegram's settings are shown by
    /// selecting it and pushing the settings controller on the root's stack. Nil while the settings are a tab of their own
    /// (or not shown).
    public let settingsHostIndex: Int?
    // OldGram: a design system may show the chats with a screen of its own (2к17's Messages) and keep Telegram's chat
    // list alive behind it, and the root has to know which tab sends what would show the list.
    /// The tab that stands in for Telegram's chat list (2к17's Messages), which is then not among `controllers`: the
    /// root keeps the list off screen and sends what would show it to this tab. Nil while the chat list is a tab.
    public let chatListHostIndex: Int?
    // OldGram: a design system that hosts Telegram's settings may show settings of its own first (2к17's
    // reference-style list, which More's gear pushes), with Telegram's screens behind its rows.
    /// The system's own settings, which the tab at `settingsHostIndex` pushes in place of Telegram's: what shows the
    /// settings (a `tg://settings` link, the app icon, the contacts) shows these, and what needs Telegram's settings
    /// controller itself (its edit mode, the birthday, the avatars) pushes it over them. Nil to show Telegram's alone.
    public let settingsHomeController: ViewController?

    // OldGram: `settingsHostIndex` added, last and nil by default, so systems with the settings as a tab pass nothing;
    // `chatListHostIndex` after it in the same way, for systems with the chat list as a tab; `settingsHomeController`
    // after it, for systems without settings of their own.
    public init(controllers: [ViewController], selectedIndex: Int, bar: TabBarControllerCustomBar, settingsHostIndex: Int? = nil, chatListHostIndex: Int? = nil, settingsHomeController: ViewController? = nil) {
        self.controllers = controllers
        self.selectedIndex = selectedIndex
        self.bar = bar
        self.settingsHostIndex = settingsHostIndex
        self.chatListHostIndex = chatListHostIndex
        self.settingsHomeController = settingsHomeController
    }
}
