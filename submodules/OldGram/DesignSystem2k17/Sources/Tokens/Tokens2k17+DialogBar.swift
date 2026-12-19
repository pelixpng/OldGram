import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 dialog's screen around its list (DialogScreen2k17): the top bar (a person's, a group's,
// a channel's, a forum topic's), the reply panel over the input bar, the microphone and slow mode's countdown in the
// input bar's send slot. The list's and the
// bubbles' are Tokens2k17.Dialog; the input bar is the «Запись» screen's (Tokens2k17.PostComments.InputBar), the title's
// menu the News one's (Tokens2k17.News.Menu).
extension Tokens2k17 {
    /// The dialog's bar, measured on the reference's dialog (375 x 667 pt screenshots at 2 px per point): More's blue
    /// bar (Tokens2k17.More.barHeight, its colours) with its back chevron (Tokens2k17.More.back*), the person's name with a
    /// small down chevron and the status under it, both centred on the screen (titleCenterOffset), the
    /// person's round avatar at the right, and a hairline (a screen pixel) along its bottom edge.
    public enum DialogBar {
        /// The name: Medium 16, its baseline titleBaseline under the bar's top (the status bar's bottom).
        public static let titleFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        public static let titleBaseline: CGFloat = 20.6
        /// The chevron after the name: a "⌄" titleChevronSize big drawn with titleChevronLineWidth strokes,
        /// titleChevronSpacing after the name's advance, its top titleChevronTop under the bar's top; turned over while
        /// the menu is open.
        public static let titleChevronSize: CGSize = CGSize(width: 9.0, height: 4.5)
        public static let titleChevronLineWidth: CGFloat = 1.5
        public static let titleChevronSpacing: CGFloat = 4.0
        public static let titleChevronTop: CGFloat = 12.5
        /// The status: Regular 13, its baseline statusBaseline under the bar's top.
        public static let statusFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        public static let statusBaseline: CGFloat = 35.6
        /// The phone after the status (ProfileIcon2k17.device, 8 x 12 pt): deviceSpacing after the status's advance, its
        /// top deviceTop under the bar's top.
        public static let deviceSpacing: CGFloat = 4.0
        public static let deviceTop: CGFloat = 26.0
        /// The name's line and the status's line are each centred on the screen (the user's choice; the reference
        /// centred them on x 238 of its 375 pt screen, 50.5 pt right of the middle), titleCenterOffset from the middle.
        /// A long name is cut short as far from the middle on both sides, clear of the back button's square
        /// (titleSideSpacing) and of the avatar (groupTitleAvatarSpacing), so that it stays centred.
        public static let titleCenterOffset: CGFloat = 0.0
        public static let titleSideSpacing: CGFloat = 4.0
        /// The avatar: an avatarSize circle avatarRightInset from the right safe edge, centred on the bar
        /// (avatarCenterY under its top); its initials in avatarFontSize. Its tap target is avatarTapSize square around
        /// it.
        public static let avatarSize: CGFloat = 32.0
        public static let avatarRightInset: CGFloat = 5.0
        public static let avatarCenterY: CGFloat = 22.0
        public static let avatarFontSize: CGFloat = 14.0
        public static let avatarTapSize: CGFloat = 44.0

        /// A group's bar (the reference's «беседа», measured the same way): the title's line (the title, a muted group's
        /// speaker, the chevron) stays centred as a person's name and ends groupTitleAvatarSpacing short of the avatar,
        /// the title cut short with «…» (the block ran from x 161 to 316, 22 left of the avatar: about 142 pt of title).
        public static let groupTitleAvatarSpacing: CGFloat = 22.0
        /// A muted group's struck-through speaker after the title (MessagesIcon2k17.mute, in the phone's colour; the
        /// reference's ink 11 x 11.5 at the title's advance + 5, from 10 under the bar's top): its box mutedGlyphSpacing
        /// after the title's advance, its top mutedGlyphTop under the bar's top. The chevron follows
        /// mutedGlyphChevronSpacing after the box (3 pt after the ink).
        public static let mutedGlyphSpacing: CGFloat = 4.5
        public static let mutedGlyphTop: CGFloat = 10.0
        public static let mutedGlyphChevronSpacing: CGFloat = 2.0

        /// The panel over the input bar's field while a message is answered (not the reference's, which had no replies:
        /// drawn in the input bar's colours): a line in the bar's blue at the left, the author's name over one line of
        /// the message, the cancel cross at the right.
        public enum ReplyPanel {
            public static let height: CGFloat = 44.0
            /// The line: lineWidth wide, lineLeft from the left edge, from lineTop to lineBottom under the panel's top.
            public static let lineLeft: CGFloat = 12.0
            public static let lineWidth: CGFloat = 2.0
            public static let lineTop: CGFloat = 7.0
            public static let lineBottom: CGFloat = 37.0
            /// The name (Medium 14, blue) and the line of the message (Regular 14), from textLeft, their baselines
            /// nameBaseline and textBaseline under the panel's top, up to the cancel's button.
            public static let textLeft: CGFloat = 22.0
            public static let nameFont: UIFont = UIFont.systemFont(ofSize: 14.0, weight: .medium)
            public static let nameBaseline: CGFloat = 19.0
            public static let textFont: UIFont = UIFont.systemFont(ofSize: 14.0)
            public static let textBaseline: CGFloat = 36.0
            /// The cancel (PostCommentsIcon2k17.cancel) centred in a cancelTapSize square at the right edge.
            public static let cancelTapSize: CGFloat = 44.0
        }

        /// The microphone in the input bar's send slot while the field is empty (Tokens2k17.PostComments.InputBar
        /// .sendSize square), the reference's: an outlined capsule on a U-shaped holder and a stem, its ink 18 x 24.5
        /// centred on the slot's middle, from 12 to 36.5 under its top. Drawn with lineWidth strokes: the capsule's
        /// centre line capsuleRect (its ends round), the holder an arc of holderRadius about holderCenter from
        /// holderStartAngle past the bottom to π − holderStartAngle, the stem from the holder's bottom down to stemBottom.
        public enum Microphone {
            public static let lineWidth: CGFloat = 1.8
            public static let capsuleRect: CGRect = CGRect(x: 19.9, y: 12.9, width: 8.2, height: 14.2)
            public static let holderCenter: CGPoint = CGPoint(x: 24.0, y: 23.4)
            public static let holderRadius: CGFloat = 8.1
            public static let holderStartAngle: CGFloat = 0.12
            public static let stemBottom: CGFloat = 35.6
        }

        /// Slow mode's countdown in the input bar's send slot (Tokens2k17.PostComments.InputBar.sendSize square; not the
        /// reference's, which had no slow mode): the field's font (InputBar.textFont) in the bar's grey
        /// (PostComments colours' barSecondaryText), centred, countdownSideInset clear of the slot's sides, shrunk down to
        /// countdownMinimumScaleFactor when it does not fit («1:00:00»).
        public enum SlowMode {
            public static let countdownSideInset: CGFloat = 2.0
            public static let countdownMinimumScaleFactor: CGFloat = 0.7
        }

        public struct Colors {
            /// The status under the name; the phone after it (and a muted group's speaker after its title).
            public let status: UIColor
            public let device: UIColor
            /// The hairline along the bar's bottom edge.
            public let separator: UIColor

            public init(status: UIColor, device: UIColor, separator: UIColor) {
                self.status = status
                self.device = device
                self.separator = separator
            }
        }

        /// The Classic (day) theme: the reference's white at 70 % for the status (#cbd9ea on the bar), at 40 % for the
        /// phone (#97b3d4), its #a6aaaf hairline (over the list's background). The bar itself is More's
        /// (Tokens2k17.More.day).
        public static let day = Colors(
            status: UIColor(white: 1.0, alpha: 0.7),
            device: UIColor(white: 1.0, alpha: 0.4),
            separator: UIColor(rgb: 0xa6aaaf)
        )

        /// The Night theme (the reference had none): the same whites over More's night bar, a little dimmer, and More's
        /// night hairline.
        public static let night = Colors(
            status: UIColor(white: 1.0, alpha: 0.6),
            device: UIColor(white: 1.0, alpha: 0.35),
            separator: More.night.separator
        )
    }
}
