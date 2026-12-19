import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import ChatListUI

// OldGram: the dialogs of the 2к17 Messages tab (MessagesScreen2k17), live: Telegram's root chat list without channels and
// the Replies chat, as the tab showed it while it was Telegram's own list (`oldGramHidesChannels`), made into the
// reference's rows (MessagesRowBuilder2k17).
//
// - The list is the one Telegram's list follows (AccountViewTracker's chat list view), with the same filter in the
//   database (`keepsGroupLayout`): a window of the newest chats, pinned ones first in their pinned order, the archive row
//   (its preview without channels), the gaps in the list fetched from the server while they are in the window. The
//   window starts with 50 chats and grows by 50 as the list nears its end (loadMore), so a page counts only the chats
//   shown. The promoted chat (proxy sponsor, PSA) is not shown: the reference had none.
// - Each list is made into rows off the main thread, but for what changes with the clock or with who is typing: the
//   times («вчера» becomes a date at midnight), the online dots (one timer for the nearest expiry, as Friends has) and
//   the typing lines. Those are added on the main thread whenever the list, the typing or the time changes (the timer,
//   the screen's appearance through refresh(), the app's return to the foreground, a change of the day or time zone).
// - Who is typing is Telegram's (Account.allPeerInputActivities): any activity in the chat itself (not in a forum's
//   topic, not speaking in a voice chat, not an emoji's animation) reads as typing, as the reference had only typing.
// - The first 30 chats are given for Telegram's history preload (AccountViewTracker.chatListPreloadItems, which the
//   screen sets), as Telegram's list gives its top chats: opening one of them shows its messages at once.
// - OldGram: a feed of the archive (`archived`) is the same for Telegram's archive group, with the same filter, which
//   the tab shows in its own list in place of the dialogs (MessagesScreen2k17's «Архив»). Its chats come back from the
//   archive with their swipe; the dialogs' go to it. Each row knows whether its chat is pinned in the list shown.

/// What the dialogs list shows.
struct MessagesFeedState2k17 {
    /// The archive row first (if Telegram's archive has chats), then the pinned chats in pin order, then the others,
    /// newest first.
    let rows: [MessagesRow2k17]
    /// No list has arrived yet, or the first window is loading with no chats: a spinner in the middle, no empty text.
    let isLoading: Bool
    /// A grown window is on its way: a spinner under the rows.
    let isLoadingMore: Bool
    /// The first 30 chats (not the archive row), for Telegram's history preload (AccountViewTracker.chatListPreloadItems).
    let preloadItems: Set<ChatHistoryPreloadItem>
}

/// Whether the tab lists `peer`: today's tab's rule (ChatListNodeLocation.swift, chatListPeerIsLeftOutOfMessagesTab: no
/// channels, no Replies chat) plus ChatListUI's community rule (a community shows only while it is collapsed into a row).
/// OldGram: channels too while the tab's menu shows them (`showsChannels`, MessagesSettings2k17).
private func messagesFeed2k17Lists(_ peer: EnginePeer, showsChannels: Bool) -> Bool {
    switch peer {
    case let .channel(channel):
        if case .broadcast = channel.info {
            return showsChannels
        }
        return true
    case let .user(user):
        return !user.id.isReplies
    case .legacyGroup, .secretChat:
        return true
    case let .community(community):
        return community.collapsedInDialogs == true
    }
}

/// The root chat list's newest `count` chats, as the tab's filter leaves them (ChatListNodeLocation's predicate for
/// `oldGramHidesChannels`): the database drops the channels and the Replies chat and keeps the list's layout, its pinned
/// chats and its archive row. With `showsChannels` the channels stay. In a chat folder (`folder`, while the tab shows
/// folders) it is the folder's list, as Telegram's list shows a folder, without the Replies chat and, unless
/// `showsChannels`, without channels (ChatListUI's oldGramMessagesTabFolderPredicate): a folder has no archive row.
/// OldGram: `archived` reads Telegram's archive group instead, with the same filter (no folder), its pinned chats first.
private func messagesFeed2k17List(context: AccountContext, count: Int, archived: Bool, showsChannels: Bool, folder: ChatListFilterData?) -> Signal<EngineChatList, NoError> {
    let accountPeerId = context.account.peerId
    let group: EngineChatList.Group = archived ? .archive : .root
    // The view's and the predicate's types are Postbox's: they are never named here (no Postbox import in OldGram code).
    if let folder, !archived {
        return context.account.viewTracker.tailChatListView(groupId: group._asGroup(), filterPredicate: oldGramMessagesTabFolderPredicate(filter: folder, accountPeerId: accountPeerId, showsChannels: showsChannels), count: count)
        |> map { update -> EngineChatList in
            return EngineChatList(update.0, accountPeerId: accountPeerId)
        }
    }
    return context.account.viewTracker.tailChatListView(groupId: group._asGroup(), filterPredicate: .init(includePeerIds: Set(), excludePeerIds: Set(), pinnedPeerIds: [], messageCounterKind: nil, includeAdditionalPeerGroupIds: [], keepsGroupLayout: true, include: { peer, _, _, _, _ in
        return messagesFeed2k17Lists(EnginePeer(peer), showsChannels: showsChannels)
    }), count: count)
    |> map { update -> EngineChatList in
        return EngineChatList(update.0, accountPeerId: accountPeerId)
    }
}

/// Who is typing in each chat (by the chat's own id), in the order Telegram gives them, as stored peers: activities in
/// the chat itself only, not in a forum's topics, without voice chats' speakers and emoji animations. A new value only
/// when the chats or the people change, not on every progress of an upload.
private func messagesFeed2k17Typing(context: AccountContext) -> Signal<[EnginePeer.Id: [EnginePeer]], NoError> {
    let engine = context.engine
    return context.account.allPeerInputActivities()
    |> map { activitiesBySpace -> [EnginePeer.Id: [EnginePeer.Id]] in
        var typing: [EnginePeer.Id: [EnginePeer.Id]] = [:]
        for (space, activities) in activitiesBySpace {
            guard case .global = space.category else {
                continue
            }
            var peerIds: [EnginePeer.Id] = []
            for (peerId, activity) in activities {
                let isTyping: Bool
                switch activity {
                case .speakingInGroupCall, .interactingWithEmoji, .seeingEmojiInteraction:
                    isTyping = false
                default:
                    isTyping = true
                }
                if isTyping && !peerIds.contains(peerId) {
                    peerIds.append(peerId)
                }
            }
            if !peerIds.isEmpty {
                typing[space.peerId] = peerIds
            }
        }
        return typing
    }
    |> distinctUntilChanged
    |> mapToSignal { typing -> Signal<[EnginePeer.Id: [EnginePeer]], NoError> in
        let peerIds = Set<EnginePeer.Id>(typing.values.joined())
        if peerIds.isEmpty {
            return .single([:])
        }
        return engine.data.get(EngineDataMap(peerIds.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) }))
        |> map { peers -> [EnginePeer.Id: [EnginePeer]] in
            var result: [EnginePeer.Id: [EnginePeer]] = [:]
            for (chatId, chatPeerIds) in typing {
                let chatPeers = chatPeerIds.compactMap { peerId -> EnginePeer? in
                    if let maybePeer = peers[peerId], let peer = maybePeer {
                        return peer
                    }
                    return nil
                }
                if !chatPeers.isEmpty {
                    result[chatId] = chatPeers
                }
            }
            return result
        }
    }
}

/// One list, made into dialogs off the main thread.
private struct MessagesFeed2k17Page {
    /// The window it was asked for (MessagesFeed2k17.count when it was subscribed).
    let count: Int
    /// The texts it was made with (language, name order, date format), for the times and VoiceOver on the main thread.
    let presentationData: PresentationData
    let strings2k17: MessagesScreen2k17Strings
    let archive: MessagesArchive2k17?
    /// The chats in the list's order: pinned first, then newest first.
    let dialogs: [MessagesDialog2k17]
    let preloadItems: Set<ChatHistoryPreloadItem>
    /// More chats are stored beyond the window (it is full): loadMore() can grow it.
    let hasEarlier: Bool
    /// The window has no chats yet: its top is a gap being fetched.
    let isLoading: Bool
}

/// The Messages tab's dialogs, live. Main thread only. Everything is disposed in deinit; there is no dispose method:
/// the screen drops its reference.
final class MessagesFeed2k17 {
    /// The chats of the first window, and the more each loadMore() asks for.
    private static let pageSize: Int = 50
    /// The top chats given for Telegram's history preload, as many as Telegram's list gives (ChatListNode).
    private static let preloadCount: Int = 30

    private let context: AccountContext
    /// OldGram: Telegram's archive rather than the main list (its own feed, MessagesScreen2k17's «Архив»).
    private let archived: Bool
    /// OldGram: whether the list has channels too, and the chat folder it shows (nil: all chats), as the tab's menu
    /// sets them (MessagesSettings2k17, the folders strip).
    private var showsChannels: Bool
    private var folder: ChatListFilterData?
    /// Counts the lists subscribed: a list that arrives for an older one (before the channels or the folder changed) is
    /// dropped.
    private var generation: Int = 0
    /// The window's size: the chats the list is asked for.
    private var count: Int = MessagesFeed2k17.pageSize
    /// The last list that came for the window, or for the window before it grew while the grown one has nothing yet.
    private var page: MessagesFeed2k17Page?
    /// Who is typing, by chat.
    private var typing: [EnginePeer.Id: [EnginePeer]] = [:]
    private let listDisposable = MetaDisposable()
    private var typingDisposable: Disposable?
    /// Fires as the nearest online dot's expiry passes.
    private var expiryTimer: SwiftSignalKit.Timer?
    /// The observers of the app's return to the foreground and of a change of the day or the time zone.
    private var observers: [NSObjectProtocol] = []

    /// The latest state. At first: no rows, isLoading true, isLoadingMore false, no preload items.
    private(set) var state: MessagesFeedState2k17 = MessagesFeedState2k17(rows: [], isLoading: true, isLoadingMore: false, preloadItems: Set())
    /// Called on the main queue after every change of `state`, with the new state.
    var stateUpdated: ((MessagesFeedState2k17) -> Void)?

    /// `archived`: the archive's chats (no folder, no archive row) rather than the main list's.
    init(context: AccountContext, archived: Bool, showsChannels: Bool, folder: ChatListFilterData?) {
        self.context = context
        self.archived = archived
        self.showsChannels = showsChannels
        self.folder = folder

        self.subscribe()

        self.typingDisposable = (messagesFeed2k17Typing(context: context)
        |> deliverOnMainQueue).start(next: { [weak self] typing in
            guard let self else {
                return
            }
            self.typing = typing
            self.assemble()
        })

        // The timer does not fire while the app is suspended, and «вчера» is a date once the day changes.
        let notificationCenter = NotificationCenter.default
        for name in [UIApplication.significantTimeChangeNotification, UIApplication.willEnterForegroundNotification] {
            let observer = notificationCenter.addObserver(forName: name, object: nil, queue: OperationQueue.main, using: { [weak self] _ in
                self?.assemble()
            })
            self.observers.append(observer)
        }
    }

    deinit {
        self.listDisposable.dispose()
        self.typingDisposable?.dispose()
        self.expiryTimer?.invalidate()
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// The list nears its end: the window grows by a page, if there are more chats and the current window has arrived.
    func loadMore() {
        guard let page = self.page, page.count == self.count, page.hasEarlier else {
            return
        }
        self.count += MessagesFeed2k17.pageSize
        self.subscribe()
        self.assemble()
    }

    /// OldGram: the list with or without channels, or another folder's (nil: all chats): it starts again from its first
    /// window, a spinner in the middle until it comes.
    func update(showsChannels: Bool, folder: ChatListFilterData?) {
        if self.showsChannels == showsChannels && self.folder == folder {
            return
        }
        self.showsChannels = showsChannels
        self.folder = folder
        self.count = MessagesFeed2k17.pageSize
        self.page = nil
        self.publish(MessagesFeedState2k17(rows: [], isLoading: true, isLoadingMore: false, preloadItems: Set()))
        self.subscribe()
    }

    /// Re-checks who is online and formats the times again (the screen calls it from viewWillAppear).
    func refresh() {
        self.assemble()
    }

    /// Follows the list's newest `count` chats (the previous window's subscription ends; its rows stay until the new
    /// window has chats).
    private func subscribe() {
        let context = self.context
        let accountPeerId = context.account.peerId
        let count = self.count
        self.generation += 1
        let generation = self.generation
        // Which list the rows are in, for their archive action.
        let dialogList: MessagesDialogList2k17
        if self.archived {
            dialogList = .archive
        } else if let folder = self.folder {
            dialogList = .folder(excludesArchived: folder.excludeArchived)
        } else {
            dialogList = .main
        }
        let signal = combineLatest(messagesFeed2k17List(context: context, count: count, archived: self.archived, showsChannels: self.showsChannels, folder: self.folder), notifications2k17TextPresentationData(context: context))
        |> map { list, presentationData -> MessagesFeed2k17Page in
            let contentSettings = context.currentContentSettings.with { $0 }
            let strings2k17 = MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
            let archive = list.groupItems.first(where: { $0.id == .archive }).map { groupItem in
                return messagesArchive2k17(groupItem: groupItem, presentationData: presentationData)
            }
            // The list's items are oldest first: the rows newest first, the pinned chats (sorted above all others) first.
            var dialogs: [MessagesDialog2k17] = []
            dialogs.reserveCapacity(list.items.count)
            var preloadItems = Set<ChatHistoryPreloadItem>()
            for item in list.items.reversed() {
                guard let dialog = messagesDialog2k17(item: item, list: dialogList, accountPeerId: accountPeerId, presentationData: presentationData, contentSettings: contentSettings, strings2k17: strings2k17) else {
                    continue
                }
                dialogs.append(dialog)
                if preloadItems.count < MessagesFeed2k17.preloadCount, case let .chatList(index) = item.index {
                    preloadItems.insert(ChatHistoryPreloadItem(index: index, threadId: nil, isMuted: item.isMuted, hasUnread: (item.readCounters?.count ?? 0) > 0))
                }
            }
            return MessagesFeed2k17Page(count: count, presentationData: presentationData, strings2k17: strings2k17, archive: archive, dialogs: dialogs, preloadItems: preloadItems, hasEarlier: list.hasEarlier, isLoading: list.isLoading)
        }
        self.listDisposable.set((signal
        |> deliverOnMainQueue).start(next: { [weak self] page in
            guard let self, generation == self.generation, page.count == self.count else {
                return
            }
            // A grown window may first come with nothing but the gap being fetched: the rows shown stay until it has its
            // chats.
            if page.isLoading && page.dialogs.isEmpty, let current = self.page, current.count < page.count, !current.dialogs.isEmpty {
                return
            }
            self.page = page
            self.assemble()
        }))
    }

    /// Makes the rows of the last list with who is typing and the current time, and publishes them if anything changed.
    private func assemble() {
        guard let page = self.page else {
            return
        }
        let date = Date()
        let now = Int32(date.timeIntervalSince1970)
        let dateFormatter = MessagesDateFormatter2k17(languageCode: page.presentationData.strings.baseLanguageCode, dateTimeFormat: page.presentationData.dateTimeFormat)

        var rows: [MessagesRow2k17] = []
        rows.reserveCapacity(page.dialogs.count + 1)
        if let archive = page.archive {
            rows.append(messagesRow2k17(archive: archive, date: date, dateFormatter: dateFormatter, strings2k17: page.strings2k17))
        }
        var nearestExpiry: Int32?
        for dialog in page.dialogs {
            let (row, onlineUntil) = messagesRow2k17(dialog: dialog, typingPeers: self.typing[dialog.peerId] ?? [], now: now, date: date, dateFormatter: dateFormatter, strings2k17: page.strings2k17)
            rows.append(row)
            if let onlineUntil {
                if let current = nearestExpiry {
                    nearestExpiry = min(current, onlineUntil)
                } else {
                    nearestExpiry = onlineUntil
                }
            }
        }
        self.updateExpiryTimer(nearestExpiry: nearestExpiry, now: now)

        self.publish(MessagesFeedState2k17(
            rows: rows,
            isLoading: page.isLoading && rows.isEmpty,
            isLoadingMore: page.count != self.count,
            preloadItems: page.preloadItems
        ))
    }

    /// One timer for the nearest online expiry, a second after it (FriendsContacts2k17): the dot goes as its time
    /// passes.
    private func updateExpiryTimer(nearestExpiry: Int32?, now: Int32) {
        self.expiryTimer?.invalidate()
        self.expiryTimer = nil
        guard let nearestExpiry else {
            return
        }
        let timer = SwiftSignalKit.Timer(timeout: Double(nearestExpiry - now) + 1.0, repeat: false, completion: { [weak self] in
            self?.assemble()
        }, queue: Queue.mainQueue())
        self.expiryTimer = timer
        timer.start()
    }

    private func publish(_ state: MessagesFeedState2k17) {
        let current = self.state
        if current.isLoading == state.isLoading && current.isLoadingMore == state.isLoadingMore && current.preloadItems == state.preloadItems && current.rows == state.rows {
            return
        }
        self.state = state
        self.stateUpdated?(state)
    }
}
