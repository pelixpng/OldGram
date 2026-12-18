import Foundation
import UIKit
import Display

// OldGram: the 2к17 News tab's tokens (NewsScreen2k17).
extension Tokens2k17 {
    /// The News tab (NewsScreen2k17), as the reference's 2017 news screen started: More's blue bar with the story
    /// camera on the left and the title, then on the grey background a white block with the stories (the account's
    /// camera first, then the stories of the people and channels it follows), the feed below it (not written yet). The
    /// reference's block of "Запись" and "Эфир" above the stories is left out. Measured from a screenshot of the
    /// reference's screen on a 320 pt iPhone (2.1 px per point: the 49 pt tab bar is 103 px; the bar's bottom is the
    /// screenshot's y 103.5) and from a close-up of the stories (the ring of an unseen story against the photo it
    /// surrounds). Edges and sizes are good to about 0.5 pt.
    public enum News {
        /// The bar is More's (Tokens2k17.More.barHeight, titleFont, titleBaseline, colours). The camera sits where the gear
        /// sits on More, mirrored: its centre gearCenterY under the status bar and cameraCenterLeftInset from the left
        /// edge (the screenshot's centre is at 24.1); its tap target is More's gearTapSize.
        public static let cameraCenterLeftInset: CGFloat = 24.0
        /// The camera glyph's square in the bar: the body 22 x 14.5 pt with its 18 pt height over the bump.
        public static let barCameraSize: CGFloat = 24.0

        /// The stories block, right under the bar, as tall as the screenshot's (106.2 pt: avatar 14.3 below its top,
        /// the name's baseline 87.8), with More's hairlines at its top and bottom edges.
        public static let storiesBlockHeight: CGFloat = 106.0
        /// The grey gap under a block, between it and the next one (9.3 to 10.7 pt on the screenshot).
        public static let blockGap: CGFloat = 10.0
        /// The stories go left to right in columns storyItemWidth wide (the avatars' centres 71.6 pt apart), the first
        /// storiesLeftInset from the left safe edge (its avatar's left edge at 16), and scroll sideways when they do not
        /// fit; the last column ends storiesLeftInset before the right edge.
        public static let storiesLeftInset: CGFloat = 8.0
        public static let storyItemWidth: CGFloat = 72.0
        /// The avatar (and the camera's circle), centred in its column, storyAvatarTop below the block's top (56.7 pt
        /// across on the screenshot, the camera's circle 55.2: the reference's 56).
        public static let storyAvatarSize: CGFloat = 56.0
        public static let storyAvatarTop: CGFloat = 14.5
        /// An unseen story's ring around the avatar: a gap storyRingGap wide in the block's colour, then the ring
        /// storyRingWidth wide (on the close-up the ring is 3.4 % and the gap 2.9 % of the photo's width: 1.9 and 1.6 pt
        /// on a 56 pt avatar). Its outer edge is 3.5 pt outside the avatar.
        public static let storyRingWidth: CGFloat = 2.0
        public static let storyRingGap: CGFloat = 1.5
        /// The camera glyph's square in the camera's circle (its body 19.3 pt wide on the screenshot, against the bar's
        /// 22: the bar's glyph at 0.875).
        public static let storyCameraSize: CGFloat = 21.0
        /// The name under the avatar, centred in its column with storyNameHorizontalInset on each side (the reference cut
        /// "Cyberspo…" at 61 pt), truncated at its end. 12 pt regular: "История" is 46.7 pt of ink (SF 12 pt: about 48.4
        /// of advance), its cap height 8.1.
        public static let storyNameFont: UIFont = UIFont.systemFont(ofSize: 12.0)
        public static let storyNameBaseline: CGFloat = 88.0
        public static let storyNameHorizontalInset: CGFloat = 4.0
        /// A story's column while it is pressed: dimmed, as the bar buttons are.
        public static let storyHighlightedAlpha: CGFloat = 0.5

        public struct Colors {
            /// The bar, the screen's grey and the block (with its hairlines) are More's.
            public let more: More.Colors
            /// The camera's circle, an unseen story's ring and its name: the reference's blue (the camera's circle on the
            /// screenshot, #5786cc, a flat area).
            public let accent: UIColor
            /// The camera glyph in the bar and in its circle.
            public let cameraGlyph: UIColor
            /// A seen story's name: More's grey.
            public let seenName: UIColor

            public init(more: More.Colors, accent: UIColor, cameraGlyph: UIColor, seenName: UIColor) {
                self.more = more
                self.accent = accent
                self.cameraGlyph = cameraGlyph
                self.seenName = seenName
            }
        }

        public static let day = Colors(
            more: More.day,
            accent: UIColor(rgb: 0x5786cc),
            cameraGlyph: UIColor(rgb: 0xffffff),
            seenName: More.day.secondaryText
        )

        /// At night the blue is the tab bar's selected icon's, as on the other 2к17 screens.
        public static let night = Colors(
            more: More.night,
            accent: TabBar.night.selectedIcon,
            cameraGlyph: UIColor(rgb: 0xffffff),
            seenName: More.night.secondaryText
        )

        /// The title «Новости ⌄» / «Архив ⌄» and the menu it opens under the bar (NewsMenu2k17View): «Новости» and
        /// «Архив», the one shown checked. Measured from the reference app's news title menu (March 2018) on a 375 pt
        /// iPhone SE (a screenshot, 750 x 1334, 2 px per pt; the bar's bottom at y 128 px), which lists «Новости»,
        /// «Друзья», «Фотографии», «Видеозаписи», «Трансляции» and «Настроить новости»: only the first row's look is
        /// taken. The title and its chevron are the Messages tab's (MessagesTitleButton2k17, Tokens2k17.Messages.Menu:
        /// the reference's chevron is 11 x 5.5 pt of ink, 6 pt after the title's ink); the reference centres the title
        /// alone on the screen (its ink 154 to 220 pt), the chevron hanging after it.
        public enum Menu {
            /// The rows, right under the bar: 44 pt each (the hairlines at y 215, 303, 391, 479, 567 px).
            public static let rowHeight: CGFloat = 44.0
            /// The glyph, in a glyphSize square centred glyphCenterX from the left safe edge and on the row: the glyphs'
            /// ink is centred at x 26 pt (news 17 to 35, people 18 to 34, camera 16 to 36, broadcasts 15 to 37) and on
            /// their rows. The news glyph's frame is 18 x 20 pt of ink (y 76 to 96): the tab bar's 30 pt news glyph
            /// (its frame 20.7 x 22.85) drawn at 26 pt.
            public static let glyphCenterX: CGFloat = 26.0
            public static let glyphSize: CGFloat = 26.0
            /// The title: Regular 17 (the cap height of «Новости» 12 pt, its ink 65 pt wide), its left edge titleLeft from
            /// the left safe edge (the ink from 52.5-53.5, «Д» from 52) and its baseline titleBaseline below the row's
            /// top (the ink of «Новости» ends at y 92 pt, the row starting at 64).
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 17.0)
            public static let titleLeft: CGFloat = 52.0
            public static let titleBaseline: CGFloat = 28.0
            /// The checkmark on the row shown: UIKit's cell checkmark of the time, its ink checkmarkSize (17 x 12.5 pt,
            /// x 339.5 to 356.5, y 80 to 92.5), ending checkmarkRightInset before the right safe edge, centred on the
            /// row; iOS's blue (#007aff, Tokens2k17.Settings' checkmark).
            public static let checkmarkSize: CGSize = CGSize(width: 17.0, height: 12.5)
            public static let checkmarkRightInset: CGFloat = 18.5
            /// The hairline under a row but the last, from the title's left edge to the right edge (from x 104 px).
            public static let separatorLeft: CGFloat = 52.0
            /// The content under the menu is dimmed with black at dimAlpha by day (a white card under it shows #999999),
            /// and at nightDimAlpha at night (the Messages menu's).
            public static let dimAlpha: CGFloat = 0.4
            public static let nightDimAlpha: CGFloat = Tokens2k17.Messages.Menu.nightDimAlpha
            /// The panel slides down from under the bar, and back, in animationDuration (the Messages menu's; the
            /// reference's is not measured).
            public static let animationDuration: Double = Tokens2k17.Messages.Menu.animationDuration

            public struct Colors {
                /// The panel: a blur of the dimmed content under it. The reference's is light and translucent: #e3e3e4
                /// over a dimmed white card, tinted by what is under it (#d4dce5 over a blue one), which is UIKit's
                /// extra light blur over the dimming (its white at 0.8 over #999999 gives #e4e4e4).
                public let blurStyle: UIBlurEffect.Style
                /// The glyphs: the reference's grey (#909499, the darkest pixel of the news glyph's frame).
                public let glyph: UIColor
                /// The titles: black (#000000 in the ink of «Новости»).
                public let title: UIColor
                /// The checkmark.
                public let checkmark: UIColor
                /// The hairlines: #cbcccd over the panel's #e3e3e4, black at about 0.1.
                public let separator: UIColor
                /// A row while it is pressed (not measured: a shade of the hairlines' colour over the blur).
                public let highlightedBackground: UIColor

                public init(blurStyle: UIBlurEffect.Style, glyph: UIColor, title: UIColor, checkmark: UIColor, separator: UIColor, highlightedBackground: UIColor) {
                    self.blurStyle = blurStyle
                    self.glyph = glyph
                    self.title = title
                    self.checkmark = checkmark
                    self.separator = separator
                    self.highlightedBackground = highlightedBackground
                }
            }

            public static let day = Colors(
                blurStyle: .extraLight,
                glyph: UIColor(rgb: 0x909499),
                title: UIColor(rgb: 0x000000),
                checkmark: Settings.day.checkmark,
                separator: UIColor(white: 0.0, alpha: 0.1),
                highlightedBackground: UIColor(white: 0.0, alpha: 0.08)
            )

            /// The reference had no night look: UIKit's dark blur, More's night text and grey, iOS's night blue, and
            /// hairlines about as light over the blur as More's night ones over its rows.
            public static let night = Colors(
                blurStyle: .dark,
                glyph: More.night.secondaryText,
                title: More.night.primaryText,
                checkmark: Settings.night.checkmark,
                separator: UIColor(white: 1.0, alpha: 0.13),
                highlightedBackground: UIColor(white: 1.0, alpha: 0.08)
            )
        }
    }
}
