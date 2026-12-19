import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 «Беседа» screen (GroupSettings2k17Screen), the reference app's settings of a group
// chat of 2018, in their own file so that Tokens2k17.swift stays as it is.
extension Tokens2k17 {
    /// «Беседа»: More's blue bar («Беседа», back, «Править» / «Готово»), then on the grouped background the group's photo
    /// beside the «НАЗВАНИЕ БЕСЕДЫ» field, «УВЕДОМЛЕНИЯ» («Звук» with a switch, «Не беспокоить»), «Показать вложения»,
    /// «УЧАСТНИКИ» («Добавить участника» and a row per member) and a red «Покинуть беседу».
    ///
    /// Measured from the reference app rendered by the iOS Simulator on a 375 x 667 pt iPhone at exactly 2 px per point
    /// (i1, i2: the screen at its top and scrolled down; i4, i5: edit mode): edges to the pixel, text sizes from the
    /// words' ink widths against SF's (each within 0.3 pt of a whole size), baselines from the ink's last full row,
    /// colours from flat areas and from the darkest pixel of 16-17 pt text. The y values below are from the list's top
    /// (the bar's bottom edge, 64 pt in the screenshots) or from their block's or row's top, as each says. The bar, its
    /// back chevron and title, the grey background, the hairlines, the chevrons and the switch are More's and the
    /// settings' (Tokens2k17.More, Tokens2k17.Settings), within a few units of the screenshots' colours, so that the
    /// screen matches the 2к17 screens it is pushed from; the reference's hairline under the bar is left out as there.
    public enum GroupSettings {
        // MARK: The bar

        /// «Править» (Regular 17, ink 64.5 pt wide) and «Готово» in edit mode (Semibold 17, UIKit's done style; 53 pt),
        /// their right edge this far from the bar's right edge inside the right safe inset (the ink ends at 358 pt),
        /// on the title's baseline (Tokens2k17.More.titleBaseline).
        public static let editFont: UIFont = UIFont.systemFont(ofSize: 17.0)
        public static let doneFont: UIFont = UIFont.systemFont(ofSize: 17.0, weight: .semibold)
        public static let editRightInset: CGFloat = 16.0
        /// How far the button's tap target reaches beyond its text on the left and right.
        public static let editTapOutset: CGFloat = 8.0

        // MARK: The top: the photo and the name

        /// The group's photo: an 80 pt circle (x 12 to 92, y 76 to 156 in the screenshot), its left edge photoLeft from
        /// the left safe edge, its top photoTop below the list's top.
        public static let photoSize: CGFloat = 80.0
        public static let photoLeft: CGFloat = 12.0
        public static let photoTop: CGFloat = 12.0
        /// The name's block: from nameBlockLeft (inside the left safe inset) to the screen's right edge, nameBlockTop
        /// below the list's top, nameBlockHeight tall with its hairlines (y 104 to 154: 12 pt right of the photo, its
        /// bottom 2 pt above the photo's).
        public static let nameBlockLeft: CGFloat = 104.0
        public static let nameBlockTop: CGFloat = 40.0
        public static let nameBlockHeight: CGFloat = 50.0
        /// «НАЗВАНИЕ БЕСЕДЫ» over the block and the name in it start this far inside the block's left edge (the ink of
        /// «Н» at 113 pt, of «В» at 113.5).
        public static let nameTextInset: CGFloat = 8.0
        /// The header's baseline, from the list's top (8.5 pt above the block, where the sections' headers are 10).
        public static let nameHeaderBaseline: CGFloat = 31.5
        /// The name: Regular 17 (the title of the rows), its baseline from the block's top.
        public static let nameFont: UIFont = UIFont.systemFont(ofSize: 17.0)
        public static let nameBaseline: CGFloat = 31.5

        // MARK: Sections

        /// A section's header in capitals (Regular 13, UIKit's grey of the time: Tokens2k17.Settings.headerText), its
        /// left edge inside the left safe inset, its baseline headerBaselineAboveBlock above its block's top hairline.
        public static let headerFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        public static let headerLeft: CGFloat = 15.0
        public static let headerBaselineAboveBlock: CGFloat = 10.0
        /// The grey between two blocks: UIKit's grouped spacing of the time, a footer and a header of 17.5 pt each, the
        /// header 38 pt with a title (55.5 pt measured between «НАЗВАНИЕ БЕСЕДЫ»'s block and «УВЕДОМЛЕНИЯ»'s, and above
        /// «УЧАСТНИКИ»; 35 pt above «Показать вложения» and «Покинуть беседу»).
        public static let titledGap: CGFloat = 55.5
        public static let gap: CGFloat = 35.0
        /// The grey under the last block.
        public static let bottomGap: CGFloat = 35.0

        // MARK: Rows

        /// «Звук» and «Не беспокоить»: rows 49 pt apart (y 209.5, 258.5, 307.5), their titles Regular 17 at 15 pt, on the
        /// row's middle (the baselines 30.5 and 31 below the rows' tops), the hairline between them from 15 pt.
        public static let notificationRowHeight: CGFloat = 49.0
        public static let plainTitleLeft: CGFloat = 15.0
        public static let plainSeparatorLeft: CGFloat = 15.0
        public static let rowTitleFont: UIFont = UIFont.systemFont(ofSize: 17.0)
        /// «Не беспокоить»'s grey value when the group is muted for a while («до 15:30»; ours): the settings' value.
        public static let valueFont: UIFont = Settings.valueFont
        public static let valueRightInset: CGFloat = 15.0

        /// «Показать вложения»: More's 44 pt row with its glyph (the title menu's gallery, ink 20 x 20 pt centred on
        /// x 27 and on the row, #aaaeb3), its title at 54 pt and its chevron; the baseline 28 pt below the row's top.
        public static let rowHeight: CGFloat = 44.0
        public static let glyphCenterX: CGFloat = 27.0
        public static let glyphTitleLeft: CGFloat = 54.0
        public static let rowBaseline: CGFloat = 28.0

        /// «Покинуть беседу»: Regular 17 in its own 44 pt block, at plainTitleLeft (not centred), on rowBaseline.
        public static let leaveFont: UIFont = UIFont.systemFont(ofSize: 17.0)

        // MARK: Members

        /// «Добавить участника»: a 44 pt row, a plus 18 pt square of 2 pt strokes centred on addGlyphCenterX and on the
        /// row, the title Regular 16 (ink 153 pt wide) at memberTextLeft, its baseline 27.5 below the row's top, both
        /// in the link blue.
        public static let addGlyphSize: CGFloat = 18.0
        public static let addGlyphLineWidth: CGFloat = 2.0
        public static let addGlyphCenterX: CGFloat = 33.0
        public static let addTitleFont: UIFont = UIFont.systemFont(ofSize: 16.0)
        public static let addTitleBaseline: CGFloat = 27.5

        /// A member's row: 55 pt (the hairlines 55 pt apart), the avatar a 47 pt circle (x 9 to 56) centred on the row,
        /// the name Medium 16 («Максим Григорьев» 144 pt of ink) and under it the status Regular 13 («online», «заходил
        /// 15 дек в 14:28»), both from 65 pt; the hairline under the row from 65 pt too.
        public static let memberRowHeight: CGFloat = 55.0
        public static let avatarSize: CGFloat = 47.0
        public static let avatarLeft: CGFloat = 9.0
        /// The avatar's initials: SF Regular (their capitals 12.5 pt tall in «МГ»).
        public static let avatarFont: UIFont = UIFont.systemFont(ofSize: 18.0)
        public static let memberTextLeft: CGFloat = 65.0
        public static let memberTextRightInset: CGFloat = 12.0
        public static let memberNameFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .medium)
        public static let memberNameBaseline: CGFloat = 24.0
        public static let memberStatusFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        public static let memberStatusBaseline: CGFloat = 40.0
        /// The phone after a status with a time (ProfileIcon2k17.device, 8 x 12 pt): its left edge deviceSpacing after
        /// the status's width rounded up to a whole point (the ink 5.5 pt after «14:28»'s), its bottom deviceBelowBaseline
        /// under the status's baseline.
        public static let deviceSpacing: CGFloat = 5.0
        public static let deviceBelowBaseline: CGFloat = 1.0
        public static let memberSeparatorLeft: CGFloat = 65.0
        /// An admin's rank (ours; the reference marked only the creator): the status's font, on the name's baseline at
        /// the row's right, memberTextRightInset from it, rankSpacing after the name.
        public static let rankFont: UIFont = UIFont.systemFont(ofSize: 13.0)
        public static let rankSpacing: CGFloat = 8.0

        /// The creator's badge over the avatar's bottom right: a blue disc badgeSize across (#74aded; x 38 to 54.5) in a
        /// ring of the row's colour badgeRingWidth wide, its centre badgeCenterOffset right of and below the avatar's
        /// (46.25, 168.5 against 32.5, 155), and a white five-pointed star in it (ink about 10 x 9 pt).
        public static let badgeSize: CGFloat = 17.0
        public static let badgeRingWidth: CGFloat = 1.5
        public static let badgeCenterOffset: CGFloat = 13.5
        public static let badgeStarOuterRadius: CGFloat = 5.2
        public static let badgeStarInnerRadius: CGFloat = 2.1

        /// The row under the members while more of them load: a member row's height, a grey spinner on its middle.
        public static let loadingRowHeight: CGFloat = 55.0
        /// More members are asked for when the last loaded one is this close under the screen's bottom.
        public static let loadMoreDistance: CGFloat = 600.0

        // MARK: Edit mode

        /// A member the account may remove gets UIKit's red delete control of the time: a 22 pt disc (x 17 to 39)
        /// centred on removeCenterX and on the row, a white bar in it 10.5 x 1.5 pt; the row's avatar and text move
        /// editShift right (the avatar to 50, the name to 106 pt); the hairlines stay.
        public static let removeSize: CGFloat = 22.0
        public static let removeCenterX: CGFloat = 28.0
        public static let removeBarSize: CGSize = CGSize(width: 10.5, height: 1.5)
        /// The delete control's tap target, centred on it.
        public static let removeTapSize: CGFloat = 44.0
        public static let editShift: CGFloat = 41.0
        /// «Добавить участника» in edit mode: the plus moves addGlyphEditShift right (to 63 pt), the title
        /// addTitleEditShift (to 93 pt), as UIKit indented the cell.
        public static let addGlyphEditShift: CGFloat = 39.0
        public static let addTitleEditShift: CGFloat = 28.0
        /// How long the rows take to move into edit mode and back (UIKit's of the time).
        public static let editAnimationDuration: Double = 0.3

        public struct Colors {
            /// The member's name (#2e3033: the reference's, not black).
            public let memberName: UIColor
            /// The member's status, rank and the phone.
            public let memberStatus: UIColor
            /// «Добавить участника» and the plus; the name field's caret.
            public let link: UIColor
            /// «Покинуть беседу».
            public let leave: UIColor
            /// The delete control's disc; its bar is `removeBar`.
            public let remove: UIColor
            public let removeBar: UIColor
            /// The creator's badge and its star.
            public let badge: UIColor
            public let badgeStar: UIColor
            /// The glyph of «Показать вложения».
            public let glyph: UIColor
            /// The spinner while members load.
            public let spinner: UIColor
        }

        /// The Classic (day) theme: the screenshots' colours.
        public static let day = Colors(
            memberName: UIColor(rgb: 0x2e3033),
            memberStatus: UIColor(rgb: 0x909499),
            link: UIColor(rgb: 0x528bcc),
            leave: UIColor(rgb: 0xe64646),
            remove: UIColor(rgb: 0xff3b30),
            removeBar: UIColor(rgb: 0xffffff),
            badge: UIColor(rgb: 0x74aded),
            badgeStar: UIColor(rgb: 0xffffff),
            glyph: UIColor(rgb: 0xaaaeb3),
            spinner: UIColor(rgb: 0x909499)
        )

        /// The Night theme (PresentationTheme.overallDarkAppearance; the reference had none): More's night text and
        /// greys, the night link blue (More.night.link), iOS's night red, the badge in the night blue.
        public static let night = Colors(
            memberName: More.night.primaryText,
            memberStatus: More.night.secondaryText,
            link: More.night.link,
            leave: Settings.night.destructive,
            remove: UIColor(rgb: 0xff453a),
            removeBar: UIColor(rgb: 0xffffff),
            badge: More.night.link,
            badgeStar: UIColor(rgb: 0xffffff),
            glyph: More.night.icon,
            spinner: More.night.secondaryText
        )
    }
}
