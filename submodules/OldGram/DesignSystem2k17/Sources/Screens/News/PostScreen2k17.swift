import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import UndoUI
import OverlayStatusController
import PresentationDataUtils

// OldGram: the reference's «Запись» screen for a channel post of the 2к17 News feed, opened by the post's comments
// button (NewsScreen2k17). More's blue bar with the back chevron, «Запись» and «•••» («Скопировать ссылку», «Перейти в
// канал»), then a white list: the post's card as the feed draws it (NewsPostCard2k17View, its whole text, without its
// own «•••»), «Показать ещё K из M комментариев» while older comments are not loaded, and the comments in the
// reference's two-level threads (2019, drawn in the 2018 look): a comment to the post starts a thread, and every
// comment under it (an answer to it or to an answer, at any depth) is listed under it in one second level, oldest
// first. A thread shows its first answer, then «— Показать N ответов», which opens the rest in place, then its
// «Комментарий» field, which starts an answer to the thread's first comment. At the bottom the reference's input bar
// (PostCommentInputBar2k17View), over the home indicator's area and moving up with the keyboard, the list's end
// following it; it answers the post, or a comment in reply mode («ответ Александру ×»). The comments are the post's
// discussion thread (CommentsThread2k17); the rows and the bar are PostComments2k17Views'. Opened from the comments
// button, the screen is scrolled to the newest comments and the field is focused, as the reference opened it; opened
// at a comment (a reply the Notifications tab lists), it reads older comments until that one is in, scrolls to it and
// tints it light blue for a moment. The card's avatar and name open the channel's 2к17 page (ChannelScreen2k17; back
// to it when the screen was opened from it). What the screen does not have opens Telegram's screens: the author's page
// or chat, the gallery at a photo (paging through the thread's media), a link's target, the thread's chat for
// attachments (the paperclip), the report sheet.
final class PostScreen2k17: ViewController {
    /// How long a wait goes on before Telegram's spinner covers the screen.
    private static let progressDelay: Double = 0.25
    /// How often the comments' and the post's dates on screen are shown again («только что» becomes «минуту назад»).
    private static let dateUpdateInterval: Double = 30.0
    /// How long after a send the screen waits for the new comment to scroll to it.
    private static let sentCommentScrollTimeout: Double = 10.0
    /// How long the screen opened at a comment waits for that comment to be read (each page of older comments asked
    /// for it starts the wait again) before it gives up and stays at the post.
    private static let focusCommentTimeout: Double = 10.0

    private let context: AccountContext
    private let thread: CommentsThread2k17

    private var presentationData: PresentationData
    private var strings: PostScreen2k17Strings
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?
    private var postDisposable: Disposable?
    private var accountPeerDisposable: Disposable?
    /// The messages whose photo or video Telegram's media viewer shows, hidden in their rows meanwhile.
    private var hiddenMediaDisposable: Disposable?
    private var dateTimer: SwiftSignalKit.Timer?
    /// The post's link being made.
    private let linkDisposable = MetaDisposable()
    /// A link being resolved and opened.
    private let urlDisposable = MetaDisposable()
    /// A mentioned peer being read.
    private let peerDisposable = MetaDisposable()
    /// Telegram's built-in reactions being read for the post's reactions popup.
    private let reactionsDisposable = MetaDisposable()

    /// The post, as the thread keeps it current (its counters, its reactions).
    private var post: NewsFeedPost2k17
    private var state: NewsCommentsState2k17
    /// The account, for the threads' «Комментарий» fields.
    private var accountPeer: EnginePeer?
    /// The threads opened by «Показать N ответов» (their first comments' stableIds), as long as the screen lives.
    private var expandedThreadIds = Set<UInt32>()
    /// The comment the bar answers (reply mode); nil: the post.
    private var replyTarget: NewsComment2k17?
    /// A comment just sent: the list scrolls to it once it shows (a comment not among `knownIds`, the account's own).
    private var pendingSentComment: (knownIds: Set<UInt32>, deadline: Double)?
    /// Opened from the comments button: the field is focused once the account may write.
    private var wantsInitialFocus: Bool
    /// Opened at a comment (a reply the Notifications tab lists): its message, and when the wait for it to be read ends.
    private var pendingFocusComment: (messageId: EngineMessage.Id, deadline: Double)?
    /// The comment scrolled to before the screen was on show: it is highlighted when the screen appears.
    private var pendingHighlightId: UInt32?
    /// Between viewDidAppear and viewDidDisappear.
    private var isAppeared = false

    private var contentView: PostScreen2k17ContentView?

    /// `focusComments`: opened from the comments button (scrolled to the end, input focused, as the reference did).
    /// `focusCommentId`: opened at that comment (a message of the post's discussion thread, as a reply the
    /// Notifications tab lists): older comments are read until it is among them, then the list is scrolled to it and it
    /// is highlighted; if it is never read (deleted, older than the comments the screen reads), the screen stays at the
    /// post.
    init(context: AccountContext, post: NewsFeedPost2k17, focusComments: Bool, focusCommentId: EngineMessage.Id? = nil) {
        self.context = context
        self.post = post
        let thread = CommentsThread2k17(context: context, post: post)
        self.thread = thread
        self.state = thread.currentState
        self.wantsInitialFocus = focusComments && focusCommentId == nil
        self.pendingFocusComment = focusCommentId.flatMap { ($0, CFAbsoluteTimeGetCurrent() + PostScreen2k17.focusCommentTimeout) }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = PostScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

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
        self.stateDisposable = (thread.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.stateUpdated(state)
        })
        self.postDisposable = (thread.post
        |> deliverOnMainQueue).start(next: { [weak self] post in
            guard let self else {
                return
            }
            self.post = post
            self.updateContent()
        })
        self.accountPeerDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self else {
                return
            }
            self.accountPeer = peer
            self.updateContent()
        })
        // The media viewer hides the photo or video it shows in its source, as a chat does.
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
            self.contentView?.update(hiddenMediaIds: messageIds)
        })

        // The thread is read while the screen is on the stack: from now (its push) until it goes.
        thread.start()
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
        self.postDisposable?.dispose()
        self.accountPeerDisposable?.dispose()
        self.hiddenMediaDisposable?.dispose()
        self.dateTimer?.invalidate()
        self.linkDisposable.dispose()
        self.urlDisposable.dispose()
        self.peerDisposable.dispose()
        self.reactionsDisposable.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = postComments2k17Colors(theme: self.presentationData.theme).background

        let contentView = PostScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, content: self.makeContent(), keepsToEnd: self.wantsInitialFocus)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.morePressed = { [weak self] in
            self?.openScreenMenu()
        }
        contentView.postAction = { [weak self] action in
            self?.postActionPressed(action)
        }
        contentView.commentAction = { [weak self] action, comment in
            self?.commentActionPressed(action, comment: comment)
        }
        contentView.showRepliesPressed = { [weak self] rootId in
            self?.expandThread(rootId: rootId)
        }
        contentView.threadFieldPressed = { [weak self] root in
            self?.startReply(to: root)
        }
        contentView.showOlderPressed = { [weak self] in
            self?.loadOlder()
        }
        contentView.retryPressed = { [weak self] in
            self?.thread.retry()
        }
        contentView.visibleCommentsChanged = { [weak self] ids in
            guard let self, self.isAppeared else {
                return
            }
            self.thread.setVisibleComments(ids)
        }
        contentView.draggingBegan = { [weak self] in
            // The list is the reader's: a comment the screen was opened at, not read yet, is not jumped to any more.
            self?.pendingFocusComment = nil
        }

        let inputBar = contentView.inputBar
        inputBar.sendPressed = { [weak self] text in
            self?.send(text: text)
        }
        inputBar.attachPressed = { [weak self] in
            self?.openThreadChat()
        }
        inputBar.sendAsPressed = { [weak self] in
            self?.openSendAsMenu()
        }
        inputBar.cancelReplyPressed = { [weak self] in
            self?.cancelReply()
        }
        inputBar.joinPressed = { [weak self] in
            self?.join()
        }
        inputBar.heightChanged = { [weak self] in
            self?.contentView?.inputBarHeightChanged()
        }

        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        self.updateInputBar()

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout, transition: transition)
        }
        self.focusCommentIfNeeded()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        self.isAppeared = true
        self.thread.setVisibleComments(self.contentView?.visibleCommentIds() ?? [])
        self.contentView?.updateDates()
        if self.dateTimer == nil {
            let dateTimer = SwiftSignalKit.Timer(timeout: PostScreen2k17.dateUpdateInterval, repeat: true, completion: { [weak self] in
                self?.contentView?.updateDates()
            }, queue: Queue.mainQueue())
            self.dateTimer = dateTimer
            dateTimer.start()
        }
        self.focusInitiallyIfNeeded()
        self.focusCommentIfNeeded()
        if let pendingHighlightId = self.pendingHighlightId {
            self.pendingHighlightId = nil
            self.contentView?.highlightComment(stableId: pendingHighlightId)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // The keyboard goes with the screen (another screen is pushed over it, or it is closed); the text stays.
        self.contentView?.inputBar.unfocus()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        self.isAppeared = false
        self.thread.setVisibleComments([])
        self.dateTimer?.invalidate()
        self.dateTimer = nil
        // A mention still being read is given up: its screen would come over another one.
        self.peerDisposable.set(nil)
        self.reactionsDisposable.set(nil)
        self.contentView?.dismissReactionPicker(animated: false)
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the status bar the theme's style: this screen's bar is blue by
        // day too, so the white one goes back (MoreScreen2k17 does the same).
        self.setStatusBarStyle(.White, animated: false)
        self.strings = PostScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = postComments2k17Colors(theme: self.presentationData.theme).background
        }
        // The reactions popup is in the old colours: it goes.
        self.contentView?.dismissReactionPicker(animated: false)
        self.contentView?.update(presentationData: self.presentationData, strings: self.strings)
        self.updateInputBar()
    }

    // MARK: - The content

    private func stateUpdated(_ state: NewsCommentsState2k17) {
        self.state = state
        // The comment answered may have changed (its reactions) or gone (deleted): the bar follows.
        if let replyTarget = self.replyTarget {
            self.replyTarget = self.comment(stableId: replyTarget.stableId)
        }
        switch state.phase {
        case .failed, .notAvailable:
            self.wantsInitialFocus = false
        case .resolving, .loaded:
            break
        }
        self.updateContent()
        self.updateInputBar()
        self.scrollToSentCommentIfNeeded()
        self.focusInitiallyIfNeeded()
        self.focusCommentIfNeeded()
    }

    private func makeContent() -> PostScreen2k17Content {
        return PostScreen2k17Content(post: self.post, state: self.state, expandedThreadIds: self.expandedThreadIds, fieldPeer: self.fieldPeer(), showsThreadFields: self.canWrite)
    }

    private func updateContent() {
        self.contentView?.update(content: self.makeContent())
    }

    /// The account may write a comment now or once slow mode lets it: the threads' fields and «Ответить» start one.
    private var canWrite: Bool {
        switch self.state.composer {
        case .available, .slowmode:
            return true
        case .hidden, .join, .restricted:
            return false
        }
    }

    /// The avatar of the threads' «Комментарий» fields: the author the account writes as (itself, a channel, the group).
    private func fieldPeer() -> EnginePeer? {
        if case let .available(sendAsPeers, currentSendAs, _) = self.state.composer, let currentSendAs, currentSendAs != self.context.account.peerId, let peer = sendAsPeers.first(where: { $0.id == currentSendAs }) {
            return peer
        }
        return self.accountPeer
    }

    /// The comment of the row `stableId`, as the thread has it now.
    private func comment(stableId: UInt32) -> NewsComment2k17? {
        for thread in self.state.threads {
            if thread.root.stableId == stableId {
                return thread.root
            }
            if let reply = thread.replies.first(where: { $0.stableId == stableId }) {
                return reply
            }
        }
        return nil
    }

    /// The thread the comment `stableId` is in: its first comment's stableId.
    private func threadRootId(containing stableId: UInt32) -> UInt32? {
        for thread in self.state.threads {
            if thread.root.stableId == stableId || thread.replies.contains(where: { $0.stableId == stableId }) {
                return thread.root.stableId
            }
        }
        return nil
    }

    private func allCommentIds() -> Set<UInt32> {
        var ids = Set<UInt32>()
        for thread in self.state.threads {
            ids.insert(thread.root.stableId)
            for reply in thread.replies {
                ids.insert(reply.stableId)
            }
        }
        return ids
    }

    /// «Показать N ответов»: the rest of the thread, in place.
    private func expandThread(rootId: UInt32) {
        if self.expandedThreadIds.insert(rootId).inserted {
            self.contentView?.update(content: self.makeContent(), animated: true)
        }
    }

    /// «Показать ещё K из M комментариев».
    private func loadOlder() {
        let state = self.state
        if state.canLoadOlder && !state.isLoadingOlder {
            self.thread.loadOlder()
        }
    }

    /// The field is focused once, when the screen was opened from the comments button, it is on screen and the account
    /// may write.
    private func focusInitiallyIfNeeded() {
        guard self.wantsInitialFocus, self.isAppeared, let contentView = self.contentView else {
            return
        }
        if case .available = self.state.composer {
            self.wantsInitialFocus = false
            contentView.inputBar.focus()
        }
    }

    /// Opened at a comment: once it is among the comments read (pages of older ones are asked for until it is, as
    /// «Показать ещё» reads them), its thread is opened if it is behind «Показать N ответов», the list is scrolled to it,
    /// and it is highlighted once the screen is on show. Given up when the thread cannot be read or the wait runs out:
    /// the screen then stays at the post.
    private func focusCommentIfNeeded() {
        guard let pending = self.pendingFocusComment, let contentView = self.contentView else {
            return
        }
        let now = CFAbsoluteTimeGetCurrent()
        switch self.state.phase {
        case .failed, .notAvailable:
            self.pendingFocusComment = nil
            return
        case .resolving:
            // The thread's own wait for the server is under way (it fails by itself): the wait for the comment starts
            // once the comments are in.
            self.pendingFocusComment = (pending.messageId, now + PostScreen2k17.focusCommentTimeout)
            return
        case .loaded:
            break
        }
        if now > pending.deadline {
            self.pendingFocusComment = nil
            return
        }
        var found: (rootId: UInt32, comment: NewsComment2k17, replyIndex: Int?)?
        for commentThread in self.state.threads {
            if commentThread.root.messages.contains(where: { $0.id == pending.messageId }) {
                found = (commentThread.root.stableId, commentThread.root, nil)
                break
            }
            if let index = commentThread.replies.firstIndex(where: { $0.messages.contains(where: { $0.id == pending.messageId }) }) {
                found = (commentThread.root.stableId, commentThread.replies[index], index)
                break
            }
        }
        guard let found else {
            if self.state.canLoadOlder {
                self.pendingFocusComment = (pending.messageId, now + PostScreen2k17.focusCommentTimeout)
                self.thread.loadOlder()
            }
            return
        }
        // An answer after the thread's first is behind «Показать N ответов»: the thread opens.
        if let replyIndex = found.replyIndex, replyIndex > 0, self.expandedThreadIds.insert(found.rootId).inserted {
            self.updateContent()
        }
        // Not laid out yet: done after the next layout.
        guard contentView.focus(commentStableId: found.comment.stableId, animated: self.isAppeared) else {
            return
        }
        self.pendingFocusComment = nil
        if self.isAppeared {
            contentView.highlightComment(stableId: found.comment.stableId)
        } else {
            self.pendingHighlightId = found.comment.stableId
        }
    }

    /// Scrolls to the comment the account just sent once it shows.
    private func scrollToSentCommentIfNeeded() {
        guard let pending = self.pendingSentComment else {
            return
        }
        if CFAbsoluteTimeGetCurrent() > pending.deadline {
            self.pendingSentComment = nil
            return
        }
        for thread in self.state.threads {
            for comment in [thread.root] + thread.replies where comment.isOutgoing && !pending.knownIds.contains(comment.stableId) {
                self.pendingSentComment = nil
                self.contentView?.scrollToComment(stableId: comment.stableId, animated: true)
                return
            }
        }
    }

    // MARK: - The input bar

    /// The bar for the composer's state, the author the account writes as, and the comment it answers.
    private func updateInputBar() {
        guard let contentView = self.contentView else {
            return
        }
        var sendAsName: String?
        if case let .available(sendAsPeers, currentSendAs, _) = self.state.composer, sendAsPeers.count > 1 {
            let currentId = currentSendAs ?? self.context.account.peerId
            if currentId == self.context.account.peerId {
                sendAsName = self.strings.ownName
            } else if let peer = sendAsPeers.first(where: { $0.id == currentId }) {
                sendAsName = peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
            }
        }
        let replyToName = self.replyTarget.flatMap { postScreen2k17ReplyName($0) }
        contentView.updateInputBar(composer: self.state.composer, sendAsName: sendAsName, replyToName: replyToName)
    }

    private func send(text: String) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return
        }
        if case let .available(_, _, paidStars) = self.state.composer, paidStars != nil {
            // The group charges for comments: Telegram's thread chat sends it, asking before it pays.
            self.openThreadChat()
            return
        }
        let replyTarget = self.replyTarget
        let knownIds = self.allCommentIds()
        if !self.thread.send(text: trimmed, replyTo: replyTarget?.message.id) {
            return
        }
        // An answer shows in its thread, which opens for it.
        if let replyTarget, let rootId = self.threadRootId(containing: replyTarget.stableId) {
            self.expandedThreadIds.insert(rootId)
        }
        self.replyTarget = nil
        self.contentView?.inputBar.text = ""
        self.pendingSentComment = (knownIds, CFAbsoluteTimeGetCurrent() + PostScreen2k17.sentCommentScrollTimeout)
        self.updateInputBar()
        self.updateContent()
        self.scrollToSentCommentIfNeeded()
    }

    /// Reply mode on `comment` («ответ Имя ×» over the field), the field focused.
    private func startReply(to comment: NewsComment2k17) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if !self.canWrite || comment.isSending || comment.isFailed {
            return
        }
        self.replyTarget = comment
        self.updateInputBar()
        self.contentView?.inputBar.focus()
    }

    private func cancelReply() {
        if self.replyTarget == nil {
            return
        }
        self.replyTarget = nil
        self.updateInputBar()
    }

    private func join() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.thread.join()
    }

    /// «от своего имени»: a sheet of the authors the account may write as, the current one checked.
    private func openSendAsMenu() {
        guard case let .available(sendAsPeers, currentSendAs, _) = self.state.composer, sendAsPeers.count > 1 else {
            return
        }
        self.contentView?.inputBar.unfocus()
        let accountPeerId = self.context.account.peerId
        let currentId = currentSendAs ?? accountPeerId
        let presentationData = self.presentationData
        let actionSheet = ActionSheetController(presentationData: presentationData)
        var items: [ActionSheetItem] = [
            ActionSheetTextItem(title: self.strings.sendAsTitle, parseMarkdown: false)
        ]
        for peer in sendAsPeers {
            let title: String
            if peer.id == accountPeerId {
                title = self.strings.sendAsSelf
            } else {
                title = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
            }
            let peerId = peer.id
            items.append(ActionSheetCheckboxItem(title: title, label: "", value: peerId == currentId, action: { [weak self, weak actionSheet] _ in
                actionSheet?.dismissAnimated()
                self?.thread.setSendAs(peerId)
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// The paperclip (and a comment where the group charges for them): Telegram's chat of the thread, with its attachment
    /// menu, the text typed so far and the comment answered carried over (the bar is emptied). It shares the thread's
    /// context with this screen.
    private func openThreadChat() {
        guard let navigationController = self.navigationController as? NavigationController, case let .replyThread(message)? = self.thread.chatLocation else {
            return
        }
        let text = self.contentView?.inputBar.text ?? ""
        var inputState: ChatTextInputState?
        if !text.isEmpty {
            let length = (text as NSString).length
            inputState = ChatTextInputState(inputText: NSAttributedString(string: text), selectionRange: length ..< length)
        }
        var subject: ChatControllerSubject?
        if let replyTarget = self.replyTarget, replyTarget.message.id.namespace == Namespaces.Message.Cloud {
            subject = .message(id: .id(replyTarget.message.id), highlight: nil, timecode: nil, setupReply: true)
        }
        self.contentView?.inputBar.unfocus()
        self.contentView?.inputBar.text = ""
        self.replyTarget = nil
        self.updateInputBar()
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .replyThread(message), chatLocationContextHolder: self.thread.chatLocationContextHolder, subject: subject, updateTextInputState: inputState, activateInput: .text, keepStack: .always, showsUnreadChatsBackBadge: false))
    }

    // MARK: - The comments

    private func commentActionPressed(_ action: NewsCommentAction2k17, comment: NewsComment2k17) {
        switch action {
        case .author:
            if let author = comment.author {
                self.openPeer(author)
            }
        case .reply:
            self.startReply(to: comment)
        case .like:
            self.toggleLike(comment)
        case .menu:
            self.openCommentMenu(comment)
        case let .media(messageId):
            if let message = comment.messages.first(where: { $0.id == messageId }) {
                let _ = self.openMedia(message: message, isComment: true)
            }
        case let .link(link):
            self.openLink(link)
        case .resend:
            self.thread.resend(comment: comment)
        }
    }

    private func toggleLike(_ comment: NewsComment2k17) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if comment.isSending || comment.isFailed || postScreen2k17ReactionsDisabled(self.state.allowedReactions) {
            return
        }
        self.thread.toggleLike(comment: comment)
    }

    /// A tap on a comment: the reference's sheet. «Ответить», «Мне нравится» (or «Больше не нравится»), «Скопировать»,
    /// «Удалить комментарий» (the account's own, or as the group's admin), «Пожаловаться» (another's), «Отмена». A
    /// comment being sent or not sent has only its text and its removal.
    private func openCommentMenu(_ comment: NewsComment2k17) {
        self.contentView?.inputBar.unfocus()
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        let isSent = !comment.isSending && !comment.isFailed
        if isSent && self.canWrite {
            items.append(ActionSheetButtonItem(title: strings.reply, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.startReply(to: comment)
            }))
        }
        if isSent && !postScreen2k17ReactionsDisabled(self.state.allowedReactions) {
            items.append(ActionSheetButtonItem(title: comment.isLiked ? strings.unlike : strings.like, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.toggleLike(comment)
            }))
        }
        let text = postScreen2k17Text(comment)
        if !text.isEmpty && !comment.messages.contains(where: { $0._asMessage().isCopyProtected() }) {
            items.append(ActionSheetButtonItem(title: strings.copy, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                guard let self else {
                    return
                }
                UIPasteboard.general.string = text
                self.presentToast(.copy(text: self.strings.textCopied))
            }))
        }
        if comment.canDelete {
            items.append(ActionSheetButtonItem(title: strings.deleteComment, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.thread.delete(comment: comment)
            }))
        }
        if isSent && comment.canReport {
            items.append(ActionSheetButtonItem(title: strings.report, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.report(comment)
            }))
        }
        if items.isEmpty {
            return
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Telegram's report sheet for the comment (an album's every message).
    private func report(_ comment: NewsComment2k17) {
        let ids = comment.messages.map { $0.id }
        self.context.sharedContext.makeContentReportScreen(context: self.context, subject: .messages(ids), forceDark: false, present: { [weak self] controller in
            self?.present(controller, in: .window(.root))
        }, completion: {}, requestSelectMessages: nil)
    }

    // MARK: - The post

    private func postActionPressed(_ action: NewsPostAction2k17) {
        let post = self.post
        switch action {
        case .channel:
            self.openChannel(post.channel)
        case .forwardSource:
            self.openForwardSource(post)
        case .more:
            self.openScreenMenu()
        case let .media(messageId):
            if let message = post.messages.first(where: { $0.id == messageId }) {
                let _ = self.openMedia(message: message, isComment: false)
            }
        case let .link(link):
            self.openLink(link)
        case .showMore:
            // The card shows the whole text already.
            break
        case .webpage:
            self.openWebpage(post)
        case .openInChannel:
            self.openInChannel(post)
        case .like:
            self.openReactionPicker()
        case .comments:
            // The comments' button: the newest comments, and the field.
            self.contentView?.scrollToEnd(animated: true)
            if case .available = self.state.composer {
                self.contentView?.inputBar.focus()
            }
        case .share:
            self.sharePost(post)
        }
    }

    /// «•••» in the bar, as the feed's card's: «Скопировать ссылку», «Перейти в канал», «Отмена».
    private func openScreenMenu() {
        self.contentView?.inputBar.unfocus()
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.copyLink, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.copyLink()
                }),
                ActionSheetButtonItem(title: strings.goToChannel, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    guard let self else {
                        return
                    }
                    self.openInChannel(self.post)
                })
            ]),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// The post's link, copied, with a toast: t.me/<username>/<id> for a public channel at once, otherwise the link
    /// Telegram makes for it (a private channel's t.me/c/… one, for its members).
    private func copyLink() {
        let post = self.post
        guard let messageId = post.messages.first?.id else {
            return
        }
        if let addressName = post.channel.addressName, !addressName.isEmpty {
            self.linkCopied("https://t.me/\(addressName)/\(messageId.id)")
            return
        }
        self.linkDisposable.set((self.context.engine.messages.exportMessageLink(peerId: messageId.peerId, messageId: messageId)
        |> deliverOnMainQueue).start(next: { [weak self] link in
            guard let self, let link else {
                return
            }
            self.linkCopied(link)
        }))
    }

    private func linkCopied(_ link: String) {
        UIPasteboard.general.string = link
        self.presentToast(.linkCopied(title: nil, text: self.strings.linkCopied))
    }

    /// The heart of the post's card: the reactions popup over the list, as in the feed (NewsReactionPicker2k17View: the
    /// post's reactions with their counts, then the others its channel allows).
    private func openReactionPicker() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if self.contentView?.isReactionPickerShown ?? true {
            return
        }
        self.contentView?.inputBar.unfocus()
        self.reactionsDisposable.set((self.context.engine.stickers.availableReactions()
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] availableReactions in
            guard let self, self.isAppeared, let contentView = self.contentView, !contentView.isReactionPickerShown else {
                return
            }
            // The post as the thread has it now (its reactions may have changed while the reactions were read).
            let items = newsReactionPicker2k17Items(post: self.post, availableReactions: availableReactions)
            if items.isEmpty {
                return
            }
            let picker = NewsReactionPicker2k17View(context: self.context, items: items, presentationData: self.presentationData)
            picker.selected = { [weak self] reaction in
                self?.setPostReaction(reaction)
            }
            contentView.presentReactionPicker(picker)
        }))
    }

    /// The account's reaction on the post (on the message whose reactions the card shows), or none; as NewsFeed2k17
    /// sets it.
    private func setPostReaction(_ reaction: MessageReaction.Reaction?) {
        guard let message = self.post.reactionsMessage, message.id.namespace == Namespaces.Message.Cloud else {
            return
        }
        var reactions: [UpdateMessageReaction] = []
        if let reaction {
            switch reaction {
            case let .builtin(value):
                reactions = [.builtin(value)]
            case let .custom(fileId):
                reactions = [.custom(fileId: fileId, file: nil)]
            case .stars:
                return
            }
        }
        self.context.engine.messages.setMessageReactions(ids: [message.id], reactions: reactions)
    }

    /// Telegram's share sheet with the post's messages (an album's all).
    private func sharePost(_ post: NewsFeedPost2k17) {
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .messages(post.messages.map { $0._asMessage() }),
            externalShare: true
        ))
        self.present(shareController, in: .window(.root))
    }

    // MARK: - Opening

    /// The channel's 2к17 page (the card's avatar and name), which the app opens for Telegram's profile of a broadcast
    /// channel (ChannelScreen2k17), on the stack over this screen; opened from that channel's page, back to it instead.
    private func openChannel(_ channel: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.contentView?.inputBar.unfocus()
        let viewControllers = navigationController.viewControllers
        if let index = viewControllers.firstIndex(where: { $0 === self }), index > 0, let channelScreen = viewControllers[index - 1] as? ChannelScreen2k17, channelScreen.peerId == channel.id {
            let _ = navigationController.popToViewController(channelScreen, animated: true)
            return
        }
        let context = self.context
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: channel, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                (self?.navigationController as? NavigationController)?.pushViewController(controller)
            })
        }
    }

    /// The post in its channel («Перейти в канал», a document, a poll): the channel's 2к17 dialog at the post, which the
    /// app opens for such an open (its hook), else Telegram's chat at it, highlighted.
    private func openInChannel(_ post: NewsFeedPost2k17) {
        self.openMessage(peer: post.channel, messageId: post.messages.first?.id ?? post.id)
    }

    /// `peer`'s chat at `messageId`, highlighted: the 2к17 dialog where the app shows it there, else Telegram's chat with
    /// the stored message shown at once (`cachedAnchor`; the app's hook does not mind it).
    private func openMessage(peer: EnginePeer, messageId: EngineMessage.Id) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), subject: .message(id: .id(messageId), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false, cachedAnchor: true), keepStack: .always, showsUnreadChatsBackBadge: false))
    }

    /// A repost's header: the original's author, as the reference's repost header opens its community: a broadcast
    /// channel's or a person's 2к17 page, a group's chat (the 2к17 dialog); the author is read by the original message's
    /// chat when the forward names only that. Nothing for a hidden author.
    private func openForwardSource(_ post: NewsFeedPost2k17) {
        guard let message = post.messages.first, let forwardInfo = message.forwardInfo else {
            return
        }
        let source = (forwardInfo.source ?? forwardInfo.author).map { EnginePeer($0) }
        if let sourceMessageId = forwardInfo.sourceMessageId, sourceMessageId.namespace == Namespaces.Message.Cloud {
            if let source, source.id == sourceMessageId.peerId {
                self.openPeer(source)
                return
            }
            self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: sourceMessageId.peerId))
            |> deliverOnMainQueue).start(next: { [weak self] peer in
                guard let self, let peer else {
                    return
                }
                self.openPeer(peer)
            }))
            return
        }
        if let source {
            self.openPeer(source)
        }
    }

    /// A comment's author, a mention, a forward's author: a person's or a broadcast channel's page (the 2к17 pages,
    /// which the app opens for Telegram's profile of them; newsPost2k17OpensPage), a group's chat (an anonymous admin's
    /// comment: the group's).
    private func openPeer(_ peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.contentView?.inputBar.unfocus()
        if newsPost2k17OpensPage(peer) {
            let context = self.context
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                    (self?.navigationController as? NavigationController)?.pushViewController(controller)
                })
            }
        } else {
            self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), keepStack: .always))
        }
    }

    /// A peer a resolved link opens, the way the link asks, as Telegram's chat opens one.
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
                    context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                        (self?.navigationController as? NavigationController)?.pushViewController(controller)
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

    /// A link in the post's or a comment's text.
    private func openLink(_ link: NewsPostLink2k17) {
        switch link {
        case let .url(url, concealed):
            self.openUrl(url, concealed: concealed)
        case let .peerMention(peerId):
            self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
            |> deliverOnMainQueue).start(next: { [weak self] peer in
                guard let self, let peer else {
                    return
                }
                self.openPeer(peer)
            }))
        case let .mention(mention):
            self.openMention(mention)
        case let .hashtag(hashtag):
            // Telegram's search of the hashtag, the channel's posts first, as a hashtag tapped in the channel opens it.
            self.contentView?.inputBar.unfocus()
            self.push(self.context.sharedContext.makeHashtagSearchController(context: self.context, peer: self.post.channel, query: hashtag, stories: false, forceDark: false))
        case .botCommand:
            // A command means nothing outside a chat with the bot.
            break
        }
    }

    /// A link's target through Telegram's resolver: an alert first for a link whose text shows something else
    /// (`concealed`), its spinner while it resolves, then whatever the link is.
    private func openUrl(_ url: String, concealed: Bool) {
        self.contentView?.inputBar.unfocus()
        let context = self.context
        self.urlDisposable.set(context.sharedContext.openUserGeneratedUrl(context: context, peerId: nil, url: url, webpage: nil, concealed: concealed, forceConcealed: false, skipUrlAuth: false, skipConcealedAlert: false, forceDark: false, present: { [weak self] controller in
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
        }, dismissInput: { [weak self] in
            self?.contentView?.inputBar.unfocus()
        }, contentContext: nil, progress: nil, completion: nil)
    }

    /// "@username": the peer, read by its name (behind Telegram's spinner if it takes a moment), or Telegram's alert that
    /// there is none.
    private func openMention(_ mention: String) {
        let name = mention.hasPrefix("@") ? String(mention.dropFirst()) : mention
        if name.isEmpty {
            return
        }
        let progressDisposable = self.startDelayedProgress(cancelled: { [weak self] in
            self?.peerDisposable.set(nil)
        })
        self.peerDisposable.set((self.context.engine.peers.resolvePeerByName(name: name, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(peer) = result else {
                return .complete()
            }
            return .single(peer)
        }
        |> take(1)
        |> deliverOnMainQueue
        |> afterDisposed {
            Queue.mainQueue().async {
                progressDisposable.dispose()
            }
        }).start(next: { [weak self] peer in
            progressDisposable.dispose()
            guard let self else {
                return
            }
            if let peer {
                self.openPeer(peer)
            } else {
                let presentationData = self.presentationData
                self.present(textAlertController(context: self.context, title: nil, text: presentationData.strings.Resolve_ErrorNotFound, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
            }
        }))
    }

    /// A photo or video: Telegram's media viewer at it, flying out of its picture and back into it (hidden meanwhile).
    /// A comment's pages through the thread's media (the thread's location and context, as its chat's viewer does), the
    /// post's through the channel's. False if Telegram has no viewer for it.
    private func openMedia(message: EngineMessage, isComment: Bool) -> Bool {
        guard let navigationController = self.navigationController as? NavigationController else {
            return false
        }
        self.contentView?.inputBar.unfocus()
        var chatLocation: ChatLocation = .peer(id: message.id.peerId)
        var chatLocationContextHolder: Atomic<ChatLocationContextHolder?>?
        if isComment, let threadLocation = self.thread.chatLocation {
            chatLocation = threadLocation
            chatLocationContextHolder = self.thread.chatLocationContextHolder
        }
        return self.context.sharedContext.openChatMessage(OpenChatMessageParams(context: self.context, chatLocation: chatLocation, chatFilterTag: nil, chatLocationContextHolder: chatLocationContextHolder, message: message._asMessage(), standalone: false, reverseMessageGalleryOrder: false, navigationController: navigationController, dismissInput: { [weak self] in
            self?.contentView?.inputBar.unfocus()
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
            self?.openUrl(url, concealed: false)
        }, openPeer: { [weak self] peer, navigation in
            self?.openResolvedPeer(EnginePeer(peer), navigation: navigation)
        }, callPeer: { _, _ in
        }, openConferenceCall: { _ in
        }, enqueueMessage: { _ in
        }, sendSticker: nil, sendEmoji: nil, setupTemporaryHiddenMedia: { _, _, _ in
        }, chatAvatarHiddenMedia: { _, _ in
        }))
    }

    /// The link preview's card, as a tap on it in the chat opens it: the page's Instant View if it has one, a video
    /// site's player in the media viewer, else the link.
    private func openWebpage(_ post: NewsFeedPost2k17) {
        for message in post.messages {
            guard let webpage = message.media.first(where: { $0 is TelegramMediaWebpage }) as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content else {
                continue
            }
            if content.instantPage != nil, let controller = self.context.sharedContext.makeInstantPageController(context: self.context, message: message, sourcePeerType: nil) {
                self.contentView?.inputBar.unfocus()
                self.push(controller)
                return
            }
            if content.file == nil, content.image == nil || content.isMediaLargeByDefault != false, let embedUrl = content.embedUrl, !embedUrl.isEmpty, self.openMedia(message: message, isComment: false) {
                return
            }
            self.openUrl(content.url, concealed: false)
            return
        }
    }

    // MARK: - Sheets and toasts

    /// A frozen account can do none of what it asks: Telegram's screen about the freeze instead. True if it was shown.
    private func presentAccountFrozenInfoIfNeeded() -> Bool {
        if self.context.isFrozen {
            self.contentView?.inputBar.unfocus()
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return true
        }
        return false
    }

    /// The sheet's last group: Cancel.
    private func cancelGroup(actionSheet: ActionSheetController) -> ActionSheetItemGroup {
        return ActionSheetItemGroup(items: [
            ActionSheetButtonItem(title: self.strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })
        ])
    }

    private func presentToast(_ content: UndoOverlayContent) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }

    /// Telegram's spinner over the screen, shown only once a wait has lasted PostScreen2k17.progressDelay; disposing of
    /// the result takes it away. Its cancel button calls `cancelled`.
    private func startDelayedProgress(cancelled: @escaping () -> Void) -> Disposable {
        let presentationData = self.presentationData
        return (Signal<Never, NoError> { [weak self] _ in
            let controller = OverlayStatusController(theme: presentationData.theme, type: .loading(cancelled: cancelled))
            self?.present(controller, in: .window(.root))
            return ActionDisposable { [weak controller] in
                Queue.mainQueue().async {
                    controller?.dismiss()
                }
            }
        }
        |> runOn(Queue.mainQueue())
        |> delay(PostScreen2k17.progressDelay, queue: Queue.mainQueue())).start()
    }
}

/// The name the bar's reply mode shows for `comment`'s author («ответ Александру»): a person's first name, a community's
/// title.
private func postScreen2k17ReplyName(_ comment: NewsComment2k17) -> String? {
    guard let author = comment.author else {
        return nil
    }
    let name = author.compactDisplayTitle
    return name.isEmpty ? nil : name
}

/// A comment's text, an album's texts one under the other.
private func postScreen2k17Text(_ comment: NewsComment2k17) -> String {
    return comment.messages.map { $0.text }.filter { !$0.isEmpty }.joined(separator: "\n")
}

/// The discussion group is known to allow no reaction (paid ones aside): its comments have no heart and no «Мне нравится».
private func postScreen2k17ReactionsDisabled(_ allowedReactions: PeerAllowedReactions?) -> Bool {
    switch allowedReactions {
    case .empty:
        return true
    case let .limited(reactions):
        return !reactions.contains(where: { reaction in
            if case .stars = reaction {
                return false
            }
            return true
        })
    case .all, .none:
        return false
    }
}

/// What the list shows, made by the controller.
private struct PostScreen2k17Content {
    let post: NewsFeedPost2k17
    let state: NewsCommentsState2k17
    /// The threads opened by «Показать N ответов» (their first comments' stableIds).
    let expandedThreadIds: Set<UInt32>
    /// The avatar of the threads' «Комментарий» fields.
    let fieldPeer: EnginePeer?
    /// The threads with answers have their «Комментарий» field: the account may write.
    let showsThreadFields: Bool
}

/// The list's own measures.
private enum PostScreen2k17Metrics {
    /// The row under the post while the comments are read, or saying there are none or that they could not be read:
    /// a spinner or a line of Regular 14, centred.
    static let statusHeight: CGFloat = 88.0
    static let statusTextInset: CGFloat = 16.0
    static let statusFont: UIFont = Tokens2k17.Profile.Wall.endFont
    /// The comment a send or a tap scrolls to stays this far above the input bar.
    static let scrollTargetMargin: CGFloat = 8.0
    /// The comment the screen was opened at is tinted with the links' blue at this alpha (a light blue by day), fading
    /// in, held, then fading out.
    static let focusHighlightAlpha: CGFloat = 0.15
    static let focusHighlightFadeIn: Double = 0.2
    static let focusHighlightHold: Double = 1.2
    static let focusHighlightFadeOut: Double = 0.6
}

/// What the status row says.
private enum PostScreen2k17Status: Equatable {
    /// The thread is being resolved: a spinner.
    case loading
    /// «Комментариев пока нет».
    case empty
    /// The comments could not be read: a tap reads them again.
    case failed
    /// The post has no discussion any more.
    case notAvailable
}

/// The screen: the bar, the list under it, the input bar at the bottom.
private final class PostScreen2k17ContentView: UIView, UITableViewDataSource, UITableViewDelegate {
    /// A row, by what it shows: the rows are matched by it when the content changes.
    private enum ItemId: Hashable {
        case post
        case status
        case showOlder
        case comment(UInt32)
        case showReplies(UInt32)
        case threadField(UInt32)
    }

    private enum ItemKind {
        case post(NewsFeedPost2k17)
        case status(PostScreen2k17Status)
        case showOlder(hidden: Int, total: Int, isLoading: Bool)
        case comment(NewsComment2k17, isReply: Bool)
        case showReplies(rootId: UInt32, count: Int)
        case threadField(root: NewsComment2k17)
    }

    private struct Item {
        let id: ItemId
        let kind: ItemKind
        let height: CGFloat
    }

    /// What the rows' heights depend on besides their content.
    private struct LayoutParams: Equatable {
        let width: CGFloat
        let leftInset: CGFloat
        let rightInset: CGFloat
    }

    /// The reader's place before the rows change: the rows then, in order, with their edges in the list, and the row
    /// at the top of the screen.
    private struct Anchor {
        let ids: [ItemId]
        /// Row i spans edges[i] ..< edges[i + 1] (one more edge than rows).
        let edges: [CGFloat]
        /// The row at the top of the screen.
        let index: Int
        /// The table's offset then.
        let offsetY: CGFloat
    }

    /// The rows deleted, inserted and moved from one list of rows to the next (old indices for deleted rows and moves'
    /// sources, new ones for inserted rows and moves' destinations, as a batch takes them).
    private struct RowChanges {
        var deleted: [IndexPath] = []
        var inserted: [IndexPath] = []
        var moved: [(from: IndexPath, to: IndexPath)] = []
    }

    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: PostScreen2k17Strings
    /// The bar's colours (More's, as on the person's page).
    private var colors: Tokens2k17.Profile.Colors
    /// The list's colours (the comments' white).
    private var listColors: Tokens2k17.PostComments.Colors
    private var content: PostScreen2k17Content
    private var items: [Item] = []
    /// The rows' heights added up: the content's height, known as soon as the rows are.
    private var rowsHeight: CGFloat = 0.0
    private var layoutParams: LayoutParams?
    private var currentLayout: ContainerViewLayout?
    /// The messages whose photo or video Telegram's media viewer shows, hidden in their rows.
    private var hiddenMediaIds = Set<EngineMessage.Id>()
    /// The comments last reported by `visibleCommentsChanged`.
    private var reportedVisibleIds: [EngineMessage.Id] = []
    /// Opened from the comments button: until the list is touched it keeps to its end as the comments come in.
    private var keepsToEnd: Bool
    /// The comment highlighted (the one the screen was opened at), until its highlight fades.
    private var highlightedCommentId: UInt32?
    /// The reactions popup the post's heart opened, over the list; nil when none is shown.
    private var reactionPicker: NewsReactionPicker2k17View?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let moreButton: MoreScreen2k17BarButton
    private let tableView: PostScreen2k17TableView
    /// Under the input bar, the full width and down to the screen's bottom (the home indicator's area, the keyboard's).
    private let inputBackgroundView: UIView
    let inputBar: PostCommentInputBar2k17View

    var backPressed: (() -> Void)?
    var morePressed: (() -> Void)?
    var postAction: ((NewsPostAction2k17) -> Void)?
    /// A comment row's button, with the comment as the thread has it now.
    var commentAction: ((NewsCommentAction2k17, NewsComment2k17) -> Void)?
    var showRepliesPressed: ((UInt32) -> Void)?
    /// A thread's «Комментарий» field: its first comment.
    var threadFieldPressed: ((NewsComment2k17) -> Void)?
    var showOlderPressed: (() -> Void)?
    var retryPressed: (() -> Void)?
    /// The messages of the comments on screen changed.
    var visibleCommentsChanged: (([EngineMessage.Id]) -> Void)?
    /// A finger started dragging the list.
    var draggingBegan: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: PostScreen2k17Strings, content: PostScreen2k17Content, keepsToEnd: Bool) {
        self.context = context
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.listColors = postComments2k17Colors(theme: presentationData.theme)
        self.content = content
        self.keepsToEnd = keepsToEnd

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.moreButton = MoreScreen2k17BarButton()

        self.tableView = PostScreen2k17TableView(frame: CGRect(), style: .plain)
        // The reference's «Запись» has no hairlines between comments; the card draws its own.
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        // The rows keep within the layout's safe insets themselves; the table must not inset them again.
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        // Every row's height is known from its content: the table asks for them all, and its offsets are exact.
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        // The rows' own controls take the taps; a row is never selected.
        self.tableView.allowsSelection = false
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A drag puts the keyboard away: the list is short over it.
        self.tableView.keyboardDismissMode = .onDrag
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(PostScreen2k17CardCell.self, forCellReuseIdentifier: PostScreen2k17CardCell.reuseIdentifier)
        self.tableView.register(PostScreen2k17StatusCell.self, forCellReuseIdentifier: PostScreen2k17StatusCell.reuseIdentifier)
        self.tableView.register(PostScreen2k17ShowOlderCell.self, forCellReuseIdentifier: PostScreen2k17ShowOlderCell.reuseIdentifier)
        self.tableView.register(PostScreen2k17CommentCell.self, forCellReuseIdentifier: PostScreen2k17CommentCell.reuseIdentifier)
        self.tableView.register(PostScreen2k17ShowRepliesCell.self, forCellReuseIdentifier: PostScreen2k17ShowRepliesCell.reuseIdentifier)
        self.tableView.register(PostScreen2k17ThreadFieldCell.self, forCellReuseIdentifier: PostScreen2k17ThreadFieldCell.reuseIdentifier)

        self.inputBackgroundView = UIView()
        self.inputBar = PostCommentInputBar2k17View(context: context)

        super.init(frame: CGRect())

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.moreButton.pressed = { [weak self] in
            self?.morePressed?()
        }

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.addSubview(self.inputBackgroundView)
        self.addSubview(self.inputBar)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, then "•••", as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.barView.addSubview(self.moreButton)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(presentationData: PresentationData, strings: PostScreen2k17Strings) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.listColors = postComments2k17Colors(theme: presentationData.theme)
        self.updateColors()
        // Every row in the new colours and texts, and their heights again (the texts may differ in length).
        self.applyContent(reuseHeights: false, reload: true, animated: false)
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
    }

    /// `animated`: rows inserted and removed fade (a thread opened).
    func update(content: PostScreen2k17Content, animated: Bool = false) {
        self.content = content
        self.applyContent(reuseHeights: true, reload: false, animated: animated)
    }

    func updateInputBar(composer: NewsCommentsComposer2k17, sendAsName: String?, replyToName: String?) {
        let wasHidden = self.inputBar.isHidden
        self.inputBar.update(composer: composer, sendAsName: sendAsName, replyToName: replyToName, presentationData: self.presentationData, strings: self.strings)
        let isHidden: Bool
        if case .hidden = composer {
            isHidden = true
        } else {
            isHidden = false
        }
        if isHidden {
            self.inputBar.unfocus()
        }
        self.inputBar.isHidden = isHidden
        self.inputBackgroundView.isHidden = isHidden
        self.inputBackgroundView.backgroundColor = self.inputBar.backgroundColor ?? self.listColors.barBackground
        if wasHidden != isHidden {
            self.inputBarHeightChanged()
        } else if let currentLayout = self.currentLayout {
            // The row above the field may have come or gone (reply mode, the author).
            self.layoutInput(layout: currentLayout, transition: .immediate)
        }
    }

    /// The input bar grew or shrank (its text, its row above the field): the list's end follows.
    func inputBarHeightChanged() {
        if let currentLayout = self.currentLayout {
            self.layoutInput(layout: currentLayout, transition: .animated(duration: 0.2, curve: .easeInOut))
        }
    }

    /// Hides the media of these messages in the rows (Telegram's media viewer shows them), and shows the others'.
    func update(hiddenMediaIds: Set<EngineMessage.Id>) {
        if self.hiddenMediaIds == hiddenMediaIds {
            return
        }
        self.hiddenMediaIds = hiddenMediaIds
        for cell in self.tableView.visibleCells {
            if let cell = cell as? PostScreen2k17CardCell {
                cell.update(hiddenMediaIds: hiddenMediaIds)
            } else if let cell = cell as? PostScreen2k17CommentCell {
                cell.update(hiddenMediaIds: hiddenMediaIds)
            }
        }
    }

    /// The rows on screen again with the time now: their dates move on.
    func updateDates() {
        self.reconfigureVisibleCells(force: true)
    }

    func scrollToTop() {
        self.keepsToEnd = false
        let offset = CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top)
        if self.tableView.contentOffset != offset {
            self.tableView.setContentOffset(offset, animated: true)
        }
    }

    /// The newest comments, right above the input bar.
    func scrollToEnd(animated: Bool) {
        let offsetY = self.maxContentOffsetY()
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.setContentOffset(CGPoint(x: self.tableView.contentOffset.x, y: offsetY), animated: animated)
        }
    }

    /// The comment `stableId`'s row, on screen above the input bar (scrolled to as little as needed).
    func scrollToComment(stableId: UInt32, animated: Bool) {
        var rowMinY: CGFloat = 0.0
        var rowHeight: CGFloat?
        for item in self.items {
            if item.id == .comment(stableId) {
                rowHeight = item.height
                break
            }
            rowMinY += item.height
        }
        guard let rowHeight else {
            return
        }
        self.keepsToEnd = false
        let insets = self.tableView.adjustedContentInset
        let visibleHeight = self.tableView.bounds.height - insets.top - insets.bottom
        let top = self.tableView.contentOffset.y + insets.top
        let bottom = top + visibleHeight
        let margin = PostScreen2k17Metrics.scrollTargetMargin
        var offsetY = self.tableView.contentOffset.y
        if rowMinY + rowHeight + margin > bottom {
            offsetY = rowMinY + rowHeight + margin - visibleHeight - insets.top
        } else if rowMinY < top {
            offsetY = rowMinY - insets.top
        } else {
            return
        }
        offsetY = min(self.maxContentOffsetY(), max(-insets.top, offsetY))
        self.tableView.setContentOffset(CGPoint(x: self.tableView.contentOffset.x, y: offsetY), animated: animated)
    }

    /// Scrolls the comment `stableId`'s row to the middle of the list above the input bar (as far as the list goes; a
    /// row taller than the list shows its top). False when the list has no such row yet (not laid out).
    func focus(commentStableId stableId: UInt32, animated: Bool) -> Bool {
        guard self.layoutParams != nil, self.tableView.bounds.height > 0.0 else {
            return false
        }
        var rowMinY: CGFloat = 0.0
        var rowHeight: CGFloat?
        for item in self.items {
            if item.id == .comment(stableId) {
                rowHeight = item.height
                break
            }
            rowMinY += item.height
        }
        guard let rowHeight else {
            return false
        }
        self.keepsToEnd = false
        let insets = self.tableView.adjustedContentInset
        let visibleHeight = self.tableView.bounds.height - insets.top - insets.bottom
        var offsetY: CGFloat
        if rowHeight >= visibleHeight {
            offsetY = rowMinY - insets.top
        } else {
            offsetY = rowMinY + rowHeight / 2.0 - visibleHeight / 2.0 - insets.top
        }
        offsetY = min(self.maxContentOffsetY(), max(-insets.top, offsetY))
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.setContentOffset(CGPoint(x: self.tableView.contentOffset.x, y: offsetY), animated: animated)
        }
        return true
    }

    /// Tints the comment `stableId`'s row (the comment the screen was opened at) for a moment, then fades it out.
    func highlightComment(stableId: UInt32) {
        self.highlightedCommentId = stableId
        let color = self.focusHighlightColor
        for cell in self.tableView.visibleCells {
            if let cell = cell as? PostScreen2k17CommentCell, cell.comment?.stableId == stableId {
                cell.setFocusHighlight(color: color, isVisible: true, animated: true)
            }
        }
        Queue.mainQueue().after(PostScreen2k17Metrics.focusHighlightFadeIn + PostScreen2k17Metrics.focusHighlightHold, { [weak self] in
            guard let self, self.highlightedCommentId == stableId else {
                return
            }
            self.highlightedCommentId = nil
            for cell in self.tableView.visibleCells {
                if let cell = cell as? PostScreen2k17CommentCell {
                    cell.setFocusHighlight(color: self.focusHighlightColor, isVisible: false, animated: true)
                }
            }
        })
    }

    /// The highlight's tint: the links' blue, light.
    private var focusHighlightColor: UIColor {
        return self.listColors.link.withAlphaComponent(PostScreen2k17Metrics.focusHighlightAlpha)
    }

    /// The node showing a message's photo or video in a row on screen (the post's or a comment's), for Telegram's media
    /// viewer to fly from and back to.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        for cell in self.tableView.visibleCells {
            if let cell = cell as? PostScreen2k17CardCell, let post = cell.post, post.messages.contains(where: { $0.id == messageId }) {
                return cell.cardView?.mediaTransition(messageId: messageId)
            }
            if let cell = cell as? PostScreen2k17CommentCell, let comment = cell.comment, comment.messages.contains(where: { $0.id == messageId }) {
                return cell.rowView?.mediaTransition(messageId: messageId)
            }
        }
        return nil
    }

    /// The messages of the comments whose rows are on screen (above the input bar), in the list's order: their reactions
    /// are kept current, and the newest of them marks the thread read.
    func visibleCommentIds() -> [EngineMessage.Id] {
        let top = self.tableView.contentOffset.y
        let bottom = top + self.tableView.bounds.height - self.tableView.contentInset.bottom
        var firstIndex: Int?
        var lastIndex: Int?
        var y: CGFloat = 0.0
        for (index, item) in self.items.enumerated() {
            if y >= bottom {
                break
            }
            let maxY = y + item.height
            if maxY > top {
                if firstIndex == nil {
                    firstIndex = index
                }
                lastIndex = index
            }
            y = maxY
        }
        guard let firstIndex, let lastIndex else {
            return []
        }
        var ids: [EngineMessage.Id] = []
        for index in firstIndex ... lastIndex {
            if case let .comment(comment, _) = self.items[index].kind {
                for message in comment.messages {
                    ids.append(message.id)
                }
            }
        }
        return ids
    }

    // MARK: The reactions popup

    var isReactionPickerShown: Bool {
        return self.reactionPicker != nil
    }

    /// Shows `picker` over the list, coming out of the post's heart; nothing if the heart is not on screen.
    func presentReactionPicker(_ picker: NewsReactionPicker2k17View) {
        self.dismissReactionPicker(animated: false)
        guard let layout = self.currentLayout else {
            return
        }
        // Over the list (not over the bar).
        picker.frame = self.tableView.frame
        self.addSubview(picker)
        var anchor: CGRect?
        for cell in self.tableView.visibleCells {
            if let cell = cell as? PostScreen2k17CardCell {
                anchor = cell.cardView?.likeButtonFrame(in: picker)
            }
        }
        guard let anchor else {
            picker.removeFromSuperview()
            return
        }
        let bottomInset = max(0.0, self.tableView.frame.maxY - self.inputBar.frame.minY)
        picker.update(anchor: anchor, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: self.inputBar.isHidden ? max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom) : bottomInset)
        picker.dismissed = { [weak self, weak picker] in
            guard let self, let picker, self.reactionPicker === picker else {
                return
            }
            self.reactionPicker = nil
        }
        self.reactionPicker = picker
        picker.animateIn()
    }

    func dismissReactionPicker(animated: Bool) {
        guard let picker = self.reactionPicker else {
            return
        }
        self.reactionPicker = nil
        picker.dismiss(animated: animated)
    }

    // MARK: Layout

    func update(layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        if let currentLayout = self.currentLayout, currentLayout.size != layout.size || currentLayout.safeInsets != layout.safeInsets {
            // The heart it came out of moves (a rotation): the reactions popup goes.
            self.dismissReactionPicker(animated: false)
        }
        self.currentLayout = layout

        let size = layout.size
        self.layoutBar(layout: layout)

        // The list, below the bar, down to the screen's bottom; its end scrolls clear of the input bar.
        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        let listFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        if self.tableView.frame != listFrame {
            self.tableView.frame = listFrame
        }
        self.layoutInput(layout: layout, transition: transition)

        let params = LayoutParams(width: size.width, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
        if self.layoutParams != params {
            self.layoutParams = params
            // The rows' heights follow the width: all of them again.
            self.applyContent(reuseHeights: false, reload: true, animated: false)
        } else {
            self.reportVisibleComments()
        }
    }

    /// The bar, the status bar's area above it in the bar's colour: More's, with the back chevron and "•••".
    private func layoutBar(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        // The back chevron, its tap target centred on it, where the settings have it (SettingsList2k17View).
        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // "•••", where the person's page has it, clear of a status island beside the bar (iPhone Duo).
        let moreCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.Profile.Bar.moreCenterRightInset
        let moreCenterY = statusBarHeight + Tokens2k17.Profile.Bar.moreCenterY
        let moreTapSize = Tokens2k17.Profile.Bar.moreTapSize
        let moreFrame = CGRect(x: moreScreen2k17Round(moreCenterX - moreTapSize / 2.0), y: moreScreen2k17Round(moreCenterY - moreTapSize / 2.0), width: moreTapSize, height: moreTapSize)
        self.moreButton.frame = moreFrame

        // The title, centred on the screen between the two buttons, as far from either edge as the other's.
        let titleMinX = max(backFrame.maxX, leftInset + (size.width - rightInset - moreFrame.minX))
        let titleMaxX = min(moreFrame.minX, size.width - rightInset - (backFrame.maxX - leftInset))
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)
    }

    /// The input bar at the bottom: on the keyboard while it is up, else over the home indicator's area (its colour under
    /// it), spanning the bottom edge's strip; the list's end inset follows it, and the list moves with it so that what
    /// was right above it stays there (the reference: the offset rises by the keyboard's height over the bar's place).
    private func layoutInput(layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        let size = layout.size
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let keyboardHeight = layout.inputHeight ?? 0.0
        let panelBottom = size.height - max(bottomInset, keyboardHeight)

        let listBottomInset: CGFloat
        if self.inputBar.isHidden {
            listBottomInset = max(bottomInset, keyboardHeight)
        } else {
            let sideInsets = layout.bottomEdgeSideInsets()
            let barWidth = max(0.0, size.width - sideInsets.left - sideInsets.right)
            let barHeight = self.inputBar.height(width: barWidth)
            let panelTop = panelBottom - barHeight
            transition.updateFrame(view: self.inputBar, frame: CGRect(x: sideInsets.left, y: panelTop, width: barWidth, height: barHeight))
            transition.updateFrame(view: self.inputBackgroundView, frame: CGRect(x: 0.0, y: panelTop, width: size.width, height: max(0.0, size.height - panelTop)))
            listBottomInset = max(0.0, size.height - panelTop)
        }

        let tableView = self.tableView
        let previousInset = tableView.contentInset.bottom
        if previousInset != listBottomInset {
            let hasLaidOut = self.layoutParams != nil && !self.items.isEmpty
            let delta = listBottomInset - previousInset
            let minOffsetY = -tableView.adjustedContentInset.top
            let maxOffsetY = max(minOffsetY, self.rowsHeight + listBottomInset - tableView.bounds.height)
            var offset = tableView.contentOffset
            if self.keepsToEnd {
                offset.y = maxOffsetY
            } else if hasLaidOut && !tableView.isTracking && !tableView.isDecelerating {
                // Not under a finger or a fling (a drag puts the keyboard away): the list is the reader's then.
                offset.y = min(maxOffsetY, max(minOffsetY, offset.y + delta))
            }
            transition.animateView {
                tableView.contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: listBottomInset, right: 0.0)
                if tableView.contentOffset != offset {
                    tableView.contentOffset = offset
                }
            }
        }
        tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: listBottomInset, right: layout.safeInsets.right)
    }

    /// Colours, texts and glyphs for the current presentation data.
    private func updateColors() {
        let colors = self.colors
        // The list is white, as the reference's «Запись» (not the feed's grey).
        self.backgroundColor = self.listColors.background
        self.barView.backgroundColor = colors.more.barBackground
        self.titleLabel.textColor = colors.more.barForeground
        self.titleLabel.text = self.strings.title
        let profileStrings = ProfileScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.more.barForeground), accessibilityLabel: profileStrings.back)
        self.moreButton.update(image: ProfileIcon2k17.more.image(color: colors.more.barForeground), accessibilityLabel: profileStrings.more)
        // The table's own background: a drag that starts below the last row scrolls it too, since a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.tableView.backgroundColor = self.listColors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
        self.inputBackgroundView.backgroundColor = self.inputBar.backgroundColor ?? self.listColors.barBackground
    }

    // MARK: The rows

    /// Shows the content as rows. `reuseHeights`: a row whose content did not change keeps its height (false when the
    /// width or the presentation data changed); `reload`: every row is shown again.
    private func applyContent(reuseHeights: Bool, reload: Bool, animated: Bool) {
        guard let params = self.layoutParams else {
            return
        }
        let content = self.content
        let presentationData = self.presentationData

        var previousPost: (post: NewsFeedPost2k17, height: CGFloat)?
        var previousComments: [UInt32: (comment: NewsComment2k17, isReply: Bool, height: CGFloat)] = [:]
        if reuseHeights {
            for item in self.items {
                switch item.kind {
                case let .post(post):
                    previousPost = (post, item.height)
                case let .comment(comment, isReply):
                    previousComments[comment.stableId] = (comment, isReply, item.height)
                default:
                    break
                }
            }
        }

        var items: [Item] = []
        let postHeight: CGFloat
        if let previousPost, previousPost.post == content.post {
            postHeight = previousPost.height
        } else {
            postHeight = NewsPostCard2k17View.height(post: content.post, isExpanded: true, width: params.width, leftInset: params.leftInset, rightInset: params.rightInset, presentationData: presentationData)
        }
        items.append(Item(id: .post, kind: .post(content.post), height: postHeight))

        let state = content.state
        if state.threads.isEmpty {
            switch state.phase {
            case .resolving:
                items.append(Item(id: .status, kind: .status(.loading), height: PostScreen2k17Metrics.statusHeight))
            case .failed:
                items.append(Item(id: .status, kind: .status(.failed), height: PostScreen2k17Metrics.statusHeight))
            case .notAvailable:
                items.append(Item(id: .status, kind: .status(.notAvailable), height: PostScreen2k17Metrics.statusHeight))
            case .loaded:
                if state.hiddenOlderCount > 0 {
                    items.append(Item(id: .showOlder, kind: .showOlder(hidden: state.hiddenOlderCount, total: state.totalCount, isLoading: state.isLoadingOlder), height: PostCommentsShowOlder2k17View.height))
                } else {
                    items.append(Item(id: .status, kind: .status(.empty), height: PostScreen2k17Metrics.statusHeight))
                }
            }
        } else {
            if state.hiddenOlderCount > 0 {
                items.append(Item(id: .showOlder, kind: .showOlder(hidden: state.hiddenOlderCount, total: state.totalCount, isLoading: state.isLoadingOlder), height: PostCommentsShowOlder2k17View.height))
            }
            func commentHeight(_ comment: NewsComment2k17, isReply: Bool) -> CGFloat {
                if let previous = previousComments[comment.stableId], previous.isReply == isReply, previous.comment == comment {
                    return previous.height
                }
                return PostCommentRow2k17View.height(comment: comment, isReply: isReply, width: params.width, leftInset: params.leftInset, rightInset: params.rightInset, presentationData: presentationData)
            }
            for thread in state.threads {
                let root = thread.root
                items.append(Item(id: .comment(root.stableId), kind: .comment(root, isReply: false), height: commentHeight(root, isReply: false)))
                let isExpanded = content.expandedThreadIds.contains(root.stableId)
                // The first answer, then «Показать N ответов» for the rest, until the thread is opened.
                let shownReplies = isExpanded ? thread.replies : Array(thread.replies.prefix(1))
                for reply in shownReplies {
                    items.append(Item(id: .comment(reply.stableId), kind: .comment(reply, isReply: true), height: commentHeight(reply, isReply: true)))
                }
                let hiddenCount = thread.replies.count - shownReplies.count
                if hiddenCount > 0 {
                    items.append(Item(id: .showReplies(root.stableId), kind: .showReplies(rootId: root.stableId, count: hiddenCount), height: PostCommentsShowReplies2k17View.height))
                }
                if !thread.replies.isEmpty && content.showsThreadFields {
                    items.append(Item(id: .threadField(root.stableId), kind: .threadField(root: root), height: PostCommentsThreadField2k17View.height))
                }
            }
        }

        self.apply(items: items, reload: reload, animated: animated)
    }

    /// Puts `newItems` in the table: the rows still shown keep their cells (updated in place, their heights again if any
    /// changed; a row whose place among them changed, as a comment that starts its own thread, moves), the others are
    /// inserted and deleted (fading if `animated`); everything is reloaded when `reload`, or while the table is off
    /// screen. What the reader looks at stays where it is on screen (`restore`), unless the list keeps to its end.
    private func apply(items newItems: [Item], reload: Bool, animated: Bool) {
        let anchor = self.keepsToEnd ? nil : self.currentAnchor()
        let oldItems = self.items
        self.items = newItems
        self.rowsHeight = newItems.reduce(0.0, { $0 + $1.height })

        let oldIds = oldItems.map { $0.id }
        let newIds = newItems.map { $0.id }
        var rowsMoved = true
        // A table that is not in a window may not have read its rows yet: a batch would then find the new count where it
        // expects the old one. A reload on screen is laid out at once, so that a batch right after it starts from these
        // rows.
        if reload || oldItems.isEmpty || self.tableView.window == nil {
            self.tableView.reloadData()
            if self.tableView.window != nil {
                self.tableView.layoutIfNeeded()
            }
        } else if oldIds == newIds {
            var heightsChanged = false
            for (oldItem, newItem) in zip(oldItems, newItems) where oldItem.height != newItem.height {
                heightsChanged = true
                break
            }
            if heightsChanged {
                // An empty batch: the table asks for the heights again and moves the rows to them.
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates(nil, completion: nil)
                }
            } else {
                rowsMoved = false
            }
            self.reconfigureVisibleCells(force: false)
        } else if let changes = PostScreen2k17ContentView.rowChanges(from: oldIds, to: newIds) {
            let rowAnimation: UITableView.RowAnimation = animated ? .fade : .none
            let updates: () -> Void = {
                self.tableView.deleteRows(at: changes.deleted, with: rowAnimation)
                self.tableView.insertRows(at: changes.inserted, with: rowAnimation)
                for move in changes.moved {
                    self.tableView.moveRow(at: move.from, to: move.to)
                }
            }
            if animated {
                self.tableView.performBatchUpdates(updates, completion: nil)
            } else {
                UIView.performWithoutAnimation {
                    self.tableView.performBatchUpdates(updates, completion: nil)
                }
            }
            self.reconfigureVisibleCells(force: false)
        } else {
            self.tableView.reloadData()
            self.tableView.layoutIfNeeded()
        }

        if self.keepsToEnd && self.hasComments {
            self.scrollToEnd(animated: false)
        } else if rowsMoved, let anchor {
            self.restore(anchor: anchor)
        }
        self.clampContentOffset()
        self.reportVisibleComments()
    }

    /// The list shows comments (or knows there are none): the end to keep to is there.
    private var hasComments: Bool {
        return self.items.contains(where: { item in
            switch item.kind {
            case .comment, .showOlder:
                return true
            case .status(.empty):
                return true
            default:
                return false
            }
        })
    }

    /// The rows deleted from `oldIds`, inserted into `newIds`, and moved: of the rows in both, the longest run that keeps
    /// its order stays, the others move (a comment whose thread changed). Nil only if a list has an id twice.
    private static func rowChanges(from oldIds: [ItemId], to newIds: [ItemId]) -> RowChanges? {
        var oldIndexById: [ItemId: Int] = [:]
        for (index, id) in oldIds.enumerated() {
            if oldIndexById.updateValue(index, forKey: id) != nil {
                return nil
            }
        }
        var newIndexById: [ItemId: Int] = [:]
        for (index, id) in newIds.enumerated() {
            if newIndexById.updateValue(index, forKey: id) != nil {
                return nil
            }
        }
        var changes = RowChanges()
        // The rows in both, in their old order, and their new indices.
        var keptOldIndices: [Int] = []
        var keptNewIndices: [Int] = []
        for (index, id) in oldIds.enumerated() {
            if let newIndex = newIndexById[id] {
                keptOldIndices.append(index)
                keptNewIndices.append(newIndex)
            } else {
                changes.deleted.append(IndexPath(row: index, section: 0))
            }
        }
        for (index, id) in newIds.enumerated() where oldIndexById[id] == nil {
            changes.inserted.append(IndexPath(row: index, section: 0))
        }
        var isInOrder = true
        for i in 1 ..< max(1, keptNewIndices.count) where keptNewIndices[i - 1] > keptNewIndices[i] {
            isInOrder = false
            break
        }
        if !isInOrder {
            let staying = PostScreen2k17ContentView.longestIncreasingPositions(keptNewIndices)
            for position in 0 ..< keptOldIndices.count where !staying.contains(position) {
                changes.moved.append((IndexPath(row: keptOldIndices[position], section: 0), IndexPath(row: keptNewIndices[position], section: 0)))
            }
        }
        return changes
    }

    /// The positions in `values` (distinct) of a longest run of them that increases.
    private static func longestIncreasingPositions(_ values: [Int]) -> Set<Int> {
        // tails[k]: the position of the smallest last value of an increasing run of k + 1 values found so far.
        var tails: [Int] = []
        var previous = [Int](repeating: -1, count: values.count)
        for (position, value) in values.enumerated() {
            var low = 0
            var high = tails.count
            while low < high {
                let middle = (low + high) / 2
                if values[tails[middle]] < value {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            if low > 0 {
                previous[position] = tails[low - 1]
            }
            if low == tails.count {
                tails.append(position)
            } else {
                tails[low] = position
            }
        }
        var result = Set<Int>()
        var position = tails.last ?? -1
        while position >= 0 {
            result.insert(position)
            position = previous[position]
        }
        return result
    }

    /// The reader's place: the row at the top of the screen, unless the table is at its top (older comments loaded there
    /// push the rest down, the post staying on top, as the reference did). The rows' edges are their heights added up,
    /// as the table lays them out (its heights are the rows' own, nothing estimated, no headers).
    private func currentAnchor() -> Anchor? {
        let offsetY = self.tableView.contentOffset.y
        let insets = self.tableView.adjustedContentInset
        if offsetY <= -insets.top || self.items.isEmpty {
            return nil
        }
        let visibleTop = offsetY + insets.top
        var ids: [ItemId] = []
        var edges: [CGFloat] = []
        ids.reserveCapacity(self.items.count)
        edges.reserveCapacity(self.items.count + 1)
        var topIndex: Int?
        var y: CGFloat = 0.0
        for (index, item) in self.items.enumerated() {
            ids.append(item.id)
            edges.append(y)
            y += item.height
            if topIndex == nil && y > visibleTop {
                topIndex = index
            }
        }
        edges.append(y)
        guard let topIndex else {
            return nil
        }
        return Anchor(ids: ids, edges: edges, index: topIndex, offsetY: offsetY)
    }

    /// Scrolls the table so that what the reader saw stays where it was on screen:
    /// - The row at the top of the screen keeps its top edge as far from the screen's top as it was (on a rotation too,
    ///   all heights changed). Rows put after it push the ones below down, as a tapped «Показать N ответов» or
    ///   «Показать ещё» unfolds; rows put before it, off the screen (a new answer in a thread above), move nothing.
    /// - If that row is gone and rows were put where it was (a tapped «Показать N ответов» cut by the screen's top, the
    ///   last «Показать ещё» replaced by the older comments), the row above it keeps its bottom edge: they unfold down
    ///   from there. If it is gone with nothing in its place (deleted), the row below it keeps its top.
    private func restore(anchor: Anchor) {
        var newIndexById: [ItemId: Int] = [:]
        for (index, item) in self.items.enumerated() {
            newIndexById[item.id] = index
        }
        // The rows' edges now.
        var newEdges: [CGFloat] = []
        newEdges.reserveCapacity(self.items.count + 1)
        var y: CGFloat = 0.0
        for item in self.items {
            newEdges.append(y)
            y += item.height
        }
        newEdges.append(y)

        // The point of the list kept in place: where it was, where it is now.
        let oldY: CGFloat
        let newY: CGFloat
        if let newIndex = newIndexById[anchor.ids[anchor.index]] {
            oldY = anchor.edges[anchor.index]
            newY = newEdges[newIndex]
        } else {
            var above: (oldIndex: Int, newIndex: Int)?
            var index = anchor.index - 1
            while index >= 0 {
                if let newIndex = newIndexById[anchor.ids[index]] {
                    above = (index, newIndex)
                    break
                }
                index -= 1
            }
            var below: (oldIndex: Int, newIndex: Int)?
            index = anchor.index + 1
            while index < anchor.ids.count {
                if let newIndex = newIndexById[anchor.ids[index]] {
                    below = (index, newIndex)
                    break
                }
                index += 1
            }
            if let above, below.map({ $0.newIndex > above.newIndex + 1 }) ?? true {
                oldY = anchor.edges[above.oldIndex + 1]
                newY = newEdges[above.newIndex + 1]
            } else if let below {
                oldY = anchor.edges[below.oldIndex]
                newY = newEdges[below.newIndex]
            } else {
                return
            }
        }
        let minOffsetY = -self.tableView.adjustedContentInset.top
        let offsetY = min(self.maxContentOffsetY(), max(minOffsetY, anchor.offsetY + (newY - oldY)))
        if self.tableView.contentOffset.y != offsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: offsetY)
        }
    }

    /// The offset that shows the end of the rows right above the input bar (the top when they are shorter than the list).
    private func maxContentOffsetY() -> CGFloat {
        let insets = self.tableView.adjustedContentInset
        return max(-insets.top, self.rowsHeight + insets.bottom - self.tableView.bounds.height)
    }

    /// A table keeps its offset when its content gets shorter: it is put back at its end then, unless a finger or a
    /// fling is moving it.
    private func clampContentOffset() {
        if self.tableView.isTracking || self.tableView.isDecelerating {
            return
        }
        let maxOffsetY = self.maxContentOffsetY()
        if self.tableView.contentOffset.y > maxOffsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: maxOffsetY)
        }
    }

    private func reconfigureVisibleCells(force: Bool) {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard indexPath.row < self.items.count, let cell = self.tableView.cellForRow(at: indexPath) else {
                continue
            }
            self.configure(cell: cell, item: self.items[indexPath.row], force: force)
        }
    }

    /// Tells `visibleCommentsChanged` when the comments on screen changed.
    private func reportVisibleComments() {
        let ids = self.visibleCommentIds()
        if ids != self.reportedVisibleIds {
            self.reportedVisibleIds = ids
            self.visibleCommentsChanged?(ids)
        }
    }

    private func configure(cell: UITableViewCell, item: Item, force: Bool) {
        guard let params = self.layoutParams else {
            return
        }
        let background = self.listColors.background
        let frame = CGRect(x: 0.0, y: 0.0, width: params.width, height: item.height)
        switch item.kind {
        case let .post(post):
            if let cell = cell as? PostScreen2k17CardCell {
                cell.actionPressed = { [weak self] action in
                    self?.postAction?(action)
                }
                cell.update(context: self.context, post: post, presentationData: self.presentationData, background: background, frame: frame, leftInset: params.leftInset, rightInset: params.rightInset, hiddenMediaIds: self.hiddenMediaIds, force: force)
            }
        case let .status(status):
            if let cell = cell as? PostScreen2k17StatusCell {
                cell.pressed = { [weak self] in
                    self?.retryPressed?()
                }
                cell.update(text: self.statusText(status), actionText: status == .failed ? self.strings.retry : nil, isLoading: status == .loading, colors: self.listColors)
            }
        case let .showOlder(hidden, total, isLoading):
            if let cell = cell as? PostScreen2k17ShowOlderCell {
                cell.pressed = { [weak self] in
                    guard let self else {
                        return
                    }
                    self.keepsToEnd = false
                    self.showOlderPressed?()
                }
                cell.update(hidden: hidden, total: total, isLoading: isLoading, presentationData: self.presentationData, strings: self.strings, background: background)
            }
        case let .comment(comment, isReply):
            if let cell = cell as? PostScreen2k17CommentCell {
                let stableId = comment.stableId
                cell.actionPressed = { [weak self] action in
                    self?.commentActionPressed(action, stableId: stableId)
                }
                cell.update(context: self.context, comment: comment, isReply: isReply, areReactionsDisabled: postScreen2k17ReactionsDisabled(self.content.state.allowedReactions), presentationData: self.presentationData, strings: self.strings, background: background, frame: frame, leftInset: params.leftInset, rightInset: params.rightInset, hiddenMediaIds: self.hiddenMediaIds, force: force)
                cell.setFocusHighlight(color: self.focusHighlightColor, isVisible: stableId == self.highlightedCommentId, animated: false)
            }
        case let .showReplies(rootId, count):
            if let cell = cell as? PostScreen2k17ShowRepliesCell {
                cell.pressed = { [weak self] in
                    guard let self else {
                        return
                    }
                    self.keepsToEnd = false
                    self.showRepliesPressed?(rootId)
                }
                cell.update(count: count, presentationData: self.presentationData, strings: self.strings, leftInset: params.leftInset, background: background)
            }
        case let .threadField(root):
            if let cell = cell as? PostScreen2k17ThreadFieldCell {
                let stableId = root.stableId
                cell.pressed = { [weak self] in
                    guard let self, let root = self.comment(stableId: stableId) else {
                        return
                    }
                    self.keepsToEnd = false
                    self.threadFieldPressed?(root)
                }
                cell.update(context: self.context, accountPeer: self.content.fieldPeer, presentationData: self.presentationData, strings: self.strings, leftInset: params.leftInset, background: background)
            }
        }
    }

    private func statusText(_ status: PostScreen2k17Status) -> String? {
        switch status {
        case .loading:
            return nil
        case .empty:
            return self.strings.noComments
        case .failed:
            return self.strings.loadFailed
        case .notAvailable:
            return self.strings.notAvailable
        }
    }

    /// The comment `stableId` as the content has it now (the cell's may be older).
    private func comment(stableId: UInt32) -> NewsComment2k17? {
        for thread in self.content.state.threads {
            if thread.root.stableId == stableId {
                return thread.root
            }
            if let reply = thread.replies.first(where: { $0.stableId == stableId }) {
                return reply
            }
        }
        return nil
    }

    private func commentActionPressed(_ action: NewsCommentAction2k17, stableId: UInt32) {
        guard let comment = self.comment(stableId: stableId) else {
            return
        }
        self.keepsToEnd = false
        self.commentAction?(action, comment)
    }

    // MARK: UITableViewDataSource

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard indexPath.row < self.items.count else {
            return tableView.dequeueReusableCell(withIdentifier: PostScreen2k17StatusCell.reuseIdentifier, for: indexPath)
        }
        let item = self.items[indexPath.row]
        let reuseIdentifier: String
        switch item.kind {
        case .post:
            reuseIdentifier = PostScreen2k17CardCell.reuseIdentifier
        case .status:
            reuseIdentifier = PostScreen2k17StatusCell.reuseIdentifier
        case .showOlder:
            reuseIdentifier = PostScreen2k17ShowOlderCell.reuseIdentifier
        case .comment:
            reuseIdentifier = PostScreen2k17CommentCell.reuseIdentifier
        case .showReplies:
            reuseIdentifier = PostScreen2k17ShowRepliesCell.reuseIdentifier
        case .threadField:
            reuseIdentifier = PostScreen2k17ThreadFieldCell.reuseIdentifier
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: reuseIdentifier, for: indexPath)
        self.configure(cell: cell, item: item, force: false)
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        guard indexPath.row < self.items.count else {
            return 0.0
        }
        return self.items[indexPath.row].height
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.reportVisibleComments()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        // The list is the reader's from now on.
        self.keepsToEnd = false
        self.dismissReactionPicker(animated: true)
        self.draggingBegan?()
    }
}

/// The list's table. A drag that starts on a control (a row's) scrolls the table too: the control's touch is cancelled,
/// whereas a plain UITableView leaves controls their touches.
private final class PostScreen2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// The post's row: its card, as the feed draws it, with its whole text and without its «•••».
private final class PostScreen2k17CardCell: UITableViewCell {
    static let reuseIdentifier = "PostScreen2k17CardCell"

    /// Made with the first post the cell shows (it needs the account's context).
    private(set) var cardView: NewsPostCard2k17View?
    /// The post shown; nil once the cell is reused.
    private(set) var post: NewsFeedPost2k17?
    /// What the card was last updated with besides the post: the same again leaves it as it is.
    private var shownPresentationData: PresentationData?
    private var shownFrame = CGRect()
    private var shownInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0)

    var actionPressed: ((NewsPostAction2k17) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.cardView?.prepareForReuse()
        self.post = nil
        self.shownPresentationData = nil
    }

    /// Shows `post` in the card at `frame`; the card is left as it is when nothing it shows changed, unless `force` (its
    /// date moves on).
    func update(context: AccountContext, post: NewsFeedPost2k17, presentationData: PresentationData, background: UIColor, frame: CGRect, leftInset: CGFloat, rightInset: CGFloat, hiddenMediaIds: Set<EngineMessage.Id>, force: Bool) {
        let cardView: NewsPostCard2k17View
        if let current = self.cardView {
            cardView = current
        } else {
            cardView = NewsPostCard2k17View(context: context, showsMoreButton: false)
            cardView.action = { [weak self] action in
                self?.actionPressed?(action)
            }
            self.contentView.addSubview(cardView)
            self.cardView = cardView
        }

        // Drawn, so that the row takes touches everywhere.
        self.backgroundColor = background
        self.contentView.backgroundColor = background

        var isSame = false
        if !force, let shownPost = self.post, shownPost == post, self.shownPresentationData === presentationData, self.shownFrame == frame, self.shownInsets.left == leftInset, self.shownInsets.right == rightInset {
            isSame = true
        }
        self.post = post

        // The frame first, then the content.
        cardView.frame = frame
        if !isSame {
            cardView.update(post: post, isExpanded: true, presentationData: presentationData, leftInset: leftInset, rightInset: rightInset)
            self.shownPresentationData = presentationData
            self.shownFrame = frame
            self.shownInsets = (leftInset, rightInset)
        }
        self.update(hiddenMediaIds: hiddenMediaIds)
    }

    /// Hides the media of the post's messages among `hiddenMediaIds`.
    func update(hiddenMediaIds: Set<EngineMessage.Id>) {
        guard let cardView = self.cardView, let post = self.post else {
            return
        }
        var ids = Set<EngineMessage.Id>()
        for message in post.messages where hiddenMediaIds.contains(message.id) {
            ids.insert(message.id)
        }
        cardView.setHiddenMedia(ids)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.cardView?.frame = self.contentView.bounds
    }
}

/// A comment's row, level 1 or 2.
private final class PostScreen2k17CommentCell: UITableViewCell {
    static let reuseIdentifier = "PostScreen2k17CommentCell"

    /// Made with the first comment the cell shows (it needs the account's context).
    private(set) var rowView: PostCommentRow2k17View?
    /// The comment shown; nil once the cell is reused.
    private(set) var comment: NewsComment2k17?
    private var shownIsReply = false
    private var shownAreReactionsDisabled = false
    private var shownPresentationData: PresentationData?
    private var shownFrame = CGRect()
    private var shownInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0)
    /// The tint over the row while it is highlighted (the comment the screen was opened at); made the first time.
    private var focusHighlightView: UIView?

    var actionPressed: ((NewsCommentAction2k17) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.rowView?.prepareForReuse()
        self.comment = nil
        self.shownPresentationData = nil
        if let focusHighlightView = self.focusHighlightView {
            focusHighlightView.layer.removeAllAnimations()
            focusHighlightView.alpha = 0.0
        }
    }

    /// Shows or hides the highlight's tint over the row (fading when `animated`).
    func setFocusHighlight(color: UIColor, isVisible: Bool, animated: Bool) {
        if !isVisible && self.focusHighlightView == nil {
            return
        }
        let view: UIView
        if let current = self.focusHighlightView {
            view = current
        } else {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.alpha = 0.0
            self.contentView.addSubview(view)
            self.focusHighlightView = view
        }
        // Over the row, which is opaque.
        self.contentView.bringSubviewToFront(view)
        view.frame = self.rowView?.frame ?? self.contentView.bounds
        view.backgroundColor = color
        let alpha: CGFloat = isVisible ? 1.0 : 0.0
        if animated {
            UIView.animate(withDuration: isVisible ? PostScreen2k17Metrics.focusHighlightFadeIn : PostScreen2k17Metrics.focusHighlightFadeOut, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                view.alpha = alpha
            })
        } else if view.alpha != alpha {
            view.layer.removeAllAnimations()
            view.alpha = alpha
        }
    }

    /// Shows `comment` at `frame` (without its heart when the discussion allows no reaction); the row is left as it is
    /// when nothing it shows changed, unless `force` (its date moves on).
    func update(context: AccountContext, comment: NewsComment2k17, isReply: Bool, areReactionsDisabled: Bool, presentationData: PresentationData, strings: PostScreen2k17Strings, background: UIColor, frame: CGRect, leftInset: CGFloat, rightInset: CGFloat, hiddenMediaIds: Set<EngineMessage.Id>, force: Bool) {
        let rowView: PostCommentRow2k17View
        if let current = self.rowView {
            rowView = current
        } else {
            rowView = PostCommentRow2k17View(context: context)
            rowView.action = { [weak self] action in
                self?.actionPressed?(action)
            }
            self.contentView.addSubview(rowView)
            self.rowView = rowView
        }

        // Drawn, so that the row takes touches everywhere.
        self.backgroundColor = background
        self.contentView.backgroundColor = background

        var isSame = false
        if !force, let shownComment = self.comment, shownComment == comment, self.shownIsReply == isReply, self.shownAreReactionsDisabled == areReactionsDisabled, self.shownPresentationData === presentationData, self.shownFrame == frame, self.shownInsets.left == leftInset, self.shownInsets.right == rightInset {
            isSame = true
        }
        self.comment = comment

        // The frame first, then the content (the heart's setting before it).
        rowView.frame = frame
        if !isSame {
            rowView.areReactionsDisabled = areReactionsDisabled
            rowView.update(comment: comment, isReply: isReply, presentationData: presentationData, strings: strings, leftInset: leftInset, rightInset: rightInset)
            self.shownIsReply = isReply
            self.shownAreReactionsDisabled = areReactionsDisabled
            self.shownPresentationData = presentationData
            self.shownFrame = frame
            self.shownInsets = (leftInset, rightInset)
        }
        self.update(hiddenMediaIds: hiddenMediaIds)
    }

    /// Hides the media of the comment's messages among `hiddenMediaIds`.
    func update(hiddenMediaIds: Set<EngineMessage.Id>) {
        guard let rowView = self.rowView, let comment = self.comment else {
            return
        }
        var ids = Set<EngineMessage.Id>()
        for message in comment.messages where hiddenMediaIds.contains(message.id) {
            ids.insert(message.id)
        }
        rowView.setHiddenMedia(ids)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.rowView?.frame = self.contentView.bounds
    }
}

/// «— Показать N ответов» under a thread's first answer.
private final class PostScreen2k17ShowRepliesCell: UITableViewCell {
    static let reuseIdentifier = "PostScreen2k17ShowRepliesCell"

    private let control: PostCommentsShowReplies2k17View

    var pressed: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.control = PostCommentsShowReplies2k17View()

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.control)
        self.control.addTarget(self, action: #selector(self.controlPressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func controlPressed() {
        self.pressed?()
    }

    func update(count: Int, presentationData: PresentationData, strings: PostScreen2k17Strings, leftInset: CGFloat, background: UIColor) {
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        self.control.update(count: count, presentationData: presentationData, strings: strings, leftInset: leftInset)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.control.frame = self.contentView.bounds
    }
}

/// A thread's «Комментарий» field: the account's avatar and a pill; a tap starts an answer to the thread.
private final class PostScreen2k17ThreadFieldCell: UITableViewCell {
    static let reuseIdentifier = "PostScreen2k17ThreadFieldCell"

    /// Made with the first update (it needs the account's context).
    private var control: PostCommentsThreadField2k17View?

    var pressed: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func controlPressed() {
        self.pressed?()
    }

    func update(context: AccountContext, accountPeer: EnginePeer?, presentationData: PresentationData, strings: PostScreen2k17Strings, leftInset: CGFloat, background: UIColor) {
        let control: PostCommentsThreadField2k17View
        if let current = self.control {
            control = current
        } else {
            control = PostCommentsThreadField2k17View(context: context)
            control.addTarget(self, action: #selector(self.controlPressed), for: .touchUpInside)
            self.contentView.addSubview(control)
            self.control = control
        }
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        control.update(accountPeer: accountPeer, presentationData: presentationData, strings: strings, leftInset: leftInset)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.control?.frame = self.contentView.bounds
    }
}

/// «Показать ещё K из M комментариев» over the first thread.
private final class PostScreen2k17ShowOlderCell: UITableViewCell {
    static let reuseIdentifier = "PostScreen2k17ShowOlderCell"

    private let control: PostCommentsShowOlder2k17View

    var pressed: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.control = PostCommentsShowOlder2k17View()

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.control)
        self.control.addTarget(self, action: #selector(self.controlPressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func controlPressed() {
        self.pressed?()
    }

    func update(hidden: Int, total: Int, isLoading: Bool, presentationData: PresentationData, strings: PostScreen2k17Strings, background: UIColor) {
        self.backgroundColor = background
        self.contentView.backgroundColor = background
        self.control.update(hidden: hidden, total: total, isLoading: isLoading, presentationData: presentationData, strings: strings)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.control.frame = self.contentView.bounds
    }
}

/// The row under the post while the comments are read (a spinner), or saying there are none, that they are not available,
/// or that they could not be read (a tap reads them again).
private final class PostScreen2k17StatusCell: UITableViewCell {
    static let reuseIdentifier = "PostScreen2k17StatusCell"

    private let button: PostScreen2k17StatusButton

    var pressed: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.button = PostScreen2k17StatusButton()

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.contentView.addSubview(self.button)
        self.button.addTarget(self, action: #selector(self.buttonPressed), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func buttonPressed() {
        self.pressed?()
    }

    func update(text: String?, actionText: String?, isLoading: Bool, colors: Tokens2k17.PostComments.Colors) {
        // Drawn, so that the row takes touches everywhere.
        self.backgroundColor = colors.background
        self.contentView.backgroundColor = colors.background
        self.button.update(text: text, actionText: actionText, isLoading: isLoading, colors: colors)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.button.frame = self.contentView.bounds
    }
}

/// The status row's content: a grey line (and under it the blue one that reads the comments again), or a spinner.
private final class PostScreen2k17StatusButton: UIControl {
    private let label: UILabel
    private let indicator: UIActivityIndicatorView
    private var isButton = false

    override init(frame: CGRect) {
        self.label = UILabel()
        self.label.font = PostScreen2k17Metrics.statusFont
        self.label.textAlignment = .center
        self.label.numberOfLines = 2
        self.label.lineBreakMode = .byTruncatingTail
        self.label.isUserInteractionEnabled = false

        self.indicator = UIActivityIndicatorView(style: .medium)
        self.indicator.hidesWhenStopped = true
        self.indicator.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.label)
        self.addSubview(self.indicator)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                self.label.alpha = self.isHighlighted && self.isButton ? Tokens2k17.More.highlightedAlpha : 1.0
            }
        }
    }

    /// `actionText`: the blue line under `text` that makes the row a button.
    func update(text: String?, actionText: String?, isLoading: Bool, colors: Tokens2k17.PostComments.Colors) {
        let isButton = actionText != nil
        self.isButton = isButton
        self.isEnabled = isButton
        // Drawn, so that all of the row takes touches.
        self.backgroundColor = colors.background
        let string = NSMutableAttributedString()
        if let text {
            string.append(NSAttributedString(string: text, attributes: [.font: PostScreen2k17Metrics.statusFont, .foregroundColor: colors.secondaryText]))
        }
        if let actionText {
            if string.length != 0 {
                string.append(NSAttributedString(string: "\n", attributes: [.font: PostScreen2k17Metrics.statusFont]))
            }
            string.append(NSAttributedString(string: actionText, attributes: [.font: PostScreen2k17Metrics.statusFont, .foregroundColor: colors.link]))
        }
        self.label.attributedText = string
        // After the text: it applies to all of it.
        self.label.textAlignment = .center
        self.label.isHidden = isLoading || string.length == 0
        self.indicator.color = colors.spinner
        if isLoading {
            self.indicator.startAnimating()
        } else {
            self.indicator.stopAnimating()
        }
        self.isAccessibilityElement = !isLoading
        self.accessibilityLabel = [text, actionText].compactMap { $0 }.joined(separator: ", ")
        self.accessibilityTraits = isButton ? .button : .staticText
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        let inset = PostScreen2k17Metrics.statusTextInset
        self.label.frame = CGRect(x: inset, y: 0.0, width: max(0.0, bounds.width - inset * 2.0), height: bounds.height)
        let indicatorSize = self.indicator.bounds.size
        self.indicator.frame = CGRect(x: floorToScreenPixels((bounds.width - indicatorSize.width) / 2.0), y: floorToScreenPixels((bounds.height - indicatorSize.height) / 2.0), width: indicatorSize.width, height: indicatorSize.height)
    }
}
