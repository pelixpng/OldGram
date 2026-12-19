import Foundation
import UIKit
import Display

// OldGram: the tokens of a channel's «Видео» and «Музыка» in 2к17 (Screens/MediaLists: VideoList2k17Screen,
// MusicList2k17Screen), which the channel page's «видео» and «аудио» counters push, in their own file as the other
// screens' are.
extension Tokens2k17 {
    /// The reference app's video list (a community's «Видео») and music list («Музыка»): More's blue bar with the back
    /// chevron and the centred title, as on every pushed 2к17 screen (Tokens2k17.More.barHeight, titleFont, titleBaseline,
    /// back*), then plain white rows with hairlines between them.
    ///
    /// Measured from the reference app rendered by the iOS Simulator on a 375 x 667 pt iPhone at exactly 2 px per point
    /// (the screenshots 30-video and 30-music of the reference demo, and the user's own shots of the two screens): edges
    /// read to the pixel, colours the flat pixels of areas and the darkest pixels of texts and glyphs, text sizes and
    /// weights from the ink's widths and heights against SF with CoreText. Numbers are from the top of the row they are
    /// in. The video list's «Добавить видеозапись» row and «Править», and the music list's playlists, «Перемешать все»
    /// and the bar's search are the account's own lists' and are not drawn.
    public enum MediaLists {
        /// «Видео»: Friends' search band under the bar (Tokens2k17.Friends.searchBand*, the field 8 pt from both sides:
        /// Groups' searchFieldRightInset; measured: the band 48 tall, the field 32 tall at x 8 … 367, radius 16), then a
        /// row per video: the thumbnail on the left with the duration in its bottom right corner, the title (up to two
        /// lines), the channel's name and the view count, grey, under it.
        public enum Video {
            /// The search field's right edge from the band's, inside the right safe inset (measured 8.0).
            public static let searchFieldRightInset: CGFloat = Groups.searchFieldRightInset

            /// A video's row: the pitch of the hairlines (measured 94.0 for one-line and two-line titles alike).
            public static let rowHeight: CGFloat = 94.0
            /// The thumbnail (measured 130 x 73 at x 10, square corners, centred in the row: 10.5 above and under it),
            /// the picture aspect-filled in it.
            public static let thumbnailLeft: CGFloat = 10.0
            public static let thumbnailSize = CGSize(width: 130.0, height: 73.0)
            /// The duration's box in the thumbnail's bottom right corner (measured 16 tall, 5 from the thumbnail's right
            /// and bottom edges, square corners): the text (Regular 11: "8:00" 22.5 of ink, "22:40" 29.0, digits 8.0
            /// tall) badgePadding from either side, its baseline badgeBaseline under the box's top.
            public static let badgeHeight: CGFloat = 16.0
            public static let badgeInset: CGFloat = 5.0
            public static let badgePadding: CGFloat = 4.0
            public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 11.0)
            public static let badgeBaseline: CGFloat = 12.0

            /// The texts' left edge, inside the left safe inset (the title's ink at 150.0: the thumbnail's 10 again after
            /// it), and how far before the row's right edge (inside the right safe inset) they stop: "Как приготовить
            /// идеальный" (212.8 at 16 pt) wraps and "Смешные коты — подборка" (209.4) does not, so 13 to 15.
            public static let textLeft: CGFloat = 150.0
            public static let textRightInset: CGFloat = 14.0
            /// The title: Regular 16 (cap height 11.5, x-height 8.5), up to two lines 19 apart (UILabel's own pitch at
            /// 16 pt), its first baseline titleBaseline under the row's top (measured 24.5 in both rows).
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 16.0)
            public static let titleMaxLines: Int = 2
            public static let titleBaseline: CGFloat = 24.5
            /// The channel's name and the view count: Regular 13 (cap height 9.0, x-height 7.0), on one line each. The
            /// name's baseline is channelBaselineGap under the title's last one (measured 20.0 and 19.5), the count's
            /// viewsBaselineGap under the name's (18.0 in both rows).
            public static let subtitleFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let channelBaselineGap: CGFloat = 19.75
            public static let viewsBaselineGap: CGFloat = 18.0
            /// The hairline between two rows, from here (inside the left safe inset; measured 10.0, under the thumbnails)
            /// to the row's right edge.
            public static let separatorLeft: CGFloat = 10.0
        }

        /// «Музыка»: a row per track: the square tile with the note (or the track's album art), the title over the
        /// performer, the duration and the blue «•••» on the right.
        public enum Music {
            /// A track's row: the pitch of the hairlines (measured 56.0).
            public static let rowHeight: CGFloat = 56.0
            /// The tile (measured 48 x 48 at x 12, centred in the row, corners rounded by about 3).
            public static let tileLeft: CGFloat = 12.0
            public static let tileSize: CGFloat = 48.0
            public static let tileCornerRadius: CGFloat = 3.0
            /// The note in the tile's middle (measured: its ink 14 x 22, centred in the tile): a stem 2 wide on the right
            /// of a tilted oval head 8 x 7, and a flag 8 wide off the stem's top.
            public static let noteSize = CGSize(width: 14.0, height: 22.0)
            /// The play or pause glyph over the playing track's tile (not in the screenshots: the reference's player was
            /// not running), on a dimming of the tile.
            public static let playbackGlyphSize: CGFloat = 16.0

            /// The title's and the performer's left edge, inside the left safe inset (measured: the hairlines from 72.0,
            /// the title's ink from 73.5).
            public static let textLeft: CGFloat = 72.0
            /// The title: Regular 16 (cap height 11.5), on one line, its baseline titleBaseline under the row's top
            /// (measured 23.25).
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 16.0)
            public static let titleBaseline: CGFloat = 23.25
            /// The performer: Regular 13 (cap height 9.0), its baseline 20 under the title's (measured 43.25).
            public static let performerFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let performerBaseline: CGFloat = 43.25
            /// The duration: Regular 13 ("3:32" 26.0 of ink), its cap height centred in the row (baseline measured
            /// 32.75), its right edge durationRightInset from the row's right edge inside the right safe inset (measured
            /// 57.0); the title and the performer stop durationSpacing before it (not measured).
            public static let durationFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let durationBaseline: CGFloat = 32.75
            public static let durationRightInset: CGFloat = 57.0
            public static let durationSpacing: CGFloat = 8.0
            /// The «•••»: three dots 3 across, 5 apart centre to centre (measured 2.75 to 3 across), centred in the row,
            /// the middle one dotsCenterRightInset from the row's right edge inside the right safe inset (measured 23.5);
            /// its tap target is dotsTapWidth wide and as tall as the row, centred on it.
            public static let dotSize: CGFloat = 3.0
            public static let dotSpacing: CGFloat = 5.0
            public static let dotsCenterRightInset: CGFloat = 23.5
            public static let dotsTapWidth: CGFloat = 44.0
            /// The hairline between two rows, from the text's left edge (inside the left safe inset; measured 72.0) to the
            /// row's right edge.
            public static let separatorLeft: CGFloat = textLeft
        }

        /// Both lists: how far from the end of the rows read the next page is asked for (in points of the list), and the
        /// list's end, Photos' (Tokens2k17.PhotoAlbums.Grid.footerHeight and footerFont: a spinner while a page is read,
        /// centred 32 under the last row as the reference's first spinner is under the band and the bar, measured 31.5;
        /// then the count).
        public static let loadMoreDistance: CGFloat = 600.0
        public static let footerHeight: CGFloat = PhotoAlbums.Grid.footerHeight
        public static let footerFont: UIFont = PhotoAlbums.Grid.footerFont
        public static let footerTextInset: CGFloat = PhotoAlbums.List.footerTextInset
        /// How long a pressed row's highlight takes to fade once the finger lifts: the birthday rows' (and Groups').
        public static let highlightFadeDuration: Double = More.Birthdays.highlightFadeDuration
        /// The «•••» while it is pressed: dimmed, as the bar's buttons are.
        public static let highlightedAlpha: CGFloat = More.highlightedAlpha

        public struct Colors {
            /// The bar, the search band and its field: Friends'.
            public let friends: Friends.Colors
            /// The hairline along the search band's bottom edge.
            public let bandSeparator: UIColor
            /// The list and its rows.
            public let background: UIColor
            /// A row while it is pressed.
            public let itemHighlightedBackground: UIColor
            /// The hairlines between rows.
            public let separator: UIColor
            /// The titles.
            public let title: UIColor
            /// A video's channel name and view count.
            public let videoSubtitle: UIColor
            /// A track's performer and duration.
            public let musicSubtitle: UIColor
            /// Behind a thumbnail not loaded yet.
            public let thumbnailPlaceholder: UIColor
            /// The duration's box and its text.
            public let badgeBackground: UIColor
            public let badgeText: UIColor
            /// A track's tile and its note.
            public let tileBackground: UIColor
            public let note: UIColor
            /// The dimming over the playing track's tile, and the play or pause glyph on it.
            public let playbackOverlay: UIColor
            public let playbackGlyph: UIColor
            /// The «•••».
            public let accent: UIColor
            /// The list's end: its count and spinner.
            public let footerText: UIColor
        }

        /// The Classic (day) theme: the reference app's. The video list's grey is a neutral #8c8c8c, the music list's
        /// the reference's blue grey #909499 (Photos' count); the hairlines between rows #d7d8d9, the band's #d1d6dc;
        /// the tile #ebedf0 with its note #b1bbc7; the «•••» #528bcc; the duration's box black at 0.6 (the thumbnail's
        /// #a385ab under it measures #3e3241). The pressed row is More's; the placeholder and the end line Photos'.
        public static let day = Colors(
            friends: Friends.day,
            bandSeparator: UIColor(rgb: 0xd1d6dc),
            background: UIColor(rgb: 0xffffff),
            itemHighlightedBackground: More.day.itemHighlightedBackground,
            separator: UIColor(rgb: 0xd7d8d9),
            title: UIColor(rgb: 0x000000),
            videoSubtitle: UIColor(rgb: 0x8c8c8c),
            musicSubtitle: UIColor(rgb: 0x909499),
            thumbnailPlaceholder: PhotoAlbums.day.placeholder,
            badgeBackground: UIColor(white: 0.0, alpha: 0.6),
            badgeText: UIColor(rgb: 0xffffff),
            tileBackground: UIColor(rgb: 0xebedf0),
            note: UIColor(rgb: 0xb1bbc7),
            playbackOverlay: UIColor(white: 0.0, alpha: 0.4),
            playbackGlyph: UIColor(rgb: 0xffffff),
            accent: UIColor(rgb: 0x528bcc),
            footerText: PhotoAlbums.day.footerText
        )

        /// The Night theme (the reference app had none): More's night rows, hairlines, texts and link blue, as the other
        /// pushed screens' night; the tile the night grey of Notifications' gift button, its note More's night chevron.
        public static let night = Colors(
            friends: Friends.night,
            bandSeparator: More.night.separator,
            background: More.night.itemBackground,
            itemHighlightedBackground: More.night.itemHighlightedBackground,
            separator: More.night.separator,
            title: More.night.primaryText,
            videoSubtitle: More.night.secondaryText,
            musicSubtitle: More.night.secondaryText,
            thumbnailPlaceholder: PhotoAlbums.night.placeholder,
            badgeBackground: UIColor(white: 0.0, alpha: 0.6),
            badgeText: UIColor(rgb: 0xffffff),
            tileBackground: Notifications.night.buttonBackground,
            note: More.night.chevron,
            playbackOverlay: UIColor(white: 0.0, alpha: 0.4),
            playbackGlyph: UIColor(rgb: 0xffffff),
            accent: More.night.link,
            footerText: PhotoAlbums.night.footerText
        )
    }
}
