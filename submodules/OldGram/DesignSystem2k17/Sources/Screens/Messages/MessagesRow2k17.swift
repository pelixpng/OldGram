import Foundation
import TelegramCore

// OldGram: the rows of the 2к17 Messages tab (MessagesScreen2k17), the reference's dialogs of 2017: one row per chat,
// with every value the row shows already resolved (the title, the avatar or Telegram's icon in its place, the glyphs,
// the time, the preview line, the counter or the dot, the swipe actions and what a tap opens). The feeds make them
// (MessagesFeed2k17 for the dialogs, MessagesSearchFeed2k17 for the search, both by the rules of MessagesRowBuilder2k17);
// the cell (MessagesRow2k17Cell) only lays a row out, and the list (MessagesList2k17View) tells rows apart by their id.

/// A row's identity: what the list keeps in place when rows move, and what tells search results apart.
enum MessagesRowId2k17: Hashable {
    /// The archive row.
    case archive
    /// A chat, by its own id (a secret chat's id, not its user's).
    case peer(EnginePeer.Id)
    /// A message found by the search.
    case message(EngineMessage.Id)
}

/// What a tap on the row opens (MessagesScreen2k17).
enum MessagesRowTarget2k17: Equatable {
    /// The chat with `peer`, which is the chat's own peer (`EngineRenderedPeer.peer`: a secret chat, not its user).
    /// `activateInput` puts the keyboard up, as Telegram's list does after a join, a creation, a migration or a cleared
    /// history.
    case chat(peer: EnginePeer, activateInput: Bool)
    /// Telegram's archive: the tab shows its chats in place (MessagesScreen2k17's «Архив»).
    case archive
    /// The chat at a found message. `threadId` is the message's forum topic, if any.
    case message(peer: EnginePeer, messageId: EngineMessage.Id, threadId: Int64?)
    /// A community (the fork's collapsed group of chats), opened as its own screen.
    case community(EnginePeer.Id)
}

/// What the avatar shows: the peer's photo or its lettered placeholder, or one of Telegram's icons in its place.
enum MessagesAvatarIcon2k17: Equatable {
    case none
    case savedMessages
    case archive
    case deleted
}

/// The glyph before the title.
enum MessagesTitleGlyph2k17: Equatable {
    case none
    /// Basic groups and supergroups, forums included (MessagesIcon2k17.group).
    case group
    /// Secret chats (MessagesIcon2k17.secret).
    case secret
}

/// The second line, on one line, truncated at its end.
enum MessagesPreview2k17: Equatable {
    case none
    /// A message's text, in the preview grey.
    case text(String)
    /// A media or service description from TelegramStringFormatting ("Фотография", "Стикер"), in link blue.
    case media(String)
    /// A draft: MessagesScreen2k17Strings.draft in red, then this text in grey.
    case draft(String)
    /// Someone typing ("печатает", "Иван печатает", "3 человека печатают"), in grey, followed by three animated dots.
    case typing(String)
}

/// What sits right of the second line.
enum MessagesBadge2k17: Equatable {
    case none
    /// The unread counter with its text ("1" for a chat only marked unread). It is grey when the chat is muted.
    case counter(String, isMuted: Bool)
    /// The account's own last message is not yet read by the other side: the blue dot.
    case outgoingUnread
    /// The last message failed to send: a red counter with "!".
    case failed
}

/// The trailing "Удалить" action, by the button its confirmation sheet shows.
enum MessagesDeleteKind2k17: Equatable {
    /// «Удалить диалог»: private chats, bots, secret chats, a channel's direct messages.
    case deleteChat
    /// «Покинуть группу»: basic groups, supergroups and forums.
    case leaveGroup
}

/// The row's swipe actions, also offered by its long press sheet. Each nil field means that action is not offered.
struct MessagesRowActions2k17: Equatable {
    /// Trailing, red.
    let delete: MessagesDeleteKind2k17?
    /// Trailing, grey: «Вкл. звук» when true (the chat is muted now), «Выкл. звук» when false.
    let isMuted: Bool?
    /// Leading, blue: «Прочитано» when true (the chat is unread now), «Не прочитано» when false.
    let isUnread: Bool?
    /// Leading, green: «Открепить» when true (the chat is pinned in the list shown now), «Закрепить» when false.
    let isPinned: Bool?
    /// Trailing, slate: «Из архива» when true (the chat is in Telegram's archive), «Архив» when false.
    let isArchived: Bool?

    /// No actions: the archive row, every search result.
    static let none = MessagesRowActions2k17(delete: nil, isMuted: nil, isUnread: nil, isPinned: nil, isArchived: nil)

    /// Whether any action is offered (the row's long press opens its sheet).
    var isEmpty: Bool {
        return self.delete == nil && self.isMuted == nil && self.isUnread == nil && self.isPinned == nil && self.isArchived == nil
    }
}

/// What a swipe action, a row's long press sheet or a tap asks of the screen (MessagesScreen2k17).
enum MessagesRowAction2k17 {
    /// A tap: what the row opens.
    case open
    /// A long press: the row's sheet with its actions.
    case menu
    case delete
    case toggleMuted
    case toggleRead
    case togglePinned
    case toggleArchived
}

/// One row of the Messages tab, every display value resolved: the cell only lays it out.
struct MessagesRow2k17: Equatable {
    let id: MessagesRowId2k17
    /// The avatar's peer: the chat's main peer (a secret chat's user, the account for Saved Messages). Nil for the archive.
    let avatarPeer: EnginePeer?
    let avatarIcon: MessagesAvatarIcon2k17
    let title: String
    let titleGlyph: MessagesTitleGlyph2k17
    /// Shows the mute glyph after the title.
    let isMuted: Bool
    /// Shows the pin glyph before the time: the chat is pinned in the list shown.
    let isPinned: Bool
    /// Shows the green online dot on the avatar.
    let isOnline: Bool
    /// The last message's time or date, already formatted (MessagesDateFormatter2k17). Nil for none.
    let time: String?
    /// The small avatar before the preview: the account's own (its last message), or a group message's author. Nil for none.
    let smallAvatarPeer: EnginePeer?
    let preview: MessagesPreview2k17
    let badge: MessagesBadge2k17
    let actions: MessagesRowActions2k17
    let target: MessagesRowTarget2k17
    /// What VoiceOver says after the title (the cell's accessibilityValue): online, muted, the preview, the time, the badge.
    let accessibilityValue: String
}

/// A section of a list: the dialogs (one section, no header) or one of the search's three.
struct MessagesListSection2k17: Equatable {
    /// The header's title, given as written («Диалоги»); the header shows it in capitals. Nil: no header.
    let title: String?
    let rows: [MessagesRow2k17]
}
