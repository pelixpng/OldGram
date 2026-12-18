import Foundation
import UIKit
import Display

// OldGram: the 2к17 profile's tokens (ProfileScreen2k17 and its details screen), in their own file so that
// Tokens2k17.swift stays as it is; measured from the reference app (March 2018) running in the iOS Simulator.
extension Tokens2k17 {
    /// A person's page (ProfileScreen2k17), as the reference app showed one, the account's own or another person's:
    /// More's blue bar with the back chevron, the first name and "•••", then on the grey background a white header
    /// block (avatar, name, status, buttons, counters, photos, actions), the wall's filter block and the wall's posts
    /// as white cards, and the number of posts at the end. The (i) button opens the details screen
    /// (Tokens2k17.Profile.Details).
    ///
    /// Measured from the reference app rendered by the iOS Simulator on a 375 x 667 pt iPhone at exactly 2 px per
    /// point, with no blur and no scaling: edges are read to the pixel (half a point), colours are the flat pixels of
    /// areas and of text (each colour below is the darkest pixel of its text or glyph, found on hundreds of pixels),
    /// and every text was fitted by rendering it with CoreText in SF at the same scale and comparing pixel by pixel:
    /// size, weight, origin and baseline come from the best fit, most of them exact (the squared error under 1 % of the
    /// text's ink). Frames the reference reported for its views (a dump of the view tree) agree with all of it.
    /// Baselines and tops are from the top of the block or row they are in; a block's hairlines lie inside it, along
    /// its top and bottom edges (as Tokens2k17.More's).
    public enum Profile {
        /// The bar is More's (Tokens2k17.More.barHeight, titleFont, titleBaseline, back*, colours), its title the person's
        /// first name. The reference app's title measures Medium 17 and it draws a #b2b2b2 hairline under the bar:
        /// More's bar is kept, as the settings keep it. On the right, "•••" (ProfileIcon2k17.more) in its 24 pt square,
        /// which is the reference's bar button frame (x 335, y 30 on screen): the dots' centre 28.25 from the right
        /// edge, where More has its gear.
        public enum Bar {
            public static let moreSize: CGFloat = 24.0
            /// The square's centre, from the bar's right edge inside the right safe inset, and from the bar's top.
            public static let moreCenterRightInset: CGFloat = 28.0
            public static let moreCenterY: CGFloat = 22.0
            /// The button's square tap target, centred on the square.
            public static let moreTapSize: CGFloat = 44.0
        }

        /// The grey gap between two white blocks (between the wall's filter and the first post, between posts): 9 pt,
        /// with each block's hairline inside it.
        public static let blockGap: CGFloat = 9.0
        /// The gap under the header block is half a point shorter in the reference (its block ends on a half point).
        public static let headerBlockGap: CGFloat = 8.5

        /// The header block's top part: the avatar on the left, the name, the status line and the details line right of
        /// it, the (i) button on the right. Numbers are from the block's top (the bar's bottom).
        public enum Header {
            /// The avatar's circle (the reference's measures 85.0 across by its area): its left edge inside the left
            /// safe inset, its top.
            public static let avatarSize: CGFloat = 85.0
            public static let avatarLeft: CGFloat = 7.0
            public static let avatarTop: CGFloat = 10.0
            /// The name's, the status's and the details line's left edge (inside the left safe inset).
            public static let textLeft: CGFloat = 106.0
            /// Where the texts stop, from the block's right edge inside the right safe inset: the reference's labels
            /// end 1 pt right of the (i) button's left edge; without the button (the details screen) 16 pt from the
            /// edge.
            public static let textRightInset: CGFloat = 46.0
            public static let textRightInsetWithoutInfo: CGFloat = 16.0

            /// The full name, black: Medium 17 (the fit: 17.04 for the ink's width; SemiBold is twice as far off).
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 17.0, weight: .medium)
            public static let nameBaseline: CGFloat = 35.6
            /// The status ("online", "заходил 13 дек в 19:08"), grey: Regular 14.
            public static let statusFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let statusBaseline: CGFloat = 54.0
            /// The phone after the status of someone on a phone (ProfileIcon2k17.device, its image 8 x 12 pt): its left
            /// edge deviceSpacing after the status's width rounded up to a whole point (the reference: "online" 38.7 pt
            /// wide, the phone at 106 + 39 + 5; "заходил 13 дек в 19:08" 153.0 pt, at 106 + 153 + 5), its bottom
            /// deviceBelowBaseline under the status's baseline (its top 3 pt under the status label's top).
            public static let deviceSize = CGSize(width: 8.0, height: 12.0)
            public static let deviceSpacing: CGFloat = 5.0
            public static let deviceBelowBaseline: CGFloat = 2.0
            /// The details line under the status ("31 год, Санкт-Петербург"), grey: Regular 14.
            public static let detailFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let detailBaseline: CGFloat = 81.1

            /// The (i) button (ProfileIcon2k17.info: a 22 pt ring in its 24 pt square): the square centred in a 44 pt
            /// tap target whose centre is infoCenterRightInset from the block's right edge (inside the right safe inset)
            /// and infoCenterY under the block's top (the reference's button: x 328, y 95 on screen, 44 x 44).
            public static let infoTapSize: CGFloat = 44.0
            public static let infoCenterRightInset: CGFloat = 25.0
            public static let infoCenterY: CGFloat = 53.0
        }

        /// The row of buttons under the header: "Редактировать" alone on the account's own page, "Сообщение" (filled with
        /// the bar's blue) and the friendship button ("У Вас в друзьях", light) side by side on another person's.
        public enum Buttons {
            /// The buttons' top, from the header block's top (173 on screen), their height and corner radius: capsules.
            public static let top: CGFloat = 109.0
            public static let height: CGFloat = 36.0
            public static let cornerRadius: CGFloat = 18.0
            /// The row's side insets (inside the safe insets) and the space between two buttons, which share the width
            /// equally (the reference: 12, 171, 9, 171, 12).
            public static let sideInset: CGFloat = 12.0
            public static let spacing: CGFloat = 9.0
            /// The title, centred in its button: Medium 15 (the fits: 15.07, 15.03, 14.97 for the three titles' ink).
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
            /// The title's baseline, from the button's top (196.0 on screen; the fit puts it at 195.6).
            public static let titleBaseline: CGFloat = 22.6
        }

        /// The counters under the buttons ("40 друзей", "5 общих", "87 подписчиков", …): the number over its caption, both
        /// centred in their item; the items stand side by side, each as wide as its wider text plus itemPadding on each
        /// side (the reference: 68, 64, 108, 58, 53, 61 pt for captions 47.5, 43.9, 87.9, 38.5, 32.9, 40.5 pt wide),
        /// the first contentInset from the left, and the row scrolls sideways when they do not fit.
        public enum Counters {
            /// The row's top, from the header block's top (215 on screen), and its height (the items' tap targets).
            public static let top: CGFloat = 151.0
            public static let height: CGFloat = 46.0
            /// The space before the first item and after the last one (inside the safe insets), and on each side of an
            /// item's text. The first caption starts at 15, where the photos' title does.
            public static let contentInset: CGFloat = 5.0
            public static let itemPadding: CGFloat = 10.0
            /// The number: Medium 18 (an exact fit), dark grey.
            public static let numberFont: UIFont = UIFont.systemFont(ofSize: 18.0, weight: .medium)
            public static let numberBaseline: CGFloat = 21.0
            /// The caption ("друзей"): Regular 14 (exact), grey.
            public static let captionFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let captionBaseline: CGFloat = 37.6
        }

        /// The photos: a header row ("24 фотографии" and a chevron) with a hairline along its top, then a strip of tiles
        /// that scrolls sideways, the first tile the stories ("9 историй") when there are any.
        public enum Photos {
            /// The header row's top, from the header block's top (267 on screen), and its height (the strip starts under
            /// it).
            public static let headerTop: CGFloat = 203.0
            public static let headerHeight: CGFloat = 35.0
            /// The hairline along the header row's top, from here (inside the left safe inset) to the block's right edge.
            public static let hairlineLeft: CGFloat = 7.0
            /// The title: Regular 14 (exact), grey; its left edge and baseline.
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let titleLeft: CGFloat = 15.0
            public static let titleBaseline: CGFloat = 22.0
            /// The chevron: More's (MoreIcon2k17.chevron: the reference's measures 7.1 x 12.1 of ink, More's
            /// 7.3 x 12.2), its apex this far from the right edge (inside the right safe inset; 5 pt nearer the edge
            /// than More's rows have it), its centre this far under the row's top.
            public static let chevronApexRightInset: CGFloat = 11.9
            public static let chevronCenterY: CGFloat = 18.0

            /// The tiles: all as tall as tileHeight, each as wide as its photo's aspect gives at that height (the
            /// reference: 100 for the square stories tile, 75 for a 3:4 photo, 150 for a 3:2 one), square-cornered,
            /// tileSpacing apart, the first stripInset from the left (inside the safe inset) and the last as far from
            /// the right.
            public static let tileHeight: CGFloat = 100.0
            public static let tileSpacing: CGFloat = 5.0
            public static let stripInset: CGFloat = 5.0

            /// The stories tile: a square, the latest story's preview, blurred, under storiesTint; the mark
            /// (ProfileIcon2k17.storyTile, a 22 pt white square with a ring cut out of it) centred across, its top
            /// storiesMarkTop under the tile's top; the count ("9 историй") centred across under it: SemiBold 12, white.
            /// The tint could not be read exactly: the reference's tile is a heavy blur of the story's photo, and the
            /// best plain black overlay over the photo explains it only to about 20 of 255 (its alpha fits 0.55 to
            /// 0.63).
            public static let storiesMarkSize: CGFloat = 22.0
            public static let storiesMarkTop: CGFloat = 30.0
            public static let storiesTitleFont: UIFont = UIFont.systemFont(ofSize: 12.0, weight: .semibold)
            public static let storiesTitleBaseline: CGFloat = 70.5
            /// The blur's radius over the preview. Not measurable: the tile shows only smooth colour fields, no edge of the
            /// photo survives; a radius of a fifth of the tile gives that.
            public static let storiesBlurRadius: CGFloat = 20.0
        }

        /// The actions at the bottom of the header block, under a hairline: "ЗАПИСЬ", "ФОТО", "МЕСТО" on the account's own
        /// page (three buttons 120 pt wide side by side from x 7, a vertical hairline at the right end of the first two),
        /// "ПОДАРОК" alone on another person's (one button from x 0 to 7 pt short of the right edge, as the reference
        /// has it). Each button holds a 24 pt glyph square and the title after it, centred together.
        public enum Actions {
            /// The hairline over the actions: its top hairlineTop under the strip's bottom, from hairlineLeft to
            /// the right edge (another person's page) or to hairlineLeft short of it (the account's own).
            public static let hairlineTop: CGFloat = 10.0
            public static let hairlineLeft: CGFloat = 7.0
            /// The buttons' top, from the hairline's top: 8 pt for the three (y 420 on screen), 10 pt for "ПОДАРОК"
            /// (y 422). The block ends bottomInset under the buttons' bottom, its bottom hairline in it.
            public static let ownTop: CGFloat = 8.0
            public static let giftTop: CGFloat = 10.0
            public static let height: CGFloat = 28.0
            public static let bottomInset: CGFloat = 10.5
            /// The three buttons of the account's own page: their width and the first one's left edge (inside the left
            /// safe inset). The vertical hairline between two of them runs along the left one's right edge, inside it,
            /// the button's height tall.
            public static let ownWidth: CGFloat = 120.0
            public static let ownLeft: CGFloat = 7.0
            /// "ПОДАРОК": its left edge, and its right edge from the block's right edge.
            public static let giftLeft: CGFloat = 0.0
            public static let giftRightInset: CGFloat = 7.0
            /// The title, in capitals: SemiBold 13 (exact), the reference's blue, its baseline from the button's top.
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .semibold)
            public static let titleBaseline: CGFloat = 18.0
            /// The glyph's square (ProfileIcon2k17.post, .photo, .place, .gift), centred on the button vertically, then
            /// glyphSpacing, then the title as wide as its text rounded up to a whole point; the three centred in the
            /// button. That reproduces the reference's "ЗАПИСЬ" and "ПОДАРОК" exactly; the reference has "ФОТО"'s
            /// camera and title 1 pt and "МЕСТО"'s pin and title 0.5 pt further right (its images were not all 24 pt
            /// wide). The reference on screen: the pencil's square at 24, its title at 54; the camera's ink centred on
            /// 163, title at 183; the pin's on 280.5, title at 297.5; the gift's on 147, title at 165.
            public static let glyphSize: CGFloat = 24.0
            public static let glyphSpacing: CGFloat = 6.0
        }

        /// The wall's filter block under the header block: on the account's own page a row for the postponed posts ("3
        /// отложенных записи", blue, with a chevron) on top of it, then the two filter pills ("Все записи", selected, and
        /// "Мои записи", or another person's "Записи Максим"). The reference's compose glyph on the right of another
        /// person's pills is left out: Telegram has no writing on another person's wall.
        public enum Wall {
            /// The postponed posts row: Regular 17 (exact), the reference's blue, its left edge, baseline and the
            /// hairline along the row's bottom (inside it) from separatorLeft to the right edge; the chevron where
            /// More's rows have it (Tokens2k17.More.chevronApexRightInset, centred vertically).
            public static let postponedHeight: CGFloat = 44.0
            public static let postponedFont: UIFont = UIFont.systemFont(ofSize: 17.0)
            public static let postponedLeft: CGFloat = 15.0
            public static let postponedBaseline: CGFloat = 27.5
            public static let postponedSeparatorLeft: CGFloat = 15.0

            /// The pills' part of the block: its height (its bottom hairline included), the pills' top in it.
            public static let filterHeight: CGFloat = 46.0
            public static let pillTop: CGFloat = 8.0
            /// A pill: a capsule as wide as its title rounded up to a whole point plus pillPadding on each side (the
            /// reference: "Все записи", 77.9 pt, in a 102 pt pill), the first pillsLeft from the left (inside the safe
            /// inset), the next pillSpacing after it. Only the selected pill is filled.
            public static let pillHeight: CGFloat = 30.0
            public static let pillCornerRadius: CGFloat = 15.0
            public static let pillsLeft: CGFloat = 7.0
            public static let pillSpacing: CGFloat = 7.0
            public static let pillPadding: CGFloat = 12.0
            /// The pills' titles: Medium 14 (exact), the baseline from the pill's top.
            public static let pillFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let pillTitleBaseline: CGFloat = 19.6
            /// Under the last post, on the grey background: the number of posts ("3 записи"), Regular 14 (exact), centred;
            /// its baseline under the last post's bottom, and the space from the last post to the content's end (the
            /// reference's table stops there, above the tab bar).
            public static let endFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let endBaseline: CGFloat = 37.6
            public static let endHeight: CGFloat = 114.0
        }

        /// A post on the wall: a white card (hairlines along its top and bottom edges, inside it) with the author's avatar,
        /// name and date, "•••" on the right, the text, a photo across the whole width, and a footer of likes, comments,
        /// shares and views. The reference's cards: 156 pt for two lines of text (75.6 + 20 + 15.4 + 1 + 44), 383 pt
        /// for a line of text and a 375 x 250 photo (75.6 + 13.4 + 250 + 44), as its view tree reports.
        public enum Post {
            /// The avatar's circle (47.0 across by its area), its left edge inside the left safe inset, its top.
            public static let avatarSize: CGFloat = 47.0
            public static let avatarLeft: CGFloat = 12.0
            public static let avatarTop: CGFloat = 9.0
            /// The author's name and the date under it: their left edge, fonts (Medium 15, Regular 13; both exact) and
            /// baselines from the card's top.
            public static let headerTextLeft: CGFloat = 67.0
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
            public static let nameBaseline: CGFloat = 28.6
            public static let dateFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let dateBaseline: CGFloat = 46.6
            /// "•••" (ProfileIcon2k17.more, light grey) in its 24 pt square: the square's right edge from the card's right
            /// edge (inside the right safe inset) and its top from the card's top (the dots on screen: 339.5 to 358 pt,
            /// 4.5 pt across, centred 25.25 under the card's top). A 44 pt tap target centred on the square.
            public static let moreRightInset: CGFloat = 14.0
            public static let moreTop: CGFloat = 13.5
            public static let moreTapSize: CGFloat = 44.0

            /// The text: Regular 15 (exact), black, from textInset to textInset short of the right edge; the first line's
            /// baseline from the card's top, each next line textLineHeight lower (the reference sets 20, UILabel's own
            /// would be 17.9).
            public static let textFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let textInset: CGFloat = 12.0
            public static let textFirstBaseline: CGFloat = 75.6
            public static let textLineHeight: CGFloat = 20.0
            /// A photo: across the whole card, as tall as its aspect gives, its top imageBelowText under the text's last
            /// baseline; the footer starts at its bottom. Without text the photo starts imageTopWithoutText under the
            /// card's top (not in the screenshots, which have no such post: the avatar's bottom plus avatarTop).
            public static let imageBelowText: CGFloat = 13.4
            public static let imageTopWithoutText: CGFloat = 65.0
            /// A card without a photo: a hairline from textInset to textInset short of the right edge, its top
            /// separatorBelowText under the text's last baseline; the footer starts separatorToFooter under the
            /// hairline's top.
            public static let separatorBelowText: CGFloat = 15.4
            public static let separatorToFooter: CGFloat = 1.0

            /// The footer: footerHeight tall to the card's bottom edge (the bottom hairline in it). Likes, comments and
            /// shares are buttons footerButtonWidth wide side by side from the left edge; in each the glyph's 24 pt square
            /// (ProfileIcon2k17.like, .comment, .share) starts footerGlyphLeft from the button's left, centred on the
            /// footer vertically, and the count's left edge is footerCountLeft from the button's left (the reference:
            /// glyphs centred on 28, 112 and 196, counts at 44 and 128).
            public static let footerHeight: CGFloat = 44.0
            public static let footerButtonWidth: CGFloat = 84.0
            public static let footerGlyphLeft: CGFloat = 16.0
            public static let footerGlyphSize: CGFloat = 24.0
            public static let footerCountLeft: CGFloat = 44.0
            /// The likes' and the comments' counts: Medium 14 (exact); the views' count: Regular 14 (exact), lighter. The
            /// baseline from the footer's top.
            public static let countFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let viewsCountFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let countBaseline: CGFloat = 26.5
            /// The views: the count's label (as wide as its text rounded up to a whole point) ends viewsRightInset from the
            /// card's right edge (inside the right safe inset; on screen at 359 for "199", "289" and "310"), the eye's 24 pt
            /// square (ProfileIcon2k17.views) ends where the label starts.
            public static let viewsRightInset: CGFloat = 16.0

            /// Not the reference's: a post here is a story posted to the profile, 9:16, which its feed never had. Its
            /// picture is shown across the card at 4:5 (width over height), centre-cropped, as Telegram's story grid
            /// nearly is (0.81), so that a post is not a whole screen tall.
            public static let imageAspectRatio: CGFloat = 0.8
            /// A video's badges on its picture (not the reference's measures; the reference app showed a video with a
            /// round play button in the middle and its duration in a dark rounded box at the bottom right): the
            /// button's circle, the duration's font, box height, corner radius, inner padding and inset from the
            /// picture's corner.
            public static let playButtonSize: CGFloat = 52.0
            public static let durationFont: UIFont = UIFont.systemFont(ofSize: 12.0, weight: .medium)
            public static let durationHeight: CGFloat = 20.0
            public static let durationCornerRadius: CGFloat = 4.0
            public static let durationPadding: CGFloat = 6.0
            public static let durationInset: CGFloat = 8.0
        }

        /// The person's gifts (ProfileGiftsScreen2k17), as the reference app's «Подарки Глеба» showed them: More's bar
        /// titled with the name, on the page's grey a white «Отправить подарок» block (another person's gifts only),
        /// then each gift as a white card: the sender's avatar, name and date as a post's header, the gift's picture in
        /// the middle, the gift's message centred under it. Measured from a screenshot of the reference app scaled to
        /// 614 px across (1.637 px per point, so to about a third of a point), fonts fitted to its texts' widths with
        /// CoreText (each within 0.3 pt). The page's colours (Profile.Colors): the name postAuthor, the date postDate,
        /// the message postText, the block's title and glyph accent.
        public enum Gifts {
            /// The grey above the first block (under the bar) and between two blocks, the blocks' hairlines inside them.
            public static let blockGap: CGFloat = 10.0
            /// «Отправить подарок»: the block's height; ProfileIcon2k17.gift's 24 pt square, `sendSpacing`, then the
            /// title (Regular 15, exact), the three centred across the block and the glyph and the title on its middle.
            public static let sendHeight: CGFloat = 45.0
            public static let sendGlyphSize: CGFloat = 24.0
            public static let sendSpacing: CGFloat = 10.0
            public static let sendFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            /// The card's header: a post's avatar and fonts, a point and a half higher than a post's (the reference:
            /// avatar 7.3 under the card's top, the name's baseline 28.0, the date's 45.2).
            public static let avatarSize: CGFloat = 47.0
            public static let avatarLeft: CGFloat = 12.0
            public static let avatarTop: CGFloat = 7.5
            public static let headerTextLeft: CGFloat = 67.0
            public static let headerTextRightInset: CGFloat = 12.0
            public static let nameBaseline: CGFloat = 28.0
            public static let dateBaseline: CGFloat = 45.2
            /// The gift's picture: a square centred across the card, its top under the card's top. The reference's
            /// pictures were 150 pt images; a Telegram gift is an animated sticker drawn in the same square.
            public static let imageSize: CGFloat = 150.0
            public static let imageTop: CGFloat = 87.0
            /// The message: Regular 15 (exact), centred, from textInset to textInset short of the right edge; its first
            /// baseline under the picture's bottom, the next lines textLineHeight apart (a post's), the card's bottom
            /// bottomInset under the last baseline (the reference: 283.8 and 299.3 under the card's top). Without a
            /// message the card ends bottomInsetWithoutText under the picture (not in the screenshot).
            public static let textFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let textInset: CGFloat = 12.0
            public static let textFirstBaselineBelowImage: CGFloat = 46.8
            public static let textLineHeight: CGFloat = 20.0
            public static let bottomInset: CGFloat = 15.5
            public static let bottomInsetWithoutText: CGFloat = 20.0
        }

        public struct Colors {
            /// The bar, the back chevron and "•••" in it: More's.
            public let more: More.Colors
            /// The grey between the blocks and under the last post (the reference app's #ebedf0; More's 2017 grey is
            /// #ededf2).
            public let background: UIColor
            /// The blocks and the cards.
            public let blockBackground: UIColor
            /// The hairlines: the blocks' edges, the photos' and the actions' hairlines, the vertical ones between the
            /// actions, the postponed row's, a post's over its footer.
            public let separator: UIColor
            /// A tappable row (counters, the photos' header, the postponed row) while it is pressed (not in the
            /// screenshots: More's).
            public let itemHighlightedBackground: UIColor
            /// The name in the header.
            public let name: UIColor
            /// The status, the details line, the counters' captions and the photos' title.
            public let secondaryText: UIColor
            /// The phone after the status.
            public let device: UIColor
            /// The reference's blue: the (i) glyph, the actions' glyphs and titles, the postponed row.
            public let accent: UIColor
            /// The filled button ("Сообщение") and its title.
            public let primaryButton: UIColor
            public let primaryButtonTitle: UIColor
            /// The light buttons ("Редактировать", "У Вас в друзьях") and their title.
            public let secondaryButton: UIColor
            public let secondaryButtonTitle: UIColor
            /// The buttons while they are pressed (not in the screenshots: their fill a little darker).
            public let primaryButtonHighlighted: UIColor
            public let secondaryButtonHighlighted: UIColor
            /// The counters' numbers.
            public let counterNumber: UIColor
            /// The chevrons of the photos' header and of the postponed row.
            public let chevron: UIColor
            /// Behind a photo tile that is not loaded yet (not in the screenshots).
            public let photoPlaceholder: UIColor
            /// Over the stories tile's blurred preview, and the mark and the count on it.
            public let storiesTint: UIColor
            public let storiesForeground: UIColor
            /// The selected pill's fill and title, the other pill's title.
            public let pillSelectedBackground: UIColor
            public let pillSelectedTitle: UIColor
            public let pillTitle: UIColor
            /// A post's author, date, text and "•••".
            public let postAuthor: UIColor
            public let postDate: UIColor
            public let postText: UIColor
            public let postMore: UIColor
            /// The footer's glyphs and counts (likes, comments, shares), and the views' lighter eye and count.
            public let footerGlyph: UIColor
            public let footerCount: UIColor
            public let viewsGlyph: UIColor
            public let viewsCount: UIColor
            /// A post the account liked: the filled heart and its count (the reference's red, not in the screenshots).
            public let likedGlyph: UIColor
            public let likedCount: UIColor
            /// A video's play button and duration box over its picture, and their glyph and text.
            public let videoBadgeBackground: UIColor
            public let videoBadgeForeground: UIColor
            /// The number of posts under the last one.
            public let endText: UIColor
        }

        /// The Classic (day) theme: the reference app's colours, each the flat pixel of its area or the darkest pixel
        /// of its text or glyph. The bar is More's (the reference app's is #5080b7, More's 2017 one #567db6). The
        /// pressed colours are the reference's fills a little darker; the pressed row is More's.
        public static let day = Colors(
            more: More.day,
            background: UIColor(rgb: 0xebedf0),
            blockBackground: UIColor(rgb: 0xffffff),
            separator: UIColor(rgb: 0xd7d8d9),
            itemHighlightedBackground: More.day.itemHighlightedBackground,
            name: UIColor(rgb: 0x000000),
            secondaryText: UIColor(rgb: 0xa5a5a5),
            device: UIColor(rgb: 0xaaaeb3),
            accent: UIColor(rgb: 0x528bcc),
            primaryButton: UIColor(rgb: 0x5181b8),
            primaryButtonTitle: UIColor(rgb: 0xffffff),
            secondaryButton: UIColor(rgb: 0xe4ebf0),
            secondaryButtonTitle: UIColor(rgb: 0x45678f),
            primaryButtonHighlighted: UIColor(rgb: 0x4973a5),
            secondaryButtonHighlighted: UIColor(rgb: 0xd3dde6),
            counterNumber: UIColor(rgb: 0x404040),
            chevron: UIColor(rgb: 0xc7c7cc),
            photoPlaceholder: UIColor(rgb: 0xebedf0),
            storiesTint: UIColor(white: 0.0, alpha: 0.6),
            storiesForeground: UIColor(rgb: 0xffffff),
            pillSelectedBackground: UIColor(rgb: 0xebedf0),
            pillSelectedTitle: UIColor(rgb: 0x5a5d61),
            pillTitle: UIColor(rgb: 0x71757a),
            postAuthor: UIColor(rgb: 0x3c6a9e),
            postDate: UIColor(rgb: 0x909499),
            postText: UIColor(rgb: 0x000000),
            postMore: UIColor(rgb: 0xd9d9d9),
            footerGlyph: UIColor(rgb: 0xa0a6ad),
            footerCount: UIColor(rgb: 0x676e75),
            viewsGlyph: UIColor(rgb: 0xc0c5cc),
            viewsCount: UIColor(rgb: 0xa8adb3),
            likedGlyph: UIColor(rgb: 0xff3347),
            likedCount: UIColor(rgb: 0xff3347),
            videoBadgeBackground: UIColor(white: 0.0, alpha: 0.5),
            videoBadgeForeground: UIColor(rgb: 0xffffff),
            endText: UIColor(rgb: 0x737980)
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance), on More's night mapping: the dark bar, a black
        /// background, blocks and cards in More's night row colour with its hairlines, white names and text, More's night
        /// grey for the greys and the night tab bar's blue for the reference's blue. The filled button is a darker
        /// blue, so that its white title keeps its contrast (4.7:1); the light buttons are the night grey of the
        /// Notifications' buttons. Where the reference's day greys are lighter than the rest (the views, the posts'
        /// "•••") their night ones are darker, and the other way round, so that their order holds.
        public static let night = Colors(
            more: More.night,
            background: More.night.background,
            blockBackground: More.night.itemBackground,
            separator: More.night.separator,
            itemHighlightedBackground: More.night.itemHighlightedBackground,
            name: More.night.primaryText,
            secondaryText: More.night.secondaryText,
            device: More.night.secondaryText,
            accent: TabBar.night.selectedIcon,
            primaryButton: UIColor(rgb: 0x3f75b8),
            primaryButtonTitle: UIColor(rgb: 0xffffff),
            secondaryButton: Notifications.night.buttonBackground,
            secondaryButtonTitle: UIColor(rgb: 0xa8c1df),
            primaryButtonHighlighted: UIColor(rgb: 0x34629b),
            secondaryButtonHighlighted: UIColor(rgb: 0x38393d),
            counterNumber: UIColor(rgb: 0xdcdce0),
            chevron: More.night.chevron,
            photoPlaceholder: More.night.itemHighlightedBackground,
            storiesTint: UIColor(white: 0.0, alpha: 0.6),
            storiesForeground: UIColor(rgb: 0xffffff),
            pillSelectedBackground: Notifications.night.buttonBackground,
            pillSelectedTitle: UIColor(rgb: 0xd1d1d6),
            pillTitle: More.night.secondaryText,
            postAuthor: More.night.link,
            postDate: More.night.secondaryText,
            postText: More.night.primaryText,
            postMore: More.night.chevron,
            footerGlyph: More.night.secondaryText,
            footerCount: UIColor(rgb: 0xaeb3ba),
            viewsGlyph: More.night.chevron,
            viewsCount: UIColor(rgb: 0x7c7c80),
            likedGlyph: UIColor(rgb: 0xff4d5e),
            likedCount: UIColor(rgb: 0xff4d5e),
            videoBadgeBackground: UIColor(white: 0.0, alpha: 0.5),
            videoBadgeForeground: UIColor(rgb: 0xffffff),
            endText: More.night.secondaryText
        )

        /// The details screen the (i) button opens: the same bar, the header's top part again (avatar, name, status,
        /// details line, without the (i)) on the grey background, then UIKit's grouped table of the time in the
        /// reference's colours: blocks of two-line rows (a grey title over the value: «Статус», «День рождения»,
        /// «Место работы»), the «КОНТАКТЫ» block of one-line rows with a glyph (the city, the short name), and the
        /// gifts block. Measured as the page, from the reference app's screen of another person and of the account
        /// (scrolled for the gifts).
        public enum Details {
            /// The header (on the screen's grey, no hairline at its top): the page's Header numbers, the texts stopping
            /// Header.textRightInsetWithoutInfo from the edge; it ends headerHeight under the bar (18 pt under the avatar),
            /// where the first block's top hairline is.
            public static let headerHeight: CGFloat = 113.0
            /// The grey between two blocks (hairlines inside the blocks), and between two blocks when a section title
            /// stands in it: the title's baseline sectionTitleAboveBlock above the next block's top.
            public static let blockGap: CGFloat = 12.0
            public static let titledGap: CGFloat = 48.0
            /// The section's title, in capitals: Regular 13 (exact), its left edge.
            public static let sectionTitleFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let sectionTitleLeft: CGFloat = 15.0
            public static let sectionTitleAboveBlock: CGFloat = 10.5

            /// A two-line row: the grey title (Regular 15, exact) over the value (Regular 17, exact), both from textLeft;
            /// the hairline between two rows from textLeft to the right edge.
            public static let infoRowHeight: CGFloat = 63.0
            public static let textLeft: CGFloat = 16.0
            public static let infoTitleFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let infoTitleBaseline: CGFloat = 24.6
            public static let infoValueFont: UIFont = UIFont.systemFont(ofSize: 17.0)
            public static let infoValueBaseline: CGFloat = 46.5

            /// A contact row: the glyph's 24 pt square (ProfileIcon2k17.house, .at) contactGlyphLeft from the left (its
            /// centre on 28), centred vertically; the value (Regular 17, exact) from contactTextLeft; the hairline between
            /// two rows from contactSeparatorLeft to the right edge.
            public static let contactRowHeight: CGFloat = 44.0
            public static let contactGlyphLeft: CGFloat = 16.0
            public static let contactTextLeft: CGFloat = 51.0
            public static let contactTextBaseline: CGFloat = 27.6
            public static let contactSeparatorLeft: CGFloat = 52.0

            /// The gifts block: a header ("5 подарков", Regular 14, exact, grey; a chevron on the right) and one row of up
            /// to four gift images giftSize square, giftPitch apart from giftsLeft (read from the emoji's ink: the ball and
            /// the cake, symmetric, centre on 230 and 317; about half a point).
            public static let giftsHeight: CGFloat = 128.0
            public static let giftsTitleFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let giftsTitleLeft: CGFloat = 16.0
            public static let giftsTitleBaseline: CGFloat = 22.6
            /// The header's chevron: More's, lighter and a little smaller in the reference (7.2 x 11.1 of ink), its
            /// apex this far from the right edge, its centre this far under the block's top.
            public static let giftsChevronApexRightInset: CGFloat = 18.0
            public static let giftsChevronCenterY: CGFloat = 18.75
            public static let giftSize: CGFloat = 64.0
            public static let giftsTop: CGFloat = 46.0
            public static let giftsLeft: CGFloat = 24.0
            public static let giftPitch: CGFloat = 87.0

            public struct Colors {
                /// The screen's grey, under the header too: UIKit's grouped grey, not the page's.
                public let background: UIColor
                public let blockBackground: UIColor
                public let separator: UIColor
                /// A two-line row's grey title and the values.
                public let title: UIColor
                public let value: UIColor
                public let sectionTitle: UIColor
                /// The contact rows' glyphs.
                public let glyph: UIColor
                /// The gifts' header and its chevron.
                public let giftsTitle: UIColor
                public let giftsChevron: UIColor
            }

            /// The Classic (day) theme: the reference app's, measured as the page's.
            public static let day = Colors(
                background: UIColor(rgb: 0xefeff4),
                blockBackground: UIColor(rgb: 0xffffff),
                separator: UIColor(rgb: 0xd7d8d9),
                title: UIColor(rgb: 0x8c8c8c),
                value: UIColor(rgb: 0x2e3033),
                sectionTitle: UIColor(rgb: 0x6d6d72),
                glyph: UIColor(rgb: 0xaaaeb3),
                giftsTitle: UIColor(rgb: 0x808080),
                giftsChevron: UIColor(rgb: 0xd5d5d8)
            )

            /// The Night theme: the page's night mapping.
            public static let night = Colors(
                background: More.night.background,
                blockBackground: More.night.itemBackground,
                separator: More.night.separator,
                title: More.night.secondaryText,
                value: More.night.primaryText,
                sectionTitle: Settings.night.headerText,
                glyph: More.night.secondaryText,
                giftsTitle: More.night.secondaryText,
                giftsChevron: More.night.chevron
            )
        }
    }
}
