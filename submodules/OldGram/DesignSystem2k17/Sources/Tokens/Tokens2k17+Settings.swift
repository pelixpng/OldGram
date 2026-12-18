import Foundation
import UIKit
import Display

// OldGram: the 2к17 settings' tokens (SettingsScreen2k17), in their own file so that Tokens2k17.swift stays as it is;
// measured from the reference app (March 2018) running in the iOS Simulator.
extension Tokens2k17 {
    /// The settings (SettingsScreen2k17), which the More tab's gear pushes: the reference's «Настройки» of 2018 and the
    /// lists it opens («Учётная запись», «Основные», «О приложении» and the pickers), with Telegram's screens behind
    /// their rows.
    ///
    /// Measured from the reference app rendered by the iOS Simulator on a 375 x 667 pt iPhone at exactly 2 px per
    /// point, with no blur and no scaling: edges are read to the pixel (half a point), text sizes from the words' ink
    /// widths against SF's (all within 0.5 pt of 17 or 13 pt), colours from flat areas and from the darkest pixel of
    /// 17 pt text.
    ///
    /// The main list is More's in every measure: its 44 pt rows, the 30 pt glyph square at 12 pt, the titles and the
    /// hairlines between rows at 54 pt, the chevron, the title's baseline, the 16 pt gaps between blocks and the
    /// blocks' hairlines inside their edges, so it uses Tokens2k17.More's numbers; its glyphs are SettingsIcon2k17.
    /// Its colours differ from the 2017 screenshots More was measured from by a few units at most (the bar #5080b7
    /// against #567db6, the background #ebedf0 against #ededf2, the hairlines #d7d8d9 against #d8d8dc, the glyphs
    /// #aaaeb3 against #acaeb2), and the reference app draws a #a4a6a8 hairline under its bar: More's colours and bar
    /// are kept, so that the settings match the tab they are pushed from.
    ///
    /// The other lists are UIKit's grouped tables of iOS 11 in the reference's colours: no glyphs, titles and hairlines
    /// at 15 pt, grey values before the chevron, grey section headers in capitals over their blocks and grey footers
    /// under them, and UIKit's spacing: 17.5 pt above the first section, a header 17.5 pt tall (38 pt with a title), a
    /// footer 17.5 pt tall (8 pt above and below its text when it has one).
    public enum Settings {
        /// A row's title and the hairline under it, from the row's left edge inside the left safe inset, in the
        /// lists without glyphs. The main list's are More's (Tokens2k17.More.rowTitleLeft, separatorLeft).
        public static let plainTitleLeft: CGFloat = 15.0
        public static let plainSeparatorLeft: CGFloat = 15.0

        /// The grey value at a row's right end («@a.morozov» in the reference's «Короткое имя»): the title's size, its
        /// right edge this far from the row's right edge inside the right safe inset (13 pt before the chevron's ink).
        public static let valueFont: UIFont = UIFont.systemFont(ofSize: 17.0)
        public static let valueRightInset: CGFloat = 36.0
        /// The space kept between a title and the value after it.
        public static let valueLeadingSpacing: CGFloat = 8.0

        /// «Выйти»: the row's title centred in it, in red, with no chevron; the title's size and baseline.
        public static let destructiveFont: UIFont = UIFont.systemFont(ofSize: 17.0)

        /// The space above the first section, under the bar.
        public static let topInset: CGFloat = 17.5
        /// A section's header: the space between the previous section (or the top inset) and the block, with the
        /// header's title in it when it has one.
        public static let headerHeight: CGFloat = 17.5
        public static let titledHeaderHeight: CGFloat = 38.0
        /// The header's title, in capitals: its left edge (inside the left safe inset), its baseline from the header's
        /// top (9.5 pt above the block's top hairline), its size.
        public static let headerLeft: CGFloat = 15.0
        public static let headerBaseline: CGFloat = 28.5
        public static let headerFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        /// A section's footer: the space under the block, or, with a text, the text with this much space above and
        /// below it.
        public static let footerHeight: CGFloat = 17.5
        public static let footerTextTop: CGFloat = 8.0
        public static let footerTextBottom: CGFloat = 8.0
        public static let footerLeft: CGFloat = 15.0
        /// The footer's right edge, from the list's right edge inside the right safe inset.
        public static let footerRight: CGFloat = 15.0
        public static let footerFont: UIFont = UIFont.systemFont(ofSize: 13.0)

        /// A picked row's checkmark (the reference's pickers, as «Кого видно в списке моих друзей»: UIKit's cell
        /// checkmark in iOS's blue), in its square: its ink 15 x 14.5 pt, ending checkmarkRightInset from the row's
        /// right edge (inside the right safe inset), centred on the row.
        public static let checkmarkSize: CGFloat = 16.0
        public static let checkmarkRightInset: CGFloat = 17.0

        /// A row with a picture before its title («Иконка приложения»'s icons), as the reference's «Уведомления» draws
        /// its rows with a round glyph: the picture 30 pt square, 15 pt from the row's left edge (inside the left safe
        /// inset) and centred on the row; the title and the hairline under the row from 56 pt. Measured from the
        /// reference app's «Уведомления» (the glyphs' ink 60 px wide from x = 30 px, the titles' ink and the hairlines
        /// from 112-113 px).
        public static let imageLeft: CGFloat = 15.0
        public static let imageSize: CGFloat = 30.0
        public static let imageTitleLeft: CGFloat = 56.0
        /// An app icon's corners in such a row: iOS's icon mask at 30 pt, in the proportion of aboutIconCornerRadius
        /// (21 pt at 96 pt).
        public static let appIconCornerRadius: CGFloat = 6.5

        /// A switch row (the reference's «Сжимать фотографии» in «Основные», «Разрешить комментарии» in «Учётная
        /// запись»): UIKit's switch of the time, 51 x 31 pt (ClassicSwitchView.classicSize; 102 x 62 px in the
        /// screenshots), centred on the row, its right edge this far from the row's right edge inside the right safe
        /// inset (the track's green ends at x = 719 px of 750).
        public static let switchRightInset: CGFloat = 15.0

        /// «О приложении»'s top: the app's icon, centred, and the version under it, then the list.
        public static let aboutIconTop: CGFloat = 40.0
        public static let aboutIconSize: CGFloat = 96.0
        /// The icon's corner radius: iOS's for a 96 pt icon of the time (the reference's is part of its picture).
        public static let aboutIconCornerRadius: CGFloat = 21.0
        /// The version's baseline, from the list's top.
        public static let aboutVersionBaseline: CGFloat = 163.0
        public static let aboutVersionFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        /// The first block's top, from the list's top.
        public static let aboutBlockTop: CGFloat = 204.0

        public struct Colors {
            /// A row's grey value.
            public let value: UIColor
            /// The headers' and the footers' text.
            public let headerText: UIColor
            /// The about screen's version.
            public let versionText: UIColor
            /// «Выйти».
            public let destructive: UIColor
            /// A picked row's checkmark.
            public let checkmark: UIColor
            /// A switch's track when it is on.
            public let switchOn: UIColor
            /// A switch's track when it is off.
            public let switchOff: UIColor
        }

        /// The Classic (day) theme: UIKit's greys of the time, which the screenshots show (#8a8a8e is the darkest pixel
        /// of the 17 pt values, #6d6d72 the headers' and footers'), the reference's own grey for the version, iOS's
        /// red. The switch's green is the flat colour of the on tracks in the reference's «Основные» and «Учётная
        /// запись» (#34c759); the screenshots show no switch that is off, so the off track is UIKit's light grey.
        public static let day = Colors(
            value: UIColor(rgb: 0x8e8e93),
            headerText: UIColor(rgb: 0x6d6d72),
            versionText: UIColor(rgb: 0x6c737a),
            destructive: UIColor(rgb: 0xff3b30),
            checkmark: UIColor(rgb: 0x007aff),
            switchOn: UIColor(rgb: 0x34c759),
            switchOff: UIColor(rgb: 0xe9e9ea)
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance): the greys of More's night text, iOS's dark red,
        /// blue and green, and UIKit's dark grey for a switch that is off (the 2018 reference had no night look to
        /// measure).
        public static let night = Colors(
            value: UIColor(rgb: 0x8e8e93),
            headerText: UIColor(rgb: 0x8e8e93),
            versionText: UIColor(rgb: 0x8e8e93),
            destructive: UIColor(rgb: 0xff453a),
            checkmark: UIColor(rgb: 0x0a84ff),
            switchOn: UIColor(rgb: 0x30d158),
            switchOff: UIColor(rgb: 0x39393d)
        )
    }
}
