// OldGram: a design system's own tab bar, shown by `TabBarControllerImpl` instead of Telegram's floating bar.
import UIKit
import Display
import TelegramPresentationData

/// A tab bar a design system draws itself (`TabBarControllerImpl.customBar`). While one is set, the tab bar controller
/// shows it docked at the bottom across the full width in every layout (never at a side), gives the current tab its
/// height as the bottom inset, switches tabs by taps on it only (no swipes between tabs), moves it below the screen while
/// the bar is hidden, and shows the edit toolbar in its place while the current tab has one.
public protocol TabBarControllerCustomBar: AnyObject {
    /// The bar's view; the tab bar controller adds it to its own view and sets its frame.
    var view: UIView { get }
    /// Set by the tab bar controller: called when the user taps the item at an index (isLongTap for a long press).
    var itemSelected: ((Int, Bool) -> Void)? { get set }
    /// Lays the bar out for the full width and returns its height, including the bottom safe inset it pads with.
    /// items are the tabs' UITabBarItems in order; the bar observes their badgeValue itself (UITabBarItem_addSetBadgeListener).
    func update(items: [UITabBarItem], selectedIndex: Int, theme: PresentationTheme, width: CGFloat, bottomInset: CGFloat, transition: ContainedViewLayoutTransition) -> CGFloat
    /// The item's frame in the bar view's coordinates, or nil.
    func frameForItem(at index: Int) -> CGRect?
}
