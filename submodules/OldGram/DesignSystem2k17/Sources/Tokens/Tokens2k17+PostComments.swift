import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 «Запись» screen's comments (PostComments2k17Views: the comment rows, the threads' rows
// and the input bar), in their own file as the feed's are.
extension Tokens2k17 {
    /// A channel post's comments on the «Запись» screen (PostScreen2k17), in the reference's two-level threads: a
    /// comment to the post (level 1) and, under it, every answer in its thread (level 2), then «— Показать N ответов»
    /// and the thread's «Комментарий» field; «Показать ещё K из M комментариев» over the first thread; the 2018
    /// reference's input bar at the bottom.
    ///
    /// The rows are measured from the user's design (`design-threads.png`, the reference's 2019 threads drawn in the
    /// 2018 look: a photo of a phone, 2.59 px per point across its 375 pt screen, the status bar and the reference's
    /// bar 166 px for 64 pt), its texts' fonts fitted by the width of their ink with CoreText (the comment's text
    /// exactly SF 15 Regular), its distances the mean of the rows that show them, good to about half a point. What the
    /// design does not show (the «Показать ещё» row, the input bar, a liked heart's count, the GIF badge) is the
    /// reference app's «Запись» (2018), measured exactly in the Simulator at 2 px per point. Numbers are from the row's
    /// top (rows have no hairlines: the list is white).
    public enum PostComments {
        /// A comment row (PostCommentRow2k17View). Level 1: the avatar at the left margin, the text column right of it;
        /// level 2 (an answer): a smaller avatar where level 1's text starts, its text column further right. The design:
        /// level 1's avatar 36 pt (its centre 29.3 from the left edge), its name's ink at 58.5; level 2's avatar 24 pt
        /// (centre 69.3), its name's ink at 90.9.
        public enum Row {
            public static let avatarSize: CGFloat = 36.0
            public static let avatarLeft: CGFloat = 12.0
            public static let textLeft: CGFloat = 58.0
            public static let replyAvatarSize: CGFloat = 24.0
            public static let replyAvatarLeft: CGFloat = 58.0
            public static let replyTextLeft: CGFloat = 90.0
            /// The text column ends here, from the row's right edge inside the right safe inset (the 2018 reference: 8;
            /// the design's heart ends 13 from it).
            public static let textRightInset: CGFloat = 12.0
            /// The placeholder initials of an avatar without a photo, in the proportion of the card's (18 on 47).
            public static let avatarPlaceholderFontSize: CGFloat = 14.0
            public static let replyAvatarPlaceholderFontSize: CGFloat = 10.0

            /// Both avatars' tops are 14.3 to 14.7 pt above the name's baseline in the design, and a row's top is where
            /// the 10 pt above its avatar start (the 2018 reference's cells too start their avatar 7 under the cell's
            /// top): the space between two rows (the date's baseline to the next name's) is bottomInset + nameBaseline,
            /// 37.5 pt in the design.
            public static let avatarTop: CGFloat = 10.0
            /// The author's name: Medium 14 in the author's blue (the design's ink: 147.9 pt for «Александр Ларионов»,
            /// Medium 14 145.8, Semibold 14 148.4; the 2018 reference's comment names are exactly Medium 14). After it,
            /// in grey Regular 14 (79.5 for «Александру», measured 78.4), the first name of the one it answers in the
            /// dative, and an anonymous admin's title.
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let nameSuffixFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let nameBaseline: CGFloat = 24.0
            /// The text: Regular 15, black (the design: 220.2 pt for «Посмотри «Звезда родилась»!», CoreText 220.0), its
            /// first baseline textBelowName under the name's (19.3, 19.0 and 20.3 in the design), the next lines
            /// textLineHeight apart (18.1 and 18.0 in the design's thread screen).
            public static let textFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let textBelowName: CGFloat = 19.5
            public static let textLineHeight: CGFloat = 18.0
            /// A line's baseline under its top, for the taps on the text (the line's 18 pt from 14 above its baseline).
            public static let textBaselineInLine: CGFloat = 14.0
            /// The entities' fonts in the text's size (the reference had none: Telegram's, as the feed's card
            /// draws them).
            public static let boldFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .semibold)
            public static let italicFont: UIFont = UIFont.italicSystemFont(ofSize: 15.0)
            public static let fixedFont: UIFont = UIFont.monospacedSystemFont(ofSize: 14.0, weight: .regular)
            public static let spoilerCornerRadius: CGFloat = 3.0

            /// Photos and videos under the text: mediaBelowText under its last baseline (12.4 in the design), or
            /// mediaBelowName under the name's when there is no text. One picture keeps its aspect in a square
            /// mediaMaxSide wide (the design's video, 3:2: 121 x 80), at least mediaMinSide on its short side; an album is
            /// Telegram's mosaic in a square albumMaxSide wide, its pictures mediaSpacing apart. Its corners are rounded by
            /// mediaCornerRadius (about 8 in the design).
            public static let mediaBelowText: CGFloat = 12.5
            public static let mediaBelowName: CGFloat = 9.0
            public static let mediaMaxSide: CGFloat = 120.0
            public static let mediaMinSide: CGFloat = 48.0
            public static let albumMaxSide: CGFloat = 200.0
            public static let mediaSpacing: CGFloat = 2.0
            public static let mediaCornerRadius: CGFloat = 8.0
            /// A video's duration and a GIF's badge at the picture's bottom right (the design: «▶ 3:37» in white): a dark
            /// box badgeHeight tall, badgePadding inside either side, badgeInset from the corner, its text Medium 12; a
            /// video's play triangle (PostCommentsIcon2k17.play) badgePlaySpacing before the duration.
            public static let badgeFont: UIFont = UIFont.systemFont(ofSize: 12.0, weight: .medium)
            public static let badgeHeight: CGFloat = 20.0
            public static let badgePadding: CGFloat = 6.0
            public static let badgeInset: CGFloat = 6.0
            public static let badgeCornerRadius: CGFloat = 4.0
            public static let badgeBaseline: CGFloat = 14.2
            public static let badgePlaySpacing: CGFloat = 4.0
            /// What the row does not draw (a sticker, a voice message, a file, a poll…): one grey line in the text's font,
            /// infoBelowText under the text's last baseline (a line), or where the text would start.
            public static let infoBelowText: CGFloat = 18.0

            /// The date and «Ответить» on one line: the date (Regular 13; the design's ink fits 12.5 to 13), its baseline
            /// dateBelowText under the text's last baseline (18.1 and 18.7 in the design) or dateBelowMedia under the
            /// picture (17.9); «Ответить» (Medium 13, 57.95 for the design's 58.4) replyButtonSpacing after the date (the
            /// design: 13.5 pt between their inks).
            public static let dateFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let dateBelowText: CGFloat = 18.5
            public static let dateBelowMedia: CGFloat = 18.0
            public static let replyButtonFont: UIFont = UIFont.systemFont(ofSize: 13.0, weight: .medium)
            public static let replyButtonSpacing: CGFloat = 13.0
            /// The tap targets of «Ответить», the name and the heart: replyTapHeight tall, centred on the date's line.
            public static let replyTapHeight: CGFloat = 32.0
            public static let replyTapPadding: CGFloat = 6.0
            /// The row ends bottomInset under the date's baseline (the design: the next row's avatar 23 under it).
            public static let bottomInset: CGFloat = 13.0

            /// The heart on the right of the date's line (PostCommentsIcon2k17.like, an outline; likeFilled when the account
            /// liked it): its likeSize square likeRightInset from the right edge (the design's heart centred 20.9 from it),
            /// its top likeAboveDateBaseline above the date's baseline (the design's heart centred 4.6 above it). A count
            /// (the 2018 reference's Regular 14) follows it likeCountSpacing on (the reference: the heart 20 before the
            /// count's left edge), its baseline likeCountBelowDateBaseline under the date's, and moves the heart left
            /// so that the count ends where the heart did.
            public static let likeSize: CGFloat = 16.0
            public static let likeRightInset: CGFloat = 13.0
            public static let likeAboveDateBaseline: CGFloat = 13.0
            public static let likeCountFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let likeCountSpacing: CGFloat = 4.0
            public static let likeCountBelowDateBaseline: CGFloat = 0.5
            public static let likeTapWidth: CGFloat = 44.0
            /// A failed comment's mark (PostCommentsIcon2k17.failed) in the heart's place.
            public static let failedSize: CGFloat = 20.0
        }

        /// «— Показать N ответов» (PostCommentsShowReplies2k17View) under a thread's first answer: a grey dash from
        /// dashLeft, dashWidth long and dashThickness thick (the design: 62 to 77.4, a point thick), its middle
        /// dashAboveBaseline above the text's baseline; the text (Medium 14 in the author's blue: 134.4 for the design's
        /// 133.8) from level 2's text column, its baseline at `baseline`. The design: the answer's date baseline to this
        /// baseline 33.8, this baseline to the field's pill 15.1.
        public enum ShowReplies {
            public static let height: CGFloat = 32.0
            public static let dashLeft: CGFloat = 62.0
            public static let dashWidth: CGFloat = 16.0
            public static let dashThickness: CGFloat = 1.0
            public static let dashAboveBaseline: CGFloat = 4.3
            public static let textLeft: CGFloat = Row.replyTextLeft
            public static let font: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let baseline: CGFloat = 21.0
        }

        /// A thread's «Комментарий» row (PostCommentsThreadField2k17View): the account's avatar (avatarSize, where level
        /// 2's avatars are) and a white pill with a grey border from level 2's text column to pillRightInset from the
        /// right edge (the design: 90.2 to 361.4, 28 tall, the avatar centred on it), «Комментарий» in it (Regular 15:
        /// 96.9 for the design's 96.8) placeholderLeft from its left, its baseline placeholderBaseline under its top.
        public enum ThreadField {
            public static let height: CGFloat = 38.0
            public static let avatarLeft: CGFloat = Row.replyAvatarLeft
            public static let avatarSize: CGFloat = 24.0
            public static let pillLeft: CGFloat = Row.replyTextLeft
            public static let pillRightInset: CGFloat = 13.0
            public static let pillTop: CGFloat = 5.0
            public static let pillHeight: CGFloat = 28.0
            public static let borderWidth: CGFloat = 1.0
            public static let placeholderFont: UIFont = UIFont.systemFont(ofSize: 15.0)
            public static let placeholderLeft: CGFloat = 12.0
            public static let placeholderBaseline: CGFloat = 19.0
        }

        /// «Показать ещё K из M комментариев» (PostCommentsShowOlder2k17View): the 2018 reference's DetailMoreCell,
        /// full width, hairlines along its top and bottom inside it; the text centred, Regular 14 with the numbers
        /// Medium 14, its baseline at `baseline`; while loading, a spinner in the middle in its place.
        public enum ShowOlder {
            public static let height: CGFloat = 40.0
            public static let font: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let numberFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let baseline: CGFloat = 24.5
            public static let sideInset: CGFloat = 12.0
        }

        /// The input bar (PostCommentInputBar2k17View), the 2018 reference's AdminInputPanelView: a rowHeight row (the
        /// paperclip's button, the field with the smile inside its right end, the round send button), and the
        /// topRowHeight row above it when it says whom the comment answers or as whom it is written. A hairline along
        /// its top.
        public enum InputBar {
            public static let rowHeight: CGFloat = 48.0
            public static let topRowHeight: CGFloat = 24.0
            /// The paperclip: a button attachWidth wide and the row tall, its glyph's square (PostCommentsIcon2k17.attach)
            /// glyphLeft from its left and glyphTop under the row's top. Kept at the bottom as the field grows.
            public static let attachWidth: CGFloat = 44.0
            public static let glyphSize: CGFloat = 28.0
            public static let attachGlyphLeft: CGFloat = 8.0
            public static let glyphTop: CGFloat = 10.0
            /// The field: from attachWidth to the send button, fieldVerticalInset under the row's top and above its bottom,
            /// fieldMinHeight tall for a line, each more line fieldLineHeight more, at most fieldMaxHeight (6 lines), then
            /// it scrolls; a pill (corners fieldCornerRadius) with a border fieldBorderWidth wide.
            public static let fieldVerticalInset: CGFloat = 6.0
            public static let fieldMinHeight: CGFloat = 36.0
            public static let fieldMaxHeight: CGFloat = 131.0
            public static let fieldLineHeight: CGFloat = 19.0
            public static let fieldCornerRadius: CGFloat = 18.0
            public static let fieldBorderWidth: CGFloat = 1.0
            /// The text and the placeholder (Regular 16): from textLeft inside the field to textRightInset short of its
            /// right edge (the smile's square starts emojiRightInset - 1 short of it), the first baseline
            /// textFirstBaseline under the field's top.
            public static let textFont: UIFont = UIFont.systemFont(ofSize: 16.0)
            public static let textLeft: CGFloat = 16.0
            public static let textRightInset: CGFloat = 36.0
            public static let textFirstBaseline: CGFloat = 24.1
            /// The smile: a button emojiWidth wide and the row tall whose left edge is emojiRightInset short of the
            /// field's right edge, the glyph's square at its left.
            public static let emojiWidth: CGFloat = 32.0
            public static let emojiRightInset: CGFloat = 33.0
            /// The send button: sendSize square at the right edge, the row's bottom; its 34 pt disc centred in it
            /// (PostCommentsIcon2k17.send), at sendDisabledAlpha while the field is empty.
            public static let sendSize: CGFloat = 48.0
            public static let sendDisabledAlpha: CGFloat = 0.5
            /// The row above: «от» / «ответ» (Regular 13, grey) from topRowTextLeft, their baseline topRowBaseline under
            /// the row's top, then the name in blue (a button, topRowTapHeight tall); the reply's cancel
            /// (PostCommentsIcon2k17.cancel) cancelSpacing after it.
            public static let topRowFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let topRowTextLeft: CGFloat = 10.0
            public static let topRowBaseline: CGFloat = 20.0
            public static let topRowTapHeight: CGFloat = 32.0
            public static let cancelSize: CGFloat = 16.0
            public static let cancelSpacing: CGFloat = 4.0
            /// «Вступить» in place of the row (Medium 15, blue, centred), or why the account may not write (Regular 14,
            /// grey, centred, the row's height).
            public static let joinFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
            public static let restrictedFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let restrictedSideInset: CGFloat = 16.0
        }

        public struct Colors {
            /// The list and the rows; a row while it is pressed.
            public let background: UIColor
            public let highlightedBackground: UIColor
            /// The author's name, the text, its links.
            public let name: UIColor
            public let text: UIColor
            public let link: UIColor
            /// The date, the answered name after the author's, an admin's title, the heart's count
            /// (the 2018 reference's #8c8c8c).
            public let secondaryText: UIColor
            /// «Ответить» (the design's grey-blue).
            public let replyButton: UIColor
            /// The heart; a liked heart and its count.
            public let likeGlyph: UIColor
            public let liked: UIColor
            /// A comment that could not be sent: its mark and its date line.
            public let failed: UIColor
            /// Under a photo until it is in; under a video's picture; the badges' box and text.
            public let photoPlaceholder: UIColor
            public let videoBackground: UIColor
            public let badgeBackground: UIColor
            public let badgeForeground: UIColor
            /// A concealed spoiler's fill; the grey line of media the row does not draw.
            public let spoiler: UIColor
            public let info: UIColor
            /// «Показать N ответов» and its dash.
            public let showReplies: UIColor
            public let dash: UIColor
            /// The thread's «Комментарий» pill: its fill, its border and the placeholder.
            public let threadFieldBackground: UIColor
            public let threadFieldBorder: UIColor
            public let placeholder: UIColor
            /// «Показать ещё»: the row, its hairlines, its text and its spinner.
            public let showOlderBackground: UIColor
            public let separator: UIColor
            public let showOlderText: UIColor
            public let spinner: UIColor
            /// The input bar: its background and top hairline, the paperclip, the field's fill, border, text and caret, the
            /// smile, the send button's disc and arrow, «от» / «ответ» and the blue names and «Вступить», the reply's cancel,
            /// the text of a bar that may not be written in.
            public let barBackground: UIColor
            public let barSeparator: UIColor
            public let attachGlyph: UIColor
            public let fieldBackground: UIColor
            public let fieldBorder: UIColor
            public let fieldText: UIColor
            public let caret: UIColor
            public let smileGlyph: UIColor
            public let sendBackground: UIColor
            public let sendArrow: UIColor
            public let barSecondaryText: UIColor
            public let barAccent: UIColor
            public let cancelGlyph: UIColor
        }

        /// The Classic (day) theme: the reference app's colours where it had the part (the reference notes, §8), the
        /// design's for its new parts (its photo washes colours out: the blue of «Показать N ответов» and the names is
        /// the author's blue).
        public static let day = Colors(
            background: Profile.day.blockBackground,
            highlightedBackground: Profile.day.background,
            name: Profile.day.postAuthor,
            text: Profile.day.postText,
            link: NewsFeed.day.link,
            secondaryText: UIColor(rgb: 0x8c8c8c),
            replyButton: UIColor(rgb: 0x818c99),
            likeGlyph: UIColor(rgb: 0xaaaeb3),
            liked: UIColor(rgb: 0xff3347),
            failed: UIColor(rgb: 0xe64646),
            photoPlaceholder: NewsFeed.day.photoPlaceholder,
            videoBackground: NewsFeed.day.videoBackground,
            badgeBackground: UIColor(white: 0.0, alpha: 0.45),
            badgeForeground: UIColor(rgb: 0xffffff),
            spoiler: NewsFeed.day.spoiler,
            info: NewsFeed.day.attachmentSubtitle,
            showReplies: Profile.day.postAuthor,
            dash: UIColor(rgb: 0xc4c8cc),
            threadFieldBackground: Profile.day.blockBackground,
            threadFieldBorder: UIColor(rgb: 0xd7dbe0),
            placeholder: UIColor(rgb: 0x7c8998),
            showOlderBackground: UIColor(rgb: 0xf9f9f9),
            separator: Profile.day.separator,
            showOlderText: UIColor(rgb: 0x3f6c9e),
            spinner: UIColor(rgb: 0x8c8c8c),
            barBackground: UIColor(rgb: 0xfefefe),
            barSeparator: UIColor(rgb: 0xb2b2b2),
            attachGlyph: UIColor(rgb: 0x99a2ad),
            fieldBackground: UIColor(rgb: 0xf2f3f5),
            fieldBorder: UIColor(rgb: 0xdadee3),
            fieldText: UIColor(rgb: 0x000000),
            caret: UIColor(rgb: 0x346fd9),
            smileGlyph: UIColor(rgb: 0x99a2ae),
            sendBackground: UIColor(rgb: 0x528bcc),
            sendArrow: UIColor(rgb: 0xffffff),
            barSecondaryText: UIColor(rgb: 0x909499),
            barAccent: UIColor(rgb: 0x528bcc),
            cancelGlyph: UIColor(rgb: 0x99a2ad)
        )

        /// The Night theme (the reference app had none): the wall's and the feed's night (Profile.night,
        /// NewsFeed.night), More's night greys, the reference's blue the night tab bar's.
        public static let night = Colors(
            background: Profile.night.blockBackground,
            highlightedBackground: Profile.night.itemHighlightedBackground,
            name: Profile.night.postAuthor,
            text: Profile.night.postText,
            link: NewsFeed.night.link,
            secondaryText: More.night.secondaryText,
            replyButton: UIColor(rgb: 0xa3abb5),
            likeGlyph: More.night.secondaryText,
            liked: Profile.night.likedGlyph,
            failed: UIColor(rgb: 0xff4d5e),
            photoPlaceholder: NewsFeed.night.photoPlaceholder,
            videoBackground: NewsFeed.night.videoBackground,
            badgeBackground: UIColor(white: 0.0, alpha: 0.45),
            badgeForeground: UIColor(rgb: 0xffffff),
            spoiler: NewsFeed.night.spoiler,
            info: NewsFeed.night.attachmentSubtitle,
            showReplies: Profile.night.postAuthor,
            dash: More.night.chevron,
            threadFieldBackground: Profile.night.blockBackground,
            threadFieldBorder: More.night.separator,
            placeholder: More.night.secondaryText,
            showOlderBackground: UIColor(rgb: 0x252527),
            separator: More.night.separator,
            showOlderText: NewsFeed.night.link,
            spinner: More.night.secondaryText,
            barBackground: More.night.barBackground,
            barSeparator: More.night.separator,
            attachGlyph: More.night.secondaryText,
            fieldBackground: UIColor(rgb: 0x2c2c2e),
            fieldBorder: More.night.separator,
            fieldText: More.night.primaryText,
            caret: TabBar.night.selectedIcon,
            smileGlyph: More.night.secondaryText,
            sendBackground: TabBar.night.selectedIcon,
            sendArrow: UIColor(rgb: 0xffffff),
            barSecondaryText: More.night.secondaryText,
            barAccent: TabBar.night.selectedIcon,
            cancelGlyph: More.night.secondaryText
        )
    }
}
