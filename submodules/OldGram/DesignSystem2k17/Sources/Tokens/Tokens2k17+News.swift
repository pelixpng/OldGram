import Foundation
import UIKit
import Display

// OldGram: the 2к17 News tab's tokens (NewsScreen2k17).
extension Tokens2k17 {
    /// The News tab (NewsScreen2k17), as the reference's 2017 news screen started: More's blue bar with the story camera on the left
    /// and the title, then on the grey background a white block with the stories (the account's camera first, then the
    /// stories of the people and channels it follows), the feed below it (not written yet). The reference's block of "Запись" and
    /// "Эфир" above the stories is left out. Measured from a screenshot of the reference's screen on a 320 pt iPhone (2.1 px per
    /// point: the 49 pt tab bar is 103 px; the bar's bottom is the screenshot's y 103.5) and from a close-up of the
    /// stories (the ring of an unseen story against the photo it surrounds). Edges and sizes are good to about 0.5 pt.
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
    }
}
