import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 Messages tab's title menu and folder tabs (MessagesMenu2k17.swift).
extension Tokens2k17.Messages {
    /// The title «Сообщения ⌄» (a button: it opens the menu) and the menu under the bar, as the reference's later
    /// versions had their title open a list under it. Not measured: the reference's 2017 Messages title had no menu
    /// (the user's 2018 picture has the chevron, 11 x 6 pt at 375 pt, 4 pt after the title); the menu's rows are More's
    /// section rows: «Сообщения» and «Архив» with a checkmark on the list shown, then the switches.
    public enum Menu {
        /// The chevron after the title: a "⌄" titleChevronSize big, its line titleChevronLineWidth, titleChevronSpacing
        /// after the title, its middle titleChevronBaselineOffset above the title's baseline (the lower-case letters'
        /// middle); turned over while the menu is open.
        public static let titleChevronSize: CGSize = CGSize(width: 11.0, height: 6.0)
        public static let titleChevronLineWidth: CGFloat = 1.6
        public static let titleChevronSpacing: CGFloat = 4.0
        public static let titleChevronBaselineOffset: CGFloat = 5.5
        /// The menu's rows: More's section rows (Tokens2k17.More.rowHeight, rowTitleFont, rowTitleBaseline), the title
        /// rowTitleLeftInset from the left safe edge, the switch rowSwitchRightInset from the right one, the hairlines
        /// between the rows from the title's left edge.
        public static let rowTitleLeftInset: CGFloat = 16.0
        public static let rowSwitchRightInset: CGFloat = 16.0
        /// The rows «Сообщения» and «Архив» above the switches, the list shown checked: the title menu's checkmark
        /// (Tokens2k17.TitleMenu.checkmarkSize, its line), in the switches' blue, its ink ending checkmarkRightInset
        /// before the right safe edge (about where the switches end), centred on the row.
        public static let checkmarkRightInset: CGFloat = 18.0
        /// The content under the menu is dimmed with black at dimAlpha by day and nightDimAlpha at night.
        public static let dimAlpha: CGFloat = 0.3
        public static let nightDimAlpha: CGFloat = 0.5
        /// The menu slides down from under the bar, and back, in animationDuration.
        public static let animationDuration: Double = 0.25
    }

    /// The folder tabs under the search band while the menu's "Папки" is on: Telegram's folders as text tabs, "Все чаты"
    /// among them where Telegram puts it, with each folder's unread count in a capsule after its title, the selected tab
    /// in the bar's blue with a line under it; they scroll sideways when they do not fit. Not the reference's (it had
    /// no folders): a strip of the 2к17 screens' look, More's white with a hairline under it.
    public enum Folders {
        public static let stripHeight: CGFloat = 40.0
        /// The first tab starts stripLeftInset from the left safe edge; a tab has tabHorizontalPadding on each side of
        /// its title (and counter).
        public static let stripLeftInset: CGFloat = 4.0
        public static let tabHorizontalPadding: CGFloat = 12.0
        public static let titleFont: UIFont = UIFont.systemFont(ofSize: 15.0)
        public static let selectedTitleFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
        /// The title's baseline, from the strip's top.
        public static let titleBaseline: CGFloat = 25.0
        /// The counter after the title: a capsule counterHeight tall and at least as wide, counterSpacing after it.
        public static let counterHeight: CGFloat = 18.0
        public static let counterHorizontalPadding: CGFloat = 5.5
        public static let counterSpacing: CGFloat = 5.0
        public static let counterFont: UIFont = UIFont.systemFont(ofSize: 12.0, weight: .semibold)
        /// The selected tab's line along the strip's bottom, as wide as the tab's text, selectionLineHeight tall with
        /// rounded top corners.
        public static let selectionLineHeight: CGFloat = 2.0
    }
}
