import Foundation
import UIKit
import Display

// OldGram: the 2к17 News feed's tokens (NewsPostCard2k17View), in their own file as the profile's are; measured from
// the reference app (March 2018) running in the iOS Simulator.
extension Tokens2k17 {
    /// A channel post in the News tab's feed (NewsPostCard2k17View), as the reference app drew a post of its news feed:
    /// the wall's card (Tokens2k17.Profile.Post: the header, the text's font and 20 pt lines, the hairlines, the footer),
    /// with what a feed post can carry under its text: photos and videos, a repost, a link's card, a poll, audio and
    /// document rows, the author's signature.
    ///
    /// Measured from 39 screenshots of the reference app's feed (375 x 667 pt iPhone, exactly 2 px per point) and from
    /// the view trees it reported for them (`recursiveDescription`: every frame below is one of those, to the half
    /// point), its texts' fonts fitted by their labels' widths with CoreText, its colours the flat pixels of areas or
    /// the darkest pixel of a text's ink. Numbers are from the card's top (the top of the white, its hairline in it) or
    /// from the top of the part they belong to, and inside the card's safe insets. A UILabel-like text of the
    /// reference's (TextKitLabel) has its baseline 0.7 pt above its frame's top plus the font's ascender: 13.6 under the
    /// top of a 15 pt label 18 tall, 11.6 under a 13 pt label's (16 tall), 12.5 under a 14 pt label's (17 tall);
    /// baselines below are worked out so.
    public enum NewsFeed {
        /// The card's frame: the parts follow one another down the card, each its own space under the previous one's
        /// bottom (the reference's components with their top margins).
        public enum Post {
            /// The header's bottom: the avatar's (Profile.Post.avatarTop + avatarSize, 9 + 47), the first part's
            /// reference. Measured: the text label at 61, a photo of a post without text at 64 (photo items).
            public static let headerBottom: CGFloat = 56.0
            /// The text: its first line's top headerBottom + textSpacing under the header (the label at y 61), each line
            /// Profile.Post.textLineHeight tall, the baseline textBaselineInLine under the line's top (75.6 for the first,
            /// as Profile.Post.textFirstBaseline). The text's bottom is its last line's.
            public static let textSpacing: CGFloat = 5.0
            public static let textBaselineInLine: CGFloat = 14.6
            /// The reference's cut (ExpandableTextComponent, decoded from the binary): a text of up to
            /// collapsedLineLimit lines is shown whole; a longer one shows collapsedLines, the last ending with «…»
            /// (cut inside a word if it must: «…два новых вести…»), then «Показать полностью…».
            public static let collapsedLineLimit: Int = 15
            public static let collapsedLines: Int = 10
            /// «Показать полностью…»: Regular 15 in the author's blue (`wall_expand_text`), the next line under the cut
            /// text: the reference's cut text label is 199 tall for 10 lines, the link's label (12, 260, 165 x 20) at its
            /// bottom, so its baseline is showMoreBelowLastBaseline under the last line's (a line less 1 pt). Its tap
            /// target is showMoreTapPadding wider than its label (171 for 165).
            public static let showMoreFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let showMoreBelowLastBaseline: CGFloat = 19.0
            public static let showMoreLineHeight: CGFloat = 20.0
            public static let showMoreTapPadding: CGFloat = 6.0
            /// The text's fonts for its entities: bold and italic in the text's size, code in a monospaced one a point
            /// smaller (the reference app of 2018 had none of them: Telegram's, at the reference's size).
            public static let boldFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
            public static let italicFont: UIFont = UIFont.italicSystemFont(ofSize: 15.0)
            public static let fixedFont: UIFont = UIFont.monospacedSystemFont(ofSize: 14.0, weight: .regular)
            /// A concealed spoiler: its glyphs' rects filled, rounded (the reference had no spoilers), until tapped.
            public static let spoilerCornerRadius: CGFloat = 3.0

            /// The space above each part, under the previous part's bottom: photos, videos and a repost's header
            /// mediaSpacing (photo at text label bottom + 8 in every photo post, video at + 8, repost header at + 8);
            /// the bordered cards (poll, link) cardSpacing (+ 10); audio and document rows rowsSpacing (+ 10); the
            /// signature's row signerSpacing under a photo (+ 10).
            public static let mediaSpacing: CGFloat = 8.0
            public static let cardSpacing: CGFloat = 10.0
            public static let rowsSpacing: CGFloat = 10.0
            public static let signerSpacing: CGFloat = 10.0
            /// The hairline over the footer of a card whose last part is not a photo, a video or a bordered card (those
            /// meet the footer): textSeparatorSpacing under a text (the label's bottom + 10; Profile.Post's 15.4 under
            /// the last baseline), rowsSeparatorSpacing under rows and the signature (+ 12); the footer starts
            /// Profile.Post.separatorToFooter under the hairline's top. The hairline runs from Profile.Post.textInset to
            /// as far from the right edge (12, 351 wide).
            public static let textSeparatorSpacing: CGFloat = 10.0
            public static let rowsSeparatorSpacing: CGFloat = 12.0

            /// The badge after a verified channel's name (`verified_blue_16`, NewsFeedIcon2k17.verified): its square,
            /// its left edge verifiedSpacing after the name's width rounded up to a whole point (the reference: label to
            /// 173, badge at 179), its top verifiedTopInLabel under the name label's top (y 16 under a label at 15; a
            /// repost's at 92 under 91).
            public static let verifiedSize: CGFloat = 16.0
            public static let verifiedSpacing: CGFloat = 6.0
            public static let verifiedTopInLabel: CGFloat = 1.0
            /// The name label's top above its baseline (a 15 pt label 18 tall: 13.6).
            public static let nameLabelTopAboveBaseline: CGFloat = 13.6
        }

        /// Photos and videos: across the card inside the safe insets (no inset, no rounding), at the parts' mediaSpacing.
        public enum Media {
            /// One photo or video: as tall as its aspect gives across the card (3:2: 250, 1:1: 375, 3:4: 500 at 375 pt),
            /// at most maxHeightRatio times the width (the feed's tallest, 3:4; nothing taller was in it) and at least
            /// minHeightRatio times it (not measured: nothing in the feed was wider than 3:2), centre-cropped beyond.
            public static let maxHeightRatio: CGFloat = 4.0 / 3.0
            public static let minHeightRatio: CGFloat = 0.5
            /// Several photos (an album): Telegram's mosaic (chatMessageBubbleMosaicLayout) in a block at most the card's
            /// width square, the pictures gridSpacing apart on the card's white. The reference's own grid gives the same
            /// for 2 and 4 wide photos (375 x 186 twice; 375 x 246 over three 123 x 82) and the same to a point for 3.
            public static let gridSpacing: CGFloat = 3.0
            /// The play button in the middle of a video (`attachments/play_big`, NewsFeedIcon2k17.videoPlay). The
            /// reference's feed showed a video as a 16:9 picture (375 x 211) on #27282a; a Telegram video keeps its own
            /// aspect, under the caps above.
            public static let playSize: CGFloat = 44.0
            /// The duration's box at the bottom right (45 x 24 for "2:34"), inset badgeInset from the picture's right and
            /// bottom edges: the text (Medium 13, exact: "2:34" 29 wide) durationPadding from either side, its baseline
            /// durationBaseline under the box's top (the label at 4, 16 tall); corners rounded by badgeCornerRadius (about
            /// 3 to 4 on the shot).
            public static let durationFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .medium)
            public static let durationHeight: CGFloat = 24.0
            public static let durationPadding: CGFloat = 8.0
            public static let badgeInset: CGFloat = 8.0
            public static let badgeCornerRadius: CGFloat = 4.0
            public static let durationBaseline: CGFloat = 15.6
            /// A GIF's badge in the same place: "GIF" (Medium 13, 21 wide) in a 33 x 22 box, gifPadding either side, its
            /// baseline gifBaseline under the box's top (the label at 3, 16 tall).
            public static let gifHeight: CGFloat = 22.0
            public static let gifPadding: CGFloat = 6.0
            public static let gifBaseline: CGFloat = 15.6
            /// The photo's size asked of Telegram (its largest, 1280 px): a picture across the card is 375 pt, 1125 px at 3 px
            /// per point.
            public static let representationSide: CGFloat = 1280.0
        }

        /// A repost (a forwarded post): the original's header row under the reposter's text, at Post.mediaSpacing; the
        /// original's text Post.textSpacing under it, its media under that as a post's. Measured from 15-repost (the
        /// row at y 109: avatar (12, 109, 40), arrow (60, 114, 11), name label (76, 111, h 18), date label (60, 131,
        /// h 16), the original's text at 154).
        public enum Repost {
            public static let height: CGFloat = 40.0
            /// The original's avatar, its left edge Profile.Post.avatarLeft, its top the row's.
            public static let avatarSize: CGFloat = 40.0
            /// The repost arrow (`post/repost`, NewsFeedIcon2k17.repost, 11 x 11): its left edge and top in the row.
            public static let arrowLeft: CGFloat = 60.0
            public static let arrowTop: CGFloat = 5.0
            /// The name (15 pt, the reference's author blue; Medium as the header's, not fitted): its left edge and
            /// baseline.
            public static let nameLeft: CGFloat = 76.0
            public static let nameBaseline: CGFloat = 15.6
            /// The original's date (Regular 13, grey), its left edge under the arrow, its baseline.
            public static let dateLeft: CGFloat = 60.0
            public static let dateBaseline: CGFloat = 33.6
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
            public static let dateFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        }

        /// Audio and document rows (22-audio, 27-docs, 32-note-and-wiki): rowHeight tall, rowPitch apart, from
        /// Profile.Post.textInset; the 40 pt icon on the left (`attachments/audio/play`, `attachment_document_40`,
        /// `attachment_link_40`), the title (Regular 15) and the subtitle (Regular 13, grey) from textLeft, an audio's
        /// duration (Regular 13, grey) ending durationRightInset from the card's right edge (x 363).
        public enum Rows {
            public static let rowHeight: CGFloat = 40.0
            public static let rowPitch: CGFloat = 52.0
            public static let iconSize: CGFloat = 40.0
            public static let textLeft: CGFloat = 60.0
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let titleBaseline: CGFloat = 15.6
            public static let subtitleFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let subtitleBaseline: CGFloat = 33.6
            public static let durationRightInset: CGFloat = 12.0
            /// The space between the title or subtitle and the duration.
            public static let durationSpacing: CGFloat = 8.0
        }

        /// The bordered cards (poll, link): cardInset from the card's sides (8, 359 wide), a 0.5 pt border, corners
        /// rounded by cornerRadius (about 4 on the shot).
        public enum BorderedCard {
            public static let cardInset: CGFloat = 8.0
            public static let cornerRadius: CGFloat = 4.0
            public static let borderWidth: CGFloat = 0.5
        }

        /// A poll (20-poll: the card at (8, 111, 359 x 211), four answers).
        public enum Poll {
            /// The question (Medium-looking 15, the attachments' dark grey): from textLeft, its first baseline
            /// questionFirstBaseline under the card's top (the label at 8, 18 tall), questionLineHeight per line.
            public static let textLeft: CGFloat = 12.0
            public static let questionFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
            public static let questionFirstBaseline: CGFloat = 21.6
            public static let questionLineHeight: CGFloat = 18.0
            /// «Открытое голосование, 1 843 голоса» (Regular 13, grey): its baseline subtitleBelowQuestion under the
            /// question's last baseline (the label at 27, a point under the question's).
            public static let subtitleFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let subtitleBelowQuestion: CGFloat = 17.0
            /// The answers: answerInset from the card's sides (343 wide), the first answersBelowSubtitle under the
            /// subtitle's baseline (at 51), each answerHeight tall, answerPitch apart; the card ends bottomInset under
            /// the last one (card height 51 + 40 x answers).
            public static let answerInset: CGFloat = 8.0
            public static let answersBelowSubtitle: CGFloat = 12.4
            public static let answerHeight: CGFloat = 32.0
            public static let answerPitch: CGFloat = 40.0
            /// The answer's corners (about 3 on the shot).
            public static let answerCornerRadius: CGFloat = 3.0
            public static let bottomInset: CGFloat = 8.0
            /// An answer: the track, filled from the left to its share of the votes; its text (Regular 15, black) from
            /// answerTextLeft, baseline answerTextBaseline under the answer's top (the label at 7); its percentage
            /// ("44 %", Medium 13, exact: 33 wide) ending percentRightInset from the answer's right edge, baseline
            /// percentBaseline (the label at 8); the voted answer's check (`post/poll_voted_check`, 16) checkSpacing
            /// before the percentage, its top checkTop.
            public static let answerFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let answerTextLeft: CGFloat = 10.0
            public static let answerTextBaseline: CGFloat = 20.6
            public static let percentFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .medium)
            public static let percentRightInset: CGFloat = 10.0
            public static let percentBaseline: CGFloat = 19.6
            public static let checkSize: CGFloat = 16.0
            public static let checkSpacing: CGFloat = 8.0
            public static let checkTop: CGFloat = 8.0
            /// The space between an answer's text and its percentage or check.
            public static let answerTextSpacing: CGFloat = 8.0
        }

        /// A link's card (24-link-snippet: (8, 111, 359 x 250)): its picture across the top, photoHeight tall; under
        /// it the title (Regular 15, at most titleMaxLines lines titleLineHeight apart, the first baseline
        /// titleFirstBaseline under the picture's bottom: the label at + 8), the domain (Regular 13, grey, baseline
        /// domainBelowTitle under the title's last baseline: the label 2 under the title's), the card's bottom
        /// bottomInset under the domain's label; the button («Читать», Medium 13, exact: 45 wide) on the right,
        /// buttonRightInset from the card's right edge, centred on the text part, buttonPadding either side of its
        /// title, a 1 pt outline. Without a picture it is a row of Rows (`attachment_link_40`).
        public enum Link {
            public static let photoHeight: CGFloat = 180.0
            public static let textLeft: CGFloat = 12.0
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let titleFirstBaseline: CGFloat = 21.6
            public static let titleLineHeight: CGFloat = 18.0
            public static let titleMaxLines: Int = 2
            public static let domainFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let domainBelowTitle: CGFloat = 18.0
            public static let bottomInset: CGFloat = 12.4
            public static let buttonHeight: CGFloat = 28.0
            public static let buttonPadding: CGFloat = 10.0
            public static let buttonRightInset: CGFloat = 12.0
            public static let buttonCornerRadius: CGFloat = 4.0
            public static let buttonBorderWidth: CGFloat = 1.0
            public static let buttonFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .medium)
            public static let buttonBaseline: CGFloat = 17.6
            /// The space between the title and the button (not measured: the reference's title ended well before it).
            public static let buttonSpacing: CGFloat = 12.0
        }

        /// The author's signature (the reference's signer, 35-signer): a row signerHeight tall at Post.signerSpacing,
        /// the person glyph (`post/author_icon`, NewsFeedIcon2k17.signer) at the card's text inset, iconTop under the
        /// row's top, the name (Regular 15, the author's blue) from textLeft, its baseline nameBaseline.
        public enum Signer {
            public static let height: CGFloat = 18.0
            public static let iconSize: CGFloat = 16.0
            public static let iconTop: CGFloat = 1.0
            public static let textLeft: CGFloat = 32.0
            public static let font: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let nameBaseline: CGFloat = 13.6
        }

        /// The reactions popup the footer's heart opens (NewsReactionPicker2k17View). The reference app of 2018 had only
        /// the like; this is the reactions popover of its later versions (not measured: drawn after it): a white capsule,
        /// corners popupCornerRadius, with a soft shadow, popupSpacing over the heart (under it when there is no room
        /// above), at least screenMargin from the screen's sides, the screen dimmed lightly under it. In it one row of
        /// chips chipHeight tall, popupInset from the capsule's edges and chipSpacing apart, scrolling sideways when they
        /// do not fit: the reactions on the post with their counts (the account's own on the reference's light blue), then
        /// the others the channel allows, the emoji alone.
        public enum Reactions {
            public static let popupHeight: CGFloat = 44.0
            public static let popupCornerRadius: CGFloat = 22.0
            public static let popupInset: CGFloat = 4.0
            public static let popupSpacing: CGFloat = 2.0
            public static let screenMargin: CGFloat = 8.0
            public static let shadowRadius: CGFloat = 12.0
            public static let shadowOffset: CGFloat = 4.0
            public static let chipHeight: CGFloat = 36.0
            public static let chipSpacing: CGFloat = 2.0
            /// A chip without a count: the emoji centred in a chipHeight square, its corners round.
            public static let emojiChipWidth: CGFloat = 36.0
            /// A chip with a count: the emoji's square from countChipLeftInset, the count (the footer's Medium 14)
            /// countSpacing after it, countChipRightInset to the chip's end.
            public static let countChipLeftInset: CGFloat = 4.0
            public static let countSpacing: CGFloat = 4.0
            public static let countChipRightInset: CGFloat = 12.0
            public static let countFont: UIFont = Profile.Post.countFont
            /// The emoji: a built-in reaction's text in emojiFont, centred in an emojiSize square; a custom emoji's
            /// animation in the same square.
            public static let emojiSize: CGFloat = 28.0
            public static let emojiFont: UIFont = UIFont.systemFont(ofSize: 24.0)
            /// The popup comes out of the heart: from this scale and transparent, in animationDuration; it fades out in
            /// dismissDuration.
            public static let appearScale: CGFloat = 0.8
            public static let animationDuration: Double = 0.2
            public static let dismissDuration: Double = 0.15

            public struct Colors {
                /// The screen under the popup.
                public let dim: UIColor
                /// The capsule, its outline (night only, where the shadow does not show) and its shadow's opacity.
                public let background: UIColor
                public let border: UIColor
                public let shadowOpacity: Float
                /// The account's own reaction: the reference's light blue fill (its light buttons') and its count;
                /// another reaction's count (the footer's); a chip while pressed.
                public let selectedBackground: UIColor
                public let selectedCount: UIColor
                public let count: UIColor
                public let highlightedBackground: UIColor
                /// A custom emoji whose file is not in yet.
                public let placeholder: UIColor
            }

            public static let day = Colors(
                dim: UIColor(white: 0.0, alpha: 0.12),
                background: Profile.day.blockBackground,
                border: UIColor.clear,
                shadowOpacity: 0.2,
                selectedBackground: Profile.day.secondaryButton,
                selectedCount: Profile.day.secondaryButtonTitle,
                count: Profile.day.footerCount,
                highlightedBackground: Profile.day.background,
                placeholder: Profile.day.background
            )

            public static let night = Colors(
                dim: UIColor(white: 0.0, alpha: 0.4),
                background: Profile.night.blockBackground,
                border: Profile.night.separator,
                shadowOpacity: 0.5,
                selectedBackground: Profile.night.secondaryButton,
                selectedCount: Profile.night.secondaryButtonTitle,
                count: Profile.night.footerCount,
                highlightedBackground: Profile.night.itemHighlightedBackground,
                placeholder: Profile.night.itemHighlightedBackground
            )
        }

        public struct Colors {
            /// The card's own colours (background, hairlines, author, date, text, "•••", footer, views, liked heart):
            /// the wall's, which the reference's feed shares.
            public let post: Profile.Colors
            /// A liked post's count: the reference's feed draws it a darker red than the heart (#e62e40 under a #ff3347
            /// heart, 07).
            public let likedCount: UIColor
            /// Links, hashtags, mentions and «Показать полностью…»: the author's blue.
            public let link: UIColor
            /// A concealed spoiler's fill.
            public let spoiler: UIColor
            /// The repost arrow and the signature's glyph (#93aecc), the verified badge (#74a2d6).
            public let repostGlyph: UIColor
            public let verified: UIColor
            /// A row's or a card's title (#2e3033), a link's title (#393c40), and their grey second lines (#909499).
            public let attachmentTitle: UIColor
            public let linkTitle: UIColor
            public let attachmentSubtitle: UIColor
            /// The bordered cards' border (#c2c5c8), the link's button (#478ad6).
            public let cardBorder: UIColor
            public let linkButton: UIColor
            /// A poll: the answer's track (#e9edf2) and fill (#cedff2), its text (black) and percentage (#2e3033), the
            /// voted check (#5181b8).
            public let pollTrack: UIColor
            public let pollFill: UIColor
            public let pollAnswer: UIColor
            public let pollPercent: UIColor
            public let pollCheck: UIColor
            /// An audio row's play button (#5885b8); a document's or a link's round icon: the disc (#e9e9ea on white)
            /// and the glyph cut into it (#a5a8ab on white).
            public let audioPlay: UIColor
            public let rowIconBackground: UIColor
            public let rowIconGlyph: UIColor
            /// Under a photo until it is in (the reference's ThumbnailView: black at 0.06 over white), under a video's
            /// picture (#27282a).
            public let photoPlaceholder: UIColor
            public let videoBackground: UIColor
            /// The play button's ring and triangle (white) and its disc (`play_big`: #0b0b0b at 0.25); the duration's and
            /// the GIF's box (black at about 0.35: its alpha varies on the shots with the picture under it) and text.
            public let videoPlayGlyph: UIColor
            public let videoPlayBackground: UIColor
            public let videoBadgeBackground: UIColor
            public let videoBadgeForeground: UIColor
        }

        /// The Classic (day) theme: the reference app's colours (reference notes §9), each the flat pixel of its area or
        /// the darkest pixel of its text or glyph; the glyphs' from its own images.
        public static let day = Colors(
            post: Profile.day,
            likedCount: UIColor(rgb: 0xe62e40),
            link: UIColor(rgb: 0x3c6a9e),
            spoiler: UIColor(rgb: 0xe1e3e6),
            repostGlyph: UIColor(rgb: 0x93aecc),
            verified: UIColor(rgb: 0x74a2d6),
            attachmentTitle: UIColor(rgb: 0x2e3033),
            linkTitle: UIColor(rgb: 0x393c40),
            attachmentSubtitle: UIColor(rgb: 0x909499),
            cardBorder: UIColor(rgb: 0xc2c5c8),
            linkButton: UIColor(rgb: 0x478ad6),
            pollTrack: UIColor(rgb: 0xe9edf2),
            pollFill: UIColor(rgb: 0xcedff2),
            pollAnswer: UIColor(rgb: 0x000000),
            pollPercent: UIColor(rgb: 0x2e3033),
            pollCheck: UIColor(rgb: 0x5181b8),
            audioPlay: UIColor(rgb: 0x5885b8),
            rowIconBackground: UIColor(rgb: 0xe9e9ea),
            rowIconGlyph: UIColor(rgb: 0xa5a8ab),
            photoPlaceholder: UIColor(rgb: 0xf0f0f0),
            videoBackground: UIColor(rgb: 0x27282a),
            videoPlayGlyph: UIColor(rgb: 0xffffff),
            videoPlayBackground: UIColor(rgb: 0x0b0b0b, alpha: 0.25),
            videoBadgeBackground: UIColor(white: 0.0, alpha: 0.35),
            videoBadgeForeground: UIColor(rgb: 0xffffff)
        )

        /// The Night theme (the reference app had none): the wall's night (Profile.night) and More's night mapping, the
        /// reference's blue the night tab bar's, the light fills More's night greys.
        public static let night = Colors(
            post: Profile.night,
            likedCount: UIColor(rgb: 0xff4d5e),
            link: More.night.link,
            spoiler: UIColor(rgb: 0x3a3a3e),
            repostGlyph: UIColor(rgb: 0x5f7fa6),
            verified: TabBar.night.selectedIcon,
            attachmentTitle: More.night.primaryText,
            linkTitle: More.night.primaryText,
            attachmentSubtitle: More.night.secondaryText,
            cardBorder: More.night.separator,
            linkButton: TabBar.night.selectedIcon,
            pollTrack: UIColor(rgb: 0x2c2d30),
            pollFill: UIColor(rgb: 0x2b4060),
            pollAnswer: More.night.primaryText,
            pollPercent: UIColor(rgb: 0xdcdce0),
            pollCheck: TabBar.night.selectedIcon,
            audioPlay: TabBar.night.selectedIcon,
            rowIconBackground: UIColor(rgb: 0x2c2d30),
            rowIconGlyph: More.night.secondaryText,
            photoPlaceholder: More.night.itemHighlightedBackground,
            videoBackground: UIColor(rgb: 0x27282a),
            videoPlayGlyph: UIColor(rgb: 0xffffff),
            videoPlayBackground: UIColor(rgb: 0x0b0b0b, alpha: 0.25),
            videoBadgeBackground: UIColor(white: 0.0, alpha: 0.35),
            videoBadgeForeground: UIColor(rgb: 0xffffff)
        )
    }
}
