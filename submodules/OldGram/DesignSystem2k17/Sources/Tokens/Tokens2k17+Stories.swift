import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 story viewer (Screens/Stories: StoryViewer2k17Screen), in their own file as the other
// screens' are.
extension Tokens2k17 {
    /// The reference app's story viewer of 2018: a black screen, the story's card with rounded corners; over its top
    /// white progress segments, under them the author's round avatar, name and date, a ✕ on the right; over its bottom a
    /// pill «Сообщение…» field and two round buttons, a megaphone (share) and «•••».
    ///
    /// Measured from the reference app's screenshots at exactly 2 px per point (750 x 1334 of a 375 x 667 pt iPhone: the
    /// story 31-story, tk_story; and the user's 25.png, the same screen inside the simulator's window): flat pixels of
    /// areas, ink edges of texts and glyphs (half-covered edge pixels counted as half), fonts fitted with CoreText. The
    /// reference showed the story over the whole 375 x 667 screen with the status bar hidden; here the card starts
    /// under the status bar and keeps the reference's 9:16 (see `cardAspect`). Every number below is from the card's own
    /// top-left corner.
    public enum Stories {
        /// The card's width over its height: the reference's screen, 375 x 667 (9:16, a story's own aspect). The card is
        /// as wide as the screen unless the height under the status bar is shorter than that aspect wants (an iPad, a
        /// short window): then it is as tall as that height, centred.
        public static let cardAspect: CGFloat = 9.0 / 16.0
        /// The card's corners (the user's 25.png: 16 px at 1.63 px per point).
        public static let cardCornerRadius: CGFloat = 10.0

        /// The progress segments: one per story of the author (the day's, on a profile's wall), side by side over the
        /// card's width inside `progressSideInset`, `progressSpacing` apart. Measured: 16 … 734 px across, rows 16 … 21
        /// (the first and last 88 % covered): 8 pt in, 8 pt down, 2.4 pt tall, ends rounded.
        public static let progressTop: CGFloat = 8.0
        public static let progressHeight: CGFloat = 2.5
        public static let progressSideInset: CGFloat = 8.0
        /// Between two segments: no reference shot has more than one story; Telegram's and the later reference's gap.
        public static let progressSpacing: CGFloat = 4.0
        /// Above this many stories one continuous track is drawn instead, filled as far as the story shown.
        public static let progressMaxSegments: Int = 40

        /// The author's avatar: 64 px across at (24, 46) px: 32 pt at 12 pt from the left, its centre 39 pt down.
        public static let avatarSize: CGFloat = 32.0
        public static let avatarLeft: CGFloat = 12.0
        public static let avatarCenterY: CGFloat = 39.0
        /// The name and the date start here (their ink at 114 … 115 px, the font's side bearing of about 1 pt before it).
        public static let textLeft: CGFloat = 56.0
        /// The name: white, Medium 14 (fit: «Сергей Попов» and «Глеб Семёнов» are both 96.4 pt of ink; its cap height
        /// 9.6 pt), its baseline at 73.4 px.
        public static let nameFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
        public static let nameBaseline: CGFloat = 36.75
        /// The date: Regular 12 (fit: «сегодня в 16:35» 90 pt and «час назад» 56.5 pt of ink), its baseline at 104.5 px.
        public static let dateFont: UIFont = UIFont.systemFont(ofSize: 12.0)
        public static let dateBaseline: CGFloat = 52.25
        /// Where the name and the date stop, from the card's right edge: before the ✕'s touch area.
        public static let textRightInset: CGFloat = 52.0

        /// The ✕: two strokes crossing at (693.5, 77.5) px, 25 px of ink each way, the strokes 4.6 px wide with flat ends:
        /// centred 28.25 pt from the card's right edge and 38.75 pt down (on the avatar's centre line), each stroke
        /// reaching `closeArm` from the centre along both axes.
        public static let closeCenterRightInset: CGFloat = 28.25
        public static let closeCenterY: CGFloat = 38.75
        public static let closeArm: CGFloat = 5.5
        public static let closeLineWidth: CGFloat = 2.25
        /// The ✕'s touch area, a square around its centre.
        public static let closeHitSize: CGFloat = 44.0

        /// The shade under the header and over the bottom (not in the reference's flat shots; there so that the white
        /// texts read on a white story): black from `shadeAlpha` to clear over these heights.
        public static let topShadeHeight: CGFloat = 96.0
        public static let bottomShadeHeight: CGFloat = 140.0
        public static let shadeAlpha: CGFloat = 0.28

        /// The bottom bar: the field and two round buttons, all `barHeight` tall, their bottoms `barBottomInset` above
        /// the card's bottom, `barSideInset` from its sides, `barSpacing` apart. Measured: the field at 24 … 534 px
        /// across, the buttons at 550 … 630 and 646 … 726, all at rows 1230 … 1310: 40 pt tall, 12 pt from the sides
        /// and the bottom (615 … 655 of 667), 8 pt apart, the buttons 40 pt round.
        public static let barHeight: CGFloat = 40.0
        public static let barSideInset: CGFloat = 12.0
        public static let barBottomInset: CGFloat = 12.0
        public static let barSpacing: CGFloat = 8.0
        /// The field's and the buttons' outline: 2 px of white over 45 % of the story (#98c320 under, #c7de89 on it).
        public static let outlineWidth: CGFloat = 1.0
        /// The field's text and «Сообщение…»: white Regular 15 (fit: 96.25 pt of ink for «Сообщение...»), from 16 pt
        /// inside the field (the ink at 58 px), centred in it (cap top at 1258.5 px).
        public static let fieldFont: UIFont = UIFont.systemFont(ofSize: 15.0)
        public static let fieldTextInset: CGFloat = 16.0
        /// Above the keyboard, the bar keeps this far from it.
        public static let barKeyboardSpacing: CGFloat = 8.0

        /// The megaphone (share): 25 x 26 px of ink at (575, 1256) px, its circle's centre at (590, 1270): drawn in a
        /// `megaphoneSize` square, its centre `megaphoneOffsetX` left of the circle's (the horn's mouth is on the right).
        public static let megaphoneSize: CGFloat = 13.0
        public static let megaphoneOffsetX: CGFloat = -0.75
        /// «•••»: three dots of 6.5 px, their centres 12 px apart, centred in the circle.
        public static let dotDiameter: CGFloat = 3.25
        public static let dotSpacing: CGFloat = 6.0

        /// A story's caption (Telegram's stories have them; the reference's had none): white Regular 15, up to
        /// `captionMaxLines` lines over the bottom bar, `captionSpacing` above it.
        public static let captionFont: UIFont = UIFont.systemFont(ofSize: 15.0)
        public static let captionMaxLines: Int = 4
        public static let captionSpacing: CGFloat = 10.0
        public static let captionSideInset: CGFloat = 16.0

        /// How long a photo stays (the reference's and Telegram's 5 s); a video stays as long as it plays.
        public static let photoDuration: Double = 5.0
        /// A press this long pauses the story while it is held.
        public static let pauseDelay: Double = 0.2
        /// A tap this far into the card's width from its left goes back; anywhere else forward.
        public static let backTapFraction: CGFloat = 1.0 / 3.0
        /// The swipe down: past this far (or this fast, in points per second) the viewer closes.
        public static let dismissDistance: CGFloat = 120.0
        public static let dismissVelocity: CGFloat = 800.0
        /// The swipe sideways to the next or the previous author: past this fraction of the card's width, or this fast.
        public static let peerSwipeFraction: CGFloat = 0.3
        public static let peerSwipeVelocity: CGFloat = 500.0
        /// The spinner shows only when a story is not in after this long.
        public static let spinnerDelay: Double = 0.35
        /// How long an opening waits for the stories and the first one's media before the viewer is pushed anyway (it
        /// shows the spinner over what is not in yet).
        public static let openWait: Double = 0.8
        /// The longest a story (or the viewer's first state) is waited for, and a video's stall: after it the card says
        /// the story did not load and offers Telegram's viewer, while loading goes on.
        public static let loadTimeout: Double = 12.0
        /// A photo shown from a smaller representation starts its time after this long, if the largest is not in by
        /// then (it replaces the smaller one as it comes).
        public static let partialPhotoDelay: Double = 2.0
        /// The representations of a photo read from the cache are those at least this many pixels on their longer side
        /// (below it the blurred thumbnail is as good); the one fetched ahead of the largest is the smallest at least
        /// `mediumPhotoSide` there.
        public static let minimumPhotoSide: CGFloat = 320.0
        public static let mediumPhotoSide: CGFloat = 800.0
        /// A streamed video plays once this many seconds ahead are in (AVPlayer's own wait asks for more).
        public static let streamStartBuffer: Double = 1.0

        /// The message for a story the viewer cannot show (a live stream, a kind it does not know) and its button: white
        /// Regular 15 and Medium 15.
        public static let unsupportedFont: UIFont = UIFont.systemFont(ofSize: 15.0)
        public static let unsupportedButtonFont: UIFont = UIFont.systemFont(ofSize: 15.0, weight: .medium)
        public static let unsupportedButtonHeight: CGFloat = 36.0

        public struct Colors {
            /// The screen around the card, and the card before its picture is in.
            public let background: UIColor
            public let cardPlaceholder: UIColor
            public let progressTrack: UIColor
            public let progressFill: UIColor
            public let name: UIColor
            public let date: UIColor
            public let close: UIColor
            public let outline: UIColor
            public let glyph: UIColor
            public let fieldText: UIColor
            public let fieldPlaceholder: UIColor
            public let caption: UIColor
            /// Over the card while the keyboard is up.
            public let keyboardDim: UIColor
            public let unsupportedText: UIColor
            public let unsupportedButtonBackground: UIColor
            public let unsupportedButtonText: UIColor
        }

        /// The day theme. Measured: the track white at 25 % (#7477c2 under, #9598d1 on it), the date white at 85 %
        /// (#5367cd under, #e4e7f7 on it), the name, ✕, field text and glyphs white.
        public static let day = Colors(
            background: UIColor(rgb: 0x000000),
            cardPlaceholder: UIColor(rgb: 0x1c1c1d),
            progressTrack: UIColor(white: 1.0, alpha: 0.25),
            progressFill: UIColor(rgb: 0xffffff),
            name: UIColor(rgb: 0xffffff),
            date: UIColor(white: 1.0, alpha: 0.85),
            close: UIColor(rgb: 0xffffff),
            outline: UIColor(white: 1.0, alpha: 0.45),
            glyph: UIColor(rgb: 0xffffff),
            fieldText: UIColor(rgb: 0xffffff),
            fieldPlaceholder: UIColor(rgb: 0xffffff),
            caption: UIColor(rgb: 0xffffff),
            keyboardDim: UIColor(white: 0.0, alpha: 0.5),
            unsupportedText: UIColor(white: 1.0, alpha: 0.85),
            unsupportedButtonBackground: UIColor(white: 1.0, alpha: 0.2),
            unsupportedButtonText: UIColor(rgb: 0xffffff)
        )

        /// The night theme (PresentationTheme.overallDarkAppearance): the viewer is black and white in both, as the
        /// reference's was and Telegram's is; only the card's empty colour is a shade darker.
        public static let night = Colors(
            background: UIColor(rgb: 0x000000),
            cardPlaceholder: UIColor(rgb: 0x121212),
            progressTrack: UIColor(white: 1.0, alpha: 0.25),
            progressFill: UIColor(rgb: 0xffffff),
            name: UIColor(rgb: 0xffffff),
            date: UIColor(white: 1.0, alpha: 0.85),
            close: UIColor(rgb: 0xffffff),
            outline: UIColor(white: 1.0, alpha: 0.45),
            glyph: UIColor(rgb: 0xffffff),
            fieldText: UIColor(rgb: 0xffffff),
            fieldPlaceholder: UIColor(rgb: 0xffffff),
            caption: UIColor(rgb: 0xffffff),
            keyboardDim: UIColor(white: 0.0, alpha: 0.5),
            unsupportedText: UIColor(white: 1.0, alpha: 0.85),
            unsupportedButtonBackground: UIColor(white: 1.0, alpha: 0.2),
            unsupportedButtonText: UIColor(rgb: 0xffffff)
        )
    }
}
