import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import FileMediaResourceStatus

// OldGram: a chat's «Вложения» in 2к17, as the reference app's attachments screen of a dialog showed them in 2018 (the
// user's screenshots: «Фотографии ⌄» loading, and its title menu open), pushed by the 2к17 dialog's «Показать вложения»
// and the «Беседа» screen's, and by a channel page's counters (files, links, voice, GIF, polls: the screen opens at that
// kind, `initialKind`). More's blue bar with the back chevron and the current kind as the title with a small chevron
// after it; a tap on the title opens the reference's title menu (TitleMenu2k17View) with the kinds, a ✓ on the current
// one: «Фотографии», «Видео», «Музыка», «Документы», «Ссылки», then Telegram's three the reference lacked, «Голосовые»
// (voice and round video messages), «GIF» and «Опросы» (polls and quizzes). Under the bar the chat's messages of that
// kind (a forum topic's with `threadId`), by Telegram's message tags, newest first, a page at a time
// (MediaList2k17Loader), a grey spinner under the bar while the first page is read: the photos and the GIFs in Photos'
// grid, the videos and the music in the channel lists' rows, the documents, the links, the voice messages and the polls
// in rows of the reference dialog's row template (ChatAttachments2k17KindView and its kinds); an empty kind says so,
// grey, in the middle («Нет фотографий»). A tap opens the message as the dialog does: photos, videos and GIFs in
// Telegram's media viewer (flying out of the tile or the thumbnail, paging through the chat's media), music and voice
// messages in Telegram's player (the player's own track pauses and plays on), a document once it is loaded, a link
// through Telegram's resolver (its Instant View if Telegram has one), a poll in the chat at its message (as «Перейти к
// сообщению»: the 2к17 screens where the app shows a chat at a message there). A long press (a track's «•••» too)
// opens the message's sheet: «Перейти к сообщению» (the chat at the message, the 2к17 dialog where the app shows it
// there), «Поделиться» (Telegram's share sheet; not for a copy-protected message), «Отмена». Metrics and colours are
// Tokens2k17.Attachments' and the reused views', the texts ChatAttachments2k17Strings'.
final class ChatAttachments2k17Screen: ViewController {
    private let context: AccountContext
    private let peer: EnginePeer
    /// A forum topic's attachments; nil for the whole chat's.
    private let threadId: Int64?

    private var presentationData: PresentationData
    private var strings: ChatAttachments2k17Strings
    /// The kind shown.
    private var kind: ChatAttachments2k17Kind
    /// The kinds read so far, kept while the screen is: a kind shown again is where it was.
    private var loaders: [ChatAttachments2k17Kind: MediaList2k17Loader] = [:]
    private var isMenuOpen = false
    /// Between viewDidAppear and viewDidDisappear.
    private var isAppeared = false
    /// The messages whose media Telegram's viewer shows, hidden in their tiles and rows meanwhile.
    private var hiddenMessageIds = Set<EngineMessage.Id>()
    /// Telegram's music player's track, when it is one of the chat's.
    private var playback: MusicList2k17Playback?
    /// A document being loaded to be opened once it is in.
    private var loadingDocumentId: EngineMessage.Id?

    private var presentationDataDisposable: Disposable?
    private var hiddenMediaDisposable: Disposable?
    private var playbackDisposable: Disposable?
    /// A document being loaded, and the wait for it to be in.
    private let documentFetchDisposable = MetaDisposable()
    private let documentStatusDisposable = MetaDisposable()
    /// A link being resolved and opened.
    private let urlDisposable = MetaDisposable()

    private var contentView: ChatAttachments2k17ContentView?

    /// `peer` is the chat (a person, a group, a channel); with `threadId`, a forum and the topic whose attachments are
    /// shown. The screen opens at `initialKind` (a channel page's counter's), its menu changing it as usual.
    init(context: AccountContext, peer: EnginePeer, threadId: Int64? = nil, initialKind: ChatAttachments2k17Kind = .photos) {
        self.context = context
        self.peer = peer
        self.threadId = threadId
        self.kind = initialKind
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ChatAttachments2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder || previous.dateTimeFormat != presentationData.dateTimeFormat {
                self.presentationDataUpdated()
            }
        })

        // Telegram's media viewer hides the media it shows in its source, as a chat does.
        self.hiddenMediaDisposable = (context.sharedContext.mediaManager.galleryHiddenMediaManager.hiddenIds()
        |> deliverOnMainQueue).start(next: { [weak self] ids in
            guard let self else {
                return
            }
            var messageIds = Set<EngineMessage.Id>()
            for id in ids {
                switch id {
                case let .chat(accountId, messageId, _):
                    if accountId == self.context.account.id {
                        messageIds.insert(messageId)
                    }
                }
            }
            if self.hiddenMessageIds != messageIds {
                self.hiddenMessageIds = messageIds
                self.contentView?.update(hiddenMessageIds: messageIds)
            }
        })

        // The music player's track, for the music's rows (and a tap on it pausing it).
        self.playbackDisposable = (musicList2k17Playback(context: context, peerId: peer.id)
        |> deliverOnMainQueue).start(next: { [weak self] playback in
            guard let self else {
                return
            }
            self.playback = playback
            self.contentView?.update(playback: playback)
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.hiddenMediaDisposable?.dispose()
        self.playbackDisposable?.dispose()
        self.documentFetchDisposable.dispose()
        self.documentStatusDisposable.dispose()
        self.urlDisposable.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = chatAttachments2k17Colors(theme: self.presentationData.theme).lists.background

        let contentView = ChatAttachments2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.titlePressed = { [weak self] in
            guard let self else {
                return
            }
            self.setMenuOpen(!self.isMenuOpen)
        }
        contentView.menuSelected = { [weak self] id in
            self?.menuItemSelected(id)
        }
        contentView.menuDismissRequested = { [weak self] in
            self?.setMenuOpen(false)
        }
        contentView.makeKindView = { [weak self] kind in
            return self?.makeKindView(kind)
        }
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

        self.show(kind: self.kind)

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        self.isAppeared = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // The title's menu goes with the screen (another screen is pushed over it, or it is closed).
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        self.isAppeared = false
        // A document still being loaded to be opened is not opened over another screen.
        self.documentStatusDisposable.set(nil)
        self.loadingDocumentId = nil
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the status bar the theme's style: this screen's bar is blue by
        // day too, so the white one goes back (MoreScreen2k17 does the same).
        self.setStatusBarStyle(.White, animated: false)
        self.strings = ChatAttachments2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = chatAttachments2k17Colors(theme: self.presentationData.theme).lists.background
        }
        self.contentView?.update(presentationData: self.presentationData, strings: self.strings)
        self.contentView?.updateTitle(self.kind.title(strings: self.strings))
        if self.isMenuOpen {
            self.contentView?.setMenu(isOpen: true, items: self.menuItems())
        }
    }

    // MARK: - The kinds

    /// Shows `kind` under the bar, read from the first time it is shown; the title says it.
    private func show(kind: ChatAttachments2k17Kind) {
        self.kind = kind
        guard let contentView = self.contentView else {
            return
        }
        let loader = self.loader(kind: kind)
        contentView.show(kind: kind, state: loader.currentState)
        contentView.updateTitle(kind.title(strings: self.strings))
    }

    /// The kind's loader, made the first time.
    private func loader(kind: ChatAttachments2k17Kind) -> MediaList2k17Loader {
        if let loader = self.loaders[kind] {
            return loader
        }
        let loader = MediaList2k17Loader(context: self.context, peerId: self.peer.id, tag: kind.tag, threadId: self.threadId)
        loader.updated = { [weak self, weak loader] in
            guard let self, let loader else {
                return
            }
            self.contentView?.update(kind: kind, state: loader.currentState)
        }
        self.loaders[kind] = loader
        return loader
    }

    /// A kind's view, made the first time it is shown, its taps sent here.
    private func makeKindView(_ kind: ChatAttachments2k17Kind) -> ChatAttachments2k17KindView {
        let kindView: ChatAttachments2k17KindView
        switch kind {
        case .photos, .gifs:
            kindView = ChatAttachments2k17GridKindView(kind: kind, context: self.context, presentationData: self.presentationData)
        case .videos:
            kindView = ChatAttachments2k17VideoKindView(context: self.context, presentationData: self.presentationData)
        case .music:
            kindView = ChatAttachments2k17MusicKindView(context: self.context, presentationData: self.presentationData)
        case .documents, .links, .voice, .polls:
            kindView = ChatAttachments2k17RowsKindView(kind: kind, context: self.context, presentationData: self.presentationData)
        }
        kindView.openMessage = { [weak self] message in
            self?.open(message, kind: kind)
        }
        kindView.openMenu = { [weak self] message in
            self?.openMenu(message)
        }
        kindView.loadMore = { [weak self] in
            self?.loaders[kind]?.loadMore()
        }
        kindView.authorName = { [weak self] message in
            return self?.authorName(message) ?? ""
        }
        kindView.update(hiddenMessageIds: self.hiddenMessageIds)
        kindView.update(playback: self.playback)
        return kindView
    }

    /// A message's author's name: the person, or the chat for a post without one (a channel's).
    private func authorName(_ message: EngineMessage) -> String {
        let presentationData = self.presentationData
        let author = message.author ?? self.peer
        return author.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
    }

    // MARK: - The title's menu

    /// The title's menu (TitleMenu2k17View) opens under the bar, or closes.
    private func setMenuOpen(_ isOpen: Bool) {
        self.isMenuOpen = isOpen
        self.contentView?.setMenu(isOpen: isOpen, items: isOpen ? self.menuItems() : [])
    }

    private func menuItems() -> [TitleMenu2k17Item] {
        return ChatAttachments2k17Kind.allCases.map { kind in
            return TitleMenu2k17Item(id: kind.rawValue, title: kind.title(strings: self.strings), icon: kind.icon, isChecked: kind == self.kind)
        }
    }

    private func menuItemSelected(_ id: String) {
        self.setMenuOpen(false)
        guard let kind = ChatAttachments2k17Kind(rawValue: id), kind != self.kind else {
            return
        }
        self.show(kind: kind)
    }

    // MARK: - Opening

    /// A tap on a message of `kind`, as the dialog opens it.
    private func open(_ message: EngineMessage, kind: ChatAttachments2k17Kind) {
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        switch kind {
        case .photos, .videos, .gifs:
            // The viewer pages to the older media as the list goes, newest first.
            self.openChatMessage(message, reverseGalleryOrder: true)
        case .music:
            if let playback = self.playback, playback.messageId == message.id {
                self.context.sharedContext.mediaManager.playlistControl(.playback(.togglePlayPause), type: .music)
            } else {
                // Telegram's player, the chat's music its playlist from this track.
                self.openChatMessage(message, reverseGalleryOrder: false)
            }
        case .voice:
            // The row has already paused or played on the player's own message: another one starts here.
            self.openChatMessage(message, reverseGalleryOrder: false)
        case .documents:
            for media in message.engineMedia {
                if case let .file(file) = media {
                    self.openDocument(message: message, file: file)
                    return
                }
            }
        case .links:
            self.openLink(message)
        case .polls:
            // A poll is voted on and its results seen in the chat: the chat at its message.
            self.goToMessage(message)
        }
    }

    /// The location Telegram's viewers page through: the topic's for a forum topic, else the chat's.
    private var chatLocation: ChatLocation {
        if let threadId = self.threadId {
            return .replyThread(message: self.replyThreadMessage(threadId: threadId))
        }
        return .peer(id: self.peer.id)
    }

    private func replyThreadMessage(threadId: Int64) -> ChatReplyThreadMessage {
        return ChatReplyThreadMessage(peerId: self.peer.id, threadId: threadId, channelMessageId: nil, isChannelPost: false, isForumPost: true, isMonoforumPost: false, maxMessage: nil, maxReadIncomingMessageId: nil, maxReadOutgoingMessageId: nil, unreadCount: 0, initialFilledHoles: IndexSet(), initialAnchor: .automatic, isNotAvailable: false)
    }

    /// Telegram's viewer at `message` in the chat (the topic): the media viewer flying out of its tile or thumbnail, the
    /// player for a track or a voice message, a document's viewer. False if Telegram has none for it.
    @discardableResult
    private func openChatMessage(_ message: EngineMessage, reverseGalleryOrder: Bool) -> Bool {
        guard let navigationController = self.navigationController as? NavigationController else {
            return false
        }
        return self.context.sharedContext.openChatMessage(OpenChatMessageParams(context: self.context, chatLocation: self.chatLocation, chatFilterTag: nil, chatLocationContextHolder: nil, message: message._asMessage(), standalone: false, reverseMessageGalleryOrder: reverseGalleryOrder, navigationController: navigationController, dismissInput: {
        }, present: { [weak self] controller, arguments, _ in
            self?.present(controller, in: .window(.root), with: arguments)
        }, transitionNode: { [weak self] messageId, _, _ in
            guard let transition = self?.contentView?.mediaTransition(messageId: messageId) else {
                return nil
            }
            return (transition.node, transition.rect, transition.snapshot)
        }, addToTransitionSurface: { [weak self] view in
            self?.view.addSubview(view)
        }, openUrl: { [weak self] url in
            self?.openUrl(url, webpage: nil)
        }, openPeer: { [weak self] peer, navigation in
            self?.openResolvedPeer(EnginePeer(peer), navigation: navigation)
        }, callPeer: { _, _ in
        }, openConferenceCall: { _ in
        }, enqueueMessage: { _ in
        }, sendSticker: nil, sendEmoji: nil, setupTemporaryHiddenMedia: { _, _, _ in
        }, chatAvatarHiddenMedia: { _, _ in
        }))
    }

    /// A document: Telegram's viewer once the file is on the device; until then it is loaded (as a tap on it in the
    /// chat does) and opened when it is in, if the screen is still shown. A tap while it loads stops it.
    private func openDocument(message: EngineMessage, file: TelegramMediaFile) {
        let context = self.context
        if self.loadingDocumentId == message.id {
            self.loadingDocumentId = nil
            self.documentStatusDisposable.set(nil)
            self.documentFetchDisposable.set(nil)
            messageMediaFileCancelInteractiveFetch(context: context, messageId: message.id, file: file)
            return
        }
        let isLocal = messageFileMediaResourceStatus(context: context, file: file, message: message, isRecentActions: false)
        |> map { status -> Bool in
            if case .Local = status.fetchStatus {
                return true
            }
            return false
        }
        self.loadingDocumentId = message.id
        var startedFetch = false
        self.documentStatusDisposable.set((isLocal
        |> deliverOnMainQueue).start(next: { [weak self] isLocal in
            guard let self, self.loadingDocumentId == message.id else {
                return
            }
            if isLocal {
                self.loadingDocumentId = nil
                self.documentStatusDisposable.set(nil)
                if self.isAppeared {
                    self.openChatMessage(message, reverseGalleryOrder: false)
                }
            } else if !startedFetch {
                startedFetch = true
                self.documentFetchDisposable.set(messageMediaFileInteractiveFetched(context: context, message: message._asMessage(), file: file, userInitiated: true).start())
            }
        }))
    }

    /// A link's row: its address through Telegram's resolver, with its preview (Telegram opens its Instant View when the
    /// page has one, a chat or a post for a Telegram link).
    private func openLink(_ message: EngineMessage) {
        guard let row = chatAttachments2k17Rows(messages: [message], kind: .links).first, case let .link(url, webpage) = row.content else {
            return
        }
        self.openUrl(url, webpage: webpage)
    }

    private func openUrl(_ url: String, webpage: TelegramMediaWebpage?) {
        let context = self.context
        self.urlDisposable.set(context.sharedContext.openUserGeneratedUrl(context: context, peerId: self.peer.id, url: url, webpage: webpage, concealed: false, forceConcealed: false, skipUrlAuth: false, skipConcealedAlert: false, forceDark: false, present: { [weak self] controller in
            self?.present(controller, in: .window(.root))
        }, openResolved: { [weak self] resolved in
            self?.openResolved(resolved)
        }, progress: nil, alertDisplayUpdated: nil, concealedAlertOption: nil))
    }

    private func openResolved(_ resolved: ResolvedUrl) {
        let context = self.context
        context.sharedContext.openResolvedUrl(resolved, context: context, urlContext: .generic, navigationController: self.navigationController as? NavigationController, forceExternal: false, forceUpdate: false, openPeer: { [weak self] peer, navigation in
            self?.openResolvedPeer(peer, navigation: navigation)
        }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak self] controller, arguments in
            self?.present(controller, in: .window(.root), with: arguments)
        }, dismissInput: {
        }, contentContext: nil, progress: nil, completion: nil)
    }

    /// A peer a resolved link opens, the way the link asks (its chat, at a message, its profile, a bot's start), as
    /// Telegram's chat opens one; the app shows the 2к17 screens where it has them.
    private func openResolvedPeer(_ peer: EnginePeer, navigation: ChatControllerInteractionNavigateToPeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        let context = self.context
        switch navigation {
        case .default:
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
        case let .chat(_, subject, peekData):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), subject: subject, keepStack: .always, peekData: peekData))
        case .info:
            if peer.restrictionText(platform: "ios", contentSettings: context.currentContentSettings.with { $0 }) == nil {
                Task { @MainActor [weak self] in
                    guard let self else {
                        return
                    }
                    context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] pushed in
                        self?.push(pushed)
                    })
                }
            }
        case let .withBotStartPayload(botStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), botStart: botStart, keepStack: .always))
        case let .withAttachBot(attachBotStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), attachBotStart: attachBotStart, keepStack: .always))
        case let .withBotApp(botAppStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), botAppStart: botAppStart, keepStack: .always))
        }
    }

    // MARK: - The message's sheet

    /// A long press or a track's «•••»: «Перейти к сообщению», «Поделиться» (not for a message the chat protects from
    /// copying, as Telegram's share is not offered there), «Отмена».
    private func openMenu(_ message: EngineMessage) {
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = [
            ActionSheetButtonItem(title: strings.goToMessage, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.goToMessage(message)
            })
        ]
        if !message._asMessage().isCopyProtected() {
            items.append(ActionSheetButtonItem(title: strings.share, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.share(message)
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// «Перейти к сообщению»: the chat (the topic) at the message, highlighted, as the app opens a chat at a message: the
    /// 2к17 dialog under this screen goes to it (the app's hook), else Telegram's chat, showing the stored message first.
    private func goToMessage(_ message: EngineMessage) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        let location: NavigateToChatControllerParams.Location
        if let threadId = self.threadId {
            location = .replyThread(self.replyThreadMessage(threadId: threadId))
        } else {
            location = .peer(self.peer)
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: location, subject: .message(id: .id(message.id), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false, cachedAnchor: true), keepStack: .always, showsUnreadChatsBackBadge: false))
    }

    /// «Поделиться»: Telegram's share sheet with the message, as the News cards share a post.
    private func share(_ message: EngineMessage) {
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .messages([message._asMessage()]),
            externalShare: true
        ))
        self.present(shareController, in: .window(.root))
    }
}

// MARK: - The screen's view

/// The screen: the bar (the back chevron, the kind's title with its chevron), under it the kind's view (or an empty
/// kind's line), the title's menu over them while it is open.
private final class ChatAttachments2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: ChatAttachments2k17Strings
    private var colors: Tokens2k17.Attachments.Colors
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let barSeparatorView: UIView
    private let backButton: MoreScreen2k17BarButton
    private let titleButton: MessagesTitleButton2k17
    private let emptyView: ChatAttachments2k17EmptyView
    /// The title's menu, hidden while closed.
    private let menuView: TitleMenu2k17View
    /// The menu's rows while it is open (they stay on the panel while it closes).
    private var menuItems: [TitleMenu2k17Item] = []

    /// The kinds' views shown so far, and the one shown now.
    private var kindViews: [ChatAttachments2k17Kind: ChatAttachments2k17KindView] = [:]
    private var kind: ChatAttachments2k17Kind?

    var backPressed: (() -> Void)?
    var titlePressed: (() -> Void)?
    /// A row of the menu was pressed: its id (the kind's raw value).
    var menuSelected: ((String) -> Void)?
    var menuDismissRequested: (() -> Void)?
    /// Makes a kind's view the first time the kind is shown.
    var makeKindView: ((ChatAttachments2k17Kind) -> ChatAttachments2k17KindView?)?

    init(context: AccountContext, presentationData: PresentationData, strings: ChatAttachments2k17Strings) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = chatAttachments2k17Colors(theme: presentationData.theme)

        self.barView = UIView()
        self.barSeparatorView = UIView()
        self.barSeparatorView.isUserInteractionEnabled = false
        self.backButton = MoreScreen2k17BarButton()
        self.titleButton = MessagesTitleButton2k17(frame: CGRect())
        self.emptyView = ChatAttachments2k17EmptyView(frame: CGRect())
        self.emptyView.isHidden = true
        self.menuView = TitleMenu2k17View(frame: CGRect())

        super.init(frame: CGRect())

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.titleButton.pressed = { [weak self] in
            self?.titlePressed?()
        }
        self.menuView.itemSelected = { [weak self] id in
            self?.menuSelected?(id)
        }
        self.menuView.dimTapped = { [weak self] in
            self?.menuDismissRequested?()
        }

        self.addSubview(self.emptyView)
        // The title's menu over the content, under the bar it slides out from under and the bar's hairline, which stays
        // over the panel's first pixel as in the reference.
        self.addSubview(self.menuView)
        self.addSubview(self.barSeparatorView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleButton)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(presentationData: PresentationData, strings: ChatAttachments2k17Strings) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = chatAttachments2k17Colors(theme: presentationData.theme)
        self.updateColors()
        for kindView in self.kindViews.values {
            kindView.update(presentationData: presentationData)
        }
        self.menuView.update(items: self.menuItems, presentationData: presentationData)
        self.updateEmpty()
    }

    /// The bar's title: the kind shown.
    func updateTitle(_ title: String) {
        self.titleButton.update(title: title, color: moreScreen2k17Colors(theme: self.presentationData.theme).barForeground, hint: self.strings.titleHint)
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
    }

    /// Shows `kind`'s view (made the first time) with `state`, the others hidden.
    func show(kind: ChatAttachments2k17Kind, state: MediaList2k17State) {
        let kindView: ChatAttachments2k17KindView
        if let current = self.kindViews[kind] {
            kindView = current
        } else {
            guard let made = self.makeKindView?(kind) else {
                return
            }
            kindView = made
            self.kindViews[kind] = kindView
            self.insertSubview(kindView, belowSubview: self.emptyView)
        }
        self.kind = kind
        for (otherKind, otherView) in self.kindViews where otherKind != kind {
            otherView.isHidden = true
        }
        if let currentLayout = self.currentLayout {
            self.layoutKindView(kindView, layout: currentLayout)
        }
        kindView.update(state: state)
        self.updateEmpty()
    }

    /// `kind`'s messages read again.
    func update(kind: ChatAttachments2k17Kind, state: MediaList2k17State) {
        guard let kindView = self.kindViews[kind] else {
            return
        }
        kindView.update(state: state)
        if kind == self.kind {
            self.updateEmpty()
        }
    }

    func update(hiddenMessageIds: Set<EngineMessage.Id>) {
        for kindView in self.kindViews.values {
            kindView.update(hiddenMessageIds: hiddenMessageIds)
        }
    }

    func update(playback: MusicList2k17Playback?) {
        for kindView in self.kindViews.values {
            kindView.update(playback: playback)
        }
    }

    func scrollToTop() {
        if let kind = self.kind {
            self.kindViews[kind]?.scrollToTop()
        }
    }

    /// The picture of `messageId` in the kind shown, for Telegram's viewer.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        guard let kind = self.kind, let kindView = self.kindViews[kind], !kindView.isHidden else {
            return nil
        }
        return kindView.mediaTransition(messageId: messageId)
    }

    /// An empty kind: its line in the middle, its view hidden; otherwise its view.
    private func updateEmpty() {
        guard let kind = self.kind, let kindView = self.kindViews[kind] else {
            self.emptyView.isHidden = true
            return
        }
        let isEmpty = kindView.isEmpty
        kindView.isHidden = isEmpty
        self.emptyView.isHidden = !isEmpty
        if isEmpty {
            self.emptyView.update(text: kind.emptyText(strings: self.strings), colors: self.colors)
        }
    }

    // MARK: The title's menu

    /// The title's menu opens under the bar with `items`, or takes them while it is open; or it closes (`items` are not
    /// used then: the rows stay on the panel while it goes).
    func setMenu(isOpen: Bool, items: [TitleMenu2k17Item]) {
        self.titleButton.isOpen = isOpen
        if isOpen {
            self.menuItems = items
            self.menuView.update(items: items, presentationData: self.presentationData)
        }
        self.menuView.setOpen(isOpen, animated: true, completion: nil)
    }

    // MARK: Layout

    private func barHeight(layout: ContainerViewLayout) -> CGFloat {
        return (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout
        let size = layout.size
        let barHeight = self.barHeight(layout: layout)

        self.layoutBar(layout: layout)

        let contentFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        self.emptyView.frame = contentFrame
        self.emptyView.sideInsets = (layout.safeInsets.left, layout.safeInsets.right)
        if let kind = self.kind, let kindView = self.kindViews[kind] {
            self.layoutKindView(kindView, layout: layout)
        }

        // The menu over the whole screen, its panel from the bar's bottom edge.
        self.menuView.frame = CGRect(origin: CGPoint(), size: size)
        self.menuView.updateLayout(size: size, top: barHeight, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
    }

    /// A kind's view under the bar, its end clear of the home indicator.
    private func layoutKindView(_ kindView: ChatAttachments2k17KindView, layout: ContainerViewLayout) {
        let size = layout.size
        let barHeight = self.barHeight(layout: layout)
        let frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        kindView.frame = frame
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        kindView.updateLayout(size: frame.size, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: bottomInset)
    }

    /// The bar, the status bar's area above it in the bar's colour: the back chevron, the title with its chevron, the
    /// hairline under it. As the reference's, the title alone is centred on the screen, the chevron after it.
    private func layoutBar(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)
        self.barSeparatorView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: UIScreenPixel)

        // The back chevron, its tap target centred on it, where the other 2к17 screens have it.
        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // The title with its chevron; it keeps as far from the right safe edge (and a status island beside the bar) as
        // the back button's right edge is from the left one. Its button is the bar's height under the status bar.
        let titleMinX = backFrame.maxX
        let titleMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset)
        let chevronWidth = Tokens2k17.Messages.Menu.titleChevronSpacing + Tokens2k17.Messages.Menu.titleChevronSize.width
        let titleButtonWidth = min(self.titleButton.contentWidth, max(0.0, titleMaxX - titleMinX))
        let titleWidth = max(0.0, titleButtonWidth - chevronWidth)
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX - chevronWidth)
        self.titleButton.frame = CGRect(x: titleX, y: statusBarHeight, width: titleButtonWidth, height: Tokens2k17.More.barHeight)
    }

    private func updateColors() {
        let moreColors = moreScreen2k17Colors(theme: self.presentationData.theme)
        self.barView.backgroundColor = moreColors.barBackground
        self.barSeparatorView.backgroundColor = self.colors.barSeparator
        self.backButton.update(image: MoreIcon2k17.back.image(color: moreColors.barForeground), accessibilityLabel: self.strings.back)
        self.backgroundColor = self.colors.lists.background
        if let kind = self.kind {
            self.titleButton.update(title: kind.title(strings: self.strings), color: moreColors.barForeground, hint: self.strings.titleHint)
            if !self.emptyView.isHidden {
                self.emptyView.update(text: kind.emptyText(strings: self.strings), colors: self.colors)
            }
        }
    }
}
