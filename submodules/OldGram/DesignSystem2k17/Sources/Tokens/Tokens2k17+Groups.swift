import Foundation
import UIKit
import Display

// OldGram: the 2к17 Groups screen's tokens (GroupsScreen2k17), in their own file so that Tokens2k17.swift stays as it
// is; the rows measured from a photo of the reference's 2017 «Группы».
extension Tokens2k17 {
    /// The Groups screen (GroupsScreen2k17), which the More tab's "Группы" pushes: the channels and groups of the
    /// account, one per row (the round avatar, the name, a grey second line saying what it is), under Friends' chrome:
    /// More's blue bar with the back chevron and the centred title, Friends' grey band with the round search field, and
    /// Friends' toolbar at the bottom, whose two-segment control switches between the account's subscriptions and the
    /// communities it manages. The chrome is Tokens2k17.Friends' (searchBand*, searchField*, search*, cancel*,
    /// sectionHeader*, toolbarHeight, segmented*, empty*, and Friends' colours); this enum holds the rows, the field's
    /// right inset and the rows' colours.
    ///
    /// The rows are measured from a hand-held photo of the 2017 reference on a 320 x 568 pt iPhone (the 64 pt bar ends
    /// 11.33 % down the screen: 64/568 is 11.27 %, 64/667 would be 9.60 %), rectified by a homography fitted to the
    /// screen's four edges and the bar's bottom (residuals 0.1 to 0.5 pt) at 1.05 to 1.3 px per point, under a blur of
    /// about 1.5 pt. Circles were fitted to the avatars' edges, and Inter renderings standing in for SF (SF's width
    /// factor and tracking) to the texts: the pitch and the avatar's size are good to about 0.3 pt, edges and baselines
    /// to about 0.6 pt, text sizes to about half a point, weights and colours only roughly. The photo's build draws its
    /// band (44 pt, a 28 pt field) and its toolbar control (29.5 pt, radius about 4, 10 pt side insets, 13 pt titles, a
    /// dark grey fill) in UIKit's style of the time, unlike the Friends screenshot's later build: Friends' are kept, so
    /// that the two screens pushed from More match. The bar matches More's within 0.8 pt (title baseline 27.5, the back
    /// chevron's apex 21.75 below the bar's top). The reference's dropdown chevron after the title and its globe right of it (a
    /// wireframe globe in More's gear square, its community search) are not drawn: the toolbar switches the lists, and
    /// the search band searches globally too.
    public enum Groups {
        /// The search field's right edge from the band's, inside the right safe inset, while it is resting: there is no
        /// section index to keep clear of, so the field ends as far from the right as it starts from the left (Friends'
        /// searchFieldLeftInset; the photo's UIKit-style field measures 6.8 ± 0.5).
        public static let searchFieldRightInset: CGFloat = Friends.searchFieldLeftInset

        /// A community's row: the avatar, then the name over the second line. Measured: pitch 57.92 (the avatars'
        /// centres), 57.98 (the names' baselines), 58.08 (the second lines').
        public static let rowHeight: CGFloat = 58.0
        /// The avatar's diameter (measured 46.06 to 46.65 on the cleanest disks, as tall as wide within 0.5 %), centred
        /// in the row vertically, and its left edge inside the left safe inset (measured 9.4 to 9.9). Round for every
        /// kind of community, forums included, as the reference's were.
        public static let avatarSize: CGFloat = 46.0
        public static let avatarLeft: CGFloat = 10.0
        /// The avatar's lettered placeholder (not measured: between Friends' 40 pt avatars with 16 and More's 48 pt
        /// with 20).
        public static let avatarFontSize: CGFloat = 18.0
        /// The name's and the second line's left edge inside the left safe inset (measured 65.0 to 66.1: the avatar's
        /// 10 pt again after it), and how far before the row's right edge (inside the right safe inset) they stop (a
        /// truncated name and a whole one put it between 12 and 18.5: Friends').
        public static let textLeft: CGFloat = 66.0
        public static let textRightInset: CGFloat = Friends.nameRightInset
        /// The community's name, on one line, truncated at its end. Measured 16 to 16.5 (word widths; the letters'
        /// heights lean to 16), Medium or SemiBold by its ink, Regular fitting worst: Medium, More's name weight.
        public static let nameFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        /// The name's baseline, from the row's top: 2.75 above the avatar's centre (measured 2.58 to 2.97).
        public static let nameBaseline: CGFloat = 26.25
        /// The second line (the reference's «Открытая группа»; here the kind of the community, and in the global search its
        /// subscriber or member count), on one line, truncated at its end: More's subtitle font (measured 13 to 13.5,
        /// regular).
        public static let subtitleFont: UIFont = More.subtitleFont
        /// The second line's baseline, from the row's top: 15.25 below the avatar's centre (measured 14.83 to 15.52),
        /// 18 below the name's.
        public static let subtitleBaseline: CGFloat = 44.25
        /// The hairline between two rows, from here (inside the left safe inset) to the row's right edge. The photo's
        /// hairlines are at the edge of what it shows (a dip under 1 % of the white, from about 70 pt in); they start
        /// at the text, as UIKit's of the time and More's rows do.
        public static let separatorLeft: CGFloat = textLeft
        /// How long a pressed row's highlight takes to fade once the finger lifts: the birthday rows' (and Friends').
        public static let highlightFadeDuration: Double = More.Birthdays.highlightFadeDuration

        public struct Colors {
            /// The bar, the band, the global search's header, the toolbar and its control, and the empty text:
            /// Friends'.
            public let friends: Friends.Colors
            /// The list and its rows.
            public let background: UIColor
            /// A row while it is pressed.
            public let itemHighlightedBackground: UIColor
            /// The hairlines between rows.
            public let separator: UIColor
            public let name: UIColor
            /// The second line.
            public let subtitle: UIColor
        }

        /// The Classic (day) theme: Friends' chrome and list (white rows, More's hairlines and pressed grey, black
        /// names). The second line measures a slightly blue mid grey (#6d6d6d to #888888 from its ink against the black
        /// names, by how the photo's tone curve is read): More's "go to profile" grey, #7f7f84, sits in the middle.
        public static let day = Colors(
            friends: Friends.day,
            background: Friends.day.background,
            itemHighlightedBackground: Friends.day.itemHighlightedBackground,
            separator: Friends.day.separator,
            name: Friends.day.name,
            subtitle: More.day.secondaryText
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance): Friends' night chrome and list, More's night
        /// grey.
        public static let night = Colors(
            friends: Friends.night,
            background: Friends.night.background,
            itemHighlightedBackground: Friends.night.itemHighlightedBackground,
            separator: Friends.night.separator,
            name: Friends.night.name,
            subtitle: More.night.secondaryText
        )
    }
}
