import Foundation
import UIKit
import Display

// OldGram: the tokens of what the 2к17 dialog (DialogScreen2k17) adds around its list for bots and long histories, none of
// which the reference app of 2018 had, so they are ours in its style: the round button that goes down to the newest
// messages (with its unread badge), a bot's inline keyboard under a bubble, its reply keyboard and its commands in the
// system keyboard's place, and the bot's buttons in the input bar. The list's own tokens are Tokens2k17.Dialog, the
// bar's Tokens2k17.DialogBar, the input bar's Tokens2k17.PostComments.InputBar.
extension Tokens2k17 {
    public enum DialogBots {
        /// The round button at the bottom right of the list, over the input bar: a circle `size` across with a hairline
        /// ring and a light shadow, a thin chevron down in it; the unread count's badge on its top edge. It shows when
        /// the list is more than `showDistanceScreens` of the visible height above its end (or newer messages are not
        /// loaded), and comes and goes in `appearDuration`, from `hiddenScale`.
        public enum GoDown {
            public static let size: CGFloat = 40.0
            public static let rightInset: CGFloat = 8.0
            public static let bottomSpacing: CGFloat = 10.0
            public static let ringWidth: CGFloat = 0.5
            public static let shadowRadius: CGFloat = 3.0
            public static let shadowOffsetY: CGFloat = 1.0
            /// The chevron: chevronSize, strokes chevronLineWidth wide with round ends, chevronOffsetY under the centre
            /// (optically).
            public static let chevronSize: CGSize = CGSize(width: 15.0, height: 7.5)
            public static let chevronLineWidth: CGFloat = 1.5
            public static let chevronOffsetY: CGFloat = 1.0
            /// The badge: Medium 12 white on the accent, badgeHeight tall, at least as wide, badgePadding at each side of
            /// its text; its centre badgeCenterY under the circle's top.
            public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 12.0, weight: .medium)
            public static let badgeHeight: CGFloat = 18.0
            public static let badgePadding: CGFloat = 5.5
            public static let badgeCenterY: CGFloat = 0.0
            public static let showDistanceScreens: CGFloat = 1.0
            public static let appearDuration: Double = 0.2
            public static let hiddenScale: CGFloat = 0.6
        }

        /// A bot's inline keyboard under a bubble (Telegram's inline markup): rows of buttons topSpacing under the bubble,
        /// buttonHeight tall, spacing apart, as wide as the bubble (or as their titles need, up to the widest bubble), the
        /// buttons of a row sharing it; each a rounded box (cornerRadius, a strokeWidth outline) with its title (Medium
        /// 14, titleInset from its sides, one line).
        public enum InlineKeyboard {
            public static let topSpacing: CGFloat = 4.0
            public static let buttonHeight: CGFloat = 36.0
            public static let spacing: CGFloat = 4.0
            public static let cornerRadius: CGFloat = 6.0
            public static let strokeWidth: CGFloat = 0.5
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let titleInset: CGFloat = 8.0
        }

        /// A bot's reply keyboard in the system keyboard's place: rows of buttons (buttonHeight, spacing apart, inset
        /// from the panel's sides and top), each a rounded box with its title (Regular 16); at most maxHeightFraction of
        /// the screen tall, scrolling beyond. It comes and goes in animationDuration.
        public enum ReplyKeyboard {
            public static let inset: CGFloat = 6.0
            public static let spacing: CGFloat = 6.0
            public static let buttonHeight: CGFloat = 42.0
            public static let cornerRadius: CGFloat = 6.0
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 16.0)
            public static let titleInset: CGFloat = 8.0
            public static let maxHeightFraction: CGFloat = 0.4
            public static let animationDuration: Double = 0.25
        }

        /// A bot's commands in the system keyboard's place: rows rowHeight tall, the command (Medium 15) and its
        /// description (Regular 13, grey) from textLeft, their baselines under the row's top, a hairline under each from
        /// textLeft; at most maxVisibleRows shown, scrolling beyond.
        public enum Commands {
            public static let rowHeight: CGFloat = 48.0
            public static let commandFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
            public static let descriptionFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let textLeft: CGFloat = 16.0
            public static let commandBaseline: CGFloat = 20.0
            public static let descriptionBaseline: CGFloat = 37.0
            public static let maxVisibleRows: CGFloat = 4.5
        }

        /// The bot's buttons in the input bar: a button leadingWidth wide left of the paperclip (the commands' «/» glyph,
        /// Tokens2k17.PostComments.InputBar.glyphSize square, at the glyph's place), or the bot's web app menu as a pill
        /// (menuHeight tall, Medium 14 white on the accent, menuPadding at its sides, at most menuMaxWidth, menuSideInset
        /// from the bar's left); the reply keyboard's toggle inside the field, fieldButtonWidth wide, left of the smile.
        public enum InputButtons {
            public static let leadingWidth: CGFloat = 40.0
            public static let leadingGlyphLeft: CGFloat = 8.0
            public static let menuHeight: CGFloat = 28.0
            public static let menuFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let menuPadding: CGFloat = 10.0
            public static let menuMaxWidth: CGFloat = 110.0
            public static let menuSideInset: CGFloat = 8.0
            public static let fieldButtonWidth: CGFloat = 30.0
        }

        public struct Colors {
            /// The go-down button: its disc, ring, chevron, shadow; its badge and the badge's text.
            public let goDownBackground: UIColor
            public let goDownRing: UIColor
            public let goDownChevron: UIColor
            public let goDownShadow: UIColor
            public let badgeBackground: UIColor
            public let badgeText: UIColor
            /// The keyboards' buttons: fill, outline, title; a reply keyboard's or the commands' panel.
            public let buttonBackground: UIColor
            public let buttonStroke: UIColor
            public let buttonTitle: UIColor
            public let panelBackground: UIColor
            /// The commands: a row's fill, its command and description, the hairlines.
            public let rowBackground: UIColor
            public let commandText: UIColor
            public let descriptionText: UIColor
            public let separator: UIColor
            /// The web app menu's pill and its title.
            public let menuBackground: UIColor
            public let menuTitle: UIColor
        }

        /// The Classic (day) theme: the dialog's white incoming bubble and its outline for the buttons and the go-down
        /// disc, the dialog's link blue for the titles, the accent blue for the badge and the menu.
        public static let day = Colors(
            goDownBackground: UIColor(rgb: 0xffffff),
            goDownRing: UIColor(rgb: 0xcbd0d6),
            goDownChevron: UIColor(rgb: 0x8d96a1),
            goDownShadow: UIColor(white: 0.0, alpha: 0.16),
            badgeBackground: UIColor(rgb: 0x5181b8),
            badgeText: UIColor(rgb: 0xffffff),
            buttonBackground: UIColor(rgb: 0xffffff),
            buttonStroke: UIColor(rgb: 0xcbd0d6),
            buttonTitle: UIColor(rgb: 0x3c6a9e),
            panelBackground: UIColor(rgb: 0xedf0f4),
            rowBackground: UIColor(rgb: 0xffffff),
            commandText: UIColor(rgb: 0x000000),
            descriptionText: UIColor(rgb: 0x818c99),
            separator: UIColor(rgb: 0xe1e3e6),
            menuBackground: UIColor(rgb: 0x5181b8),
            menuTitle: UIColor(rgb: 0xffffff)
        )

        /// The Night theme (the reference app had none), as the dialog's night: its grey incoming bubble for the buttons
        /// and the disc, More's night greys, the night bar's blue for the accents.
        public static let night = Colors(
            goDownBackground: More.night.itemBackground,
            goDownRing: More.night.separator,
            goDownChevron: More.night.secondaryText,
            goDownShadow: UIColor(white: 0.0, alpha: 0.4),
            badgeBackground: TabBar.night.selectedIcon,
            badgeText: UIColor(rgb: 0xffffff),
            buttonBackground: More.night.itemBackground,
            buttonStroke: More.night.separator,
            buttonTitle: UIColor(rgb: 0x8ab8f0),
            panelBackground: More.night.background,
            rowBackground: More.night.itemBackground,
            commandText: More.night.primaryText,
            descriptionText: More.night.secondaryText,
            separator: More.night.separator,
            menuBackground: TabBar.night.selectedIcon,
            menuTitle: UIColor(rgb: 0xffffff)
        )
    }
}
