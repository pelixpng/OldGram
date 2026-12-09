import Display
import TabBarUI

// OldGram: the tabs a design system puts in Telegram's root tab bar controller (TelegramRootController), with its own
// bar shown in place of Telegram's. See OldGramDesignSystemEntry.makeRootTabs and submodules/OldGram/README.md.
public struct OldGramRootTabs {
    /// The tabs in order; Telegram's chat list and settings controllers are among them. Every tab needs a tabBarItem
    /// with an image: the tab bar controller is not ready until all of them have one.
    public let controllers: [ViewController]
    /// The tab shown first, unless the tab bar controller's current tab is one of `controllers`.
    public let selectedIndex: Int
    /// The bar shown instead of Telegram's (TabBarControllerImpl.customBar).
    public let bar: TabBarControllerCustomBar

    public init(controllers: [ViewController], selectedIndex: Int, bar: TabBarControllerCustomBar) {
        self.controllers = controllers
        self.selectedIndex = selectedIndex
        self.bar = bar
    }
}
