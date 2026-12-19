import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the search behind the 2к17 Messages tab's field (MessagesScreen2k17), in the reference's three sections:
// - «Диалоги»: the dialogs the tab has loaded (MessagesFeed2k17) whose title has a word beginning with each word of the
//   query, case- and ё/е-insensitive (as Friends searches), in the tab's order, with their rows as the tab shows them;
// - «Другие чаты»: the chats stored on the device that Telegram's search finds by name or username
//   (TelegramEngine.contacts.searchLocalPeers), channels and the Replies chat included, which the tab leaves out, but
//   not those already in «Диалоги»;
// - «Сообщения»: messages from Telegram's servers and the secret chats stored on the device
//   (TelegramEngine.messages.searchMessages, everywhere, newest first), each as a dialog row: the chat's avatar and title,
//   the message's time and text. The search waits 0.3 s after the last change of the query, so that typing does not send a
//   request per letter, and loads 50 more as the list nears its end (loadMore).
// A change of the query starts the chats' search at once and the messages' after the pause; the dialogs are filtered
// again on every change of the query or of the dialogs.

/// What the search list shows.
struct MessagesSearchState2k17 {
    /// The query searched (trimmed). "" while there is no search.
    let query: String
    /// Only the non-empty sections, in this order: «Диалоги», «Другие чаты», «Сообщения».
    let sections: [MessagesListSection2k17]
    /// The query is not empty, nothing is shown yet, and the messages' first page has not arrived (or is still waiting
    /// out the 0.3 s pause): a spinner in the middle.
    let isLoading: Bool
    /// Rows are shown and a page of messages is on its way: a spinner under the rows.
    let isLoadingMore: Bool
}

/// The row of a chat the search found on the device, `renderedPeer` (its own peer, and a secret chat's user): its avatar
/// and title as in the dialogs, its public username as the preview, nothing else; nil for a chat whose peers are not
/// stored.
private func messagesSearchFeed2k17PeerRow(renderedPeer: EngineRenderedPeer, accountPeerId: EnginePeer.Id, presentationData: PresentationData, strings2k17: MessagesScreen2k17Strings) -> MessagesRow2k17? {
    guard let chatPeer = renderedPeer.peer, let mainPeer = renderedPeer.chatMainPeer else {
        return nil
    }
    let kind = MessagesPeerKind2k17(chatPeer: chatPeer, accountPeerId: accountPeerId)
    let preview: MessagesPreview2k17
    if let addressName = mainPeer.addressName, !addressName.isEmpty {
        preview = .text("@" + addressName)
    } else {
        preview = .none
    }
    let target: MessagesRowTarget2k17
    if kind.isCommunity {
        target = .community(renderedPeer.peerId)
    } else {
        target = .chat(peer: chatPeer, activateInput: false)
    }
    return MessagesRow2k17(
        id: .peer(renderedPeer.peerId),
        avatarPeer: mainPeer,
        avatarIcon: messagesRow2k17AvatarIcon(mainPeer: mainPeer, kind: kind),
        title: messagesRow2k17Title(mainPeer: mainPeer, kind: kind, presentationData: presentationData),
        titleGlyph: messagesRow2k17TitleGlyph(kind: kind),
        isMuted: false,
        isPinned: false,
        isOnline: false,
        time: nil,
        smallAvatarPeer: nil,
        preview: preview,
        badge: .none,
        actions: .none,
        target: target,
        accessibilityValue: messagesRow2k17AccessibilityValue([
            messagesRow2k17PreviewAccessibilityText(preview, strings2k17: strings2k17)
        ])
    )
}

/// The row of a found `message`, seen at `date`: its chat's avatar and title, the message's time, its text (or what its
/// media is) with the small avatar of its author as a dialog shows it; a tap opens the chat at the message. Nil for a
/// message whose chat is not among its peers.
private func messagesSearchFeed2k17MessageRow(message: EngineMessage, accountPeerId: EnginePeer.Id, presentationData: PresentationData, contentSettings: ContentSettings, date: Date, dateFormatter: MessagesDateFormatter2k17, strings2k17: MessagesScreen2k17Strings) -> MessagesRow2k17? {
    let peers = message.enginePeers
    guard let chatPeer = peers[message.id.peerId] else {
        return nil
    }
    let mainPeer: EnginePeer
    if case let .secretChat(secretChat) = chatPeer {
        guard let regularPeer = peers[secretChat.regularPeerId] else {
            return nil
        }
        mainPeer = regularPeer
    } else {
        mainPeer = chatPeer
    }
    let kind = MessagesPeerKind2k17(chatPeer: chatPeer, accountPeerId: accountPeerId)
    let preview = messagesRow2k17MessagePreview(message: message, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: accountPeerId)
    let time = dateFormatter.string(timestamp: message.timestamp, now: date)
    return MessagesRow2k17(
        id: .message(message.id),
        avatarPeer: mainPeer,
        avatarIcon: messagesRow2k17AvatarIcon(mainPeer: mainPeer, kind: kind),
        title: messagesRow2k17Title(mainPeer: mainPeer, kind: kind, presentationData: presentationData),
        titleGlyph: messagesRow2k17TitleGlyph(kind: kind),
        isMuted: false,
        isPinned: false,
        isOnline: false,
        time: time,
        smallAvatarPeer: messagesRow2k17SmallAvatarPeer(message: message, kind: kind, accountPeerId: accountPeerId),
        preview: preview,
        badge: .none,
        actions: .none,
        target: .message(peer: chatPeer, messageId: message.id, threadId: message.threadId),
        accessibilityValue: messagesRow2k17AccessibilityValue([
            messagesRow2k17PreviewAccessibilityText(preview, strings2k17: strings2k17),
            time
        ])
    )
}

/// The search behind the band's field: the loaded dialogs filtered locally, other local chats, and messages from the
/// server. Main thread only. Everything is disposed in deinit.
final class MessagesSearchFeed2k17 {
    /// The messages asked for at a time.
    private static let messagesPageSize: Int32 = 50
    /// The pause after the query's last change before the messages are searched.
    private static let messagesDelay: Double = 0.3

    private let context: AccountContext
    /// The texts of the rows, read again at each update (the app's language, name order and date format).
    private var presentationData: PresentationData
    private var strings2k17: MessagesScreen2k17Strings
    /// The query searched, trimmed; "" for none.
    private var query: String = ""
    /// «Диалоги»: the dialogs that match.
    private var dialogRows: [MessagesRow2k17] = []
    /// «Другие чаты» as found, each chat once; those in «Диалоги» are left out when the sections are made.
    private var peerRows: [MessagesRow2k17] = []
    /// «Сообщения»: the messages found so far, newest first (each page brings the ones before with it).
    private var messages: [EngineMessage] = []
    /// The search's state for its next page, and whether there is one.
    private var messagesState: SearchMessagesState?
    private var canLoadMoreMessages = false
    /// Whether the first page of messages has come for the query.
    private var hasMessagesFirstPage = false
    /// Whether a page of messages is on its way (or the pause before the first one is running).
    private var isLoadingMessages = false
    private let peersDisposable = MetaDisposable()
    private let messagesDisposable = MetaDisposable()

    private(set) var state: MessagesSearchState2k17 = MessagesSearchState2k17(query: "", sections: [], isLoading: false, isLoadingMore: false)
    /// Called on the main queue after every change of `state`, with the new state.
    var stateUpdated: ((MessagesSearchState2k17) -> Void)?

    init(context: AccountContext) {
        self.context = context
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings2k17 = MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
    }

    deinit {
        self.peersDisposable.dispose()
        self.messagesDisposable.dispose()
    }

    /// The field's text (trimmed by the feed), and the dialogs feed's current rows. Call it on every change of either
    /// while the field holds text. A changed query restarts the peer search at once and the message search after 0.3 s.
    /// An unchanged query only filters `dialogs` again. "" ends the search: requests are cancelled and the sections
    /// cleared.
    func update(query: String, dialogs: [MessagesRow2k17]) {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        if presentationData.strings !== self.presentationData.strings {
            self.strings2k17 = MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        }
        self.presentationData = presentationData

        if query.isEmpty {
            self.peersDisposable.set(nil)
            self.messagesDisposable.set(nil)
            self.query = ""
            self.dialogRows = []
            self.peerRows = []
            self.messages = []
            self.messagesState = nil
            self.canLoadMoreMessages = false
            self.hasMessagesFirstPage = false
            self.isLoadingMessages = false
            self.publish()
            return
        }

        // «Диалоги»: every word of the query begins a word of the title. A query with no letters or digits matches
        // no title (the other sections still search it).
        let queryWords = friendsScreen2k17SearchWords(query)
        if queryWords.isEmpty {
            self.dialogRows = []
        } else {
            self.dialogRows = dialogs.filter { row in
                if case .archive = row.id {
                    return false
                }
                let titleWords = friendsScreen2k17SearchWords(row.title)
                return queryWords.allSatisfy { queryWord in
                    return titleWords.contains(where: { $0.hasPrefix(queryWord) })
                }
            }
        }

        if query != self.query {
            self.query = query
            self.peerRows = []
            self.messages = []
            self.messagesState = nil
            self.canLoadMoreMessages = false
            self.hasMessagesFirstPage = false
            self.searchPeers(query: query)
            self.searchMessages(query: query, state: nil)
        }
        self.publish()
    }

    /// The search list nears its end: the next page of messages, if any and none is on its way.
    func loadMore() {
        guard !self.query.isEmpty, self.canLoadMoreMessages, !self.isLoadingMessages, let messagesState = self.messagesState else {
            return
        }
        self.searchMessages(query: self.query, state: messagesState)
        self.publish()
    }

    /// Searches the chats stored on the device for `query` (the previous search ends).
    private func searchPeers(query: String) {
        let accountPeerId = self.context.account.peerId
        self.peersDisposable.set((self.context.engine.contacts.searchLocalPeers(query: query)
        |> deliverOnMainQueue).start(next: { [weak self] renderedPeers in
            guard let self, self.query == query else {
                return
            }
            var seenPeerIds = Set<EnginePeer.Id>()
            var rows: [MessagesRow2k17] = []
            for renderedPeer in renderedPeers {
                if !seenPeerIds.insert(renderedPeer.peerId).inserted {
                    continue
                }
                if let row = messagesSearchFeed2k17PeerRow(renderedPeer: renderedPeer, accountPeerId: accountPeerId, presentationData: self.presentationData, strings2k17: self.strings2k17) {
                    rows.append(row)
                }
            }
            self.peerRows = rows
            self.publish()
        }))
    }

    /// Searches the messages for `query`: the first page after the pause (`state` nil), the next one at once (the
    /// previous request ends).
    private func searchMessages(query: String, state: SearchMessagesState?) {
        let engine = self.context.engine
        let location: SearchMessagesLocation = .general(scope: .everywhere, groupId: nil, tags: nil, minDate: nil, maxDate: nil, folderId: nil, communityId: nil)
        let pageSize = MessagesSearchFeed2k17.messagesPageSize
        let search: Signal<(SearchMessagesResult, SearchMessagesState), NoError>
        if let state {
            search = engine.messages.searchMessages(location: location, query: query, state: state, limit: pageSize)
        } else {
            search = Signal<Void, NoError>.single(Void())
            |> delay(MessagesSearchFeed2k17.messagesDelay, queue: Queue.mainQueue())
            |> mapToSignal { _ -> Signal<(SearchMessagesResult, SearchMessagesState), NoError> in
                return engine.messages.searchMessages(location: location, query: query, state: nil, limit: pageSize)
            }
        }
        self.isLoadingMessages = true
        self.messagesDisposable.set((search
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self, self.query == query else {
                return
            }
            // Each page brings the pages before it: the list is replaced, not added to.
            self.messages = result.0.messages.map { EngineMessage($0) }
            self.messagesState = result.1
            self.canLoadMoreMessages = !result.0.completed
            self.hasMessagesFirstPage = true
            self.isLoadingMessages = false
            self.publish()
        }, completed: { [weak self] in
            // A request that ended without a page (which it is not known to do) ends the loading, with no more pages.
            guard let self, self.query == query, self.isLoadingMessages else {
                return
            }
            self.hasMessagesFirstPage = true
            self.canLoadMoreMessages = false
            self.isLoadingMessages = false
            self.publish()
        }))
    }

    /// Makes the sections of what is found and publishes them if anything changed.
    private func publish() {
        let state: MessagesSearchState2k17
        if self.query.isEmpty {
            state = MessagesSearchState2k17(query: "", sections: [], isLoading: false, isLoadingMore: false)
        } else {
            var sections: [MessagesListSection2k17] = []
            if !self.dialogRows.isEmpty {
                sections.append(MessagesListSection2k17(title: self.strings2k17.dialogsSection, rows: self.dialogRows))
            }
            let dialogIds = Set(self.dialogRows.map { $0.id })
            let otherRows = self.peerRows.filter { row in
                return !dialogIds.contains(row.id)
            }
            if !otherRows.isEmpty {
                sections.append(MessagesListSection2k17(title: self.strings2k17.otherChatsSection, rows: otherRows))
            }
            if !self.messages.isEmpty {
                let accountPeerId = self.context.account.peerId
                let contentSettings = self.context.currentContentSettings.with { $0 }
                let date = Date()
                let dateFormatter = MessagesDateFormatter2k17(languageCode: self.presentationData.strings.baseLanguageCode, dateTimeFormat: self.presentationData.dateTimeFormat)
                let messageRows = self.messages.compactMap { message -> MessagesRow2k17? in
                    return messagesSearchFeed2k17MessageRow(message: message, accountPeerId: accountPeerId, presentationData: self.presentationData, contentSettings: contentSettings, date: date, dateFormatter: dateFormatter, strings2k17: self.strings2k17)
                }
                if !messageRows.isEmpty {
                    sections.append(MessagesListSection2k17(title: self.strings2k17.messagesSection, rows: messageRows))
                }
            }
            let hasRows = !sections.isEmpty
            state = MessagesSearchState2k17(
                query: self.query,
                sections: sections,
                isLoading: !self.hasMessagesFirstPage && !hasRows,
                isLoadingMore: hasRows && self.isLoadingMessages
            )
        }

        let current = self.state
        if current.query == state.query && current.isLoading == state.isLoading && current.isLoadingMore == state.isLoadingMore && current.sections == state.sections {
            return
        }
        self.state = state
        self.stateUpdated?(state)
    }
}
