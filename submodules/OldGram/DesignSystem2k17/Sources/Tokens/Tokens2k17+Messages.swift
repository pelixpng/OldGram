import Foundation
import UIKit
import Display

// OldGram: the 2к17 Messages tab's tokens (MessagesScreen2k17), in their own file so that Tokens2k17.swift stays as it is;
// measured from the reference's 2017 «Сообщения» (measurements.md).
extension Tokens2k17 {
    /// The Messages tab (MessagesScreen2k17), the middle tab: More's blue bar with the title and a compose glyph on the
    /// right, Friends' grey band with the round search field (no section index, so the field reaches 8 pt from the right),
    /// then the chats in a plain list, 71 pt rows with hairlines across the whole width. Measured from a 640 x 1136 @2x
    /// screenshot of the reference's screen of 2017 resized to 1135 x 2022 (3.5625 px/pt across, from the tab icons'
    /// pitch; 3.5599 down, from the 71 pt rows' pitch); the counter, the dot, the online dot, the mute glyph and the
    /// typing dots, which it does not show, from a screenshot of the reference's later version through the same
    /// pipeline and from a 375 pt promo picture, placed on the 2017 grid (measurements.md). Sizes come from cap
    /// heights, x-heights and digit heights against SF, weights from the ink against Inter renderings, baselines from
    /// the ink's half-height edges, circles and capsules from fits to their edges. The glyphs (MessagesIcon2k17) were
    /// drawn from their specs through the same resize to check them. Edges are good to about 0.15 pt, text sizes to
    /// about 0.25 pt. The reference's tinted row for unread chats and its box behind one's own unread message are not
    /// used: the later version's counter and dot say the same on every row.
    public enum Messages {
        /// The compose glyph (Telegram's new message screen): a 2 pt rounded square with a pencil across its top-right
        /// corner, in a square this size (MessagesIcon2k17.compose).
        public static let composeSize: CGFloat = 24.0
        /// The compose glyph's centre, from the bar's right edge inside the right safe inset (measured 30.5; Friends' "+"
        /// sits at 30.0), and from the bar's top (measured 22.0: More's back chevron's centre).
        public static let composeCenterRightInset: CGFloat = 30.5
        public static let composeCenterY: CGFloat = More.backCenterY
        /// The compose button's square tap target, centred on the glyph.
        public static let composeTapSize: CGFloat = More.backTapSize

        /// The band under the bar is Friends' (48 pt, a 32 pt capsule field centred in it, the magnifier and "Поиск"
        /// centred together, More's grouped background), except that the field's right edge is this far from the band's
        /// (inside the right safe inset; measured 8.0): there is no section index. The magnifier-to-text space measures 4.9
        /// against Friends' 6.0; Friends' is kept.
        public static let searchFieldRightInset: CGFloat = 8.0

        /// A chat's row. Measured: pitch 70.99.
        public static let rowHeight: CGFloat = 71.0
        /// The avatar's diameter (measured 55.94 to 56.03), its left edge inside the left safe inset (9.0) and its top from
        /// the row's (7.0: half a point above the row's middle).
        public static let avatarSize: CGFloat = 56.0
        public static let avatarLeft: CGFloat = 9.0
        public static let avatarTop: CGFloat = 7.0
        /// The avatar's lettered placeholder (not measured: Friends' 40/16 and More's 48/20 scaled).
        public static let avatarFontSize: CGFloat = 24.0
        /// The left edge of the name, the preview and the small avatar, inside the left safe inset (measured 74.2 to 74.4):
        /// the avatar's left, its diameter and as much again after it.
        public static let textLeft: CGFloat = 74.0
        /// The time's right edge, from the row's right edge inside the right safe inset (measured 8.2): the counter's and
        /// the dot's column ends there too.
        public static let rightInset: CGFloat = 8.0

        /// The chat's title (cap height and x-height give 15.85 to 15.88; the ink is Medium's), and its baseline from the
        /// row's top (measured 21.5 in every row).
        public static let nameFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        public static let nameBaseline: CGFloat = 21.5
        /// The least space between the name's end (the mute glyph's, for a muted chat) and the time (measured 8.1 to 10.4
        /// to the time's ink).
        public static let nameTimeSpacing: CGFloat = 8.0
        /// A group's glyph before the name (MessagesIcon2k17.group, two people; its box at textLeft, its bottom on the
        /// name's baseline), and the name's offset from textLeft after it (measured 20.4).
        public static let groupGlyphSize = CGSize(width: 17.0, height: 10.0)
        public static let groupNameOffset: CGFloat = 20.0
        /// A secret chat's padlock in the group glyph's place (MessagesIcon2k17.secret: the same height and baseline; not
        /// in the reference), and the name's offset after it: the group glyph's 3.3 pt of air after the ink.
        public static let secretGlyphSize = CGSize(width: 9.0, height: 10.0)
        public static let secretNameOffset: CGFloat = 12.0
        /// The space between the name's end and the mute glyph after it (measured 4.5 for the phone glyph the reference
        /// had in that place; the later version has 7.5 before its mute glyph).
        public static let nameGlyphSpacing: CGFloat = 4.5
        /// A muted chat's glyph after the name (MessagesIcon2k17.mute, a speaker struck through): its box, and how far its
        /// top is above the name's baseline (measured 11.0 on the reference's later version).
        public static let muteGlyphSize = CGSize(width: 12.0, height: 12.0)
        public static let muteGlyphTopAboveBaseline: CGFloat = 11.0
        /// A pinned chat's glyph (MessagesIcon2k17.pin, a push pin leaning right, as Telegram's list marks its pinned chats;
        /// the reference had no pinning): its box, its top above the time's baseline (its bottom a point under it, as the
        /// time's digits stand on it) and the space between it and the time. The name stops nameTimeSpacing before it.
        public static let pinGlyphSize = CGSize(width: 12.0, height: 12.0)
        public static let pinGlyphTopAboveBaseline: CGFloat = 11.0
        public static let pinGlyphTimeSpacing: CGFloat = 4.0

        /// The last message's time or date (digit heights give 12.8 to 13.0) and its baseline (measured 20.5), right
        /// aligned at rightInset.
        public static let timeFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        public static let timeBaseline: CGFloat = 20.5

        /// The last message, on one line (x-heights give 14.8 to 15.0). Its baseline without a small avatar (measured
        /// 42.5) and with one (measured 52.0: the line's middle on the small avatar's centre).
        public static let previewFont: UIFont = UIFont.systemFont(ofSize: 15.0)
        public static let previewBaseline: CGFloat = 42.5
        public static let previewWithAvatarBaseline: CGFloat = 52.0
        /// How far from the row's right edge the preview stops when there is no counter or dot (between 6 and 22.5 from
        /// the truncation; not measured more closely).
        public static let previewRightInset: CGFloat = 16.0
        /// The last sender's small avatar (a group's member, or one's own last message) at textLeft: its diameter
        /// (measured 30.84 to 31.0), its top (32.0, centre 47.5) and the space after it (measured 9.3).
        public static let smallAvatarSize: CGFloat = 31.0
        public static let smallAvatarTop: CGFloat = 32.0
        public static let smallAvatarSpacing: CGFloat = 9.0
        /// The small avatar's lettered placeholder (not measured).
        public static let smallAvatarFontSize: CGFloat = 13.0

        /// The unread counter (from the reference's later version): a capsule counterHeight tall and at least as wide
        /// (measured 24, radius 12), its right edge at rightInset, centred counterCenterAboveBaseline above the
        /// preview's baseline (the line's middle); the preview stops counterSpacing before it. The failed mark ("!")
        /// has the same shape in red. The padding is added to the text's width rounded up to a whole point, as the cell
        /// measures it: the reference's 7.35 around "49"'s own 18.3 pt make 33 pt, and so do 7.0 around 19. With 7.5 a
        /// digit 9.15 pt wide (10 rounded up) would make a 25 pt pill where the reference has a 24 pt circle (measured
        /// 23.8 on the promo picture), and "49" 34 pt.
        public static let counterHeight: CGFloat = 24.0
        public static let counterHorizontalPadding: CGFloat = 7.0
        /// The counter's digits (measured 15 regular, white).
        public static let counterFont: UIFont = UIFont.systemFont(ofSize: 15.0)
        public static let counterCenterAboveBaseline: CGFloat = 4.5
        public static let counterSpacing: CGFloat = 8.0
        /// From the reference's later version, the mark of one's own message the other side has not read: a dot
        /// (measured 7.98) centred where a one-digit counter's centre would be.
        public static let unreadDotSize: CGFloat = 8.0

        /// The online dot on the avatar's lower right (from the reference's later version; measured 10.0 with a 2.45
        /// ring in the row's colour) and its centre from the avatar's (measured (24, 22) on a 64 pt avatar, scaled to
        /// 56).
        public static let onlineDotSize: CGFloat = 10.0
        public static let onlineRingWidth: CGFloat = 2.5
        public static let onlineCenterOffset = CGPoint(x: 21.0, y: 19.25)

        /// "печатает" and three dots after it in the preview's place: the dots' largest diameter, their pitch, the first
        /// one's centre after the text's end and their centres above the baseline (measured 5.5, 8, 8.2, 4.0 on the promo
        /// picture).
        public static let typingDotSize: CGFloat = 5.0
        public static let typingDotPitch: CGFloat = 8.0
        public static let typingDotsOffset: CGFloat = 8.0
        public static let typingDotCenterAboveBaseline: CGFloat = 4.0
        /// Each dot pulses from this scale and alpha to 1 and back over typingDotPeriod, each one typingDotDelay after the
        /// one before (not measured: one frame shows 3, 4.3 and 5.5 pt dots, the largest the darkest).
        public static let typingDotMinScale: CGFloat = 0.55
        public static let typingDotMinAlpha: CGFloat = 0.4
        public static let typingDotPeriod: Double = 1.2
        public static let typingDotDelay: Double = 0.2

        /// The hairline between two rows (inside the row's bottom), from here to the right edge: the whole width.
        public static let separatorLeft: CGFloat = 0.0
        /// How long a pressed row's highlight takes to fade once the finger lifts: the birthday rows'.
        public static let highlightFadeDuration: Double = More.Birthdays.highlightFadeDuration
        /// The text of an empty list (no chats, nothing found), centred in the list: Notifications'.
        public static let emptyFont: UIFont = Notifications.emptyFont
        public static let emptyTextInset: CGFloat = Notifications.emptyTextInset
        /// The space under the last row while more rows are being loaded, with a spinner in its middle: Notifications'.
        public static let loadingFooterHeight: CGFloat = Notifications.loadingFooterHeight

        public struct Colors {
            /// The bar, and the status bar's area above it: More's.
            public let barBackground: UIColor
            /// The title and the compose glyph.
            public let barForeground: UIColor
            /// The band (FriendsSearchBand2k17View) and the search's section headers: Friends' colours, with the hairline
            /// under the bar (`barSeparator`) by day too (measured: UIKit's shadow, black at 0.3 over the band).
            public let searchBand: Friends.Colors
            /// The list, its rows, and the online dot's ring.
            public let background: UIColor
            /// A row while it is pressed.
            public let itemHighlightedBackground: UIColor
            /// The hairlines between rows and under the band.
            public let separator: UIColor
            /// The title, and the group and lock glyphs.
            public let name: UIColor
            public let time: UIColor
            public let preview: UIColor
            /// A media or service description ("Фотография").
            public let previewLink: UIColor
            /// «Черновик: » before a draft.
            public let draftLabel: UIColor
            /// The typing line and its dots.
            public let typing: UIColor
            public let counter: UIColor
            public let mutedCounter: UIColor
            /// The failed mark's capsule.
            public let failedCounter: UIColor
            public let counterText: UIColor
            public let unreadDot: UIColor
            public let online: UIColor
            public let muteGlyph: UIColor
            /// The pinned chat's glyph before the time: the mute glyph's grey.
            public let pinGlyph: UIColor
            /// The swipe actions' backgrounds (UIKit draws their titles white).
            public let swipeDelete: UIColor
            public let swipeMute: UIColor
            public let swipeRead: UIColor
            /// Pinning (green, as Telegram's pin action and the online dot) and the archive (slate, between the mute grey
            /// and the read blue). Not the reference's: it had neither.
            public let swipePin: UIColor
            public let swipeArchive: UIColor
            /// The empty lists' text and the spinners.
            public let emptyText: UIColor
        }

        /// Friends' band colours with `barSeparator` replaced.
        private static func searchBand(_ base: Friends.Colors, barSeparator: UIColor) -> Friends.Colors {
            return Friends.Colors(barBackground: base.barBackground, barForeground: base.barForeground, barSeparator: barSeparator, searchBandBackground: base.searchBandBackground, searchFieldBackground: base.searchFieldBackground, searchText: base.searchText, searchPlaceholder: base.searchPlaceholder, accent: base.accent, background: base.background, itemHighlightedBackground: base.itemHighlightedBackground, sectionHeaderText: base.sectionHeaderText, separator: base.separator, name: base.name, swipeAction: base.swipeAction, toolbarBackground: base.toolbarBackground, segmentedTint: base.segmentedTint, segmentedBackground: base.segmentedBackground, segmentedTitle: base.segmentedTitle, segmentedSelectedTitle: base.segmentedSelectedTitle, emptyText: base.emptyText)
        }

        /// The Classic (day) theme. Greys that the screenshot shows about 4 darker than More's (it does so with every mid
        /// grey: the band #e8e9ed, the preview #7b7c7f) are More's; the bar measures #5b7fb3 (More's) and the rows 255. The
        /// hairline under the bar measures UIKit's shadow (#a6a6a9 over the band). The link blue is its darkest ink + 4
        /// (#5a7090 measured, not More's #416380). The counter's blue measures #608ac6, the tab bar's selected blue; the
        /// muted counter (#c4c8cd), the dot (#80a0cc) and the online green (#68b059) come from the later screenshot and the
        /// promo. A draft's label, the failed mark and the delete action take the tab bar's badge red; the mute action is
        /// grey, the read action the counter's blue, the pin action the online green, the archive action the media
        /// description's slate blue (both not measured: the reference had neither).
        public static let day = Colors(
            barBackground: More.day.barBackground,
            barForeground: More.day.barForeground,
            searchBand: Messages.searchBand(Friends.day, barSeparator: UIColor(rgb: 0xa6a6a9)),
            background: More.day.itemBackground,
            itemHighlightedBackground: More.day.itemHighlightedBackground,
            separator: More.day.separator,
            name: More.day.primaryText,
            time: More.day.secondaryText,
            preview: More.day.secondaryText,
            previewLink: UIColor(rgb: 0x5e7494),
            draftLabel: TabBar.day.badge,
            typing: More.day.secondaryText,
            counter: TabBar.day.selectedIcon,
            mutedCounter: UIColor(rgb: 0xc4c8cd),
            failedCounter: TabBar.day.badge,
            counterText: UIColor(rgb: 0xffffff),
            unreadDot: UIColor(rgb: 0x80a0cc),
            online: UIColor(rgb: 0x68b059),
            muteGlyph: More.day.chevron,
            pinGlyph: More.day.chevron,
            swipeDelete: TabBar.day.badge,
            swipeMute: Notifications.day.date,
            swipeRead: TabBar.day.selectedIcon,
            swipePin: UIColor(rgb: 0x68b059),
            swipeArchive: UIColor(rgb: 0x5e7494),
            emptyText: Notifications.day.date
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance), on More's night mapping (not measured): the dark bar
        /// with More's night hairline under it, Friends' night band, the rows in More's night item colour, light text, More's
        /// night link blue for media, the night tab bar's blue for the counter, the dot and the read action, and More's night
        /// badge grey for a muted counter and the mute action; the pin and archive actions the day's, a little darker.
        public static let night = Colors(
            barBackground: More.night.barBackground,
            barForeground: More.night.barForeground,
            searchBand: Messages.searchBand(Friends.night, barSeparator: More.night.separator),
            background: More.night.itemBackground,
            itemHighlightedBackground: More.night.itemHighlightedBackground,
            separator: More.night.separator,
            name: More.night.primaryText,
            time: More.night.secondaryText,
            preview: More.night.secondaryText,
            previewLink: More.night.link,
            draftLabel: TabBar.night.badge,
            typing: More.night.secondaryText,
            counter: TabBar.night.selectedIcon,
            mutedCounter: More.night.badge,
            failedCounter: TabBar.night.badge,
            counterText: UIColor(rgb: 0xffffff),
            unreadDot: TabBar.night.selectedIcon,
            online: UIColor(rgb: 0x68b059),
            muteGlyph: More.night.chevron,
            pinGlyph: More.night.chevron,
            swipeDelete: TabBar.night.badge,
            swipeMute: More.night.badge,
            swipeRead: TabBar.night.selectedIcon,
            swipePin: UIColor(rgb: 0x569a48),
            swipeArchive: UIColor(rgb: 0x4b6182),
            emptyText: More.night.secondaryText
        )
    }
}
