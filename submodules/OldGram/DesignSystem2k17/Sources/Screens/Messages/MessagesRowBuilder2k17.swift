import Foundation
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting
import LocalizedPeerData

// OldGram: how a chat of Telegram's list becomes a row of the 2к17 Messages tab (MessagesRow2k17), shared by the dialogs
// (MessagesFeed2k17) and the search (MessagesSearchFeed2k17), so that a chat reads the same in both. The rules follow
// Telegram's own chat list row (ChatListItem, ChatListItemStrings) where the reference's screen has the same thing, and
// the reference's where it differs:
// - the title is Telegram's (Saved Messages by name, a deleted account as Telegram names it), with the reference's
//   group glyph before a group's title and a padlock before a secret chat's;
// - the preview is the last message's text in grey, or Telegram's description of its media or of a service message
//   («Фотография», «Стикер») in link blue, or a draft after a red «Черновик: », or who is typing, never the author's name:
//   the reference shows a small avatar before the preview instead, the account's own for its messages and the author's
//   in groups;
// - the badge is the reference's counter of unread messages (grey when the chat is muted; "1" for a chat only marked
//   unread), a red "!" for a message that failed, or the reference's blue dot while the other side has not read the
//   account's last message.
// What depends on neither the clock nor who is typing is worked out once per list, off the main thread
// (MessagesDialog2k17); the row itself, with the time, the online dot and the typing line, on the main thread.

/// What kind of chat a row is, which picks its title, its glyph, its small avatar and its actions.
struct MessagesPeerKind2k17 {
    /// The account's own chat, Saved Messages.
    let isSaved: Bool
    let isSecret: Bool
    /// A basic group or a supergroup (a forum too), not a channel's direct messages.
    let isGroup: Bool
    let isForum: Bool
    /// The fork's community: a collapsed group of chats with its own screen.
    let isCommunity: Bool

    /// The kind of the chat whose own peer is `chatPeer` (a secret chat, not its user).
    init(chatPeer: EnginePeer, accountPeerId: EnginePeer.Id) {
        self.isSaved = chatPeer.id == accountPeerId
        var isSecret = false
        var isGroup = false
        var isForum = false
        var isCommunity = false
        switch chatPeer {
        case .user:
            break
        case .secretChat:
            isSecret = true
        case .legacyGroup:
            isGroup = true
        case let .channel(channel):
            if case .group = channel.info, !channel.flags.contains(.isMonoforum) {
                isGroup = true
            }
            isForum = channel.flags.contains(.isForum)
        case .community:
            isCommunity = true
        }
        self.isSecret = isSecret
        self.isGroup = isGroup
        self.isForum = isForum
        self.isCommunity = isCommunity
    }
}

/// The row's title: "Saved Messages" in the app's language for the account's own chat, else Telegram's title of the
/// chat's main peer (a deleted account's "Deleted Account"); a user known only by a phone number by that number.
func messagesRow2k17Title(mainPeer: EnginePeer, kind: MessagesPeerKind2k17, presentationData: PresentationData) -> String {
    if kind.isSaved {
        return presentationData.strings.DialogList_SavedMessages
    }
    let title = mainPeer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
    if title.isEmpty, case let .user(user) = mainPeer, let phone = user.phone, !phone.isEmpty {
        return "+" + phone
    }
    return title
}

/// The avatar's icon in place of the photo: Telegram's Saved Messages bookmark, its deleted account's ghost, or none.
func messagesRow2k17AvatarIcon(mainPeer: EnginePeer, kind: MessagesPeerKind2k17) -> MessagesAvatarIcon2k17 {
    if kind.isSaved {
        return .savedMessages
    }
    if mainPeer.isDeleted {
        return .deleted
    }
    return .none
}

/// The glyph before the title: the reference's group glyph, or the padlock of a secret chat.
func messagesRow2k17TitleGlyph(kind: MessagesPeerKind2k17) -> MessagesTitleGlyph2k17 {
    if kind.isGroup {
        return .group
    }
    if kind.isSecret {
        return .secret
    }
    return .none
}

/// Whether `message` is a service message (a join, a title change, a call…), which has no author to show.
func messagesRow2k17IsService(_ message: EngineMessage) -> Bool {
    return message.engineMedia.contains(where: { media in
        if case .action = media {
            return true
        } else {
            return false
        }
    })
}

/// Whether `message` is the service message of a cleared history, which Telegram's list does not show as a preview.
private func messagesRow2k17IsHistoryCleared(_ message: EngineMessage) -> Bool {
    return message.engineMedia.contains(where: { media in
        if case let .action(action) = media, case .historyCleared = action.action {
            return true
        } else {
            return false
        }
    })
}

/// Whether opening the chat puts the keyboard up, as Telegram's list does when its last message is a join, the group's
/// creation, its migration to a supergroup or a cleared history (ChatListNode).
private func messagesRow2k17ActivatesInput(_ message: EngineMessage?) -> Bool {
    guard let message else {
        return false
    }
    return message.engineMedia.contains(where: { media in
        guard case let .action(action) = media else {
            return false
        }
        switch action.action {
        case .peerJoined, .groupCreated, .channelMigratedFromGroup, .historyCleared:
            return true
        default:
            return false
        }
    })
}

/// The preview of one message: its text in grey (a rich-text message's preview too), or Telegram's description of its
/// media, a poll or a service message in link blue, as Telegram's list words them (`forChatList`); none for an empty one.
func messagesRow2k17MessagePreview(message: EngineMessage, presentationData: PresentationData, contentSettings: ContentSettings, accountPeerId: EnginePeer.Id) -> MessagesPreview2k17 {
    if messagesRow2k17IsService(message) {
        guard let text = plainServiceMessageString(strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, message: message, accountPeerId: accountPeerId, forChatList: true, forForumOverview: false)?.text else {
            return .none
        }
        let folded = foldLineBreaks(text)
        return folded.isEmpty ? .none : .media(folded)
    }
    let (description, _, isText) = descriptionStringForMessage(contentSettings: contentSettings, message: message, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: accountPeerId)
    let text = foldLineBreaks(description.string)
    if text.isEmpty {
        return .none
    }
    if isText || message.richText != nil {
        return .text(text)
    }
    return .media(text)
}

/// What an album's message holds, as Telegram's list sorts albums (ChatListItemStrings): the first photo or file.
private enum MessagesAlbumKind2k17 {
    case photos
    case videos
    case music
    case files
    case other
}

private func messagesAlbumKind2k17(_ message: EngineMessage) -> MessagesAlbumKind2k17 {
    for media in message.engineMedia {
        switch media {
        case .image:
            return .photos
        case let .file(file):
            if file.isMusic {
                return .music
            }
            if file.isVideo && !file.isInstantVideo {
                return .videos
            }
            return .files
        default:
            break
        }
    }
    return .other
}

/// The preview of an album (`messages`, its messages, two or more): its caption in grey, else "3 Photos" and the like
/// in link blue when every message holds the same kind of media, else the last message's preview.
private func messagesRow2k17AlbumPreview(messages: [EngineMessage], presentationData: PresentationData, contentSettings: ContentSettings, accountPeerId: EnginePeer.Id) -> MessagesPreview2k17 {
    if let caption = messages.first(where: { !$0.text.isEmpty })?.text {
        let folded = foldLineBreaks(caption)
        if !folded.isEmpty {
            return .text(folded)
        }
    }
    let kinds = messages.map(messagesAlbumKind2k17)
    if let first = kinds.first, kinds.allSatisfy({ $0 == first }) {
        let count = Int32(clamping: messages.count)
        switch first {
        case .photos:
            return .media(presentationData.strings.ChatList_MessagePhotos(count))
        case .videos:
            return .media(presentationData.strings.ChatList_MessageVideos(count))
        case .music:
            return .media(presentationData.strings.ChatList_MessageMusic(count))
        case .files:
            return .media(presentationData.strings.ChatList_MessageFiles(count))
        case .other:
            break
        }
    }
    guard let last = messages.last else {
        return .none
    }
    return messagesRow2k17MessagePreview(message: last, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: accountPeerId)
}

/// The small avatar before the preview of `message`: the account's own for its messages, the author's for a group's
/// messages; none for a service message, an incoming message of a private chat, or in Saved Messages.
func messagesRow2k17SmallAvatarPeer(message: EngineMessage, kind: MessagesPeerKind2k17, accountPeerId: EnginePeer.Id) -> EnginePeer? {
    if kind.isSaved || messagesRow2k17IsService(message) {
        return nil
    }
    if let author = message.author, author.id == accountPeerId {
        return author
    }
    if kind.isGroup {
        return message.author
    }
    return nil
}

/// The typing line of a chat whose own peer is `chatPeer`, with `typingPeers` (one or more) typing: «печатает» in a
/// private or secret chat; in a group the one person's first name before it, or how many people are typing.
func messagesRow2k17TypingText(chatPeer: EnginePeer, typingPeers: [EnginePeer], strings2k17: MessagesScreen2k17Strings) -> String {
    switch chatPeer {
    case .user, .secretChat:
        return strings2k17.typing
    case .legacyGroup, .channel, .community:
        if typingPeers.count >= 2 {
            return strings2k17.peopleTyping(typingPeers.count)
        }
        let name = typingPeers.first?.compactDisplayTitle ?? ""
        // A person known only by a phone number has no first name: the line says only that someone types.
        return name.isEmpty ? strings2k17.typing : strings2k17.userTyping(name)
    }
}

/// What VoiceOver says of a badge after the rest of the row: the number of unread messages in the app's language, a
/// message not sent, or the account's message not read yet.
private func messagesRow2k17BadgeAccessibilityText(badge: MessagesBadge2k17, unreadCount: Int32, presentationData: PresentationData, strings2k17: MessagesScreen2k17Strings) -> String? {
    switch badge {
    case .none:
        return nil
    case .counter:
        return presentationData.strings.VoiceOver_Chat_UnreadMessages(max(unreadCount, 1))
    case .outgoingUnread:
        return strings2k17.outgoingUnread
    case .failed:
        return strings2k17.failed
    }
}

/// The text VoiceOver says for `preview`: a draft with its «Черновик: » before it.
func messagesRow2k17PreviewAccessibilityText(_ preview: MessagesPreview2k17, strings2k17: MessagesScreen2k17Strings) -> String? {
    switch preview {
    case .none:
        return nil
    case let .text(text), let .media(text), let .typing(text):
        return text
    case let .draft(text):
        return strings2k17.draft + text
    }
}

/// A row's accessibilityValue: its non-empty parts, in the row's order, joined by commas.
func messagesRow2k17AccessibilityValue(_ parts: [String?]) -> String {
    return parts.compactMap { part -> String? in
        guard let part, !part.isEmpty else {
            return nil
        }
        return part
    }.joined(separator: ", ")
}

/// The list a dialog is in, which decides its archive action, as Telegram's list decides it (ChatListItem's
/// revealOptions): the main list's chats go to the archive, the archive's come back from it, and a folder's go to the
/// archive only if the folder leaves archived chats out (otherwise they would stay in it).
enum MessagesDialogList2k17: Equatable {
    case main
    case archive
    case folder(excludesArchived: Bool)
}

/// A chat of the dialogs list with everything that depends neither on the clock nor on who is typing, worked out off
/// the main thread (MessagesFeed2k17). messagesRow2k17(dialog:…) makes its row on the main thread.
struct MessagesDialog2k17 {
    /// The chat's own id (a secret chat's, not its user's): the row's id and the key of who is typing in it.
    let peerId: EnginePeer.Id
    /// The chat's own peer, and its main peer (a secret chat's user), which the avatar and the title show.
    let chatPeer: EnginePeer
    let mainPeer: EnginePeer
    let kind: MessagesPeerKind2k17
    let title: String
    let avatarIcon: MessagesAvatarIcon2k17
    let titleGlyph: MessagesTitleGlyph2k17
    let isMuted: Bool
    /// Pinned in the list it is in (the main list, the archive or the folder): it stays on top, with the pin glyph.
    let isPinned: Bool
    /// The last message's time (seconds since 1970), 0 for none: the row's time column, formatted on the main thread.
    let timestamp: Int32
    /// The main peer's presence: whether it is online, and whether a private chat's typing is shown.
    let presence: EnginePeer.Presence?
    /// Whether the main peer may show the online dot: a person other than the account, not a service account.
    let canBeOnline: Bool
    /// The preview and the small avatar while nobody types.
    let preview: MessagesPreview2k17
    let smallAvatarPeer: EnginePeer?
    let badge: MessagesBadge2k17
    let badgeAccessibilityText: String?
    let actions: MessagesRowActions2k17
    let target: MessagesRowTarget2k17
}

/// The dialog of `item`, a chat of `list` (the main list, the archive or a folder); nil for an item that is not a chat
/// with its peers stored.
func messagesDialog2k17(item: EngineChatList.Item, list: MessagesDialogList2k17, accountPeerId: EnginePeer.Id, presentationData: PresentationData, contentSettings: ContentSettings, strings2k17: MessagesScreen2k17Strings) -> MessagesDialog2k17? {
    guard case let .chatList(peerId) = item.id, let chatPeer = item.renderedPeer.peer, let mainPeer = item.renderedPeer.chatMainPeer else {
        return nil
    }
    let kind = MessagesPeerKind2k17(chatPeer: chatPeer, accountPeerId: accountPeerId)

    // Pinned in this list: the list puts its pinned chats first, in their order (ChatListNode reads the same index).
    var isPinned = false
    if case let .chatList(index) = item.index {
        isPinned = index.pinningIndex != nil
    }

    // The last message, unless it is a cleared history's notice, which shows as no message (ChatListItem).
    var message = item.messages.last
    if let current = message, messagesRow2k17IsHistoryCleared(current) {
        message = nil
    }

    // The time: the album's first message's, or the chat's place in the list when it has no message.
    var timestamp: Int32 = 0
    if let first = item.messages.first {
        timestamp = first.timestamp
    } else if case let .chatList(index) = item.index {
        timestamp = index.messageIndex.timestamp
    }

    // A person other than the account, not a service account (Telegram's notifications, Replies) nor support.
    var canBeOnline = false
    if !kind.isSaved, case let .user(user) = mainPeer, user.id != accountPeerId, !mainPeer.isService, !user.flags.contains(.isSupport) {
        canBeOnline = true
    }

    // The preview: a draft of a voice or video message, a draft of text, then the last message (an album as one).
    let preview: MessagesPreview2k17
    var hasDraft = true
    if let mediaDraftContentType = item.mediaDraftContentType {
        switch mediaDraftContentType {
        case .audio:
            preview = .draft(presentationData.strings.Message_Audio)
        case .video:
            preview = .draft(presentationData.strings.Message_VideoMessage)
        }
    } else if let draft = item.draft, !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        preview = .draft(foldLineBreaks(draft.text))
    } else {
        hasDraft = false
        if let message {
            if item.messages.count > 1 {
                preview = messagesRow2k17AlbumPreview(messages: item.messages, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: accountPeerId)
            } else {
                preview = messagesRow2k17MessagePreview(message: message, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: accountPeerId)
            }
        } else {
            preview = .none
        }
    }

    // The small avatar: none before a draft (Telegram hides the author's name there too).
    var smallAvatarPeer: EnginePeer?
    if !hasDraft, let message {
        smallAvatarPeer = messagesRow2k17SmallAvatarPeer(message: message, kind: kind, accountPeerId: accountPeerId)
    }

    // The badge: a failed message first, then the unread counter, then the dot of the account's unread message.
    let badge: MessagesBadge2k17
    var unreadCount: Int32 = 0
    if let message, message.flags.contains(.Failed) {
        badge = .failed
    } else if let counters = item.readCounters, counters.isUnread {
        let isMuted = item.isMuted || counters.isMuted
        unreadCount = counters.count
        if counters.count > 0 {
            badge = .counter(compactNumericCountString(Int(counters.count), decimalSeparator: presentationData.dateTimeFormat.decimalSeparator), isMuted: isMuted)
        } else {
            // Marked unread with no unread message: the reference had no such mark, so it reads as one unread message.
            badge = .counter("1", isMuted: isMuted)
        }
    } else if let message, !hasDraft, message.id.peerId != accountPeerId, message.author?.id == accountPeerId, !message.flags.isSending, !message.flags.contains(.Failed) {
        // Telegram's single check (delivered, not read): the topic's read mark in a forum, else the chat's.
        let isRead: Bool
        if let topic = item.forumTopicData {
            isRead = message.id.namespace == topic.maxOutgoingReadMessageId.namespace && message.id.id <= topic.maxOutgoingReadMessageId.id
        } else {
            isRead = item.readCounters?.isOutgoingMessageIndexRead(message.index) ?? false
        }
        badge = isRead ? .none : .outgoingUnread
    } else {
        badge = .none
    }

    // The archive action, as Telegram's list offers it: never for Saved Messages or Telegram's notifications chat out
    // of the archive; in a folder only if the folder leaves archived chats out.
    let canArchive = !peerId.isTelegramNotifications && peerId != accountPeerId
    let isArchived: Bool?
    switch list {
    case .main:
        isArchived = canArchive ? false : nil
    case .archive:
        isArchived = true
    case let .folder(excludesArchived):
        isArchived = (excludesArchived && canArchive) ? false : nil
    }

    // The swipe actions: only pinning for a community (as Telegram's list); reading, pinning and the archive for Saved
    // Messages; a forum is only read, as Telegram's list offers no "Mark as Unread" for one.
    let isUnread = item.readCounters?.isUnread ?? false
    let actions: MessagesRowActions2k17
    if kind.isCommunity {
        actions = MessagesRowActions2k17(delete: nil, isMuted: nil, isUnread: nil, isPinned: isPinned, isArchived: nil)
    } else if kind.isSaved {
        actions = MessagesRowActions2k17(delete: nil, isMuted: nil, isUnread: isUnread, isPinned: isPinned, isArchived: isArchived)
    } else {
        actions = MessagesRowActions2k17(
            delete: kind.isGroup ? .leaveGroup : .deleteChat,
            isMuted: item.isMuted,
            isUnread: kind.isForum ? (isUnread ? true : nil) : isUnread,
            isPinned: isPinned,
            isArchived: isArchived
        )
    }

    let target: MessagesRowTarget2k17
    if kind.isCommunity {
        target = .community(peerId)
    } else {
        target = .chat(peer: chatPeer, activateInput: messagesRow2k17ActivatesInput(item.messages.last) && !mainPeer.isDeleted)
    }

    return MessagesDialog2k17(
        peerId: peerId,
        chatPeer: chatPeer,
        mainPeer: mainPeer,
        kind: kind,
        title: messagesRow2k17Title(mainPeer: mainPeer, kind: kind, presentationData: presentationData),
        avatarIcon: messagesRow2k17AvatarIcon(mainPeer: mainPeer, kind: kind),
        titleGlyph: messagesRow2k17TitleGlyph(kind: kind),
        isMuted: item.isMuted && !kind.isSaved,
        isPinned: isPinned,
        timestamp: timestamp,
        presence: item.presence,
        canBeOnline: canBeOnline,
        preview: preview,
        smallAvatarPeer: smallAvatarPeer,
        badge: badge,
        badgeAccessibilityText: messagesRow2k17BadgeAccessibilityText(badge: badge, unreadCount: unreadCount, presentationData: presentationData, strings2k17: strings2k17),
        actions: actions,
        target: target
    )
}

/// The row of `dialog` at `now` (seconds since 1970; `date` the same moment), with `typingPeers` typing in it (none
/// for nobody), and until when its main peer shows online (nil for not online), for the timer that takes the dot off.
func messagesRow2k17(dialog: MessagesDialog2k17, typingPeers: [EnginePeer], now: Int32, date: Date, dateFormatter: MessagesDateFormatter2k17, strings2k17: MessagesScreen2k17Strings) -> (row: MessagesRow2k17, onlineUntil: Int32?) {
    var onlineUntil: Int32?
    if dialog.canBeOnline, let presence = dialog.presence {
        onlineUntil = friendsScreen2k17OnlineUntil(presence, now: now)
    }

    // Typing, as Telegram's list shows it: in a private or secret chat only while the person is online, in a group
    // always; not in a forum or a channel's direct messages, whose typing belongs to their topics.
    var showsTyping = false
    if !dialog.kind.isSaved && !typingPeers.isEmpty {
        switch dialog.chatPeer {
        case .user, .secretChat:
            if let presence = dialog.presence, case .present = presence.status {
                showsTyping = true
            }
        case .legacyGroup, .community:
            showsTyping = true
        case let .channel(channel):
            showsTyping = !channel.flags.contains(.isForum) && !channel.flags.contains(.isMonoforum)
        }
    }
    let preview: MessagesPreview2k17
    let smallAvatarPeer: EnginePeer?
    if showsTyping {
        preview = .typing(messagesRow2k17TypingText(chatPeer: dialog.chatPeer, typingPeers: typingPeers, strings2k17: strings2k17))
        smallAvatarPeer = nil
    } else {
        preview = dialog.preview
        smallAvatarPeer = dialog.smallAvatarPeer
    }

    let time: String? = dialog.timestamp == 0 ? nil : dateFormatter.string(timestamp: dialog.timestamp, now: date)
    let isOnline = onlineUntil != nil
    let accessibilityValue = messagesRow2k17AccessibilityValue([
        dialog.isPinned ? strings2k17.pinned : nil,
        isOnline ? strings2k17.online : nil,
        dialog.isMuted ? strings2k17.muted : nil,
        messagesRow2k17PreviewAccessibilityText(preview, strings2k17: strings2k17),
        time,
        dialog.badgeAccessibilityText
    ])

    let row = MessagesRow2k17(
        id: .peer(dialog.peerId),
        avatarPeer: dialog.mainPeer,
        avatarIcon: dialog.avatarIcon,
        title: dialog.title,
        titleGlyph: dialog.titleGlyph,
        isMuted: dialog.isMuted,
        isPinned: dialog.isPinned,
        isOnline: isOnline,
        time: time,
        smallAvatarPeer: smallAvatarPeer,
        preview: preview,
        badge: dialog.badge,
        actions: dialog.actions,
        target: dialog.target,
        accessibilityValue: accessibilityValue
    )
    return (row, onlineUntil)
}

/// The archive row's content, worked out off the main thread with the list (MessagesFeed2k17).
struct MessagesArchive2k17 {
    /// The newest archived message's time (seconds since 1970), nil for none.
    let timestamp: Int32?
    /// The archived chats' names, joined by commas, in grey.
    let preview: MessagesPreview2k17
    /// The archive's unread count, always grey: the archive does not count in the tab's badge.
    let badge: MessagesBadge2k17
    let badgeAccessibilityText: String?
}

/// The archive row's content from `groupItem`, the root list's archive entry. Its chats leave out the channels and the
/// Replies chat, as the list does (`keepsGroupLayout`), but its unread count is Telegram's, channels included.
func messagesArchive2k17(groupItem: EngineChatList.GroupItem, presentationData: PresentationData) -> MessagesArchive2k17 {
    let names = groupItem.items.compactMap { item -> String? in
        return item.peer.chatMainPeer?.compactDisplayTitle
    }.filter { name in
        return !name.isEmpty
    }
    let preview: MessagesPreview2k17 = names.isEmpty ? .none : .text(names.joined(separator: ", "))
    let badge: MessagesBadge2k17
    let badgeAccessibilityText: String?
    if groupItem.unreadCount > 0 {
        badge = .counter(compactNumericCountString(groupItem.unreadCount, decimalSeparator: presentationData.dateTimeFormat.decimalSeparator), isMuted: true)
        badgeAccessibilityText = presentationData.strings.VoiceOver_Chat_UnreadMessages(Int32(clamping: groupItem.unreadCount))
    } else {
        badge = .none
        badgeAccessibilityText = nil
    }
    return MessagesArchive2k17(timestamp: groupItem.topMessage?.timestamp, preview: preview, badge: badge, badgeAccessibilityText: badgeAccessibilityText)
}

/// The archive row of `archive`, seen at `date`: first in the list, with Telegram's archive icon; a tap shows the
/// archive's chats in the tab's own list (MessagesScreen2k17), and it has no swipe actions.
func messagesRow2k17(archive: MessagesArchive2k17, date: Date, dateFormatter: MessagesDateFormatter2k17, strings2k17: MessagesScreen2k17Strings) -> MessagesRow2k17 {
    let time = archive.timestamp.map { timestamp in
        return dateFormatter.string(timestamp: timestamp, now: date)
    }
    return MessagesRow2k17(
        id: .archive,
        avatarPeer: nil,
        avatarIcon: .archive,
        title: strings2k17.archive,
        titleGlyph: .none,
        isMuted: false,
        isPinned: false,
        isOnline: false,
        time: time,
        smallAvatarPeer: nil,
        preview: archive.preview,
        badge: archive.badge,
        actions: .none,
        target: .archive,
        accessibilityValue: messagesRow2k17AccessibilityValue([
            messagesRow2k17PreviewAccessibilityText(archive.preview, strings2k17: strings2k17),
            archive.badgeAccessibilityText
        ])
    )
}
