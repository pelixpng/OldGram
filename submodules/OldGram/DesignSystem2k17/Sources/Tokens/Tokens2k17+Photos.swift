import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 «Фотографии» screens (Screens/Photos: PhotoAlbums2k17Screen, the album list a person's
// or a channel's page opens, and PhotoAlbum2k17Screen, one album's grid), in their own file as the other screens' are.
extension Tokens2k17 {
    /// The reference app's «Фотографии» (PhotoAlbumsListController: a row per album, its title, «24 фотографии» and a
    /// chevron over a sideways strip of its newest photos, «N альбомов» at the end) and an album
    /// (PhotoAlbumListController: rows of four photos justified by their aspects, «24 фотографии» at the end). The bar
    /// is More's (Tokens2k17.More.barHeight, titleFont, titleBaseline, back*), as on every pushed 2к17 screen: the
    /// reference's title there is Medium 17 white.
    ///
    /// Measured from the reference app rendered by the iOS Simulator on a 375 x 667 pt iPhone SE at exactly 2 px per
    /// point (the photos reference notes): frames from dumps of the app's view tree (`recursiveDescription`), fonts
    /// fitted with CoreText at 2x (under 0.1 % of the ink off), colours the flat pixels of areas and the darkest pixels
    /// of texts and glyphs, and the grid's rule read from the app's binary
    /// (`+[PhotoRowCell renderPhotosRow:max:width:height:padding:zoomMax:zoomMin:]`, its constants from `__const`).
    /// Where a fitted baseline and the reference's label frame disagree (by 0.4 to 0.7 pt, as in the earlier
    /// references), the label frame is taken: the labels below are placed by their tops, the reference's frames, a
    /// label as tall as its font's line. Numbers are from the top of the row or footer they are in.
    public enum PhotoAlbums {
        /// The album list (the reference notes §2; screenshots 10-own-albums-top, 41-other-albums-top,
        /// 51-community-albums-top): a plain white table, no hairlines and no grey between the albums, the rows simply
        /// stacked.
        public enum List {
            /// An album's row (the reference's PhotoAlbumRowCell, 375 x 166, white): the title block, the strip under
            /// it, 8 pt of white under the strip (158 … 166); the next row's title block follows at once.
            public static let rowHeight: CGFloat = 166.0
            /// The part of the row over the strip, which opens the album (the reference's cell; the strip's photos are
            /// their own buttons).
            public static let headerHeight: CGFloat = 58.0
            /// The title: Medium 16 (fit; the reference's medium font at 16), its label at (12, 11), 19.09 tall.
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .medium)
            public static let textLeft: CGFloat = 12.0
            public static let titleTop: CGFloat = 11.0
            /// «24 фотографии»: Regular 13 (fit; the reference's regular font at 13), its label at (12, 31), 15.51
            /// tall.
            public static let countFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let countTop: CGFloat = 31.0
            /// Where both labels stop, from the row's right edge inside the right safe inset: the reference's labels
            /// are 327 wide, 375 − 12 − 36, ending before the chevron.
            public static let textRightInset: CGFloat = 36.0
            /// The chevron (the reference's `7_profile_disclosure`, 8 x 12 at (355, 23), ink 355.5 … 362.5 x 23 … 34.5;
            /// drawn as More's, MoreIcon2k17.chevron, 7.3 x 12.2 of ink): its apex this far from the right edge inside
            /// the right safe inset, its centre this far under the row's top, between the two lines of text.
            public static let chevronApexRightInset: CGFloat = 12.5
            public static let chevronCenterY: CGFloat = 28.75

            /// The strip (a UICollectionView at (0, 58), 375 x 100, scrolling sideways, no scroll indicator): its top and
            /// height, the photos stripSpacing apart, the first flush with the left edge (inside the left safe inset), the
            /// last running off the right edge.
            public static let stripTop: CGFloat = 58.0
            public static let stripHeight: CGFloat = 100.0
            public static let stripSpacing: CGFloat = 2.0
            /// The strip's photos: up to stripMaxItems, newest first (`count:8`, `rev:1`), each stripHeight tall and as wide
            /// as its aspect gives at that height, truncated (the reference: 75 for 3:4, 150 for 3:2). The reference
            /// clamped no aspect; here the grid's clamp (Grid.minAspect … maxAspect) keeps a panorama or a tall
            /// screenshot from filling the strip.
            public static let stripMaxItems: Int = 8

            /// The list's end (the reference's LoadingFooterView, 375 x 64, right after the last row): «2 альбома»,
            /// Regular 14 (fit), its label (7, 0) 361 x 64, the text centred in it; a 20 pt spinner at (177.5, 22)
            /// while the albums load.
            public static let footerHeight: CGFloat = 64.0
            public static let footerFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let footerTextInset: CGFloat = 7.0
        }

        /// An album's grid (the reference notes §3; 20-album-all-top, 23-album-profile, 24-album-wall,
        /// 53-community-album-grid): a white table of rows of photos (the reference's PhotoRowCell), then the count.
        public enum Grid {
            /// A row: 82 tall, a gap of rowGap on top (white; the first row's is the gap under the bar: the first tiles at
            /// y 66), then the tiles, tileHeight tall.
            public static let rowHeight: CGFloat = 82.0
            public static let rowGap: CGFloat = 2.0
            public static let tileHeight: CGFloat = 80.0
            /// The tiles of a row: up to itemsPerRow, in the album's order (`subarrayWithRange(i, min(4, rest))`), tileSpacing
            /// apart, from the left edge (inside the left safe inset).
            public static let itemsPerRow: Int = 4
            public static let tileSpacing: CGFloat = 2.0
            /// The widths, justified by aspect (read from the binary): r = clamp(w / h, minAspect, maxAspect); base =
            /// round(r × tileHeight); zoom = (width − (n − 1) × tileSpacing) / (Σ r × tileHeight), at most singleZoomMax for
            /// a row of one photo and not capped otherwise; width = round(base × zoom). The tiles stay tileHeight tall,
            /// aspect-filled and cropped. A 3:4 and three 3:2 photos: 53, 105, 105, 105.
            public static let minAspect: CGFloat = 9.0 / 16.0
            public static let maxAspect: CGFloat = 16.0 / 9.0
            public static let singleZoomMax: CGFloat = 3.0
            /// How many rows' worth of photos from the end of those read the next page is asked for (the reference read
            /// 80 a page).
            public static let loadMoreRowsAhead: Int = 6

            /// The grid's end (the reference's LoadingFooterView, 375 x 64, right under the last row): «24 фотографии»,
            /// Regular 14 (fit), centred in it; the spinner while the next page loads. The bar does not hide on scroll.
            public static let footerHeight: CGFloat = 64.0
            public static let footerFont: UIFont = UIFont.systemFont(ofSize: 14.0)
        }

        public struct Colors {
            /// The tables, the rows, the gaps between the photos: the reference's white, with no grey and no hairline
            /// anywhere.
            public let background: UIColor
            /// The title block of a row while it is pressed (not in the screenshots: More's pressed row).
            public let highlightedBackground: UIColor
            /// An album's title (#2e3033) and its count (#909499).
            public let title: UIColor
            public let count: UIColor
            /// The row's chevron.
            public let chevron: UIColor
            /// The list's and the grid's end lines.
            public let footerText: UIColor
            /// Behind a photo not loaded yet (the reference's ThumbnailView: black at alpha 0.0588, #f0f0f0 on the
            /// white).
            public let placeholder: UIColor
        }

        /// The Classic (day) theme: the reference app's, the flat pixels of areas, the darkest pixels of the texts and
        /// the chevron.
        public static let day = Colors(
            background: UIColor(rgb: 0xffffff),
            highlightedBackground: More.day.itemHighlightedBackground,
            title: UIColor(rgb: 0x2e3033),
            count: UIColor(rgb: 0x909499),
            chevron: UIColor(rgb: 0xd5d5d8),
            footerText: UIColor(rgb: 0x737980),
            placeholder: UIColor(white: 0.0, alpha: 0.0588)
        )

        /// The Night theme (the reference app had none): the person page's night mapping (Profile.night) — More's night
        /// rows for the white, its night texts and chevron, white at the placeholder's alpha.
        public static let night = Colors(
            background: More.night.itemBackground,
            highlightedBackground: More.night.itemHighlightedBackground,
            title: More.night.primaryText,
            count: More.night.secondaryText,
            chevron: More.night.chevron,
            footerText: More.night.secondaryText,
            placeholder: UIColor(white: 1.0, alpha: 0.0588)
        )
    }
}
