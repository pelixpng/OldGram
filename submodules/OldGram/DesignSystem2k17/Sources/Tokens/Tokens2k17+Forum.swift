import Foundation
import UIKit
import Display

// OldGram: the tokens of the 2к17 list of a forum's topics (ForumTopics2k17Screen), in their own file so that
// Tokens2k17.swift stays as it is. The reference app of 2018 had no forums: the list is the Messages tab's (its rows,
// Tokens2k17.Messages) under the dialog's bar (Tokens2k17.DialogBar), with a topic's icon in the avatar's place; only what
// those do not have is here.
extension Tokens2k17 {
    /// The list of a forum's topics: the dialog's blue bar (the forum's title ⌄ over «N участников», its avatar at the
    /// right), the topics in the Messages tab's 71 pt rows, and, while the account is not in the forum, a bar at the
    /// bottom with a centred blue «Вступить в беседу», the input bar's height and colours.
    public enum Forum {
        /// A topic's icon, centred in the avatar's square of a Messages row (Tokens2k17.Messages.avatarSize at
        /// avatarLeft, avatarTop): Telegram's coloured speech bubble with the title's first letter, the topic's custom
        /// emoji, or the General topic's «#». Smaller than the avatar, as Telegram's topic icons are smaller than its
        /// avatars, so that the column still reads as the Messages tab's.
        public static let iconSize: CGFloat = 40.0
        /// The General topic's «#» (Telegram's glyph) in its own square, centred in the avatar's.
        public static let generalIconSize: CGFloat = 34.0
        /// The bubble's letter, as Telegram draws it at 32 pt (15 pt rounded bold), scaled to iconSize.
        public static let letterFontSize: CGFloat = 15.0 * 40.0 / 32.0

        /// The bar at the bottom while the account is not in the forum: the input bar's row height
        /// (Tokens2k17.PostComments.InputBar.rowHeight) and colours, its button's title centred in it, a hairline along
        /// its top edge.
        public static let joinBarHeight: CGFloat = PostComments.InputBar.rowHeight
        public static let joinFont: UIFont = UIFont.systemFont(ofSize: 16.0, weight: .medium)

        /// While the topics are still unknown (the first page has not come), a spinner in the list's middle; a forum
        /// without topics shows a grey text there, in the Messages tab's empty font.
        public static let emptyFont: UIFont = Messages.emptyFont
        public static let emptyTextInset: CGFloat = Messages.emptyTextInset

        public struct Colors {
            /// The General topic's «#».
            public let generalIcon: UIColor
            /// A closed topic's padlock before its title (MessagesIcon2k17.secret).
            public let closedGlyph: UIColor

            public init(generalIcon: UIColor, closedGlyph: UIColor) {
                self.generalIcon = generalIcon
                self.closedGlyph = closedGlyph
            }
        }

        /// The Classic (day) theme: the «#» in the Messages tab's muted counter grey, the padlock in its time grey.
        public static let day = Colors(
            generalIcon: Messages.day.mutedCounter,
            closedGlyph: Messages.day.time
        )

        /// The Night theme: the same roles in the Messages tab's night colours.
        public static let night = Colors(
            generalIcon: Messages.night.mutedCounter,
            closedGlyph: Messages.night.time
        )
    }
}
