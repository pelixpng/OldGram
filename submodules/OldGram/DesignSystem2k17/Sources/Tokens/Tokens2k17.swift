import Foundation
import UIKit
import Display

// OldGram: the 2к17 design tokens. Colours, fonts, spacing and radii go here as nested types
// (Tokens2k17.Colors, Tokens2k17.Typography, ...); only 2к17 code uses them.
public enum Tokens2k17 {
    /// The bottom tab bar (TabBar2k17): an opaque bar docked to the bottom edge, icons without titles.
    /// Measured from the 2017 screenshots the bar copies (3 px to the point).
    public enum TabBar {
        /// The bar's own height; the bottom safe area is added below it.
        public static let height: CGFloat = 49.0

        /// The shadow above the separator, fading out upwards over this height.
        public static let shadowHeight: CGFloat = 4.0
        /// The shadow's black, from its top (location 0) to the separator (location 1).
        public static let shadowStops: [(location: CGFloat, alpha: CGFloat)] = [
            (0.0, 0.0),
            (0.25, 0.012),
            (0.5, 0.03),
            (0.75, 0.06),
            (1.0, 0.1)
        ]

        /// The square an icon is drawn in (TabBar2k17Icon), centred in its tab horizontally.
        public static let iconSize: CGFloat = 30.0
        /// The icon square's top, from the bar's top edge.
        public static let iconTop: CGFloat = 10.0
        /// The icon's alpha while its tab is pressed.
        public static let highlightedIconAlpha: CGFloat = 0.4

        /// The badge: a circle for one character, a capsule for more.
        public static let badgeHeight: CGFloat = 18.4
        /// The ring in the bar's background colour that cuts the badge out of the icon under it.
        public static let badgeRingWidth: CGFloat = 1.0
        /// The badge circle's centre, from the icon square's centre. Wider badges grow to the right.
        public static let badgeCenterOffset = CGPoint(x: 13.65, y: -5.55)
        /// The space on each side of the text in a capsule badge.
        public static let badgeHorizontalPadding: CGFloat = 5.5
        public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .semibold)

        public struct Colors {
            public let background: UIColor
            public let separator: UIColor
            /// Whether the shadow above the separator is drawn.
            public let hasShadow: Bool
            public let icon: UIColor
            public let selectedIcon: UIColor
            public let badge: UIColor
            public let badgeText: UIColor
        }

        /// The Classic (day) theme.
        public static let day = Colors(
            background: UIColor(rgb: 0xf9f9f9),
            separator: UIColor(rgb: 0xcdcdcd),
            hasShadow: true,
            icon: UIColor(rgb: 0xaaadb2),
            selectedIcon: UIColor(rgb: 0x5f88c6),
            badge: UIColor(rgb: 0xd3524d),
            badgeText: UIColor(rgb: 0xffffff)
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance).
        public static let night = Colors(
            background: UIColor(rgb: 0x1c1c1d),
            separator: UIColor(rgb: 0x3d3d40),
            hasShadow: false,
            icon: UIColor(rgb: 0x8e8e93),
            selectedIcon: UIColor(rgb: 0x6fa1e0),
            badge: UIColor(rgb: 0xd3524d),
            badgeText: UIColor(rgb: 0xffffff)
        )
    }

    // OldGram: the More tab's tokens (MoreScreen2k17), measured from a screenshot of the 2017 screen.
    /// The More tab (MoreScreen2k17): a blue bar with the title and a gear, then the account's profile block and the
    /// section rows on a grouped background. Measured from a screenshot of the 2017 screen on an iPhone SE (320 pt wide),
    /// a video frame scaled to 2.091 px per point (fitted to the hairlines of the blocks, the rows and the 49 pt tab bar,
    /// and to the screen's right and bottom edges, which it shows; the 44 pt rows repeat every 91.95 px), cut 8 px short
    /// on the left and 48.6 px (the status bar and 3 pt of the bar) on top. Text sizes come from cap heights, x-heights
    /// and word widths against SF's metrics, baselines from the text's bottom edges; the gear, the chevron and the row
    /// glyphs were fitted to the screenshot under its blur (Gaussian, about 1.1 px), and so were the hairlines, each edge's
    /// profile across it (grey, hairline, white): the distances between them put the blocks' hairlines inside the blocks.
    /// All of it was checked in an HTML canvas copy of this code laid over the screenshot. The glyphs' own geometry is in
    /// MoreIcon2k17.
    public enum More {
        /// The bar's height below the status bar. The status bar's area above it has the bar's colour too.
        public static let barHeight: CGFloat = 44.0
        public static let titleFont: UIFont = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
        /// The title's baseline, from the bar's top (below the status bar). The title is centred on the screen.
        public static let titleBaseline: CGFloat = 28.3

        /// The square the gear is drawn in (MoreIcon2k17.gear).
        public static let gearSize: CGFloat = 22.0
        /// The gear's centre, from the bar's right edge inside the right safe inset.
        public static let gearCenterRightInset: CGFloat = 28.25
        /// The gear's centre, from the bar's top (below the status bar).
        public static let gearCenterY: CGFloat = 21.4
        /// The gear button's square tap target, centred on the gear.
        public static let gearTapSize: CGFloat = 44.0
        /// The gear's alpha while it is pressed.
        public static let highlightedAlpha: CGFloat = 0.4

        /// The grouped background above the profile block, between the blocks and below the last one. The blocks'
        /// hairlines lie inside them, along their top and bottom edges, so all of the gap is between two hairlines.
        public static let blockGap: CGFloat = 16.0

        /// The profile block: the account's avatar, name and "go to profile".
        public static let profileRowHeight: CGFloat = 72.0
        /// The avatar's diameter; it is centred in the row vertically.
        public static let avatarSize: CGFloat = 48.0
        public static let avatarLeft: CGFloat = 12.0
        /// The name's and the subtitle's left edge.
        public static let profileTextLeft: CGFloat = 72.0
        public static let nameFont: UIFont = UIFont.systemFont(ofSize: 17.0, weight: .medium)
        /// The name's baseline, from the row's top.
        public static let nameBaseline: CGFloat = 34.35
        public static let subtitleFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        /// The subtitle's baseline, from the row's top.
        public static let subtitleBaseline: CGFloat = 50.9

        /// A section row: a glyph, the title, an optional count badge and a chevron.
        public static let rowHeight: CGFloat = 44.0
        /// The glyph's square (MoreIcon2k17), centred in the row vertically.
        public static let iconSize: CGFloat = 30.0
        public static let iconLeft: CGFloat = 12.0
        public static let rowTitleLeft: CGFloat = 54.0
        public static let rowTitleFont: UIFont = UIFont.systemFont(ofSize: 17.0)
        /// The title's baseline, from the row's top.
        public static let rowTitleBaseline: CGFloat = 28.4
        /// Where the hairline between two rows starts; it runs to the row's right edge.
        public static let separatorLeft: CGFloat = 54.0
        /// The space kept between a title and the badge or chevron after it.
        public static let titleTrailingSpacing: CGFloat = 8.0

        /// The rectangle the chevron is drawn in (MoreIcon2k17.chevron), and its apex in it.
        public static let chevronSize = CGSize(width: 10.0, height: 14.0)
        public static let chevronApex = CGPoint(x: 7.5, y: 7.0)
        /// The chevron's apex, from the row's right edge inside the right safe inset.
        public static let chevronApexRightInset: CGFloat = 16.9
        /// The chevron's apex, from the row's vertical centre (it sits a little high, in the profile row too).
        public static let chevronCenterYOffset: CGFloat = -0.35

        /// The count badge: a circle for one character, a capsule for more.
        public static let badgeHeight: CGFloat = 20.0
        /// The badge's right edge, from the row's right edge inside the right safe inset.
        public static let badgeRightInset: CGFloat = 38.2
        /// The badge's centre, from the row's vertical centre.
        public static let badgeCenterYOffset: CGFloat = 0.25
        /// The space on each side of the text in a capsule badge.
        public static let badgeHorizontalPadding: CGFloat = 6.0
        public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)

        /// The back button of a screen pushed from this one (BirthdaysScreen2k17), on the same bar: a chevron
        /// (MoreIcon2k17.back). Neither screenshot has one: it is placed and drawn as iOS's back indicator of the time.
        public static let backSize = CGSize(width: 14.0, height: 22.0)
        /// The chevron's apex in its rectangle.
        public static let backApex = CGPoint(x: 2.3, y: 11.0)
        /// The chevron's left edge, from the bar's left edge inside the left safe inset.
        public static let backLeft: CGFloat = 8.0
        /// The chevron's centre, from the bar's top (below the status bar).
        public static let backCenterY: CGFloat = 22.0
        /// The back button's square tap target, centred on the chevron.
        public static let backTapSize: CGFloat = 44.0

        // OldGram: the contacts' birthdays under the sections, measured from a second screenshot of the 2017 screen.
        /// The contacts' birthdays block under the sections (MoreScreen2k17), and the rows of the list of all of them
        /// (BirthdaysScreen2k17). Measured from a second screenshot of the 2017 screen, on a 375 x 667 pt iPhone, which
        /// shows the block's top 82 pt above the tab bar: its header and the top of the first row. The picture is a JPEG
        /// of the screen in a phone's frame at 1.2793 px per point (fitted to the section rows' hairlines, which repeat
        /// every 56.29 px), the screen's left edge 4.7 px into it and its top 31.77 px above it; with that, the elements
        /// it shares with the first screenshot (the profile row's avatar and name, the separators' left ends, the 49 pt
        /// tab bar, the blocks' edges) land within 0.1 pt of their known places, and its 16 pt gap above the block and the
        /// block's hairlines are the sections' (Tokens2k17.More.blockGap). Sizes come from the texts' widths against the
        /// first screenshot's 17 pt rows (Inter standing in for SF to compare different words) and from x-heights,
        /// weights from the ink per letter, colours from the ink per channel against the name's; the avatar is a circle
        /// fitted to its edge. Baselines are where the ink falls to half below letters without descenders, compared with
        /// the HTML canvas copy of this code at the screenshot's scale and blur (about 1 px): the copy's texts land as
        /// far from the screenshot's as those whose baselines are known (the profile name, the section titles) do, within
        /// a quarter point. The picture cuts the first row off at the tab bar, 42 pt into it: the row's height, its date
        /// line and the hairline between rows follow the profile row and the section rows of the first screenshot.
        public enum Birthdays {
            /// The most rows the block shows; "show all" opens the list of all of them.
            public static let maxRows: Int = 3

            /// The header ("Birthdays" and "show all"), from the block's top to the first row's. The avatar's centre is
            /// 76.4 pt below the block's top in the screenshot: 36 pt (half a row) below this.
            public static let headerHeight: CGFloat = 40.0
            public static let headerFont: UIFont = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
            /// The header's left edge, inside the left safe inset (the avatars' too).
            public static let headerLeft: CGFloat = 12.0
            /// The header's baseline, from the block's top; "show all" shares it.
            public static let headerBaseline: CGFloat = 30.4
            /// "Show all": a link in the header's right end.
            public static let linkFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            /// The link's right edge, from the block's right edge inside the right safe inset.
            public static let linkRightInset: CGFloat = 12.0
            /// How far the link's tap target reaches left of its text; it spans the header's height and reaches the
            /// block's right edge.
            public static let linkTapLeftOutset: CGFloat = 12.0
            /// The space kept between the header and the link.
            public static let headerTrailingSpacing: CGFloat = 8.0

            /// A contact's row: the avatar, the name, the date under it, and the gift glyph. As tall as the profile row,
            /// with its avatar and text column.
            public static let rowHeight: CGFloat = More.profileRowHeight
            /// The avatar's diameter; it is centred in the row vertically.
            public static let avatarSize: CGFloat = More.avatarSize
            public static let avatarLeft: CGFloat = More.avatarLeft
            /// The name's and the date's left edge.
            public static let textLeft: CGFloat = More.profileTextLeft
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 16.0)
            /// The name's baseline, from the row's top.
            public static let nameBaseline: CGFloat = 33.5
            /// The date ("Today", "Tomorrow", "15 December"): the profile row's subtitle, in its place.
            public static let dateFont: UIFont = More.subtitleFont
            public static let dateBaseline: CGFloat = More.subtitleBaseline
            /// The square the gift glyph is drawn in (MoreIcon2k17.gift), centred in the row vertically.
            public static let giftSize: CGFloat = 24.0
            /// The gift square's right edge, from the row's right edge inside the right safe inset.
            public static let giftRightInset: CGFloat = 12.0
            /// Where the hairline between two rows starts (the text's left edge); it runs to the row's right edge.
            public static let separatorLeft: CGFloat = More.profileTextLeft
            /// How long a pressed row's highlight takes to fade once the finger lifts.
            public static let highlightFadeDuration: Double = 0.3
        }

        public struct Colors {
            /// The bar, and the status bar's area above it.
            public let barBackground: UIColor
            /// The bar's title and gear.
            public let barForeground: UIColor
            /// The grouped background between the blocks.
            public let background: UIColor
            /// The blocks' rows.
            public let itemBackground: UIColor
            /// The hairlines along each block's top and bottom edges and between its rows.
            public let separator: UIColor
            /// The name and the rows' titles.
            public let primaryText: UIColor
            /// "Go to profile".
            public let secondaryText: UIColor
            public let icon: UIColor
            public let chevron: UIColor
            public let badge: UIColor
            public let badgeText: UIColor
            // OldGram: the birthdays block's colours.
            /// The birthdays block's "show all".
            public let link: UIColor
            /// The gift glyph of a birthday row.
            public let gift: UIColor
            /// A tappable row while it is pressed (a birthday row).
            public let itemHighlightedBackground: UIColor
        }

        /// The Classic (day) theme. Flat areas are medians of the screenshot's pixels (the white rows are 254 in it);
        /// thin shapes (text, hairlines, the chevron) come from their integrated darkness against the white rows. The
        /// birthdays block's link and gift come from the second screenshot the same way (the link is a greyer, darker
        /// blue than the bar; the gift is the bar's blue); the pressed row is the grey of the time's table cells.
        public static let day = Colors(
            barBackground: UIColor(rgb: 0x567db6),
            barForeground: UIColor(rgb: 0xffffff),
            background: UIColor(rgb: 0xededf2),
            itemBackground: UIColor(rgb: 0xffffff),
            separator: UIColor(rgb: 0xd8d8dc),
            primaryText: UIColor(rgb: 0x000000),
            secondaryText: UIColor(rgb: 0x7f7f84),
            icon: UIColor(rgb: 0xacaeb2),
            chevron: UIColor(rgb: 0xc7c7cc),
            badge: UIColor(rgb: 0xb8bbbf),
            badgeText: UIColor(rgb: 0xffffff),
            link: UIColor(rgb: 0x416380),
            gift: UIColor(rgb: 0x567db6),
            itemHighlightedBackground: UIColor(rgb: 0xd9d9d9)
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance): the dark bar, hairlines and greys of
        /// Tokens2k17.TabBar.night, a black grouped background and light text. The link and the gift take the night
        /// bar's blue (Tokens2k17.TabBar.night.selectedIcon); a pressed row is Telegram's night list's.
        public static let night = Colors(
            barBackground: UIColor(rgb: 0x1c1c1d),
            barForeground: UIColor(rgb: 0xffffff),
            background: UIColor(rgb: 0x000000),
            itemBackground: UIColor(rgb: 0x1c1c1d),
            separator: UIColor(rgb: 0x3d3d40),
            primaryText: UIColor(rgb: 0xffffff),
            secondaryText: UIColor(rgb: 0x8e8e93),
            icon: UIColor(rgb: 0x8e8e93),
            chevron: UIColor(rgb: 0x5a5a5e),
            badge: UIColor(rgb: 0x5a5a5e),
            badgeText: UIColor(rgb: 0xffffff),
            link: UIColor(rgb: 0x6fa1e0),
            gift: UIColor(rgb: 0x6fa1e0),
            itemHighlightedBackground: UIColor(rgb: 0x313135)
        )
    }
}
