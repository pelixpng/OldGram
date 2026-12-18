import Foundation
import UIKit
import Display

// OldGram: the 2к17 channel page's tokens (ChannelScreen2k17 and its details screen ChannelDetailsScreen2k17), in their own
// file as the person's are: only what the reference app's community page has differently from its person page.
// Everything else is Tokens2k17.Profile's, which the reference's community page shares to the point: the name's and the
// category's fonts and baselines (the person's name and status; 35.5 measured against the person's 35.6, within 0.1),
// the buttons, the counters, the wall's cards and end, the grey gaps, the details screen's header height, block gap,
// row titles and contact rows.
extension Tokens2k17 {
    /// A broadcast channel's page, as the reference app showed a public page («Наука и техника», March 2018): the
    /// person page's header block mirrored (the avatar on the right; the name, the category and the (i) on the left),
    /// «Сообщение» and «Вы подписаны», the counters, a grey band and the stories block («1 история •», «Смотреть», the
    /// thumbnails), the blue «N предложенных новости» row, then the wall's posts.
    ///
    /// Measured as Tokens2k17.Profile, from the reference app rendered by the iOS Simulator on a 375 x 667 pt iPhone at
    /// exactly 2 px per point (no blur, no scaling): edges read to the pixel, colours the flat pixels of areas and the
    /// darkest pixels of texts and glyphs, texts fitted with CoreText; frames from a dump of the app's view tree agree
    /// with all of it. The page is the screenshot 01-top (the reference notes §1-§6), the details screen 10-info (§8).
    /// Numbers are from the top of the block or row they are in.
    public enum Channel {
        /// The header's top part (the reference notes §2, 01-top): Profile.Header mirrored. The avatar
        /// (Profile.Header's size and top) on the right; the texts from the left up to the (i), which stands left of
        /// the avatar.
        public enum Header {
            /// The avatar's right edge, from the block's right edge inside the right safe inset
            /// (the reference: x 283 … 368).
            public static let avatarRightInset: CGFloat = 7.0
            /// The name's and the category's left edge, inside the left safe inset (the reference's labels at x 16).
            public static let textLeft: CGFloat = 16.0
            /// Where the texts stop, from the block's right edge inside the right safe inset: the reference's labels
            /// end at x 239, 1 pt right of the (i)'s tap target's left edge (238); on the details screen, without the
            /// (i), at 269, 14 pt left of the avatar.
            public static let textRightInset: CGFloat = 136.0
            public static let textRightInsetWithoutInfo: CGFloat = 106.0
            /// The (i)'s centre (Profile.Header.infoTapSize, infoCenterY): the reference's 44 pt button at x 238, its
            /// ring's ink centred on 260, 23 pt left of the avatar (the button's right edge 1 pt left of it).
            public static let infoCenterRightInset: CGFloat = 115.0
        }

        /// The stories block under the counters (the reference notes §5, 01-top): a 9 pt grey band, then a white block,
        /// all of it one button (the reference's GroupProfileStoriesButton), with the stories' thumbnails, the title
        /// («1 история») and a blue dot after it while a story is new, and «Смотреть» under the title.
        public enum Stories {
            /// The band (the reference's SeparatorWithBorders, 203 under the block's top): the page's grey, a hairline
            /// along its top and its bottom inside it.
            public static let bandHeight: CGFloat = 9.0
            /// The block's height under the band (the reference: 212 … 296 under the header block's top); the header
            /// block's bottom hairline lies under it.
            public static let height: CGFloat = 84.0
            /// A thumbnail: the story's picture aspect-filled, square-ish corners, clipped (the reference: 40 x 60 at
            /// 12, 12).
            public static let thumbnailSize = CGSize(width: 40.0, height: 60.0)
            public static let thumbnailLeft: CGFloat = 12.0
            public static let thumbnailTop: CGFloat = 12.0
            public static let thumbnailCornerRadius: CGFloat = 3.0
            /// Behind each thumbnail a frame in the block's colour, thumbnailBorder wider on every side (the reference:
            /// 46 x 66 at 9, 9, corner radius 6): invisible on the block, it cuts the thumbnail behind it off 3 pt
            /// before this one.
            public static let thumbnailBorder: CGFloat = 3.0
            public static let thumbnailBorderCornerRadius: CGFloat = 6.0
            /// Up to maxThumbnails thumbnails, each thumbnailStep right of the one before and behind it, the first in front
            /// (read from the reference's binary: the mock's pages have one story each).
            public static let thumbnailStep: CGFloat = 16.0
            public static let maxThumbnails: Int = 3
            /// The title («1 история»): Medium 14 (fit), dark; its left edge titleSpacing right of the last thumbnail (x 64
            /// for one), its baseline.
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let titleSpacing: CGFloat = 12.0
            public static let titleBaseline: CGFloat = 36.1
            /// The new-story dot: a dotSize circle, its left edge dotSpacing after the title's width rounded up to a whole
            /// point (the reference: the label 64 … 131, the dot at 135), its centre dotCenterY under the block's top
            /// (29 … 35).
            public static let dotSize: CGFloat = 6.0
            public static let dotSpacing: CGFloat = 4.0
            public static let dotCenterY: CGFloat = 32.0
            /// «Смотреть»: Regular 14 (fit), the reference's blue (Profile.Colors.accent; read there as #518bcc against
            /// the accent's #528bcc), at the title's left edge, its baseline.
            public static let watchFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let watchBaseline: CGFloat = 56.6
        }

        /// The blue row under the header block (the reference's «2 предложенных новости», notes §6, 01-top): its
        /// height, font, title's left edge and baseline are the person's postponed row's (Profile.Wall.postponed*), the
        /// grey gap above it Profile.headerBlockGap. Its hairlines run along its top and bottom edges across the full
        /// width.
        public enum Suggestion {
            /// The chevron's apex (MoreIcon2k17.chevron), from the row's right edge inside the right safe inset, centred on
            /// the row (the reference's `disclosure_indicator` ink 352.5 … 359.5, its middle 22 under the row's top);
            /// More's rows have it 16.9 from the edge.
            public static let chevronApexRightInset: CGFloat = 15.5
        }

        /// The details screen (the reference's GroupInfoController, notes §8, 10-info): Profile.Details but the
        /// two-line rows («Описание»), whose value is a point smaller than the person's and the row two points shorter.
        /// Their title is Profile.Details.infoTitleFont at infoTitleBaseline, as the person's.
        public enum Details {
            /// The row's height for a one-line value (the reference: 61); a longer value adds its lines.
            public static let infoRowHeight: CGFloat = 61.0
            /// The value: Regular 16 (fit; the person's are 17), its first baseline.
            public static let infoValueFont: UIFont = UIFont.systemFont(ofSize: 16.0)
            public static let infoValueBaseline: CGFloat = 45.5
        }

        /// The page's colours of its own; the rest are Profile.Colors' (profileScreen2k17Colors(theme:)).
        public struct Colors {
            /// The stories block's title («1 история»).
            public let storiesTitle: UIColor
            /// The new-story dot after it.
            public let storiesDot: UIColor
        }

        /// The Classic (day) theme: the reference app's, the darkest pixel of the title, the flat pixel of the dot.
        public static let day = Colors(
            storiesTitle: UIColor(rgb: 0x2e3033),
            storiesDot: UIColor(rgb: 0x5c9ce6)
        )

        /// The Night theme (the reference app had none): More's night text and the night tab bar's blue, as
        /// Profile.night maps them.
        public static let night = Colors(
            storiesTitle: More.night.primaryText,
            storiesDot: TabBar.night.selectedIcon
        )
    }
}
