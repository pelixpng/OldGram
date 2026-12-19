import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramUIPreferences
import TextFormat

// OldGram: the data of the 2к17 dialog (DialogScreen2k17), the reference app's screen of a one-to-one chat or a group
// chat (a basic group, or a supergroup without topics), and in its style a channel and a forum's topic: the chat's
// history as the list's rows (Dialog2k17State), the bar's data (Dialog2k17Header) and what can be done with the
// messages. It reads the chat as Telegram's own chat reads it:
// - The history is a live view of the chat (`context.chatLocationInput(for:)` of `.peer`, or of a forum topic's
//   `.replyThread`). A chat with unread messages opens around its message of interest (the last incoming message
//   read), and the list starts at the first unread one; any other chat opens at its newest messages (the reference
//   never restored a scroll position).
// - Paging is Telegram's (ChatHistoryListNode): a window of 44 messages on each side of an anchor, moved to the oldest
//   message shown for older ones and to the newest shown for newer ones. Once a window reaches the newest message the
//   dialog follows the chat's tail: the newest `count` messages, grown by a page for older ones and by the messages
//   that come, so that what was loaded stays (up to a limit; beyond it older pages go back to windows). Holes are
//   filled by the view tracker. While a new window comes in, the rows shown stay as they were.
// - A message the dialog is asked to show (showMessage: the gallery's «Показать в чате», a link to a post, a search
//   result) is read as Telegram's chat opens at one: a window around its id, taken once holes no longer reach into its
//   surroundings (none when the rows have it already). The state's `focus` names its row, a new serial per jump; paging
//   goes on from that window as from any.
// - Rows: a date row before each local day's first message, a service row for an action message (except those
//   Telegram's chat hides), one row for an album (messages in a row with one grouping key).
// - The newest message on screen marks the chat read up to it, as Telegram's chat does (and the reactions seen on
//   it): only while the screen is shown, the app is in the foreground and no tapped notification holds chat reads.
// - Text is sent as Telegram's chat sends it (enqueueMessages, in parts of at most 4096), and the account's typing is
//   reported as its input panel reports it.
// - In a group: every incoming bubble gets its author's avatar (the reference's rule), the bar gets the member count,
//   who is typing and whether the account may write at all (left, removed, restricted: nothing is sent then), and the
//   mentions of the account on screen are marked seen as Telegram's chat marks them. Slow mode holds the account back
//   as Telegram's chat does (nothing is sent while the bar's `slowMode` is set).
// - A public group or channel the account is not in shows its history, offers to join (join()) and is never marked
//   read (it has no read state for the account).
// - In a channel every post is incoming, without an avatar; the composer is the admin's (who posts as the channel) or
//   a subscriber's (notifications on and off); the views of the posts on screen are counted and fetched, with their
//   comment counts, as a channel's chat does.
// - A forum's topic is the chat's thread (Telegram's `.replyThread` location of a forum topic): its history, its read
//   state, its typing, its notification setting; messages are sent to it as answers to its root. A closed topic takes
//   no messages unless the account may manage topics.
// - A channel's direct messages (its monoforum, `isMonoforum`), seen by a subscriber, read as Telegram's chat reads them
//   for one: the whole chat (`.peer`: the subscriber sees only its own thread), sent to without a thread (the server
//   puts the message in the subscriber's thread), read and typed in as a person's chat; the bar shows the channel.
// - A bot's chat: its reply keyboard (the history view's newest message with a keyboard markup) and its start
//   (startBot: Telegram's /start, after unblocking a blocked bot) as Telegram's chat has them.

/// How «Вступить в беседу» / «Подписаться» ended (DialogHistory2k17.join), for the screen to say so as Telegram's chat
/// does. Not Equatable: JoinChatWebView is not.
enum Dialog2k17JoinResult {
    /// Joined: the peer updates itself to a member, and the composer follows.
    case joined
    /// The chat asks for its web view first (Telegram's join web view: `context.sharedContext.openJoinChatWebView`).
    case webView(JoinChatWebView)
    /// The group approves its members: a request was sent («Заявка отправлена»); the join bar stays.
    case inviteRequestSent
    /// The account is in too many channels and groups (Telegram's screen of old channels to leave).
    case tooMuchJoined
    /// The group or channel is full (Telegram's alert).
    case tooMuchUsers
    /// Anything else (Telegram's "access denied" alert).
    case failed
}

/// The dialog's sizes and times.
private enum DialogHistory2k17Limits {
    /// Telegram's window: the messages on each side of an anchor (ChatHistoryListNode's historyMessageCount), and what
    /// an older page adds to the tail.
    static let windowCount: Int = 44
    /// The most messages the tail keeps; older pages beyond go back to windows around an anchor.
    static let tailMaxCount: Int = 308
    /// The longest message Telegram sends: a longer text is sent in parts, as Telegram's chat sends it.
    static let maxTextLength: Int = 4096
    /// How long the account shows as typing after the last change of the text (Telegram's input panel).
    static let typingTimeout: Double = 4.0
}

/// Which part of the chat the history view reads.
private enum DialogHistory2k17Window: Equatable {
    /// Around the chat's message of interest (its last incoming message read): the first window of a chat with unread
    /// messages.
    case interest
    /// Telegram's window around a message, for older or newer pages.
    case around(EngineMessage.Index)
    /// Telegram's window around a message the dialog was asked to show (showMessage), by its id: as Telegram's chat
    /// opens at a message (its initial search). Older and newer pages go on from it as from any window.
    case aroundId(EngineMessage.Id)
    /// The newest `count` messages, live.
    case tail(count: Int)

    var isTail: Bool {
        if case .tail = self {
            return true
        }
        return false
    }
}

/// One message of the history view, as the rows need it.
private struct DialogHistory2k17Entry {
    let message: EngineMessage
    /// Outgoing and read by the other side (the view's read mark; false for a message not sent yet).
    let isReadByPeer: Bool
    /// Incoming and not read by the account, by the chat's live read state.
    let isUnreadIncoming: Bool
    /// The local midnight of the message's day, as a Unix time.
    let dayStart: Int32
}

/// What lies beyond the messages of a window.
private struct DialogHistory2k17Edges {
    /// A stored message older than the window.
    var hasStoredEarlier: Bool = false
    /// Older history not stored yet.
    var holeEarlier: Bool = false
    /// A stored message newer than the window.
    var hasStoredLater: Bool = false
    /// Newer history not stored yet.
    var holeLater: Bool = false
}

/// What the history view shows, taken off the main queue.
private struct DialogHistory2k17Page {
    /// The subscription it comes from (DialogHistory2k17.generation).
    let generation: Int
    /// The messages, oldest first, but the actions Telegram's chat does not show.
    let entries: [DialogHistory2k17Entry]
    /// The view's own entries (a tail window is full when they reach its count).
    let entryCount: Int
    let oldestIndex: EngineMessage.Index?
    let newestIndex: EngineMessage.Index?
    /// The window is coming in: nothing in it yet, or only its anchor; for a window around a message to show, also
    /// while holes still reach into the messages around it (Telegram's rule for a chat opened at a message).
    let isLoading: Bool
    let edges: DialogHistory2k17Edges
    /// The chat's read edge when the view was subscribed, set only when the chat had unread messages then.
    let maxReadIndex: EngineMessage.Index?
    /// The message the window is around, when it is one (a window around a message to show: that message's place, also
    /// when the message itself is not there).
    let anchorIndex: EngineMessage.Index?
    /// The chat's newest message with a keyboard markup (the view's top indexed message, as Telegram's chat reads a
    /// bot's reply keyboard from it), whatever the window shows.
    let keyboardMessage: EngineMessage?
}

/// A message the dialog was asked to show (DialogHistory2k17.showMessage), until its row is known.
private struct DialogHistory2k17PendingFocus {
    let id: EngineMessage.Id
    /// The rows have the message's surroundings: the window around it is in, or the rows had it already.
    var isWindowIn: Bool
    /// Where the message is in the window around it, for a message the rows do not show (deleted, or hidden as Telegram's
    /// chat hides it): the row after that place.
    var anchorIndex: EngineMessage.Index?
}

/// Local days of timestamps, the last day remembered (a history's messages come in order).
private struct DialogHistory2k17Days {
    let calendar: Calendar
    private var start: Int32 = 0
    private var end: Int32 = 0

    init(calendar: Calendar) {
        self.calendar = calendar
    }

    mutating func dayStart(_ timestamp: Int32) -> Int32 {
        if timestamp >= self.start && timestamp < self.end {
            return self.start
        }
        let dayStart = self.calendar.startOfDay(for: Date(timeIntervalSince1970: Double(timestamp)))
        let nextDay = self.calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(24.0 * 60.0 * 60.0)
        self.start = Int32(clamping: Int64(dayStart.timeIntervalSince1970))
        self.end = Int32(clamping: Int64(nextDay.timeIntervalSince1970))
        return self.start
    }
}

/// The bar's data as it was read, before the time decides whether a mute is over.
private struct DialogHistory2k17HeaderValues {
    var peer: EnginePeer?
    var presence: EnginePeer.Presence?
    var muteState: EnginePeer.NotificationSettings.MuteState = .default
    /// Chats of this kind (private chats, groups) notify unless muted (Telegram's global setting, for a chat on its
    /// default).
    var chatsNotify: Bool = true
    var isTyping: Bool = false
    /// A group: its stored member count (a supergroup's full info, a basic group's stored member list).
    var participantCount: Int?
    /// A group: who is typing, oldest first.
    var typingPeers: [EnginePeer] = []
    /// A supergroup: the account boosted it enough to ignore its default restrictions.
    var bypassesDefaultRestrictions: Bool = false
    /// A supergroup in slow mode: its interval (the cached full info's), nil without slow mode or while not known.
    var slowModeTimeout: Int32?
    /// A supergroup in slow mode: when the account may send again (the cached full info's, set after each message).
    var slowModeValidUntil: Int32?
    /// A message of the account is being sent to the chat.
    var hasPendingMessages: Bool = false
    /// A supergroup that is a channel's discussion group: the account may join it without a link.
    var isDiscussionGroup: Bool = false
    /// A forum's topic, once its stored info is read.
    var thread: DialogHistory2k17ThreadValues?
    /// A channel's direct messages: the channel (the bar shows it).
    var displayPeer: EnginePeer?
}

/// A forum topic's stored info, as the bar and the composer need it.
private struct DialogHistory2k17ThreadValues {
    var title: String
    var isClosed: Bool
    var isOwnedByMe: Bool
    /// The topic's own notification setting (on its default it follows the forum's).
    var muteState: EnginePeer.NotificationSettings.MuteState
}

/// A chat with several members: a basic group, a supergroup or a channel.
private func dialogHistory2k17IsGroup(_ peerId: EnginePeer.Id) -> Bool {
    return peerId.namespace == Namespaces.Peer.CloudGroup || peerId.namespace == Namespaces.Peer.CloudChannel
}

/// A broadcast channel (not a supergroup): its posts are drawn as incoming bubbles without avatars.
private func dialogHistory2k17IsBroadcast(_ peer: EnginePeer?) -> Bool {
    if case let .channel(channel)? = peer, case .broadcast = channel.info {
        return true
    }
    return false
}

/// The account is not in the supergroup or channel (it left, was removed, or never joined): it has no read state there,
/// so nothing is marked read. Always false for a person or a basic group.
private func dialogHistory2k17IsNonMember(_ peer: EnginePeer?) -> Bool {
    if case let .channel(channel)? = peer {
        return channel.participationStatus != .member
    }
    return false
}

/// Whether slow mode holds the account back now, as Telegram's chat decides it (ChatControllerContentData): a member
/// of a supergroup in slow mode, neither its creator nor an admin, whose boosts do not lift its restrictions, while its
/// message is being sent, or until the time the group's full info gives.
private func dialogHistory2k17SlowMode(_ values: DialogHistory2k17HeaderValues, now: Int32) -> Dialog2k17SlowMode? {
    guard case let .channel(channel)? = values.peer, channel.isRestrictedBySlowmode, values.slowModeTimeout != nil, !values.bypassesDefaultRestrictions else {
        return nil
    }
    if values.hasPendingMessages {
        return .pendingMessage
    }
    if let until = values.slowModeValidUntil, until > now {
        return .until(until)
    }
    return nil
}

/// A group's member count for the bar, as Telegram's chat title counts it: a basic group's own count (its stored member
/// list once it has none, as after the account left), a supergroup's from its full info. Nil while not known.
private func dialogHistory2k17MemberCount(_ peer: EnginePeer?, participantCount: Int?) -> Int? {
    var count: Int?
    switch peer {
    case let .legacyGroup(group)?:
        count = group.participantCount > 0 ? group.participantCount : participantCount
    case .channel?:
        count = participantCount
    default:
        count = nil
    }
    if let value = count, value > 0 {
        return value
    }
    return nil
}

/// Whether the account can write in the chat, by the checks Telegram's input panel makes (ChatInterfaceStateInputPanels):
/// - a basic group it left or was removed from, or one that does not let it send text, or deactivated;
/// - a supergroup it was removed from; one it is not in: `.join` when it may join without a link (a public group, a
///   channel's discussion group), else `.left` (a private group it left); one that does not let it send text (its own
///   or the group's default restrictions, which enough boosts lift; only admins in a broadcast group); a closed forum
///   topic, unless the account may manage topics or opened it;
/// - a channel: `.allowed` for an admin who may post, `.subscriber` for a member who may not, `.join` for anyone else
///   (removed: `.removed`).
/// A person: always `.allowed`.
private func dialogHistory2k17Composer(_ values: DialogHistory2k17HeaderValues, isThread: Bool) -> Dialog2k17Composer {
    switch values.peer {
    case let .legacyGroup(group)?:
        switch group.membership {
        case .Left:
            return .left
        case .Removed:
            return .removed
        case .Member:
            break
        }
        if group.flags.contains(.deactivated) || group.hasBannedPermission(.banSendText) {
            return .restricted
        }
        return .allowed
    case let .channel(channel)?:
        if case .broadcast = channel.info {
            switch channel.participationStatus {
            case .kicked:
                return .removed
            case .left:
                return .join
            case .member:
                return channel.hasPermission(.sendText) ? .allowed : .subscriber
            }
        }
        switch channel.participationStatus {
        case .left:
            if let addressName = values.peer?.addressName, !addressName.isEmpty {
                return .join
            }
            return values.isDiscussionGroup ? .join : .left
        case .kicked:
            return .removed
        case .member:
            break
        }
        if isThread, let thread = values.thread, thread.isClosed {
            let canManage = channel.flags.contains(.isCreator) || channel.hasPermission(.manageTopics) || thread.isOwnedByMe
            if !canManage {
                return .restricted
            }
        }
        if !channel.hasPermission(.sendText, ignoreDefault: values.bypassesDefaultRestrictions) {
            return .restricted
        }
        if channel.flags.contains(.isGigagroup) && !channel.flags.contains(.isCreator) && channel.adminRights == nil {
            return .restricted
        }
        return .allowed
    default:
        return .allowed
    }
}

/// A service message: an action (a call, a pinned message, a screenshot…), drawn as grey text without a bubble.
private func dialogHistory2k17IsService(_ message: EngineMessage) -> Bool {
    return message.media.contains(where: { $0 is TelegramMediaAction })
}

/// The actions Telegram's chat does not show (ChatHistoryEntriesForView): in a forum topic (`isThread`) also the
/// topic's root, its «created the topic» action.
private func dialogHistory2k17IsHidden(_ message: EngineMessage, isThread: Bool) -> Bool {
    for media in message.media {
        if let action = media as? TelegramMediaAction {
            switch action.action {
            case .channelMigratedFromGroup, .groupMigratedToChannel, .historyCleared:
                return true
            case .topicCreated:
                return isThread
            default:
                break
            }
        }
    }
    return false
}

/// Whether an activity of the other side reads as typing in the bar: anything in the chat but a voice chat's speaker
/// and emoji animations, as the Messages tab counts it (messagesFeed2k17Typing).
private func dialogHistory2k17IsTyping(_ activity: PeerInputActivity) -> Bool {
    switch activity {
    case .speakingInGroupCall, .interactingWithEmoji, .seeingEmojiInteraction:
        return false
    default:
        return true
    }
}

/// One row's message: `entries` is an album's messages (oldest first), or one message. In a channel (`isBroadcast`)
/// every post is incoming, the account's own too, as Telegram's chat draws it (effectivelyIncoming).
private func dialogHistory2k17Message(_ entries: ArraySlice<DialogHistory2k17Entry>, isBroadcast: Bool) -> Dialog2k17Message {
    let messages = entries.map { $0.message }
    let first = messages[0]
    let isOutgoing = !isBroadcast && !first.flags.contains(.Incoming)
    let isSending = messages.contains(where: { $0.flags.isSending })
    let isFailed = messages.contains(where: { $0.flags.contains(.Failed) })
    return Dialog2k17Message(
        stableId: first.stableId,
        message: first,
        album: messages,
        isOutgoing: isOutgoing,
        isSending: isSending,
        isFailed: isFailed,
        isUnreadByPeer: isOutgoing && !isSending && !isFailed && entries.contains(where: { !$0.isReadByPeer }),
        isUnreadIncoming: entries.contains(where: { $0.isUnreadIncoming })
    )
}

/// The rows of `entries` (oldest first): albums in one row, a date row before each day's first message. The first day
/// gets its date row only when `startsAtFirstMessage` (nothing older exists): otherwise older messages of that day may
/// come above, and its date row comes with them. In a group (`isGroup`) incoming bubbles get their authors' avatars; in
/// a channel (`isBroadcast`) every post is incoming, and none gets an avatar (the channel is the other side).
private func dialogHistory2k17Items(_ entries: [DialogHistory2k17Entry], startsAtFirstMessage: Bool, isGroup: Bool, isBroadcast: Bool) -> [Dialog2k17Item] {
    var items: [Dialog2k17Item] = []
    items.reserveCapacity(entries.count + 8)
    var currentDay: Int32?
    var index = 0
    while index < entries.count {
        let first = entries[index]
        let isService = dialogHistory2k17IsService(first.message)
        var end = index + 1
        if !isService, let groupingKey = first.message.groupingKey {
            while end < entries.count, entries[end].message.groupingKey == groupingKey, !dialogHistory2k17IsService(entries[end].message) {
                end += 1
            }
        }
        if first.dayStart != currentDay {
            if currentDay != nil || startsAtFirstMessage {
                items.append(.date(dayStart: first.dayStart))
            }
            currentDay = first.dayStart
        }
        let message = dialogHistory2k17Message(entries[index ..< end], isBroadcast: isBroadcast)
        items.append(isService ? .service(message) : .message(message))
        index = end
    }
    items = dialogHistory2k17GroupForwards(items)
    if isGroup && !isBroadcast {
        dialogHistory2k17MarkAuthorAvatars(&items)
    }
    return items
}

/// A group's incoming bubbles get their author's round avatar, as the reference drew one beside every incoming
/// message (a sticker too), bottom-aligned with the bubble: a bubble shared by several rows gets it once, beside its
/// bottom row (the one with the tail). Never outgoing rows, service rows, or a message without an author.
private func dialogHistory2k17MarkAuthorAvatars(_ items: inout [Dialog2k17Item]) {
    for i in items.indices {
        guard case var .message(message) = items[i], !message.isOutgoing, message.message.author != nil else {
            continue
        }
        switch message.bubblePart {
        case .whole, .bottom:
            message.showsAuthorAvatar = true
            items[i] = .message(message)
        case .top, .middle:
            break
        }
    }
}

/// Rows sent within this many seconds of each other by one sender may share a bubble (Telegram sends messages forwarded
/// together, and the comment typed with them, as one batch).
private let dialogHistory2k17ForwardBatchGap: Int32 = 2
/// A forwarded message goes on under the header of the one above when both are by the same author and were first sent
/// within this many seconds of each other.
private let dialogHistory2k17SameAuthorGap: Int32 = 5 * 60

private func dialogHistory2k17IsForward(_ message: Dialog2k17Message) -> Bool {
    return message.message.forwardInfo != nil
}

/// A message that may be the comment sent with a forward: one plain text message (a link's preview allowed).
private func dialogHistory2k17IsComment(_ message: Dialog2k17Message) -> Bool {
    guard message.album.count == 1, message.message.forwardInfo == nil, !message.message.text.isEmpty else {
        return false
    }
    return message.message.engineMedia.allSatisfy { media in
        if case .webpage = media {
            return true
        } else {
            return false
        }
    }
}

/// `below` was sent by the same sender as `above`, in the same batch.
private func dialogHistory2k17SameBatch(_ above: Dialog2k17Message, _ below: Dialog2k17Message) -> Bool {
    return above.isOutgoing == below.isOutgoing && above.message.author?.id == below.message.author?.id && abs(below.timestamp - above.timestamp) <= dialogHistory2k17ForwardBatchGap
}

/// The original author of a forwarded message (a channel's post: the channel), for telling whether two forwarded
/// messages are by the same one.
private func dialogHistory2k17ForwardAuthorKey(_ message: EngineMessage) -> String? {
    guard let info = message.forwardInfo else {
        return nil
    }
    if let peer = info.source ?? info.author {
        return "peer:\(peer.id)"
    }
    if let signature = info.authorSignature, !signature.isEmpty {
        return "name:\(signature)"
    }
    return nil
}

/// Messages forwarded together share one bubble, as the reference drew several forwarded messages in one message: a run
/// of forwarded rows by one sender in one batch, with the comment sent with them (the text row right above) at its top.
/// A forwarded row by the same author as the forwarded row above, first sent close to it, goes on under its header.
private func dialogHistory2k17GroupForwards(_ items: [Dialog2k17Item]) -> [Dialog2k17Item] {
    var items = items
    var index = 0
    while index < items.count {
        guard case let .message(first) = items[index], dialogHistory2k17IsForward(first) || dialogHistory2k17IsComment(first) else {
            index += 1
            continue
        }
        var end = index + 1
        var above = first
        while end < items.count, case let .message(next) = items[end], dialogHistory2k17IsForward(next), dialogHistory2k17SameBatch(above, next) {
            above = next
            end += 1
        }
        if end - index < 2 {
            index += 1
            continue
        }
        for i in index ..< end {
            guard case var .message(message) = items[i] else {
                continue
            }
            message.bubblePart = i == index ? .top : (i == end - 1 ? .bottom : .middle)
            if i > index, case let .message(upper) = items[i - 1] {
                if !dialogHistory2k17IsForward(upper) {
                    message.forwardJoin = .none
                } else if let key = dialogHistory2k17ForwardAuthorKey(message.message), key == dialogHistory2k17ForwardAuthorKey(upper.message), let date = message.message.forwardInfo?.date, let upperDate = upper.message.forwardInfo?.date, abs(date - upperDate) <= dialogHistory2k17SameAuthorGap {
                    message.forwardJoin = .sameAuthor
                } else {
                    message.forwardJoin = .separate
                }
            }
            items[i] = .message(message)
        }
        index = end
    }
    return items
}

/// The row of the message `id` (the album's or the shared bubble's row that has it), else the first row at or after
/// `anchorIndex` (the message's place, when it has no row: deleted, or hidden as Telegram's chat hides it); nil if none.
private func dialogHistory2k17FocusRow(_ items: [Dialog2k17Item], id: EngineMessage.Id, anchorIndex: EngineMessage.Index?) -> UInt32? {
    var rowAfterAnchor: UInt32?
    for item in items {
        switch item {
        case .date:
            continue
        case let .message(message), let .service(message):
            if message.album.contains(where: { $0.id == id }) {
                return message.stableId
            }
            if rowAfterAnchor == nil, let anchorIndex, message.album.contains(where: { $0.index >= anchorIndex }) {
                rowAfterAnchor = message.stableId
            }
        }
    }
    return rowAfterAnchor
}

/// The row of the first incoming message after the chat's read edge: where a chat with unread messages starts.
private func dialogHistory2k17FirstUnread(_ items: [Dialog2k17Item], after maxReadIndex: EngineMessage.Index) -> UInt32? {
    for item in items {
        switch item {
        case .date:
            continue
        case let .message(message), let .service(message):
            if message.album.contains(where: { $0.flags.contains(.Incoming) && $0.index > maxReadIndex }) {
                return message.stableId
            }
        }
    }
    return nil
}

/// `range` of `string` without the white space at its ends.
private func dialogHistory2k17Trimmed(_ string: NSString, _ range: NSRange) -> NSRange {
    let whitespace = CharacterSet.whitespacesAndNewlines
    var lower = range.location
    var upper = range.upperBound
    while lower < upper, let scalar = UnicodeScalar(string.character(at: lower)), whitespace.contains(scalar) {
        lower += 1
    }
    while upper > lower, let scalar = UnicodeScalar(string.character(at: upper - 1)), whitespace.contains(scalar) {
        upper -= 1
    }
    return NSRange(location: lower, length: upper - lower)
}

/// `text` (with its `entities`, in UTF-16 offsets) as the messages Telegram's chat sends for it (trimChatInputText,
/// breakChatInputText): without the white space at its ends, and a text longer than `limit` UTF-16 units in parts, each
/// ending after the last line break or full stop that fits (else between two characters) and trimmed again. Each part
/// takes the pieces of the entities that fall in it. Empty when nothing but white space is left.
private func dialogHistory2k17Parts(_ text: String, entities: [MessageTextEntity], limit: Int) -> [(text: String, entities: [MessageTextEntity])] {
    let string = text as NSString
    var result: [(text: String, entities: [MessageTextEntity])] = []
    var offset = 0
    while offset < string.length {
        var range = NSRange(location: offset, length: min(string.length - offset, limit))
        if range.upperBound < string.length {
            var cut: Int?
            var i = range.upperBound - 1
            while i > range.location {
                let character = string.character(at: i)
                if character == 0x0A || character == 0x2E {
                    cut = i + 1
                    break
                }
                i -= 1
            }
            if let cut {
                range.length = cut - range.location
            } else {
                // Not inside a character (a surrogate pair, an emoji sequence).
                let character = string.rangeOfComposedCharacterSequence(at: range.upperBound)
                if character.location > range.location && character.location < range.upperBound {
                    range.length = character.location - range.location
                }
            }
        }
        let part = dialogHistory2k17Trimmed(string, range)
        if part.length > 0 {
            var partEntities: [MessageTextEntity] = []
            for entity in entities {
                let lower = max(entity.range.lowerBound, part.location)
                let upper = min(entity.range.upperBound, part.upperBound)
                if lower < upper {
                    partEntities.append(MessageTextEntity(range: (lower - part.location) ..< (upper - part.location), type: entity.type))
                }
            }
            result.append((text: string.substring(with: part), entities: partEntities))
        }
        offset = range.upperBound
    }
    return result
}

/// The client ids the dialogs give Telegram's view counter (AccountViewTracker.updateViewCountForMessageIds), one per
/// dialog: the counter asks the server again for a message a newer client shows, so a channel opened again counts its
/// posts again, as its chat does. Kept apart from Telegram's chats' ids (from 1) and the News feed's (from 1 << 24).
private var dialogHistory2k17NextViewCountClientId: Int32 = 1 << 26

/// A one-to-one chat's, a group's, a channel's or a forum topic's history (Dialog2k17State), its bar's data
/// (Dialog2k17Header) and its actions, for one 2к17 dialog screen. Main thread only. Nothing is read before start();
/// everything stops when it is released.
final class DialogHistory2k17 {
    private let context: AccountContext
    private let peerId: EnginePeer.Id
    /// A forum's topic, or nil.
    private let threadId: Int64?
    /// A basic group, a supergroup or a channel (by its id), not a person nor a channel's direct messages.
    private let isGroup: Bool
    /// A channel's direct messages (a monoforum), opened by a subscriber: read and written as a person's chat.
    private let isMonoforum: Bool
    /// A broadcast channel: known once its stored peer is read (before the first rows).
    private var isBroadcast = false
    /// Where the history, the reads and the sends go: the chat, or a forum's topic (Telegram's chat location of a topic).
    private let chatLocation: ChatLocation
    /// Where typing is reported and watched: the chat, or the topic.
    private let activitySpace: PeerActivitySpace
    /// The chat's location context: the topic's read state for a forum topic (made on the first read), unused by a chat
    /// without threads; the history and read calls take one.
    private let holder = Atomic<ChatLocationContextHolder?>(value: nil)

    private let statePromise: ValuePromise<Dialog2k17State>
    private let headerPromise: ValuePromise<Dialog2k17Header>

    /// The current state at once, then every change; delivered on the main queue.
    var state: Signal<Dialog2k17State, NoError> {
        return self.statePromise.get()
    }
    /// The state last published.
    private(set) var currentState: Dialog2k17State

    /// The bar's data (peer, presence, typing, muted; a group's or channel's member count, who is typing, whether the
    /// account can write and slow mode; a topic's title); main queue. Its first value comes once the stored peer is read
    /// (after start()).
    var header: Signal<Dialog2k17Header, NoError> {
        return self.headerPromise.get()
    }
    private var currentHeader = Dialog2k17Header()
    private var headerValues = DialogHistory2k17HeaderValues()
    /// Times the bar is published again at (a timed mute's end, slow mode's end), each once.
    private var headerRefreshTimes = Set<Int32>()

    private var isStarted = false

    // The history.
    private var window: DialogHistory2k17Window = .tail(count: DialogHistory2k17Limits.windowCount)
    /// Grows with every subscription of the history; pages of an earlier one are dropped.
    private var generation = 0
    /// The current subscription's last page; nil until its first one.
    private var page: DialogHistory2k17Page?
    /// The messages shown, oldest first: the page's, or while a new window comes in, the ones shown before.
    private var entries: [DialogHistory2k17Entry] = []
    /// What lies beyond `entries`.
    private var edges = DialogHistory2k17Edges()
    /// A window has come in: the list shows rows.
    private var hasLoaded = false
    /// The read edge of the first window, for the row the list starts at.
    private var initialMaxReadIndex: EngineMessage.Index?
    private var isInitialTargetResolved = false
    private var initialScrollTarget: UInt32?
    /// A window for older (newer) messages was asked for and is not in yet.
    private var isOlderRequested = false
    private var isNewerRequested = false
    /// Older (newer) messages were asked for while another window was coming in: asked for once it is in.
    private var wantsOlder = false
    private var wantsNewer = false
    private var sentCount = 0
    /// A message to show whose row is not known yet (showMessage).
    private var pendingFocus: DialogHistory2k17PendingFocus?
    /// The last message shown (the state's `focus`), and how many jumps there were.
    private var focus: Dialog2k17Focus?
    private var focusSerial = 0
    private let initialDisposable = MetaDisposable()
    private let historyDisposable = MetaDisposable()

    // Reading.
    /// The screen is shown (setActive).
    private var isActive = false
    /// The app is in the foreground and no tapped notification holds chat reads.
    private var appAllowsReading = false
    /// The account is in the chat as far as reading goes (a supergroup or channel it is not in has no read state);
    /// for a group or channel, false until the stored peer is read.
    private var membershipAllowsReading: Bool
    private var visibleIds = Set<EngineMessage.Id>()
    /// The chat was marked read up to this message from here.
    private var readUpToIndex: EngineMessage.Index?
    /// Messages whose reactions were marked seen and still show unseen ones (the mark is on its way).
    private var reactionsMarkedIds = Set<EngineMessage.Id>()
    /// Messages mentioning the account that were marked seen and still show the mention unseen.
    private var mentionsMarkedIds = Set<EngineMessage.Id>()
    private let readGateDisposable = MetaDisposable()
    /// The view counter's client id of this dialog, and the posts on screen whose views were last asked for.
    private let viewCountClientId: Int32
    private var viewCountReportedIds = Set<EngineMessage.Id>()

    // Typing.
    private let typingPromise = Promise<Bool>(false)
    /// The account shows as typing here.
    private var isReportingTyping = false
    private let typingDisposable = MetaDisposable()

    private let headerDisposable = MetaDisposable()
    private let keepUpdatedDisposable = MetaDisposable()

    /// A bot's reply keyboard: the chat's newest message with a keyboard markup, while it is a keyboard; main queue.
    var replyKeyboard: Signal<Dialog2k17ReplyKeyboard?, NoError> {
        return self.replyKeyboardPromise.get()
    }
    private let replyKeyboardPromise = ValuePromise<Dialog2k17ReplyKeyboard?>(nil, ignoreRepeated: true)

    /// How many incoming messages the chat (the topic) has unread, as its badge in the chat list counts them; main
    /// queue. Read from start().
    var unreadCount: Signal<Int, NoError> {
        return self.unreadCountPromise.get()
    }
    private let unreadCountPromise = ValuePromise<Int>(0, ignoreRepeated: true)
    private let unreadCountDisposable = MetaDisposable()
    /// A bot being started (startBot), until the request ends.
    private(set) var isStartingBot = false
    private let startBotDisposable = MetaDisposable()

    /// How the last join ended (join()); main queue.
    var joinResult: Signal<Dialog2k17JoinResult, NoError> {
        return self.joinResultPipe.signal()
    }
    private let joinResultPipe = ValuePipe<Dialog2k17JoinResult>()
    /// A join was asked for and has not ended yet.
    private(set) var isJoining = false

    /// `threadId`: a forum's topic (its dialog: the topic's messages, sending, reading and typing), else nil.
    /// `isMonoforum`: `peerId` is a channel's direct messages, opened by a subscriber.
    init(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64? = nil, isMonoforum: Bool = false) {
        self.context = context
        self.peerId = peerId
        self.threadId = threadId
        self.isMonoforum = isMonoforum
        self.isGroup = !isMonoforum && dialogHistory2k17IsGroup(peerId)
        self.membershipAllowsReading = !self.isGroup
        if let threadId {
            // As Telegram's chat opens a forum topic (its location before the thread's info is fetched).
            self.chatLocation = .replyThread(message: ChatReplyThreadMessage(peerId: peerId, threadId: threadId, channelMessageId: nil, isChannelPost: false, isForumPost: true, isMonoforumPost: false, maxMessage: nil, maxReadIncomingMessageId: nil, maxReadOutgoingMessageId: nil, unreadCount: 0, initialFilledHoles: IndexSet(), initialAnchor: .automatic, isNotAvailable: false))
            self.activitySpace = PeerActivitySpace(peerId: peerId, category: .thread(threadId))
        } else {
            self.chatLocation = .peer(id: peerId)
            self.activitySpace = PeerActivitySpace(peerId: peerId, category: .global)
        }
        self.viewCountClientId = dialogHistory2k17NextViewCountClientId
        dialogHistory2k17NextViewCountClientId += 1
        let state = Dialog2k17State()
        self.currentState = state
        self.statePromise = ValuePromise(state, ignoreRepeated: true)
        // The bar's first value is the stored peer's, not an empty one.
        self.headerPromise = ValuePromise(ignoreRepeated: true)
    }

    deinit {
        self.initialDisposable.dispose()
        self.historyDisposable.dispose()
        self.readGateDisposable.dispose()
        self.typingDisposable.dispose()
        self.headerDisposable.dispose()
        self.keepUpdatedDisposable.dispose()
        self.unreadCountDisposable.dispose()
        self.startBotDisposable.dispose()
        if self.isReportingTyping {
            self.context.account.updateLocalInputActivity(peerId: self.activitySpace, activity: .typingText, isPresent: false)
        }
    }

    // MARK: Interface

    /// Reads the history, the bar's data and the chat's read gate, keeps the peer updated. Idempotent.
    func start() {
        if self.isStarted {
            return
        }
        self.isStarted = true

        self.keepUpdatedDisposable.set(self.context.engine.peers.keepPeerUpdated(id: self.peerId, forceUpdate: true).start())
        self.subscribeHeader()
        self.subscribeReadGate()
        self.subscribeTyping()
        self.subscribeUnreadCount()

        // The first window: around the message to show if there is one by then (showMessage), else around the message
        // of interest when the chat (the topic) has unread messages, else the newest ones. The stored peer says first
        // whether it is a channel, whose rows are drawn differently.
        let engine = self.context.engine
        let hasUnread: Signal<Bool, NoError>
        if let threadId = self.threadId {
            hasUnread = engine.data.get(TelegramEngine.EngineData.Item.Messages.ThreadInfo(peerId: self.peerId, threadId: threadId))
            |> map { info -> Bool in
                return (info?.incomingUnreadCount ?? 0) > 0
            }
        } else {
            hasUnread = engine.data.get(TelegramEngine.EngineData.Item.Messages.PeerReadCounters(id: self.peerId))
            |> map { counters -> Bool in
                return counters.count > 0
            }
        }
        self.initialDisposable.set((combineLatest(engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: self.peerId)), hasUnread)
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] peer, hasUnread in
            guard let self, self.generation == 0 else {
                return
            }
            if dialogHistory2k17IsBroadcast(peer) {
                self.isBroadcast = true
            }
            if let pendingFocus = self.pendingFocus {
                self.window = .aroundId(pendingFocus.id)
            } else {
                self.window = hasUnread ? .interest : .tail(count: DialogHistory2k17Limits.windowCount)
            }
            self.subscribeHistory()
        }))
    }

    /// Older messages above the first row: the tail grows by a page, a window moves to the oldest message shown. Asked
    /// while a window is coming in, it is done once that window is in. Nothing when nothing older exists, or while the
    /// view tracker fills the hole above.
    func loadOlder() {
        guard self.hasLoaded, !self.isOlderRequested else {
            return
        }
        guard let page = self.page, !page.isLoading else {
            self.wantsOlder = true
            return
        }
        self.wantsOlder = false
        guard page.edges.hasStoredEarlier || page.edges.holeEarlier, let oldest = page.oldestIndex else {
            return
        }
        switch self.window {
        case let .tail(count):
            // A tail not full yet: the hole above it is being filled.
            guard page.entryCount >= count else {
                return
            }
            if count < DialogHistory2k17Limits.tailMaxCount {
                self.window = .tail(count: min(count + DialogHistory2k17Limits.windowCount, DialogHistory2k17Limits.tailMaxCount))
            } else {
                self.window = .around(oldest)
            }
        case .interest, .aroundId:
            self.window = .around(oldest)
        case let .around(anchor):
            if anchor == oldest {
                return
            }
            self.window = .around(oldest)
        }
        self.isOlderRequested = true
        self.isNewerRequested = false
        self.subscribeHistory()
        self.updateState()
    }

    /// Newer messages below the last row (`canLoadNewer`): the window moves to the newest message shown. Asked while a
    /// window is coming in, it is done once that window is in.
    func loadNewer() {
        guard self.hasLoaded, !self.isNewerRequested, !self.window.isTail else {
            return
        }
        guard let page = self.page, !page.isLoading else {
            self.wantsNewer = true
            return
        }
        self.wantsNewer = false
        guard page.edges.hasStoredLater || page.edges.holeLater, let newest = page.newestIndex else {
            return
        }
        if case let .around(anchor) = self.window, anchor == newest {
            return
        }
        self.window = .around(newest)
        self.isNewerRequested = true
        self.isOlderRequested = false
        self.subscribeHistory()
        self.updateState()
    }

    /// Back to the newest messages (after sending while the window is far back, or the list asks for it). Nothing when
    /// the rows already follow the chat's tail.
    func jumpToBottom() {
        guard !self.window.isTail else {
            return
        }
        // A message still to be shown is given up: the newest ones are.
        self.pendingFocus = nil
        self.moveWindow(to: .tail(count: DialogHistory2k17Limits.windowCount))
    }

    /// Shows the message `id` of this chat (of this topic for a topic's dialog): the state's `focus` gets its row (a new
    /// `serial`), at once when the rows have it, else once Telegram's window around the message is in (the rows shown
    /// stay until then; asked before start() has read the chat, the dialog's first window is that one). Older and newer
    /// messages page from there; at the newest ones the rows follow the chat's tail again. A message that has no row
    /// (deleted, or hidden as Telegram's chat hides it) is shown by the row at its place.
    func showMessage(_ id: EngineMessage.Id) {
        if self.generation == 0 {
            // start() has not asked for the first window yet: it asks for the one around the message.
            self.pendingFocus = DialogHistory2k17PendingFocus(id: id, isWindowIn: false, anchorIndex: nil)
            return
        }
        if self.hasLoaded, dialogHistory2k17FocusRow(self.currentState.items, id: id, anchorIndex: nil) != nil {
            // The rows have it: the list goes to it where it is.
            self.pendingFocus = DialogHistory2k17PendingFocus(id: id, isWindowIn: true, anchorIndex: nil)
            self.updateState()
            return
        }
        self.pendingFocus = DialogHistory2k17PendingFocus(id: id, isWindowIn: false, anchorIndex: nil)
        self.moveWindow(to: .aroundId(id))
    }

    /// Reads `window` from now on, nothing asked for older or newer messages; the rows shown stay until it is in.
    private func moveWindow(to window: DialogHistory2k17Window) {
        self.window = window
        self.isOlderRequested = false
        self.isNewerRequested = false
        self.wantsOlder = false
        self.wantsNewer = false
        self.subscribeHistory()
        self.updateState()
    }

    /// Sends `text` (with its formatting `entities`, UTF-16 ranges) as Telegram's chat sends it: links, mentions and
    /// hashtags found in it, in parts of 4096, as an answer to `replyTo` (when it is a sent message of this chat). It
    /// shows at once as the account's pending message. In a channel it is posted as the channel; in a forum topic it goes
    /// to the topic (as Telegram's chat sends there: an answer to the topic's root unless to `replyTo`). Nothing for a
    /// text of white space only, nor while the account cannot write here (the bar's `composer` is not `.allowed`) or slow
    /// mode holds it back (the bar's `slowMode`: the screen says so).
    func send(text: String, entities: [MessageTextEntity], replyTo: EngineMessage.Id?) {
        guard self.currentHeader.composer == .allowed, self.currentHeader.slowMode == nil else {
            return
        }
        let parts = dialogHistory2k17Parts(text, entities: entities, limit: DialogHistory2k17Limits.maxTextLength)
        if parts.isEmpty {
            return
        }
        // A message being sent has no id the server knows.
        var replySubject: EngineMessageReplySubject?
        if let replyTo, replyTo.peerId == self.peerId, replyTo.namespace == Namespaces.Message.Cloud {
            replySubject = EngineMessageReplySubject(messageId: replyTo, quote: nil, innerSubject: nil)
        } else if let threadId = self.threadId {
            // The topic's root (chatReplyThreadSendDefaults): the server puts the message in the topic.
            replySubject = EngineMessageReplySubject(messageId: EngineMessage.Id(peerId: self.peerId, namespace: Namespaces.Message.Cloud, id: Int32(clamping: threadId)), quote: nil, innerSubject: nil)
        }
        var messages: [EnqueueMessage] = []
        for part in parts {
            var attributes: [EngineMessage.Attribute] = []
            let partEntities = generateTextEntities(part.text, enabledTypes: .all, currentEntities: part.entities)
            if !partEntities.isEmpty {
                attributes.append(TextEntitiesMessageAttribute(entities: partEntities))
            }
            // The topic's id too, so that the pending message shows in the topic before the root is stored.
            messages.append(.message(text: part.text, attributes: attributes, inlineStickers: [:], mediaReference: nil, threadId: self.threadId, replyToMessageId: replySubject, replyToStoryId: nil, localGroupingKey: nil, correlationId: nil, bubbleUpEmojiOrStickersets: []))
        }

        self.typingPromise.set(.single(false))
        if self.currentState.canLoadNewer {
            self.jumpToBottom()
        }
        self.sentCount += 1
        let _ = enqueueMessages(account: self.context.account, peerId: self.peerId, messages: messages).start()
        self.updateState()
    }

    /// Sends a failed message (an album's failed messages) again; it goes to the bottom. Nothing while the account
    /// cannot write here, or while slow mode holds it back (the server would refuse it).
    func resend(_ message: Dialog2k17Message) {
        let ids = message.album.filter({ $0.flags.contains(.Failed) }).map { $0.id }
        if ids.isEmpty || self.currentHeader.composer != .allowed || self.currentHeader.slowMode != nil {
            return
        }
        if self.currentState.canLoadNewer {
            self.jumpToBottom()
        }
        self.sentCount += 1
        let _ = resendMessages(account: self.context.account, messageIds: ids).start()
        self.updateState()
    }

    /// Whether "delete for both" ("for everyone" in a group) is allowed for every message given
    /// (chatAvailableMessageActions: in a person's chat by Telegram's limits; in a basic group the account's own messages,
    /// or any as its creator or admin; in a supergroup its own, or any with the right to delete messages); never for a
    /// message not sent yet. Main queue.
    func canDeleteForEveryone(_ messages: [Dialog2k17Message]) -> Signal<Bool, NoError> {
        let ids = messages.flatMap { $0.album.map { $0.id } }
        if ids.isEmpty || ids.contains(where: { $0.namespace != Namespaces.Message.Cloud }) {
            return .single(false)
        }
        return self.context.sharedContext.chatAvailableMessageActions(engine: self.context.engine, accountPeerId: self.context.account.peerId, messageIds: Set(ids), keepUpdated: false)
        |> map { actions -> Bool in
            return actions.options.contains(.deleteGlobally) && !actions.disableDelete
        }
        |> take(1)
        |> deliverOnMainQueue
    }

    /// Whether "delete for me" is allowed for every message given (chatAvailableMessageActions' `.deleteLocally`): in a
    /// person's chat and a basic group always; in a supergroup or a channel never for a sent message (Telegram offers
    /// only "for everyone" there, see canDeleteForEveryone); always for a message not sent yet (it is only dropped).
    /// With neither allowed (a channel's posts for a subscriber), the sheet has no «Удалить». Main queue.
    func canDeleteForMe(_ messages: [Dialog2k17Message]) -> Signal<Bool, NoError> {
        let ids = messages.flatMap { $0.album.map { $0.id } }.filter { $0.namespace == Namespaces.Message.Cloud }
        if messages.isEmpty {
            return .single(false)
        }
        if ids.isEmpty {
            return .single(true)
        }
        return self.context.sharedContext.chatAvailableMessageActions(engine: self.context.engine, accountPeerId: self.context.account.peerId, messageIds: Set(ids), keepUpdated: false)
        |> map { actions -> Bool in
            return actions.options.contains(.deleteLocally) && !actions.disableDelete
        }
        |> take(1)
        |> deliverOnMainQueue
    }

    /// Deletes the messages (every album's messages): for the account only, or for both sides. A message not sent yet
    /// is only dropped.
    func delete(_ messages: [Dialog2k17Message], forEveryone: Bool) {
        let ids = messages.flatMap { $0.album.map { $0.id } }
        if ids.isEmpty {
            return
        }
        let cloudIds = ids.filter { $0.namespace == Namespaces.Message.Cloud }
        let otherIds = ids.filter { $0.namespace != Namespaces.Message.Cloud }
        if forEveryone && !cloudIds.isEmpty {
            let _ = self.context.engine.messages.deleteMessagesInteractively(messageIds: cloudIds, type: .forEveryone).start()
            if !otherIds.isEmpty {
                let _ = self.context.engine.messages.deleteMessagesInteractively(messageIds: otherIds, type: .forLocalPeer).start()
            }
        } else {
            let _ = self.context.engine.messages.deleteMessagesInteractively(messageIds: ids, type: .forLocalPeer).start()
        }
    }

    /// The messages now on screen: the newest of them marks the chat read up to it, while the screen is active (and
    /// the account is a member). Their views are counted and fetched, with their comment counts, as a channel's chat
    /// does for the posts it shows.
    func setVisible(_ ids: [EngineMessage.Id]) {
        self.visibleIds = Set(ids)
        self.updateViewCountsIfPossible()
        self.readVisibleIfPossible()
    }

    /// The screen appeared (true) or disappeared (false); read marking also needs the app in the foreground and
    /// `chatReadsHeld` off. The account stops showing as typing when the screen goes.
    func setActive(_ active: Bool) {
        self.isActive = active
        if !active {
            self.typingPromise.set(.single(false))
            // Counted again when the screen comes back (the tracker asks again for a newer client only after a while).
            self.viewCountReportedIds.removeAll()
        }
        self.updateViewCountsIfPossible()
        self.readVisibleIfPossible()
    }

    /// The composer's text changed: the account shows as typing until 4 s after the last change, or until the text is
    /// empty, as Telegram's input panel reports it (in a forum topic, in the topic). Never while the account cannot
    /// write here, nor in a channel (it posts as the channel).
    func composerTextChanged(isEmpty: Bool) {
        if isEmpty || self.currentHeader.composer != .allowed || self.isBroadcast {
            self.typingPromise.set(.single(false))
        } else {
            self.typingPromise.set(.single(true)
            |> then(
                .single(false)
                |> delay(DialogHistory2k17Limits.typingTimeout, queue: Queue.mainQueue())
            ))
        }
    }

    /// Joins the group or channel (composer `.join`): «Вступить в беседу» / «Подписаться», as Telegram's chat joins
    /// (engine.peers.joinChannel, no invite hash). The composer follows the membership once the peer says the account
    /// is in; a group that approves its members gets a request and the bar stays. How it ended comes on `joinResult`.
    /// The join goes on if the screen closes meanwhile: the user asked for it.
    func join() {
        guard !self.isJoining, self.currentHeader.composer == .join else {
            return
        }
        self.isJoining = true
        var didComplete = false
        let complete: (Dialog2k17JoinResult) -> Void = { [weak self] result in
            if didComplete {
                return
            }
            didComplete = true
            guard let self else {
                return
            }
            self.isJoining = false
            if case .joined = result {
                // The full info again (member count, slow mode…), as a non-member's may be missing.
                self.keepUpdatedDisposable.set(self.context.engine.peers.keepPeerUpdated(id: self.peerId, forceUpdate: true).start())
            }
            self.joinResultPipe.putNext(result)
        }
        let _ = (self.context.engine.peers.joinChannel(peerId: self.peerId, hash: nil)
        |> deliverOnMainQueue).startStandalone(next: { result in
            switch result {
            case .joined:
                complete(.joined)
            case let .webView(webView):
                complete(.webView(webView))
            }
        }, error: { error in
            switch error {
            case .inviteRequestSent:
                complete(.inviteRequestSent)
            case .tooMuchJoined:
                complete(.tooMuchJoined)
            case .tooMuchUsers:
                complete(.tooMuchUsers)
            case .generic:
                complete(.failed)
            }
        }, completed: {
            // A join that ends without an answer did not happen.
            complete(.failed)
        })
    }

    /// Starts the bot as Telegram's chat does on its «Start» (ChatControllerImpl.startBot): its /start (the engine's
    /// requestStartBot without a parameter), after unblocking it first when the account blocked it (Telegram's chat
    /// unblocks and starts again). The message shows as the account's own; the list goes to the bottom. Once at a time.
    func startBot(unblock: Bool) {
        if self.isStartingBot {
            return
        }
        self.isStartingBot = true
        let engine = self.context.engine
        let botPeerId = self.peerId
        let start: Signal<Void, NoError> = engine.messages.requestStartBot(botPeerId: botPeerId, payload: nil)
        let signal: Signal<Void, NoError>
        if unblock {
            signal = engine.privacy.requestUpdatePeerIsBlocked(peerId: botPeerId, isBlocked: false)
            |> then(start)
        } else {
            signal = start
        }
        if self.currentState.canLoadNewer {
            self.jumpToBottom()
        }
        self.sentCount += 1
        self.updateState()
        self.startBotDisposable.set((signal
        |> deliverOnMainQueue).start(completed: { [weak self] in
            self?.isStartingBot = false
        }))
    }

    /// Mutes the chat (a forum topic: the topic) for good, or unmutes it, by what the bar shows now (as the profile's
    /// «Уведомления»; a channel's «Выключить уведомления» / «Включить уведомления»).
    func toggleMuted() {
        let muteInterval: Int32 = self.currentHeader.isMuted ? 0 : Int32.max
        let _ = self.context.engine.peers.updatePeerMuteSetting(peerId: self.peerId, threadId: self.threadId, muteInterval: muteInterval).start()
    }

    // MARK: The history

    /// Follows the current window (the previous subscription ends; the rows shown stay until the new one has its own).
    private func subscribeHistory() {
        self.initialDisposable.set(nil)
        self.generation += 1
        let generation = self.generation
        self.page = nil

        let peerId = self.peerId
        let threadId = self.threadId
        let isThread = threadId != nil
        let calendar = Calendar.current
        let account = self.context.account
        // A forum topic's messages: the chat's history of that thread (its read state is the topic's).
        let input = self.context.chatLocationInput(for: self.chatLocation, contextHolder: self.holder)
        let views = switch self.window {
        case .interest:
            account.viewTracker.aroundMessageOfInterestHistoryViewForLocation(input, count: DialogHistory2k17Limits.windowCount)
        case let .around(index):
            account.viewTracker.aroundMessageHistoryViewForLocation(input, index: .message(index), anchorIndex: .message(index), count: DialogHistory2k17Limits.windowCount, fixedCombinedReadStates: nil)
        case let .aroundId(id):
            // As Telegram's chat opens at a message (ChatHistoryViewForLocation's initial search).
            account.viewTracker.aroundIdMessageHistoryViewForLocation(input, count: DialogHistory2k17Limits.windowCount, ignoreRelatedChats: false, messageId: id)
        case let .tail(count):
            account.viewTracker.aroundMessageHistoryViewForLocation(input, index: .upperBound, anchorIndex: .upperBound, count: count, fixedCombinedReadStates: nil)
        }
        let waitsForSurroundings: Bool
        if case .aroundId = self.window {
            waitsForSurroundings = true
        } else {
            waitsForSurroundings = false
        }

        let pages = views
        |> map { history -> DialogHistory2k17Page in
            let view = history.0
            var anchorIndex: EngineMessage.Index?
            if case let .message(index) = view.anchorIndex {
                anchorIndex = index
            }
            var isLoading = view.isLoading
            if waitsForSurroundings && !isLoading && !view.entries.isEmpty {
                // Telegram's rule for a chat opened at a message: the window is not shown while holes reach into the
                // messages around it (half a window on each side), which the view tracker is filling.
                var targetIndex = 0
                for i in 0 ..< view.entries.count {
                    if view.anchorIndex.isLessOrEqual(to: view.entries[i].index) {
                        targetIndex = i
                        break
                    }
                }
                let half = DialogHistory2k17Limits.windowCount / 2
                let minIndex = max(0, targetIndex - half)
                let maxIndex = min(view.entries.count, targetIndex + half)
                if (minIndex == 0 && view.holeEarlier) || (maxIndex == view.entries.count && view.holeLater) {
                    isLoading = true
                }
            }
            // The chat's live read state, reduced to what the rows need.
            var isIncomingRead: (EngineMessage.Index) -> Bool = { _ in true }
            if case let .peer(states)? = view.transientReadStates, let state = states[peerId] {
                isIncomingRead = { index in
                    return state.isIncomingMessageIndexRead(index)
                }
            }
            var days = DialogHistory2k17Days(calendar: calendar)
            var entries: [DialogHistory2k17Entry] = []
            entries.reserveCapacity(view.entries.count)
            for entry in view.entries {
                let message = EngineMessage(entry.message)
                if dialogHistory2k17IsHidden(message, isThread: isThread) {
                    continue
                }
                let isIncoming = message.flags.contains(.Incoming)
                entries.append(DialogHistory2k17Entry(
                    message: message,
                    isReadByPeer: !isIncoming && entry.isRead,
                    isUnreadIncoming: isIncoming && !isIncomingRead(message.index),
                    dayStart: days.dayStart(message.timestamp)
                ))
            }
            // A bot's reply keyboard, as Telegram's chat takes it (ChatHistoryListNode): a topic's only from the topic.
            var keyboardMessage = view.topTaggedMessages.first.map { EngineMessage($0) }
            if let threadId, keyboardMessage?.threadId != threadId {
                keyboardMessage = nil
            }
            let edges = DialogHistory2k17Edges(
                hasStoredEarlier: view.earlierId != nil,
                holeEarlier: view.holeEarlier,
                hasStoredLater: view.laterId != nil,
                holeLater: view.holeLater
            )
            return DialogHistory2k17Page(
                generation: generation,
                entries: entries,
                entryCount: view.entries.count,
                oldestIndex: view.entries.first?.index,
                newestIndex: view.entries.last?.index,
                isLoading: isLoading,
                edges: edges,
                maxReadIndex: view.maxReadIndex,
                anchorIndex: anchorIndex,
                keyboardMessage: keyboardMessage
            )
        }
        self.historyDisposable.set((pages
        |> deliverOnMainQueue).start(next: { [weak self] page in
            self?.pageUpdated(page)
        }))
    }

    private func pageUpdated(_ page: DialogHistory2k17Page) {
        guard page.generation == self.generation else {
            return
        }
        let previous = self.page
        self.page = page
        if !page.isLoading {
            // (A window coming in may not know the keyboard yet: the last one known stays until it is in.)
            self.replyKeyboardPromise.set(page.keyboardMessage.flatMap { Dialog2k17ReplyKeyboard(message: $0) })
        }

        // A window coming in: the rows shown stay as they are (none yet on the first one).
        if page.isLoading {
            self.updateState()
            return
        }
        self.isOlderRequested = false
        self.isNewerRequested = false

        // New messages slide a full tail: its oldest ones drop out. What was loaded stays, so the tail grows by the
        // messages that came, and the ones that dropped stay shown until it is in.
        if case let .tail(count) = self.window, let previous, !previous.isLoading, page.entryCount >= count, count < DialogHistory2k17Limits.tailMaxCount, let previousOldest = previous.oldestIndex, let previousNewest = previous.newestIndex, let oldest = page.oldestIndex, oldest > previousOldest {
            let arrived = page.entries.filter({ $0.message.index > previousNewest }).count
            if arrived > 0 {
                self.entries = self.entries.filter({ $0.message.index < oldest }) + page.entries
                self.window = .tail(count: min(count + arrived, DialogHistory2k17Limits.tailMaxCount))
                self.subscribeHistory()
                self.updateState()
                self.readVisibleIfPossible()
                return
            }
        }

        self.entries = page.entries
        self.edges = page.edges
        var isAroundMessageToShow = false
        if case let .aroundId(id) = self.window, var pendingFocus = self.pendingFocus, pendingFocus.id == id {
            // The window around the message to show is in: its row is known now (updateState).
            isAroundMessageToShow = true
            pendingFocus.isWindowIn = true
            pendingFocus.anchorIndex = page.anchorIndex
            self.pendingFocus = pendingFocus
        }
        if !self.hasLoaded {
            self.hasLoaded = true
            // A dialog opened at a message starts there, not at its first unread one.
            self.initialMaxReadIndex = isAroundMessageToShow ? nil : page.maxReadIndex
        }

        // A window that reaches the newest message goes on as the tail, with the same messages, so that new ones come.
        if !self.window.isTail && !page.edges.hasStoredLater && !page.edges.holeLater {
            self.window = .tail(count: max(page.entryCount, DialogHistory2k17Limits.windowCount))
            self.wantsNewer = false
            self.subscribeHistory()
        }
        self.updateState()
        self.readVisibleIfPossible()

        // What the list asked for while this window was coming in (none of it when another one is coming in now).
        if self.page?.generation == page.generation {
            if self.wantsOlder {
                self.loadOlder()
            } else if self.wantsNewer {
                self.loadNewer()
            }
        }
    }

    /// Publishes now.
    private func updateState() {
        var state = Dialog2k17State()
        state.sentCount = self.sentCount
        if self.hasLoaded {
            state.phase = .loaded
            let hasOlder = self.edges.hasStoredEarlier || self.edges.holeEarlier
            // The tail (or a jump to it) has nothing newer to load.
            let hasNewer = !self.window.isTail && (self.edges.hasStoredLater || self.edges.holeLater)

            var entries = self.entries[...]
            // An album cut by an edge of the window waits for its other messages.
            if hasOlder, let groupingKey = entries.first?.message.groupingKey {
                while let first = entries.first, first.message.groupingKey == groupingKey {
                    entries.removeFirst()
                }
            }
            if hasNewer, let groupingKey = entries.last?.message.groupingKey {
                while let last = entries.last, last.message.groupingKey == groupingKey {
                    entries.removeLast()
                }
            }
            state.items = dialogHistory2k17Items(Array(entries), startsAtFirstMessage: !hasOlder, isGroup: self.isGroup, isBroadcast: self.isBroadcast)
            state.canLoadOlder = hasOlder
            // (Older history not stored right above the rows is being filled by the view tracker.)
            state.isLoadingOlder = self.isOlderRequested || (hasOlder && self.wantsOlder) || (!self.edges.hasStoredEarlier && self.edges.holeEarlier)
            state.canLoadNewer = hasNewer

            if !self.isInitialTargetResolved {
                self.isInitialTargetResolved = true
                if let maxReadIndex = self.initialMaxReadIndex {
                    self.initialScrollTarget = dialogHistory2k17FirstUnread(state.items, after: maxReadIndex)
                }
            }
            state.initialScrollTarget = self.initialScrollTarget

            // The message to show, once the rows have its surroundings: its row, a new jump.
            if let pendingFocus = self.pendingFocus, pendingFocus.isWindowIn {
                self.pendingFocus = nil
                if let stableId = dialogHistory2k17FocusRow(state.items, id: pendingFocus.id, anchorIndex: pendingFocus.anchorIndex) {
                    self.focusSerial += 1
                    self.focus = Dialog2k17Focus(stableId: stableId, serial: self.focusSerial)
                }
            }
            state.focus = self.focus
        }
        self.currentState = state
        self.statePromise.set(state)
    }

    // MARK: Reading

    /// The app's part of the read gate, as Telegram's chat has it: in the foreground, and no tapped notification
    /// holding chat reads (it may be opening another chat).
    private func subscribeReadGate() {
        let bindings = self.context.sharedContext.applicationBindings
        self.readGateDisposable.set((combineLatest(bindings.applicationInForeground, bindings.chatReadsHeld)
        |> map { inForeground, chatReadsHeld -> Bool in
            return inForeground && !chatReadsHeld
        }
        |> distinctUntilChanged
        |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else {
                return
            }
            self.appAllowsReading = value
            self.readVisibleIfPossible()
        }))
    }

    /// Marks the chat read up to the newest sent message on screen, when that is newer than the last one read from here,
    /// and the reactions and the mentions of the account on screen seen.
    private func readVisibleIfPossible() {
        guard self.isActive, self.appAllowsReading, self.membershipAllowsReading, !self.visibleIds.isEmpty else {
            return
        }
        if self.context.sharedContext.immediateExperimentalUISettings.skipReadHistory || self.context.account.isSupportUser {
            return
        }
        var newest: EngineMessage.Index?
        var unseenReactionIds = Set<EngineMessage.Id>()
        var visibleUnseenReactionIds = Set<EngineMessage.Id>()
        var unseenMentionIds = Set<EngineMessage.Id>()
        var visibleUnseenMentionIds = Set<EngineMessage.Id>()
        for entry in self.entries {
            let message = entry.message
            guard message.id.namespace == Namespaces.Message.Cloud else {
                continue
            }
            let hasUnseenReactions = message.attributes.contains(where: { ($0 as? ReactionsMessageAttribute)?.hasUnseen == true })
            if hasUnseenReactions {
                unseenReactionIds.insert(message.id)
            }
            // A mention of the account not seen yet, as the unread mentions counter has it (Telegram's chat history).
            let hasUnseenMention = message.attributes.contains(where: { attribute in
                if let attribute = attribute as? ConsumablePersonalMentionMessageAttribute {
                    return !attribute.consumed && !attribute.pending
                }
                return false
            })
            if hasUnseenMention {
                unseenMentionIds.insert(message.id)
            }
            guard self.visibleIds.contains(message.id) else {
                continue
            }
            if hasUnseenMention {
                visibleUnseenMentionIds.insert(message.id)
            }
            if let current = newest {
                if message.index > current {
                    newest = message.index
                }
            } else {
                newest = message.index
            }
            if hasUnseenReactions {
                visibleUnseenReactionIds.insert(message.id)
            }
        }

        if let newest {
            if let readUpToIndex = self.readUpToIndex, newest <= readUpToIndex {
            } else {
                self.readUpToIndex = newest
                self.context.applyMaxReadIndex(for: self.chatLocation, contextHolder: self.holder, messageIndex: newest)
            }
        }

        // A message whose reactions are seen may get new ones later: it is forgotten once it shows none unseen.
        self.reactionsMarkedIds.formIntersection(unseenReactionIds)
        let reactionIds = visibleUnseenReactionIds.subtracting(self.reactionsMarkedIds)
        if !reactionIds.isEmpty {
            self.reactionsMarkedIds.formUnion(reactionIds)
            self.context.account.viewTracker.updateMarkReactionsAndVotesSeenForMessageIds(messageIds: reactionIds)
        }

        // Likewise a mention: forgotten once it shows as seen.
        self.mentionsMarkedIds.formIntersection(unseenMentionIds)
        let mentionIds = visibleUnseenMentionIds.subtracting(self.mentionsMarkedIds)
        if !mentionIds.isEmpty {
            self.mentionsMarkedIds.formUnion(mentionIds)
            self.context.account.viewTracker.updateMarkMentionsSeenForMessageIds(messageIds: mentionIds)
        }
    }

    /// The posts on screen that show views or comments (Telegram's rule: a sent message with a view count or a replies
    /// attribute) and were not on screen before: their views are counted and fetched again (messages.getMessagesViews
    /// with increment, which brings the comment counts too), at most every 30 s each (the tracker's limit), while the
    /// screen is shown.
    private func updateViewCountsIfPossible() {
        guard self.isActive, self.isGroup else {
            return
        }
        var ids = Set<EngineMessage.Id>()
        for entry in self.entries {
            let message = entry.message
            guard message.id.namespace == Namespaces.Message.Cloud, self.visibleIds.contains(message.id) else {
                continue
            }
            if message.attributes.contains(where: { $0 is ViewCountMessageAttribute || $0 is ReplyThreadMessageAttribute }) {
                ids.insert(message.id)
            }
        }
        let added = ids.subtracting(self.viewCountReportedIds)
        self.viewCountReportedIds = ids
        if !added.isEmpty {
            self.context.account.viewTracker.updateViewCountForMessageIds(messageIds: added, clientId: self.viewCountClientId)
        }
    }

    // MARK: Typing

    private func subscribeTyping() {
        let space = self.activitySpace
        self.typingDisposable.set((self.typingPromise.get()
        |> deliverOnMainQueue).start(next: { [weak self] value in
            guard let self else {
                return
            }
            self.isReportingTyping = value
            self.context.account.updateLocalInputActivity(peerId: space, activity: .typingText, isPresent: value)
        }))
    }

    // MARK: The unread count

    /// The chat's (the topic's) unread incoming messages, as its chat list badge counts them.
    private func subscribeUnreadCount() {
        let engine = self.context.engine
        let count: Signal<Int, NoError>
        if let threadId = self.threadId {
            count = engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.ThreadInfo(peerId: self.peerId, threadId: threadId))
            |> map { info -> Int in
                return max(0, Int(info?.incomingUnreadCount ?? 0))
            }
        } else {
            count = engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.PeerReadCounters(id: self.peerId))
            |> map { counters -> Int in
                return max(0, Int(counters.count))
            }
        }
        self.unreadCountDisposable.set((count
        |> distinctUntilChanged
        |> deliverOnMainQueue).start(next: { [weak self] value in
            self?.unreadCountPromise.set(value)
        }))
    }

    // MARK: The bar

    /// Watches the bar's data: a person's, a group's, or a channel's direct messages'.
    private func subscribeHeader() {
        if self.isMonoforum {
            self.subscribeMonoforumHeader()
        } else if self.isGroup {
            self.subscribeGroupHeader()
        } else {
            self.subscribePersonHeader()
        }
    }

    /// A channel's direct messages: the chat (its notification settings, the groups' default, as Telegram files it), the
    /// channel it belongs to (the bar's name and avatar) and whether someone of the channel types in it (anyone but the
    /// account: the channel writes there through its admins).
    private func subscribeMonoforumHeader() {
        let peerId = self.peerId
        let accountPeerId = self.context.account.peerId
        let engine = self.context.engine
        let typing = self.context.account.peerInputActivities(peerId: self.activitySpace)
        |> map { activities -> Bool in
            for (activityPeerId, activity) in activities {
                if activityPeerId != accountPeerId && dialogHistory2k17IsTyping(activity) {
                    return true
                }
            }
            return false
        }
        |> distinctUntilChanged

        let peerAndChannel = engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> mapToSignal { peer -> Signal<(EnginePeer?, EnginePeer?), NoError> in
            guard case let .channel(channel)? = peer, let linkedMonoforumId = channel.linkedMonoforumId else {
                return .single((peer, nil))
            }
            return engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: linkedMonoforumId))
            |> map { mainChannel -> (EnginePeer?, EnginePeer?) in
                return (peer, mainChannel)
            }
        }

        self.headerDisposable.set((combineLatest(
            peerAndChannel,
            engine.data.subscribe(
                TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
                TelegramEngine.EngineData.Item.NotificationSettings.Global()
            ),
            typing
        )
        |> deliverOnMainQueue).start(next: { [weak self] peers, settings, isTyping in
            guard let self else {
                return
            }
            let (notificationSettings, globalSettings) = settings
            self.headerValues = DialogHistory2k17HeaderValues(
                peer: peers.0,
                presence: nil,
                muteState: notificationSettings.muteState,
                chatsNotify: globalSettings.groupChats.enabled,
                isTyping: isTyping,
                displayPeer: peers.1
            )
            self.updateHeader()
        }))
    }

    /// Watches the person, their presence, the chat's notification settings (and the private chats' default) and
    /// their typing.
    private func subscribePersonHeader() {
        let peerId = self.peerId
        let typing = self.context.account.peerInputActivities(peerId: PeerActivitySpace(peerId: peerId, category: .global))
        |> map { activities -> Bool in
            for (activityPeerId, activity) in activities {
                if activityPeerId == peerId && dialogHistory2k17IsTyping(activity) {
                    return true
                }
            }
            return false
        }
        |> distinctUntilChanged

        self.headerDisposable.set((combineLatest(
            self.context.engine.data.subscribe(
                TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
                TelegramEngine.EngineData.Item.Peer.Presence(id: peerId),
                TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
                TelegramEngine.EngineData.Item.NotificationSettings.Global()
            ),
            typing
        )
        |> deliverOnMainQueue).start(next: { [weak self] data, isTyping in
            guard let self else {
                return
            }
            let (peer, presence, notificationSettings, globalSettings) = data
            self.headerValues = DialogHistory2k17HeaderValues(
                peer: peer,
                presence: presence,
                muteState: notificationSettings.muteState,
                chatsNotify: globalSettings.privateChats.enabled,
                isTyping: isTyping
            )
            self.updateHeader()
        }))
    }

    /// Watches the group or channel (the account's membership and rights in it), its member count (kept fresh by
    /// keepPeerUpdated), its notification settings (and the groups' or channels' default), the boosts that lift its
    /// default restrictions, its slow mode (the full info's interval and next time, the account's messages being sent),
    /// whether it is a channel's discussion group, who is typing in it (everyone but the account, each once, oldest
    /// first) and, for a forum topic, the topic (its title, whether it is closed, its own notification setting).
    private func subscribeGroupHeader() {
        let peerId = self.peerId
        let accountPeerId = self.context.account.peerId
        let engine = self.context.engine
        let typingPeers = self.context.account.peerInputActivities(peerId: self.activitySpace)
        |> map { activities -> [EnginePeer.Id] in
            var ids: [EnginePeer.Id] = []
            for (activityPeerId, activity) in activities {
                if activityPeerId != accountPeerId && dialogHistory2k17IsTyping(activity) && !ids.contains(activityPeerId) {
                    ids.append(activityPeerId)
                }
            }
            return ids
        }
        |> distinctUntilChanged
        |> mapToSignal { ids -> Signal<[EnginePeer], NoError> in
            if ids.isEmpty {
                return .single([])
            }
            return engine.data.get(EngineDataMap(ids.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) }))
            |> map { peers -> [EnginePeer] in
                return ids.compactMap { id -> EnginePeer? in
                    return peers[id] ?? nil
                }
            }
        }

        // Any message of the account being sent here, as Telegram's chat counts it for slow mode.
        let hasPendingMessages = self.context.account.pendingMessageManager.pendingMessageCount
        |> map { counts -> Bool in
            return (counts[peerId] ?? 0) != 0
        }
        |> distinctUntilChanged

        let thread: Signal<DialogHistory2k17ThreadValues?, NoError>
        if let threadId = self.threadId {
            thread = engine.data.subscribe(
                TelegramEngine.EngineData.Item.Peer.ThreadData(id: peerId, threadId: threadId),
                TelegramEngine.EngineData.Item.Peer.ThreadNotificationSettings(id: peerId, threadId: threadId)
            )
            |> map { data, notificationSettings -> DialogHistory2k17ThreadValues? in
                guard let data else {
                    return nil
                }
                return DialogHistory2k17ThreadValues(title: data.info.title, isClosed: data.isClosed, isOwnedByMe: data.isOwnedByMe, muteState: notificationSettings.muteState)
            }
        } else {
            thread = .single(nil)
        }

        self.headerDisposable.set((combineLatest(
            engine.data.subscribe(
                TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
                TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: peerId),
                TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
                TelegramEngine.EngineData.Item.NotificationSettings.Global(),
                TelegramEngine.EngineData.Item.Peer.BoostsToUnrestrict(id: peerId),
                TelegramEngine.EngineData.Item.Peer.AppliedBoosts(id: peerId),
                TelegramEngine.EngineData.Item.Peer.SlowmodeTimeout(id: peerId),
                TelegramEngine.EngineData.Item.Peer.SlowmodeValidUntilTimeout(id: peerId),
                TelegramEngine.EngineData.Item.Peer.LinkedDiscussionPeerId(id: peerId)
            ),
            typingPeers,
            hasPendingMessages,
            thread
        )
        |> deliverOnMainQueue).start(next: { [weak self] data, typingPeers, hasPendingMessages, thread in
            guard let self else {
                return
            }
            let (peer, participantCount, notificationSettings, globalSettings, boostsToUnrestrict, appliedBoosts, slowModeTimeout, slowModeValidUntil, linkedDiscussionPeerId) = data
            var bypassesDefaultRestrictions = false
            if let boostsToUnrestrict, boostsToUnrestrict > 0, let appliedBoosts, appliedBoosts >= boostsToUnrestrict {
                bypassesDefaultRestrictions = true
            }
            // A supergroup's linked peer is the channel it discusses.
            var isDiscussionGroup = false
            if case let .channel(channel)? = peer, case .group = channel.info, case let .known(linkedPeerId) = linkedDiscussionPeerId, linkedPeerId != nil {
                isDiscussionGroup = true
            }
            let isBroadcast = dialogHistory2k17IsBroadcast(peer)
            self.headerValues = DialogHistory2k17HeaderValues(
                peer: peer,
                presence: nil,
                muteState: notificationSettings.muteState,
                chatsNotify: isBroadcast ? globalSettings.channels.enabled : globalSettings.groupChats.enabled,
                isTyping: !typingPeers.isEmpty,
                participantCount: participantCount,
                typingPeers: typingPeers,
                bypassesDefaultRestrictions: bypassesDefaultRestrictions,
                slowModeTimeout: slowModeTimeout,
                slowModeValidUntil: slowModeValidUntil,
                hasPendingMessages: hasPendingMessages,
                isDiscussionGroup: isDiscussionGroup,
                thread: thread
            )
            // The rows of a channel are drawn differently (normally known before the first rows already).
            if peer != nil && isBroadcast != self.isBroadcast {
                self.isBroadcast = isBroadcast
                self.updateState()
            }
            self.updateHeader()
        }))
    }

    private func updateHeader() {
        let values = self.headerValues
        let now = Int32(Date().timeIntervalSince1970)
        var header = Dialog2k17Header()
        header.peer = values.peer
        header.presence = values.presence
        header.isTyping = values.isTyping
        header.displayPeer = values.displayPeer
        if self.isGroup {
            header.memberCount = dialogHistory2k17MemberCount(values.peer, participantCount: values.participantCount)
            header.typingPeers = values.typingPeers
            header.composer = dialogHistory2k17Composer(values, isThread: self.threadId != nil)
            header.threadTitle = values.thread?.title
            if header.composer == .allowed {
                header.slowMode = dialogHistory2k17SlowMode(values, now: now)
                if case let .until(until)? = header.slowMode {
                    self.scheduleHeaderRefresh(at: until)
                }
            }
        }
        // A topic on its default follows the forum, and a chat on its default the chats of its kind.
        var muteState = values.muteState
        if let threadMuteState = values.thread?.muteState, threadMuteState != .default {
            muteState = threadMuteState
        }
        switch muteState {
        case let .muted(until):
            header.isMuted = until > now
            if until > now && until < Int32.max {
                self.scheduleHeaderRefresh(at: until)
            }
        case .unmuted:
            header.isMuted = false
        case .default:
            header.isMuted = !values.chatsNotify
        }
        // The account no longer shows as typing where it can no longer write.
        if header.composer != .allowed && self.isReportingTyping {
            self.typingPromise.set(.single(false))
        }
        self.currentHeader = header
        self.headerPromise.set(header)

        // Reading follows the membership: a join lets the chat be read, from what is on screen.
        let membershipAllowsReading = !self.isGroup || (values.peer != nil && !dialogHistory2k17IsNonMember(values.peer))
        if membershipAllowsReading != self.membershipAllowsReading {
            self.membershipAllowsReading = membershipAllowsReading
            self.readVisibleIfPossible()
        }
    }

    /// Publishes the bar again at `time` (a timed mute's end, slow mode's end), once per time.
    private func scheduleHeaderRefresh(at time: Int32) {
        if self.headerRefreshTimes.contains(time) {
            return
        }
        self.headerRefreshTimes.insert(time)
        let delay = max(0.0, Double(time) - Date().timeIntervalSince1970) + 0.1
        Queue.mainQueue().after(delay, { [weak self] in
            guard let self else {
                return
            }
            self.headerRefreshTimes.remove(time)
            self.updateHeader()
        })
    }
}
