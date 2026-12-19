import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 dialog's list (DialogList2k17View, DialogBubbles2k17Views): the background, the date and
// service rows, the bubbles with their tails, the time outside them, the unread band and every attachment, what a
// group chat changes (the authors' avatars, its service rows) and what a channel adds (view counts, signatures, the
// comments row), in their own file as the other screens' are.
extension Tokens2k17 {
    /// The dialog's list: the reference app's dialog of 2018 (one-to-one; a group's differences in `Group`), measured in
    /// the Simulator at 2 px per point on a 375 pt screen (the dialog's research notes). Numbers are points; a bubble's
    /// frame is its outer bounds, the 0.5 pt stroke included. Widths given for the 375 pt screen follow the screen's
    /// width elsewhere (the space the time needs beside a bubble is fixed).
    public enum Dialog {
        /// The list: oldest at the top. The rows' paddings put 8 pt between the outer bounds of any two bubbles (the
        /// reference has no extra gap when the sender changes): rowTopPadding above a bubble, rowBottomPadding below
        /// it, which is also where the unread band runs (3.5 above the bubble, 4.5 below it).
        public enum List {
            public static let rowTopPadding: CGFloat = 3.5
            public static let rowBottomPadding: CGFloat = 4.5
            /// Above the first row: its date's baseline 61 under the bar (the reference at the top of a dialog), room for
            /// the spinner of older messages, centred olderSpinnerCenterY under the list's top.
            public static let topPadding: CGFloat = 48.0
            public static let olderSpinnerCenterY: CGFloat = 16.0
            /// Under the last row: the last bubble 8 above the input bar's hairline; more while newer messages exist
            /// below (their spinner centred in it).
            public static let bottomPadding: CGFloat = 3.5
            public static let newerPadding: CGFloat = 44.0
            /// Older or newer messages are asked for when the list comes this many screens near its end.
            public static let pagingDistanceScreens: CGFloat = 1.5
            /// The list counts as at its bottom (and keeps to it as messages come in) within this much of it.
            public static let bottomTolerance: CGFloat = 24.0
            /// The first unread message is put this far under the bar when the dialog opens at it.
            public static let unreadTargetTopMargin: CGFloat = 8.0
            /// «нет сообщений» (Regular 14), centred, its baseline emptyBaselineAboveBottom above the input bar.
            public static let emptyFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let emptyBaselineAboveBottom: CGFloat = 31.0
        }

        /// A day's title («сегодня, 18 декабря»): Medium 13, centred, no pill. In a row `height` tall whose baseline is
        /// `baseline` under its top: the previous bubble's bottom to the baseline 17.6, the baseline to the next
        /// bubble's top 8.4 (8 pt between bubbles become 26).
        public enum DateRow {
            public static let font: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .medium)
            public static let height: CGFloat = 18.0
            public static let baseline: CGFloat = 13.1
            public static let sideInset: CGFloat = 16.0
        }

        /// A service message (a call, a pinned message, a screenshot…), which the reference did not have: the date row's
        /// grey in Regular 13, centred, its lines lineHeight apart, in the date row's metrics (one line is as tall as a
        /// date row).
        public enum ServiceRow {
            public static let font: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let lineHeight: CGFloat = 17.0
            public static let firstBaseline: CGFloat = 13.1
            public static let lastBaselineToBottom: CGFloat = 4.9
            public static let sideInset: CGFloat = 32.0
        }

        /// The bubble: a rounded rect (cornerRadius on every corner, so a one-line bubble is a pill) with the reference's
        /// tail on every bubble, at the bottom corner on the sender's side, and a 0.5 pt stroke following the tail.
        public enum Bubble {
            /// The bubble's side edge from the screen's edge (inside the safe insets): incoming x 9.5, outgoing 365.5.
            public static let sideInset: CGFloat = 9.5
            /// The widest bubble leaves this much of the width beside it, for the time: 301 incoming, 281 outgoing on the
            /// 375 pt screen. At most maxWidth on wide screens.
            public static let incomingWidthReserve: CGFloat = 74.0
            public static let outgoingWidthReserve: CGFloat = 94.0
            public static let maxWidth: CGFloat = 480.0
            public static let minWidth: CGFloat = 32.0
            public static let cornerRadius: CGFloat = 15.0
            public static let strokeWidth: CGFloat = 0.5
            /// The tail: the side edge starts bowing outwards tailBowHeight above the bottom and ends in a tip tailTipOutset
            /// beyond the side, on the bottom line; the tip's underside curves back up to the normal corner, meeting it
            /// tailNotchHeight above the bottom (about 5 pt inside the side). Fitted to the reference within a pixel at 2x.
            public static let tailBowHeight: CGFloat = 10.0
            public static let tailTipOutset: CGFloat = 5.5
            public static let tailNotchHeight: CGFloat = 3.5
            /// Content inside a bubble: text and rows contentInset from its outer edges; media mediaInset from them.
            public static let contentInset: CGFloat = 10.5
            public static let mediaInset: CGFloat = 5.5
        }

        /// The text: Regular 16, black in both bubbles, lineHeight apart. First baseline firstBaseline under the
        /// bubble's top; a text bubble is 32 + 19 per more line tall, so its bottom is lastBaselineToBottom under the
        /// last baseline. Entities in Telegram's fonts of the same size (the reference had none).
        public enum Text {
            public static let font: UIFont = UIFont.systemFont(ofSize: 16.0)
            public static let boldFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .semibold)
            public static let italicFont: UIFont = UIFont.italicSystemFont(ofSize: 16.0)
            public static let fixedFont: UIFont = UIFont.monospacedSystemFont(ofSize: 15.0, weight: .regular)
            public static let lineHeight: CGFloat = 19.0
            public static let firstBaseline: CGFloat = 21.1
            public static let lastBaselineToBottom: CGFloat = 10.9
            /// A line's baseline under its top (the line's 19 pt from 15 above its baseline), for taps on the text.
            public static let baselineInLine: CGFloat = 15.0
            public static let spoilerCornerRadius: CGFloat = 3.0
            /// A grey line in the text's place for what the dialog does not draw (a poll, a contact, a game…).
            public static let infoFont: UIFont = UIFont.systemFont(ofSize: 16.0)
        }

        /// The time («10:33», Regular 11, grey) outside the bubble, on the side away from the screen's edge: its
        /// baseline baselineAboveBottom above the bubble's bottom (the one-line text's baseline); an incoming bubble's
        /// time incomingGap right of it, an outgoing one's ending outgoingGap left of it. A message being sent shows a
        /// clock (clockSize) there, one that could not be sent the red mark (failedSize, its tap target
        /// failedTapSize), centred markAboveBaseline above the time's baseline.
        public enum Time {
            public static let font: UIFont = UIFont.systemFont(ofSize: 11.0)
            public static let baselineAboveBottom: CGFloat = 11.0
            public static let incomingGap: CGFloat = 9.5
            public static let outgoingGap: CGFloat = 10.0
            public static let clockSize: CGFloat = 11.0
            public static let failedSize: CGFloat = 20.0
            public static let failedTapSize: CGFloat = 44.0
            public static let markAboveBaseline: CGFloat = 4.0
        }

        /// Where attachments start and end in a bubble (from the reference's shared rules): media start mediaAfterText
        /// under the text's last baseline (mediaInset under the top without text) and end mediaInset above the bottom;
        /// rows (documents, music, links, voice) start rowsAfterText under the last baseline (rowsTop under the top
        /// without text) and end rowsBottomInset above the bottom.
        public enum Attachment {
            public static let mediaAfterText: CGFloat = 5.4
            public static let rowsAfterText: CGFloat = 9.4
            public static let rowsTop: CGFloat = 14.5
            public static let rowsBottomInset: CGFloat = 13.5
            /// Between two blocks of different kinds (media after rows, rows after media).
            public static let blockSpacing: CGFloat = 8.0
        }

        /// Photos, videos and GIFs: one per row, stacked at the media's full width, tileSpacing apart (the bubble's fill
        /// between them), the stack's outer corners rounded by cornerRadius (concentric with the bubble), the inner
        /// ones square. A photo bubble is photoWidthShrink narrower than the widest (incoming 287, outgoing 268; media
        /// 276 and 257); a video's is the widest (media 290 and 270), and a stack with a video takes its width. A
        /// photo's height is its width over its aspect, at most its width (portraits are cut to a square), at least
        /// minAspectHeight of it.
        public enum Media {
            public static let cornerRadius: CGFloat = 9.5
            public static let tileSpacing: CGFloat = 2.0
            public static let incomingPhotoWidthShrink: CGFloat = 14.0
            public static let outgoingPhotoWidthShrink: CGFloat = 13.0
            public static let minAspectHeight: CGFloat = 0.4
            /// The full-size picture's square side asked of Telegram.
            public static let representationSide: CGFloat = 1280.0
            /// A video: 16:9 at the full media width; a portrait one fitted on black. The play button: a white ring
            /// playSize across, playStroke wide, no scrim, a triangle in it.
            public static let videoAspect: CGFloat = 9.0 / 16.0
            public static let playSize: CGFloat = 40.0
            public static let playStroke: CGFloat = 1.5
            /// A video's duration at the bottom right: black 60 %, badgeHeight tall, square corners, badgePadding on each
            /// side, badgeInset from the right and bottom; Regular 13 white, its baseline badgeBaseline under its top.
            public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let badgeHeight: CGFloat = 18.0
            public static let badgePadding: CGFloat = 4.0
            public static let badgeInset: CGFloat = 5.0
            public static let badgeBaseline: CGFloat = 13.0
            /// A GIF: at most gifMaxWidth wide; its badge «GIF · 600 КБ» (the comments screen's) gifBadgeInset from the
            /// left and bottom, gifBadgeHeight tall, gifBadgePadding on each side.
            public static let gifMaxWidth: CGFloat = 226.0
            public static let gifBadgeInset: CGFloat = 8.0
            public static let gifBadgeHeight: CGFloat = 22.0
            public static let gifBadgePadding: CGFloat = 8.0
            public static let gifBadgeBaseline: CGFloat = 15.5
            /// A round video: a circle at most roundMaxSide across.
            public static let roundMaxSide: CGFloat = 200.0
        }

        /// A sticker: no bubble and no tail, in a side square (fitted), stickerInset from the bubble's side line
        /// (incoming x 32), topPadding above it and bottomPadding below it (an invisible bubble's padding: a bubble to
        /// a sticker 30, a sticker to a bubble 28.5, sticker to sticker 50). Its time timeGap beyond its outer side,
        /// the baseline timeBelow under it. In a bubble (forwarded, or answering), forwardedSide.
        public enum Sticker {
            public static let side: CGFloat = 138.0
            public static let sideInset: CGFloat = 22.5
            public static let topPadding: CGFloat = 22.0
            public static let bottomPadding: CGFloat = 20.5
            public static let timeGap: CGFloat = 32.0
            public static let timeBelow: CGFloat = 8.5
            public static let forwardedSide: CGFloat = 127.0
        }

        /// The row template of documents, music and links: an iconSize circle at the content's left, the title
        /// (Regular 15) textLeft after it with its baseline titleBaseline under the circle's top, the grey subtitle
        /// (Regular 14) at subtitleBaseline; rows repeat every rowPitch. A link with a picture shows it in the circle's
        /// place, its corners thumbnailCornerRadius.
        public enum Row {
            public static let iconSize: CGFloat = 40.0
            public static let textLeft: CGFloat = 7.0
            public static let titleFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let titleBaseline: CGFloat = 15.0
            public static let subtitleFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let subtitleBaseline: CGFloat = 32.6
            public static let rowPitch: CGFloat = 50.0
            public static let thumbnailCornerRadius: CGFloat = 4.0
        }

        /// A voice message: the 40 pt play button at the content's left (a 1 pt ring and a triangle, the accent), the
        /// waveform from waveformGap after it to waveformRightInset short of the bubble's right edge (bars barWidth wide
        /// on a barPitch pitch, rounded, barMinHeight to barMaxHeight tall, centred waveformAboveCenter above the
        /// button's centre), the duration (Regular 11) under it, its baseline durationAboveBottom above the bubble's
        /// bottom. The bubble is the widest, 68 tall.
        public enum Voice {
            public static let buttonSize: CGFloat = 40.0
            public static let waveformGap: CGFloat = 8.0
            public static let waveformRightInset: CGFloat = 21.0
            public static let barWidth: CGFloat = 2.0
            public static let barPitch: CGFloat = 3.0
            public static let barMinHeight: CGFloat = 2.0
            public static let barMaxHeight: CGFloat = 20.0
            public static let waveformAboveCenter: CGFloat = 3.0
            public static let durationFont: UIFont = UIFont.systemFont(ofSize: 11.0)
            public static let durationAboveBottom: CGFloat = 14.4
            /// While it plays, the bars not reached yet at this alpha.
            public static let unplayedAlpha: CGFloat = 0.45
        }

        /// A location: the map across the media's width (270 x 87 at 270), its corners Media.cornerRadius, a red pin
        /// (pinSize, Dialog2k17Icon.pin) standing with its point on the centre.
        public enum Location {
            public static let aspect: CGFloat = 87.0 / 270.0
            public static let pinSize = CGSize(width: 16.0, height: 22.0)
        }

        /// A forwarded message, the reference's way: a barWidth bar at the content's left (black 12 %) from
        /// barAfterText under the text's last baseline (barTop under the bubble's top without text) to the block's
        /// end, the bubble ending bubbleBelowBar under it; in it the header (an avatarSize avatar bodyLeft after the bar's
        /// left, avatarTop under its top; the name, Regular 15, nameLeft after the avatar, its baseline nameBaseline
        /// under the avatar's top; the date, Regular 14 grey, at dateBaseline), then the body bodyLeft after the bar's
        /// left: its text's first baseline bodyAfterAvatar under the avatar, attachments the forward's width. The bar
        /// ends barAfterText under the body's last baseline. A reply's quote is the same header with one line of the
        /// answered message in the date's place; the bar runs quoteHeight, the text follows textAfterQuote under it.
        public enum Forward {
            public static let barWidth: CGFloat = 2.0
            public static let barAfterText: CGFloat = 12.4
            public static let barTop: CGFloat = 10.0
            public static let bubbleBelowBar: CGFloat = 8.5
            public static let bodyLeft: CGFloat = 5.0
            public static let avatarSize: CGFloat = 40.0
            public static let avatarTop: CGFloat = 2.0
            public static let avatarFontSize: CGFloat = 16.0
            public static let nameLeft: CGFloat = 7.0
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let nameBaseline: CGFloat = 15.0
            public static let dateFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let dateBaseline: CGFloat = 32.6
            public static let bodyAfterAvatar: CGFloat = 19.6
            public static let barBelowBodyText: CGFloat = 7.5
            public static let quoteHeight: CGFloat = 44.0
            public static let textAfterQuote: CGFloat = 21.0
            /// Messages forwarded together share one bubble (Dialog2k17BubblePart): a forwarded message under another one
            /// starts its bar segmentGap below the bar above (the reference's bars are 8 pt apart); under the same author's
            /// it has no header, its bar goes on and its first baseline is continuationBaseline under the bar above's end
            /// (a line and a 6 pt paragraph gap after the last baseline above, which ends barBelowBodyText under it).
            public static let segmentGap: CGFloat = 8.0
            public static let continuationBaseline: CGFloat = 17.5
        }

        /// A group chat («беседа»), the reference's measures of it; everything else is the one-to-one dialog's. Every
        /// incoming bubble (and sticker) moves avatarColumn to the right, whether its row shows an avatar or not; its
        /// right limit stays, so the widest incoming bubble is avatarColumn narrower (271 on the 375 pt screen, its text
        /// 250). The author's avatar: an avatarSize circle avatarLeft from the safe left edge, its bottom
        /// avatarAboveBubbleBottom above the bubble's outer bottom (the fill's bottom and the tail's tip), or
        /// avatarBelowSticker under a sticker without a bubble (the invisible bubble's bottom less 0.5); its initials in
        /// avatarFontSize. A photo bubble is incomingPhotoWidthShrink narrower than the widest (259, the photos 248); a
        /// map is mapHeight tall at any width (260 x 87 in a group, 270 x 87 alone).
        public enum Group {
            public static let avatarColumn: CGFloat = 30.0
            public static let avatarSize: CGFloat = 28.0
            public static let avatarLeft: CGFloat = 4.0
            public static let avatarAboveBubbleBottom: CGFloat = 0.5
            public static let avatarBelowSticker: CGFloat = 20.0
            public static let avatarFontSize: CGFloat = 12.0
            public static let incomingPhotoWidthShrink: CGFloat = 12.0
            public static let mapHeight: CGFloat = 87.0

            /// A group's service row: Regular 13 in the service grey, the people's names Medium 13 in the same grey (the
            /// weight alone sets them apart), centred, wrapped at the width less sideInset on each side (about 335 on
            /// the 375 pt screen), lines lineHeight apart. Its first baseline firstBaseline under the row's top and its
            /// last lastBaselineToBottom above its bottom, so that a bubble's bottom is 18.6 above the baseline, the
            /// baseline 12.4 above the next bubble's top, two rows' baselines 23 apart and a date's baseline 19 above it.
            /// A line with an emoji in it (drawn larger than the text) moves emojiLineAbove further down and leaves
            /// emojiLineBelow more under it. A new chat photo («… обновил фотографию беседы») is under the text: a
            /// photoSide square, corners photoCornerRadius, centred, its top photoBelowBaseline under the last baseline,
            /// the next row's baseline 19.1 under its bottom (photoToBottom, then the next row's firstBaseline).
            public enum ServiceRow {
                public static let font: UIFont = UIFont.systemFont(ofSize: 13.0)
                public static let nameFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .medium)
                public static let lineHeight: CGFloat = 17.5
                public static let firstBaseline: CGFloat = 14.1
                public static let lastBaselineToBottom: CGFloat = 8.9
                public static let sideInset: CGFloat = 20.0
                public static let emojiLineAbove: CGFloat = 5.0
                public static let emojiLineBelow: CGFloat = 1.5
                public static let photoSide: CGFloat = 80.0
                public static let photoCornerRadius: CGFloat = 8.0
                public static let photoBelowBaseline: CGFloat = 8.9
                public static let photoToBottom: CGFloat = 5.0
                /// The photo's picture asked of Telegram (a square side, in pixels).
                public static let photoRepresentationSide: CGFloat = 640.0
            }
        }

        /// A channel (broadcast), which the reference never showed in a dialog: ours, in its style. Every post is an
        /// incoming bubble with no avatars' column (the channel is the other side). Its view count stands right over its
        /// time, beside the bubble: the eye (viewsGlyphSize, the time's grey, its centre viewsGlyphAboveBaseline above
        /// the count's baseline) and, viewsGlyphGap after it, the count in the time's font, its baseline viewsAboveTime
        /// above the time's. A signed post's signature is a grey line (Regular signatureFont) under the post, in the
        /// text's rhythm. A post with comments ends in the reference's row template (Row): the comment bubble glyph
        /// (commentsGlyphSize, the accent) on the rows' disc, centred and lifted commentsGlyphLift (its ink sits low in
        /// its square: the tail), «12 комментариев» (Row.titleFont, the accent) with its baseline commentsTitleBaseline
        /// under the disc's top, centred on it.
        public enum Channel {
            public static let viewsAboveTime: CGFloat = 13.5
            public static let viewsGlyphSize = CGSize(width: 12.0, height: 9.0)
            public static let viewsGlyphAboveBaseline: CGFloat = 3.8
            public static let viewsGlyphGap: CGFloat = 3.0
            public static let signatureFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let commentsGlyphSize: CGFloat = 24.0
            public static let commentsGlyphLift: CGFloat = 2.0
            public static let commentsTitleBaseline: CGFloat = 25.0
        }

        /// The tint over the message the dialog goes to (the gallery's «Показать в чате», a link to a post), which the
        /// reference did not have: ours, as Telegram's chat marks such a message, over the bubble (a sticker's frame
        /// rounded by `stickerCornerRadius`; a service row across the row): it comes in for `fadeIn`, stays for `hold`
        /// and fades for `fadeOut` (seconds), from when the dialog is on screen with the row.
        public enum Highlight {
            public static let fadeIn: Double = 0.15
            public static let hold: Double = 0.9
            public static let fadeOut: Double = 0.75
            public static let stickerCornerRadius: CGFloat = 12.0

            public static var duration: Double {
                return Highlight.fadeIn + Highlight.hold + Highlight.fadeOut
            }
        }

        public struct Colors {
            /// The list's background, and the unread band behind an outgoing message the other side has not read.
            public let background: UIColor
            public let unreadBand: UIColor
            /// The bubbles: fill and 0.5 pt stroke.
            public let incomingFill: UIColor
            public let incomingStroke: UIColor
            public let outgoingFill: UIColor
            public let outgoingStroke: UIColor
            /// The text, its links, a concealed spoiler's rect.
            public let text: UIColor
            public let link: UIColor
            public let spoiler: UIColor
            /// The time, the date rows, the service rows, «нет сообщений», the spinners, a message's clock.
            public let time: UIColor
            public let date: UIColor
            public let service: UIColor
            public let emptyText: UIColor
            public let spinner: UIColor
            public let clock: UIColor
            /// A message that could not be sent: its mark.
            public let failed: UIColor
            /// Grey texts in bubbles (a row's subtitle, a forward's date, the grey line), the rows' icon discs and
            /// glyphs, the forward's bar, a picture's placeholder: black-alpha by day, so that they suit both fills.
            public let secondaryText: UIColor
            public let iconBackground: UIColor
            public let iconGlyph: UIColor
            public let forwardBar: UIColor
            public let placeholder: UIColor
            /// A video's box and the badges' box and text, the play ring.
            public let videoBackground: UIColor
            public let badgeBackground: UIColor
            public let badgeForeground: UIColor
            public let playRing: UIColor
            /// A voice message's and a music row's button and bars; the voice duration.
            public let audioAccent: UIColor
            public let voiceDuration: UIColor
            /// The map's pin.
            public let pin: UIColor
            /// A channel post's comments row: its glyph and its title (the reference's accent blue).
            public let commentsAccent: UIColor
            /// The tint over the message the dialog goes to (`Highlight`): the accent blue, see-through.
            public let highlight: UIColor
        }

        /// The Classic (day) theme: the reference's colours (the research notes' flat samples; alphas as measured).
        public static let day = Colors(
            background: UIColor(rgb: 0xedf3fa),
            unreadBand: UIColor(rgb: 0xe1e9f5),
            incomingFill: UIColor(rgb: 0xffffff),
            incomingStroke: UIColor(rgb: 0xcbd0d6),
            outgoingFill: UIColor(rgb: 0xcde2fa),
            outgoingStroke: UIColor(rgb: 0xb4c8e0),
            text: UIColor(rgb: 0x000000),
            link: UIColor(rgb: 0x3c6a9e),
            spoiler: UIColor(white: 0.0, alpha: 0.12),
            time: UIColor(rgb: 0x979ea8),
            date: UIColor(rgb: 0x979ea8),
            service: UIColor(rgb: 0x979ea8),
            emptyText: UIColor(rgb: 0x737980),
            spinner: UIColor(rgb: 0x979ea8),
            clock: UIColor(rgb: 0x979ea8),
            failed: UIColor(rgb: 0xe64646),
            secondaryText: UIColor(white: 0.0, alpha: 0.35),
            iconBackground: UIColor(white: 0.0, alpha: 0.085),
            iconGlyph: UIColor(white: 0.0, alpha: 0.34),
            forwardBar: UIColor(white: 0.0, alpha: 0.12),
            placeholder: UIColor(white: 0.0, alpha: 0.06),
            videoBackground: UIColor(rgb: 0x000000),
            badgeBackground: UIColor(white: 0.0, alpha: 0.6),
            badgeForeground: UIColor(rgb: 0xffffff),
            playRing: UIColor(rgb: 0xffffff),
            audioAccent: UIColor(rgb: 0x5181b8),
            voiceDuration: UIColor(rgb: 0x528bcc),
            pin: UIColor(rgb: 0xe64646),
            commentsAccent: UIColor(rgb: 0x528bcc),
            highlight: UIColor(rgb: 0x5181b8, alpha: 0.24)
        )

        /// The Night theme (the reference app had none), in the post screen's night spirit: More's black and its dark
        /// greys, the incoming bubble the night rows' grey, the outgoing one a dark blue under the night bar's blue,
        /// white-alpha where the day is black-alpha.
        public static let night = Colors(
            background: More.night.background,
            unreadBand: UIColor(rgb: 0x132131),
            incomingFill: More.night.itemBackground,
            incomingStroke: More.night.separator,
            outgoingFill: UIColor(rgb: 0x24405f),
            outgoingStroke: UIColor(rgb: 0x33557c),
            text: More.night.primaryText,
            link: UIColor(rgb: 0x8ab8f0),
            spoiler: UIColor(white: 1.0, alpha: 0.18),
            time: More.night.secondaryText,
            date: More.night.secondaryText,
            service: More.night.secondaryText,
            emptyText: More.night.secondaryText,
            spinner: More.night.secondaryText,
            clock: More.night.secondaryText,
            failed: UIColor(rgb: 0xff4d5e),
            secondaryText: UIColor(white: 1.0, alpha: 0.45),
            iconBackground: UIColor(white: 1.0, alpha: 0.1),
            iconGlyph: UIColor(white: 1.0, alpha: 0.5),
            forwardBar: UIColor(white: 1.0, alpha: 0.2),
            placeholder: UIColor(white: 1.0, alpha: 0.08),
            videoBackground: UIColor(rgb: 0x000000),
            badgeBackground: UIColor(white: 0.0, alpha: 0.6),
            badgeForeground: UIColor(rgb: 0xffffff),
            playRing: UIColor(rgb: 0xffffff),
            audioAccent: TabBar.night.selectedIcon,
            voiceDuration: TabBar.night.selectedIcon,
            pin: UIColor(rgb: 0xff4d5e),
            commentsAccent: TabBar.night.selectedIcon,
            highlight: UIColor(rgb: 0x8ab8f0, alpha: 0.22)
        )
    }
}
