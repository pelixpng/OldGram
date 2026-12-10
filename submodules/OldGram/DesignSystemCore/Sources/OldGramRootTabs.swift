import Display
import TabBarUI

// OldGram: the tabs a design system puts in Telegram's root tab bar controller (TelegramRootController), with its own
// bar shown in place of Telegram's. See OldGramDesignSystemEntry.makeRootTabs and submodules/OldGram/README.md.
public struct OldGramRootTabs {
    /// The tabs in order; Telegram's chat list is among them, and Telegram's settings controller too unless a tab
    /// hosts it (`settingsHostIndex`). Every tab needs a tabBarItem with an image: the tab bar controller is not ready
    /// until all of them have one.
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

    // OldGram: `settingsHostIndex` added, last and nil by default, so systems with the settings as a tab pass nothing.
    public init(controllers: [ViewController], selectedIndex: Int, bar: TabBarControllerCustomBar, settingsHostIndex: Int? = nil) {
        self.controllers = controllers
        self.selectedIndex = selectedIndex
        self.bar = bar
        self.settingsHostIndex = settingsHostIndex
    }
}
