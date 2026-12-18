import Foundation
import UIKit

// OldGram: the look of Telegram's settings-style lists under the 2к17 design system (submodules/OldGram/README.md,
// «Списки Telegram в 2к17»): the reference app's settings of 2018, which are UIKit's grouped tables of iOS 11.
// While it is on:
// - ItemListUI's block lists and ComponentFlow's ListSectionComponent lists are full width (no side margins, no
//   rounded corners), with hairlines along each block's top and bottom edges, 44 pt rows (the pre-glass style) and
//   section headers in capitals;
// - the navigation bars of those lists' screens (ItemListController, ViewControllerComponentContainer's block lists) are
//   2к17's opaque bar: the More tab's blue by day, its dark grey at night, with a white title, back chevron and buttons
//   and no button capsules, under a white status bar.
// Telegram's other screens (chats, profiles, pickers) are left as they are.
public enum OldGramClassicLists {
    /// True while the 2к17 design system is on. Set on the main queue by TelegramRootController.oldGramApplyDesignSystem
    /// (at launch, before any list is laid out, and when the system is picked); read by list layouts, some of which run
    /// off the main queue: it changes only while no such list is on screen.
    public static var isEnabled: Bool = false

    /// The sheets laying out their content at this moment (SheetComponent, ResizableSheetComponent): each raises it for
    /// the length of its layout. A ComponentFlow list block or row laid out for the first time while it is above zero is
    /// on a sheet and keeps Telegram's look there, as do the sheets themselves: the classic look is for full-screen
    /// lists, and a block widened to the screen's edges does not fit a sheet's inset content (it was cut off on the left
    /// in the gift offer sheet). The view keeps that answer, as its later updates may come from within (a row's own
    /// state) rather than through the sheet. Main queue only, as ComponentFlow's layout.
    public static var sheetLayoutDepth: Int = 0

    /// The opaque bar's colour: 2к17's (Tokens2k17.More.day.barBackground by day, Tokens2k17.More.night.barBackground at
    /// night), which Display cannot import.
    public static func barBackgroundColor(dark: Bool) -> UIColor {
        return dark ? UIColor(rgb: 0x1c1c1d) : UIColor(rgb: 0x567db6)
    }

    /// The bar's title, back chevron and buttons.
    public static let barForegroundColor: UIColor = UIColor(rgb: 0xffffff)

    // The reference's colours for Telegram's screens restyled under 2к17 (the gift sheet, GiftViewScreen), which cannot
    // import the design system's tokens: `dark` is PresentationTheme.overallDarkAppearance.

    /// The reference's blue for text, links and badges: 2к17's Tokens2k17.Profile.day.accent /
    /// Tokens2k17.Profile.night.accent.
    public static func accentColor(dark: Bool) -> UIColor {
        return dark ? UIColor(rgb: 0x6fa1e0) : UIColor(rgb: 0x528bcc)
    }

    /// The reference's filled button: Tokens2k17.Profile.day.primaryButton / Tokens2k17.Profile.night.primaryButton
    /// (its title is white).
    public static func buttonColor(dark: Bool) -> UIColor {
        return dark ? UIColor(rgb: 0x3f75b8) : UIColor(rgb: 0x5181b8)
    }

    /// The filled button while it is pressed: Tokens2k17.Profile.day.primaryButtonHighlighted /
    /// Tokens2k17.Profile.night.primaryButtonHighlighted.
    public static func buttonHighlightedColor(dark: Bool) -> UIColor {
        return dark ? UIColor(rgb: 0x34629b) : UIColor(rgb: 0x4973a5)
    }

    /// The reference's hairlines between rows: Tokens2k17.Profile.day.separator / Tokens2k17.Profile.night.separator
    /// (which is Tokens2k17.More.night.separator).
    public static func separatorColor(dark: Bool) -> UIColor {
        return dark ? UIColor(rgb: 0x3d3d40) : UIColor(rgb: 0xd7d8d9)
    }

    /// The reference's grey for secondary text (a table's titles): Tokens2k17.Profile.day.postDate /
    /// Tokens2k17.More.night.secondaryText.
    public static func secondaryTextColor(dark: Bool) -> UIColor {
        return dark ? UIColor(rgb: 0x8e8e93) : UIColor(rgb: 0x909499)
    }
}
