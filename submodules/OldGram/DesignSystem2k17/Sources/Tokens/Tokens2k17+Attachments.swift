import Foundation
import UIKit
import Display

// OldGram: the tokens of a chat's «Вложения» in 2к17 (Screens/Attachments: ChatAttachments2k17Screen), the reference
// app's attachments screen of a dialog («Фотографии ⌄» and its kinds), in their own file as the other screens' are.
extension Tokens2k17 {
    /// The reference's «Вложения» of 2018 (the user's two screenshots of it, 1.635 px per pt: the bar loading «Фотографии»
    /// and its title menu open): More's blue bar with the back chevron and the current kind as the title with the Messages
    /// tab's chevron after it (Tokens2k17.Messages.Menu.titleChevron*), the title alone centred on the screen; the kinds in
    /// the title menu (Tokens2k17.TitleMenu); under the bar, while the first page is read, Photos' grey spinner centred
    /// 32 pt under it (the list's end, Tokens2k17.MediaLists.footerHeight). The photos and GIFs are Photos' grid
    /// (Tokens2k17.PhotoAlbums.Grid), the videos and the music the channel's lists' rows (Tokens2k17.MediaLists); the
    /// documents, links, voice messages and polls are ours: the reference dialog's row template (Tokens2k17.Dialog.Row:
    /// the 40 pt disc, Regular 15 over Regular 14) laid out as a list row; a poll's disc has the title menu's poll glyph
    /// (TitleMenu2k17Icon.poll, its Tokens2k17.TitleMenu.glyphSize square centred on the disc).
    public enum Attachments {
        /// A document's, a link's, a voice message's or a poll's row: the disc (or the link's picture, its corners rounded) at
        /// iconLeft, centred in the row; the title and the grey line under it from textLeft, their baselines titleBaseline
        /// and subtitleBaseline under the row's top (the template's 15.0 and 32.6 under the disc's top); the date at the
        /// right on the title's baseline, the title stopping dateSpacing before it; the hairline from textLeft to the
        /// row's right edge.
        public enum Row {
            public static let rowHeight: CGFloat = 60.0
            public static let iconLeft: CGFloat = 12.0
            public static let iconSize: CGFloat = Dialog.Row.iconSize
            public static let thumbnailCornerRadius: CGFloat = Dialog.Row.thumbnailCornerRadius
            public static let textLeft: CGFloat = 64.0
            public static let textRightInset: CGFloat = 12.0
            public static let titleFont: UIFont = Dialog.Row.titleFont
            public static let titleBaseline: CGFloat = 25.0
            public static let subtitleFont: UIFont = Dialog.Row.subtitleFont
            public static let subtitleBaseline: CGFloat = 42.6
            public static let dateFont: UIFont = UIFont.systemFont(ofSize: 13.0)
            public static let dateSpacing: CGFloat = 8.0
            public static let separatorLeft: CGFloat = textLeft
        }

        /// An empty kind: «Нет фотографий», grey, centred in the content under the bar (not measured: the reference's
        /// empty lists' placeholder size).
        public static let emptyFont: UIFont = UIFont.systemFont(ofSize: 16.0)
        public static let emptySideInset: CGFloat = 16.0

        public struct Colors {
            /// The rows' background, their pressed grey, the hairlines, the list's end: the channel lists'.
            public let lists: MediaLists.Colors
            /// The bar's hairline: the dialog's bar's own (the title menu's panel lies under it).
            public let barSeparator: UIColor
            /// A row's title, its grey line, its date.
            public let title: UIColor
            public let subtitle: UIColor
            public let date: UIColor
            /// A link's address.
            public let link: UIColor
            /// The template's disc and its glyph (a document's page, a link's arrow, a poll's bars).
            public let iconBackground: UIColor
            public let iconGlyph: UIColor
            /// A voice message's play and pause rings.
            public let audioAccent: UIColor
            /// Behind a link's picture not loaded yet.
            public let thumbnailPlaceholder: UIColor
            /// An empty kind's line.
            public let empty: UIColor
        }

        /// The Classic (day) theme: the dialog's template (its disc black 8.5 %, its glyph black 34 %, the voice ring
        /// #5181b8) on the channel lists' white rows, the title black, the grey line the template's black 35 % over white,
        /// the date and the empty line the reference's blue grey #909499, the address the lists' blue #528bcc.
        public static let day = Colors(
            lists: MediaLists.day,
            barSeparator: DialogBar.day.separator,
            title: UIColor(rgb: 0x000000),
            subtitle: UIColor(rgb: 0xa6a6a6),
            date: UIColor(rgb: 0x909499),
            link: MediaLists.day.accent,
            iconBackground: Dialog.day.iconBackground,
            iconGlyph: Dialog.day.iconGlyph,
            audioAccent: Dialog.day.audioAccent,
            thumbnailPlaceholder: Dialog.day.placeholder,
            empty: UIColor(rgb: 0x909499)
        )

        /// The Night theme (the reference had none): the channel lists' night rows, More's night texts and link blue, the
        /// dialog's night disc, glyph and voice blue.
        public static let night = Colors(
            lists: MediaLists.night,
            barSeparator: DialogBar.night.separator,
            title: More.night.primaryText,
            subtitle: More.night.secondaryText,
            date: More.night.secondaryText,
            link: More.night.link,
            iconBackground: Dialog.night.iconBackground,
            iconGlyph: Dialog.night.iconGlyph,
            audioAccent: Dialog.night.audioAccent,
            thumbnailPlaceholder: Dialog.night.placeholder,
            empty: More.night.secondaryText
        )
    }
}
