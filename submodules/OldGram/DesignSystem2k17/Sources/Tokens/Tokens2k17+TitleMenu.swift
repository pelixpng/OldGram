import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 title menu (TitleMenu2k17View and its glyphs, TitleMenu2k17Icon), the dropdown the
// reference app of 2018 opened from a screen's title: a dialog's «Показать вложения» / «Отключить уведомления» /
// «Настройки беседы» / «Очистить историю», «Вложения»' kinds, «Группы» / «Управление».
extension Tokens2k17 {
    /// The title menu: a light blurred panel under the bar, the full width, a 44 pt row per item (a grey glyph, the
    /// title, a blue checkmark on the checked row), a hairline under every row but the last; everything under the bar
    /// dimmed. Measured from the reference's group title menu (a 750 x 1334 screenshot, 2 px per pt, of a 375 x 667 pt
    /// iPhone: the bar's blue ends at y 64 pt and its hairline (#abadae, the bar's own) lies over the panel's first
    /// half point; rows from 64 pt every 44 pt, the hairlines at 107.5, 151.5 and 195.5, none under the fourth row, the
    /// glyphs centred on the rows); the checkmark from two later screenshots of the same menu (the «Группы» title's,
    /// the attachments' kinds), which match it.
    public enum TitleMenu {
        /// A row, from the bar's bottom edge down.
        public static let rowHeight: CGFloat = 44.0
        /// The glyph's square (TitleMenu2k17Icon draws in it, centred), centred glyphCenterX from the left safe edge
        /// and on the row. The glyphs' ink is about 20 pt (the gallery's 20 x 20, the bin's 16 x 20.5, the two people's
        /// 22 x 13.5), centred on x 26.
        public static let glyphCenterX: CGFloat = 26.0
        public static let glyphSize: CGFloat = 26.0
        /// The title: Regular 17 (the cap height of «Показать вложения» 12 pt), its left edge titleLeft from the left
        /// safe edge (the ink of «П» from 53.5), its baseline titleBaseline below the row's top (the ink ends at 92 pt
        /// in the first row).
        public static let titleFont: UIFont = UIFont.systemFont(ofSize: 17.0)
        public static let titleLeft: CGFloat = 52.0
        public static let titleBaseline: CGFloat = 28.0
        /// The space between the title's end and the checkmark (or the right safe edge).
        public static let titleRightSpacing: CGFloat = 8.0
        /// The checkmark on the checked row: UIKit's cell checkmark of the time, its ink checkmarkSize (x 340 to 356.5,
        /// y 16 to 28 in its row), ending checkmarkRightInset before the right safe edge, centred on the row.
        public static let checkmarkSize: CGSize = CGSize(width: 17.0, height: 12.5)
        public static let checkmarkRightInset: CGFloat = 18.5
        public static let checkmarkLineWidth: CGFloat = 1.8
        /// The hairline under a row but the last, in the row's last pixel, from separatorLeft (from the left safe edge)
        /// to the right edge (from 108 px in the screenshot).
        public static let separatorLeft: CGFloat = 54.0
        /// Everything under the bar (under the panel too: the panel blurs it) is dimmed with black at dimAlpha by day
        /// (the reference's 40 %: the input panel's #edf3fa becomes #8e9296) and at nightDimAlpha at night (the
        /// Messages menu's).
        public static let dimAlpha: CGFloat = 0.4
        public static let nightDimAlpha: CGFloat = Messages.Menu.nightDimAlpha
        /// The panel drops down from under the bar and the dimming fades in, and back, in animationDuration (the
        /// Messages and News menus'; the reference's is not measured).
        public static let animationDuration: Double = Messages.Menu.animationDuration

        public struct Colors {
            /// The panel: a blur of the dimmed screen under it, panelTint over the blur. The reference's is lighter
            /// than UIKit's extra light blur alone (#f4f7f9 over a dimmed dialog, #f4f5f7 over a dimmed white list,
            /// where the blur gives about #e4e4e4): about white 0.92 over what is under it, a hint of its colour
            /// showing through.
            public let blurStyle: UIBlurEffect.Style
            public let panelTint: UIColor
            /// The glyphs: the reference's flat grey (#909499).
            public let glyph: UIColor
            /// The titles: black.
            public let title: UIColor
            /// The checkmark: iOS's blue (#007aff in the screenshots).
            public let checkmark: UIColor
            /// The hairlines: #dcdde0 over the panel's #f4f7f9, black at 0.1.
            public let separator: UIColor
            /// A row while it is pressed (not measured: a shade of the hairlines' colour over the panel).
            public let highlightedBackground: UIColor

            public init(blurStyle: UIBlurEffect.Style, panelTint: UIColor, glyph: UIColor, title: UIColor, checkmark: UIColor, separator: UIColor, highlightedBackground: UIColor) {
                self.blurStyle = blurStyle
                self.panelTint = panelTint
                self.glyph = glyph
                self.title = title
                self.checkmark = checkmark
                self.separator = separator
                self.highlightedBackground = highlightedBackground
            }
        }

        /// The Classic (day) theme.
        public static let day = Colors(
            blurStyle: .extraLight,
            panelTint: UIColor(white: 1.0, alpha: 0.6),
            glyph: UIColor(rgb: 0x909499),
            title: UIColor(rgb: 0x000000),
            checkmark: Settings.day.checkmark,
            separator: UIColor(white: 0.0, alpha: 0.1),
            highlightedBackground: UIColor(white: 0.0, alpha: 0.08)
        )

        /// The Night theme: the reference had no night look. UIKit's dark blur (the News menu's night panel) with no
        /// tint, More's night text and grey, iOS's night blue, hairlines about as light over the blur as More's night
        /// ones over its rows.
        public static let night = Colors(
            blurStyle: .dark,
            panelTint: UIColor.clear,
            glyph: More.night.secondaryText,
            title: More.night.primaryText,
            checkmark: Settings.night.checkmark,
            separator: UIColor(white: 1.0, alpha: 0.13),
            highlightedBackground: UIColor(white: 1.0, alpha: 0.08)
        )
    }
}
