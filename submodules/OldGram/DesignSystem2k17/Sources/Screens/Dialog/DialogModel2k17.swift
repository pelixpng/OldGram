import Foundation
import UIKit
import TelegramCore

// OldGram: the model of the 2к17 dialog (Screens/Dialog), the reference app's screen of a one-to-one chat or a group chat, shared by its
// data (DialogHistory2k17), its list (DialogList2k17View, DialogBubbles2k17Views) and its screen (DialogScreen2k17); a
// bot's keyboards (DialogBots2k17Views) are drawn from Telegram's markup.

/// One message of the dialog as the list draws it (or one album: messages with the same grouping key in a row).
struct Dialog2k17Message: Equatable {
    /// The row's identity: a message being sent keeps it when it gets its cloud id (`EngineMessage.stableId`); an
    /// album's is its first message's.
    let stableId: UInt32
    /// The message, or an album's first message.
    let message: EngineMessage
    /// Every message of an album, oldest first (one bubble); just `[message]` otherwise.
    let album: [EngineMessage]
    let isOutgoing: Bool
    /// Not sent yet (the clock).
    let isSending: Bool
    /// Could not be sent (the red mark; a tap offers to send it again).
    let isFailed: Bool
    /// Outgoing, sent and not read by the other side yet: the reference's unread band behind its row.
    let isUnreadByPeer: Bool
    /// Incoming and not read by the account yet.
    let isUnreadIncoming: Bool
    /// Where the row sits in a bubble it shares with its neighbours: messages forwarded together (and the comment sent
    /// with them) are one bubble, as the reference drew several forwarded messages in one message.
    var bubblePart: Dialog2k17BubblePart = .whole
    /// A forwarded row under another row of its bubble: how it joins the row above.
    var forwardJoin: Dialog2k17ForwardJoin = .none
    /// A group's incoming message: its author's round avatar beside the bubble (the reference's rule, in the groups
    /// brief). False in a one-to-one dialog.
    var showsAuthorAvatar: Bool = false

    var id: EngineMessage.Id {
        return self.message.id
    }

    var timestamp: Int32 {
        return self.message.timestamp
    }
}

/// A row's part of a bubble shared by several rows: the whole bubble (alone), its top (the rounded top), its middle (the
/// sides only) or its bottom (the rounded bottom with the tail, and the time beside it).
enum Dialog2k17BubblePart: Equatable {
    case whole
    case top
    case middle
    case bottom
}

/// How a forwarded row joins the row above it in a shared bubble.
enum Dialog2k17ForwardJoin: Equatable {
    /// Not joined: alone, the top row, or right under the comment sent with the forward (its bar starts at the top).
    case none
    /// Under another forwarded message: its own bar and header, a gap below the bar above.
    case separate
    /// Under a forwarded message by the same author, sent close to it: no header, its bar goes on from the one above.
    case sameAuthor
}

/// A row of the dialog's list.
enum Dialog2k17Item: Equatable {
    /// The day's title («сегодня, 18 декабря»), before the first message of every local day; `dayStart` is that day's
    /// local midnight as a Unix time.
    case date(dayStart: Int32)
    /// A service message (`TelegramMediaAction`: a call, a pinned message, a screenshot…): grey centred text, no bubble.
    case service(Dialog2k17Message)
    case message(Dialog2k17Message)

    /// The row's identity, for diffing and keeping the scroll position.
    var key: Dialog2k17ItemKey {
        switch self {
        case let .date(dayStart):
            return .date(dayStart)
        case let .service(message), let .message(message):
            return .message(message.stableId)
        }
    }
}

enum Dialog2k17ItemKey: Hashable {
    case date(Int32)
    case message(UInt32)
}

/// What the list shows.
struct Dialog2k17State: Equatable {
    enum Phase: Equatable {
        /// Nothing to show yet: the first window is loading.
        case loading
        case loaded
    }

    var phase: Phase = .loading
    /// Oldest first, with the date rows in place.
    var items: [Dialog2k17Item] = []
    /// Older messages exist above the first row.
    var canLoadOlder: Bool = false
    var isLoadingOlder: Bool = false
    /// The window does not reach the newest message (opened at the first unread, or moved back): newer ones exist
    /// below the last row.
    var canLoadNewer: Bool = false
    /// Where the list starts, set on the first loaded state only: the first unread incoming message (scrolled to the
    /// top of the visible area), or nil for the bottom.
    var initialScrollTarget: UInt32?
    /// Grows by one each time the account sends a message here: the list then scrolls to the bottom.
    var sentCount: Int = 0
    /// The message the dialog was last asked to show (DialogHistory2k17.showMessage), once its row is in `items`: the
    /// list puts that row in the middle of the screen and tints it for a moment, once per jump (a new `serial`), in
    /// place of `initialScrollTarget` on the first loaded state. Nil until the first jump.
    var focus: Dialog2k17Focus?
}

/// A message the dialog went to: its row, and which jump it was.
struct Dialog2k17Focus: Equatable {
    /// The row's identity (`Dialog2k17Message.stableId`; an album's or a shared bubble's row that has the message).
    let stableId: UInt32
    /// Grows by one with every jump, so that the list goes to the row again when asked for the same message again.
    let serial: Int
}

/// What the top bar shows.
struct Dialog2k17Header: Equatable {
    var peer: EnginePeer?
    var presence: EnginePeer.Presence?
    /// The other side is typing (or recording, choosing a sticker…): «печатает…» replaces the status. In a group:
    /// someone is (`typingPeers` says who).
    var isTyping: Bool = false
    var isMuted: Bool = false
    /// A group: how many members it has («8 участников»); nil for a person, or while not known yet.
    var memberCount: Int?
    /// A group: who is typing now, for «Имя печатает…»; empty otherwise.
    var typingPeers: [EnginePeer] = []
    /// Whether the account can write here; if not, the input bar gives way to a line saying why.
    var composer: Dialog2k17Composer = .allowed
    /// A group in slow mode holding the account back now: the input's send button counts down instead.
    var slowMode: Dialog2k17SlowMode?
    /// A forum's topic: its title (the bar shows it, the forum's name under it); nil otherwise.
    var threadTitle: String?
    /// The peer the bar shows when it is not the chat itself: a channel's direct messages (its monoforum) show the
    /// channel's name and avatar. Nil otherwise (the bar shows `peer`).
    var displayPeer: EnginePeer?
}

/// A bot's reply keyboard (Telegram's keyboard markup of the chat's newest message that has one, not an inline one):
/// the dialog shows its buttons in the system keyboard's place.
struct Dialog2k17ReplyKeyboard: Equatable {
    /// The message that carries the keyboard (a callback or a button's request is about it).
    let message: EngineMessage
    let rows: [ReplyMarkupRow]
    let flags: ReplyMarkupMessageFlags
    /// The input field's placeholder while the keyboard is the chat's, if the bot gave one.
    let placeholder: String?

    static func ==(lhs: Dialog2k17ReplyKeyboard, rhs: Dialog2k17ReplyKeyboard) -> Bool {
        return lhs.message.id == rhs.message.id && lhs.message.stableVersion == rhs.message.stableVersion && lhs.rows == rhs.rows && lhs.flags == rhs.flags && lhs.placeholder == rhs.placeholder
    }

    /// The keyboard of `message` (the history's newest message with a keyboard markup), or nil when its markup is an
    /// inline one, hides the keyboard (no rows) or there is none.
    init?(message: EngineMessage) {
        for attribute in message.attributes {
            guard let markup = attribute as? ReplyMarkupMessageAttribute else {
                continue
            }
            if markup.flags.contains(.inline) || markup.rows.isEmpty {
                return nil
            }
            self.message = message
            self.rows = markup.rows
            self.flags = markup.flags
            if let placeholder = markup.placeholder, !placeholder.isEmpty {
                self.placeholder = placeholder
            } else {
                self.placeholder = nil
            }
            return
        }
        return nil
    }
}

/// Slow mode holding the account back.
enum Dialog2k17SlowMode: Equatable {
    /// The next message may go at this Unix time.
    case until(Int32)
    /// The account's last message is still being sent.
    case pendingMessage
}

/// Whether the account can write in the chat.
enum Dialog2k17Composer: Equatable {
    case allowed
    /// The account left the group.
    case left
    /// The account was removed from the group.
    case removed
    /// The group does not let the account write (no right to send, read-only for members, deactivated).
    case restricted
    /// The account is not in this public group or channel and may join it: «Вступить в беседу» / «Подписаться».
    case join
    /// A channel the account follows without the right to post: the bar turns its notifications on and off.
    case subscriber
}

/// What a tap or a long press on a row asks of the screen.
enum Dialog2k17MessageAction {
    /// A long press on a bubble: the actions sheet (reply, forward, copy, delete…).
    case menu(Dialog2k17Message, sourceView: UIView)
    /// A tap on a photo, video, GIF, voice message, document, location or link preview: `media` is the message of the
    /// album that was tapped (`message.message` otherwise).
    case openMedia(Dialog2k17Message, media: EngineMessage)
    case openUrl(String)
    /// A tap on a mention, a forwarded message's author or a reply's author.
    case openPeer(EnginePeer.Id)
    /// A hashtag or a cashtag.
    case openHashtag(String)
    /// A tap on a failed message's red mark.
    case resend(Dialog2k17Message)
    /// A tap on content the dialog does not draw (a poll, a game, an invoice…): Telegram's chat at that message.
    case openInTelegram(Dialog2k17Message)
    /// A channel post's comments row: the 2к17 «Запись» screen (PostScreen2k17) with its comments.
    case openComments(Dialog2k17Message)
    /// A button of a bot's inline keyboard under a bubble: `message` is the album's message that carries the keyboard.
    case inlineButton(Dialog2k17Message, message: EngineMessage, button: ReplyMarkupButton)
}
