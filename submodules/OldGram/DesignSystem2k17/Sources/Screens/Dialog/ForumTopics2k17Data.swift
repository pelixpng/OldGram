import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramStringFormatting
import ChatListUI

// OldGram: the data of the 2к17 list of a forum's topics (ForumTopics2k17Screen), live:
// - the topics are the ones Telegram's own list of the forum shows (ChatListUI's view of the forum, `.forum` location:
//   the topics stored on the device, pinned ones first in their pinned order, then the newest first; while the view is
//   open Telegram fetches the topics it has not stored yet, page after page, so a forum with many topics fills in as
//   they come), each made into the reference's row look of the Messages tab (MessagesRowBuilder2k17's rules: the last
//   message's text or Telegram's description of its media, the author's small avatar before it, a draft after its red
//   label; the unread counter, grey when the topic is muted, the red "!" of a message not sent, the blue dot of the
//   account's message not read yet), off the main thread;
// - who is typing in each topic (Telegram's activities in the topic's own space), resolved to peers;
// - the forum itself: its peer, its member count, whether the account is in it (kept updated while the screen lives,
//   and polled for news when the account is not in it, as Telegram's chat does for a channel it only looks at);
// - the files of the topics' custom emoji icons, resolved once each (stored ones at once, the others from the server).
// The times and the typing lines are added on the main thread whenever the topics, the typing or the clock change.
// Everything is disposed in deinit.

/// What a topic's icon shows.
enum ForumTopics2k17Icon: Equatable {
    /// The General topic: Telegram's «#».
    case general
    /// Telegram's coloured speech bubble (its colour `color`, one of Telegram's six topic colours) with the title's first
    /// letter.
    case letter(String, color: Int32)
    /// A custom emoji (`fileId`); the bubble with the letter while its file is not known.
    case emoji(fileId: Int64, letter: String, color: Int32)
}

/// A topic with everything that depends neither on the clock nor on who is typing, worked out off the main thread.
struct ForumTopics2k17Topic: Equatable {
    let id: Int64
    let title: String
    let icon: ForumTopics2k17Icon
    /// Closed: only those who may manage topics write in it (a padlock before the title).
    let isClosed: Bool
    let isPinned: Bool
    let isMuted: Bool
    /// The last message's time (seconds since 1970), 0 for none.
    let timestamp: Int32
    /// The preview and the small avatar while nobody types.
    let preview: MessagesPreview2k17
    let smallAvatarPeer: EnginePeer?
    let badge: MessagesBadge2k17
    let badgeAccessibilityText: String?
}

/// A topic's row as the list draws it: the topic, its time and, while someone types in it, the typing line.
struct ForumTopics2k17Row: Equatable {
    let id: Int64
    let title: String
    let icon: ForumTopics2k17Icon
    let isClosed: Bool
    let isMuted: Bool
    let time: String?
    let smallAvatarPeer: EnginePeer?
    let preview: MessagesPreview2k17
    let badge: MessagesBadge2k17
    let accessibilityValue: String
}

/// What the list shows.
struct ForumTopics2k17ListState: Equatable {
    var rows: [ForumTopics2k17Row]
    /// Nothing known yet: the first page of topics is being fetched (a spinner in the middle).
    var isLoading: Bool
}

/// What the bar and the join bar show.
struct ForumTopics2k17Header: Equatable {
    var peer: EnginePeer?
    /// How many members the forum has; nil while not known.
    var memberCount: Int?
    /// The account is not in the forum (it never joined, or it left) and may join it: the join bar.
    var canJoin: Bool
}

/// One list of topics, made off the main thread.
private struct ForumTopics2k17Page {
    let presentationData: PresentationData
    let strings2k17: MessagesScreen2k17Strings
    let topics: [ForumTopics2k17Topic]
    let isLoading: Bool
}

final class ForumTopics2k17Data {
    private let context: AccountContext
    private let peerId: EnginePeer.Id

    private var page: ForumTopics2k17Page?
    /// Who is typing, by topic.
    private var typing: [Int64: [EnginePeer]] = [:]
    /// The forum, as the topics' rows need it (the typing line names a person in a group).
    private var peer: EnginePeer?
    private var requestedIconFileIds = Set<Int64>()

    private var listDisposable: Disposable?
    private var typingDisposable: Disposable?
    private var headerDisposable: Disposable?
    private var keepUpdatedDisposable: Disposable?
    private let pollDisposable = MetaDisposable()
    private var isPolling = false
    private let iconFilesDisposable = DisposableSet()
    /// The observers of the app's return to the foreground and of a change of the day or the time zone.
    private var observers: [NSObjectProtocol] = []

    private(set) var listState = ForumTopics2k17ListState(rows: [], isLoading: true)
    private(set) var header: ForumTopics2k17Header
    /// The custom emoji icons' files, by file id.
    private(set) var iconFiles: [Int64: TelegramMediaFile] = [:]

    /// Called on the main queue after every change of `listState`, `header` or `iconFiles`.
    var listStateUpdated: ((ForumTopics2k17ListState) -> Void)?
    var headerUpdated: ((ForumTopics2k17Header) -> Void)?
    var iconFilesUpdated: (() -> Void)?

    init(context: AccountContext, peer: EnginePeer) {
        self.context = context
        self.peerId = peer.id
        self.peer = peer
        self.header = ForumTopics2k17Header(peer: peer, memberCount: nil, canJoin: forumTopics2k17CanJoin(peer))

        let peerId = peer.id
        let accountPeerId = context.account.peerId

        // The topics, as Telegram's list of the forum has them (the view's types are Postbox's: never named here).
        let topics = chatListViewForLocation(chatListLocation: .forum(peerId: peerId), location: .initial(count: 100, filter: nil), account: context.account, shouldLoadCanMessagePeer: false)
        |> map { update -> EngineChatList in
            return update.list
        }
        self.listDisposable = (combineLatest(topics, notifications2k17TextPresentationData(context: context))
        |> map { list, presentationData -> ForumTopics2k17Page in
            let contentSettings = context.currentContentSettings.with { $0 }
            let strings2k17 = MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
            // The list's items are oldest first, the pinned topics last: the rows pinned first, then newest first.
            var result: [ForumTopics2k17Topic] = []
            result.reserveCapacity(list.items.count)
            for item in list.items.reversed() {
                if let topic = forumTopics2k17Topic(item: item, accountPeerId: accountPeerId, presentationData: presentationData, contentSettings: contentSettings, strings2k17: strings2k17) {
                    result.append(topic)
                }
            }
            return ForumTopics2k17Page(presentationData: presentationData, strings2k17: strings2k17, topics: result, isLoading: list.isLoading)
        }
        |> deliverOnMainQueue).start(next: { [weak self] page in
            guard let self else {
                return
            }
            self.page = page
            self.resolveIconFiles(page.topics)
            self.assemble()
        })

        self.typingDisposable = (forumTopics2k17Typing(context: context, peerId: peerId)
        |> deliverOnMainQueue).start(next: { [weak self] typing in
            guard let self else {
                return
            }
            self.typing = typing
            self.assemble()
        })

        self.headerDisposable = (context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
            TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: peerId)
        )
        |> deliverOnMainQueue).start(next: { [weak self] peer, participantCount in
            guard let self else {
                return
            }
            if let peer {
                self.peer = peer
            }
            let current = self.peer
            let header = ForumTopics2k17Header(peer: current, memberCount: participantCount, canJoin: current.flatMap(forumTopics2k17CanJoin) ?? false)
            self.updatePolling(canJoin: header.canJoin)
            if header != self.header {
                self.header = header
                self.headerUpdated?(header)
            }
        })
        // The forum's info (its member count) read again from the server while the screen lives.
        self.keepUpdatedDisposable = context.engine.peers.keepPeerUpdated(id: peerId, forceUpdate: true).start()

        // «вчера» is a date once the day changes; the clock does not run while the app is suspended.
        let notificationCenter = NotificationCenter.default
        for name in [UIApplication.significantTimeChangeNotification, UIApplication.willEnterForegroundNotification] {
            let observer = notificationCenter.addObserver(forName: name, object: nil, queue: OperationQueue.main, using: { [weak self] _ in
                self?.assemble()
            })
            self.observers.append(observer)
        }
    }

    deinit {
        self.listDisposable?.dispose()
        self.typingDisposable?.dispose()
        self.headerDisposable?.dispose()
        self.keepUpdatedDisposable?.dispose()
        self.pollDisposable.dispose()
        self.iconFilesDisposable.dispose()
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Formats the times again (the screen calls it as it appears).
    func refresh() {
        self.assemble()
    }

    /// The account is not in the forum: Telegram polls a channel it only looks at for its news (new topics, new messages),
    /// as its chat does; once it is a member the updates come by themselves.
    private func updatePolling(canJoin: Bool) {
        if canJoin == self.isPolling {
            return
        }
        self.isPolling = canJoin
        if canJoin {
            self.pollDisposable.set(self.context.account.viewTracker.polledChannel(peerId: self.peerId).start())
        } else {
            self.pollDisposable.set(nil)
        }
    }

    /// Asks for the files of the custom emoji icons not asked for yet.
    private func resolveIconFiles(_ topics: [ForumTopics2k17Topic]) {
        var fileIds: [Int64] = []
        for topic in topics {
            if case let .emoji(fileId, _, _) = topic.icon, !self.requestedIconFileIds.contains(fileId) {
                self.requestedIconFileIds.insert(fileId)
                fileIds.append(fileId)
            }
        }
        if fileIds.isEmpty {
            return
        }
        self.iconFilesDisposable.add((self.context.engine.stickers.resolveInlineStickers(fileIds: fileIds)
        |> deliverOnMainQueue).start(next: { [weak self] files in
            guard let self, !files.isEmpty else {
                return
            }
            for (fileId, file) in files {
                self.iconFiles[fileId] = file
            }
            self.iconFilesUpdated?()
        }))
    }

    /// Makes the rows of the last topics with who is typing and the current time, and publishes them if anything changed.
    private func assemble() {
        guard let page = self.page else {
            return
        }
        let date = Date()
        let dateFormatter = MessagesDateFormatter2k17(languageCode: page.presentationData.strings.baseLanguageCode, dateTimeFormat: page.presentationData.dateTimeFormat)
        let strings = ForumTopics2k17Strings(languageCode: page.presentationData.strings.baseLanguageCode)
        let forumPeer = self.peer

        var rows: [ForumTopics2k17Row] = []
        rows.reserveCapacity(page.topics.count)
        for topic in page.topics {
            var preview = topic.preview
            var smallAvatarPeer = topic.smallAvatarPeer
            if let typingPeers = self.typing[topic.id], !typingPeers.isEmpty, let forumPeer {
                preview = .typing(messagesRow2k17TypingText(chatPeer: forumPeer, typingPeers: typingPeers, strings2k17: page.strings2k17))
                smallAvatarPeer = nil
            }
            let time: String? = topic.timestamp == 0 ? nil : dateFormatter.string(timestamp: topic.timestamp, now: date)
            let accessibilityValue = messagesRow2k17AccessibilityValue([
                topic.isClosed ? strings.closed : nil,
                topic.isPinned ? strings.pinned : nil,
                topic.isMuted ? strings.muted : nil,
                messagesRow2k17PreviewAccessibilityText(preview, strings2k17: page.strings2k17),
                time,
                topic.badgeAccessibilityText
            ])
            rows.append(ForumTopics2k17Row(
                id: topic.id,
                title: topic.title,
                icon: topic.icon,
                isClosed: topic.isClosed,
                isMuted: topic.isMuted,
                time: time,
                smallAvatarPeer: smallAvatarPeer,
                preview: preview,
                badge: topic.badge,
                accessibilityValue: accessibilityValue
            ))
        }
        let state = ForumTopics2k17ListState(rows: rows, isLoading: page.isLoading && rows.isEmpty)
        if state != self.listState {
            self.listState = state
            self.listStateUpdated?(state)
        }
    }
}

/// Whether the account may join `peer`, a forum it is not in: it never joined it or it left it (not removed from it).
func forumTopics2k17CanJoin(_ peer: EnginePeer) -> Bool {
    if case let .channel(channel) = peer, channel.participationStatus == .left {
        return true
    }
    return false
}

/// The topic of `item`, an item of the forum's list; nil for one that is not a topic with its data stored.
private func forumTopics2k17Topic(item: EngineChatList.Item, accountPeerId: EnginePeer.Id, presentationData: PresentationData, contentSettings: ContentSettings, strings2k17: MessagesScreen2k17Strings) -> ForumTopics2k17Topic? {
    guard case let .forum(threadId) = item.id, let threadData = item.threadData, let forumPeer = item.renderedPeer.peer else {
        return nil
    }
    let kind = MessagesPeerKind2k17(chatPeer: forumPeer, accountPeerId: accountPeerId)
    let title = threadData.info.title

    let icon: ForumTopics2k17Icon
    let letter = title.first.map { String($0).uppercased() } ?? ""
    if threadId == 1 {
        icon = .general
    } else if let fileId = threadData.info.icon, fileId != 0 {
        icon = .emoji(fileId: fileId, letter: letter, color: threadData.info.iconColor)
    } else {
        icon = .letter(letter, color: threadData.info.iconColor)
    }

    var isPinned = false
    var timestamp: Int32 = 0
    if case let .forum(pinnedIndex, indexTimestamp, _, _, _) = item.index {
        if case .index = pinnedIndex {
            isPinned = true
        }
        timestamp = indexTimestamp
    }
    let message = item.messages.last
    if let first = item.messages.first {
        timestamp = first.timestamp
    }

    // The preview: a draft of text, then the last message (an album's last message).
    let preview: MessagesPreview2k17
    var hasDraft = false
    if let draft = item.draft, !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        hasDraft = true
        preview = .draft(foldLineBreaks(draft.text))
    } else if let message {
        preview = messagesRow2k17MessagePreview(message: message, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: accountPeerId)
    } else {
        preview = .none
    }

    // The author's small avatar, as in a group's row (the account's own for its messages); none before a draft.
    var smallAvatarPeer: EnginePeer?
    if !hasDraft, let message {
        smallAvatarPeer = messagesRow2k17SmallAvatarPeer(message: message, kind: kind, accountPeerId: accountPeerId)
    }

    // The badge: a failed message first, then the unread counter, then the dot of the account's unread message.
    let badge: MessagesBadge2k17
    var badgeAccessibilityText: String?
    if let message, message.flags.contains(.Failed) {
        badge = .failed
        badgeAccessibilityText = ForumTopics2k17Strings(languageCode: presentationData.strings.baseLanguageCode).failed
    } else if let counters = item.readCounters, counters.isUnread {
        let count = max(counters.count, 1)
        badge = .counter(compactNumericCountString(Int(count), decimalSeparator: presentationData.dateTimeFormat.decimalSeparator), isMuted: item.isMuted)
        badgeAccessibilityText = presentationData.strings.VoiceOver_Chat_UnreadMessages(count)
    } else if let message, !hasDraft, message.author?.id == accountPeerId, !message.flags.isSending, !message.flags.contains(.Failed) {
        // Telegram's single check: the topic's outgoing read mark.
        let isRead = message.id.namespace == Namespaces.Message.Cloud && message.id.id <= threadData.maxOutgoingReadId
        badge = isRead ? .none : .outgoingUnread
        if !isRead {
            badgeAccessibilityText = ForumTopics2k17Strings(languageCode: presentationData.strings.baseLanguageCode).outgoingUnread
        }
    } else {
        badge = .none
    }

    return ForumTopics2k17Topic(
        id: threadId,
        title: title,
        icon: icon,
        isClosed: threadData.isClosed,
        isPinned: isPinned,
        isMuted: item.isMuted,
        timestamp: timestamp,
        preview: preview,
        smallAvatarPeer: smallAvatarPeer,
        badge: badge,
        badgeAccessibilityText: badgeAccessibilityText
    )
}

/// Who is typing in each topic of the forum `peerId`, by topic, in the order Telegram gives them, as stored peers: not
/// voice chats' speakers nor emoji animations. A new value only when the topics or the people change.
private func forumTopics2k17Typing(context: AccountContext, peerId: EnginePeer.Id) -> Signal<[Int64: [EnginePeer]], NoError> {
    let engine = context.engine
    let accountPeerId = context.account.peerId
    return context.account.allPeerInputActivities()
    |> map { activitiesBySpace -> [Int64: [EnginePeer.Id]] in
        var typing: [Int64: [EnginePeer.Id]] = [:]
        for (space, activities) in activitiesBySpace {
            guard space.peerId == peerId, case let .thread(threadId) = space.category else {
                continue
            }
            var peerIds: [EnginePeer.Id] = []
            for (activityPeerId, activity) in activities {
                switch activity {
                case .speakingInGroupCall, .interactingWithEmoji, .seeingEmojiInteraction:
                    continue
                default:
                    break
                }
                if activityPeerId != accountPeerId && !peerIds.contains(activityPeerId) {
                    peerIds.append(activityPeerId)
                }
            }
            if !peerIds.isEmpty {
                typing[threadId] = peerIds
            }
        }
        return typing
    }
    |> distinctUntilChanged
    |> mapToSignal { typing -> Signal<[Int64: [EnginePeer]], NoError> in
        let peerIds = Set<EnginePeer.Id>(typing.values.joined())
        if peerIds.isEmpty {
            return .single([:])
        }
        return engine.data.get(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) }))
        |> map { peers -> [Int64: [EnginePeer]] in
            var result: [Int64: [EnginePeer]] = [:]
            for (threadId, threadPeerIds) in typing {
                let threadPeers = threadPeerIds.compactMap { typingPeerId -> EnginePeer? in
                    if let maybePeer = peers[typingPeerId], let peer = maybePeer {
                        return peer
                    }
                    return nil
                }
                if !threadPeers.isEmpty {
                    result[threadId] = threadPeers
                }
            }
            return result
        }
    }
}
