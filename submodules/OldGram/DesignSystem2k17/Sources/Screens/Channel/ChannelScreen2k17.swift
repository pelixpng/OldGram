import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import StoryContainerScreen
import PeerAvatarGalleryUI
import UndoUI
import PresentationDataUtils
import InviteLinksUI
import OldGramDesignSystemCore

// OldGram: the 2к17 page of a broadcast channel (the reference app's community page of March 2018), opened in place of
// Telegram's channel profile (DesignSystem2k17Entry.makePeerProfile). More's blue bar (the back chevron, the channel's
// full title, "•••"; it stays when the page scrolls), then on the grey background the channel's wall as the News feed's
// list (NewsFeed2k17 with the `.channel` source, NewsFeedList2k17View of kind `.wall`): its first row the header block
// (ChannelHeader2k17View: the person page's header mirrored, «Сообщение» and «Подписаться» / «Вы подписаны», the
// counters, an admin's «ЗАПИСЬ», the active stories, the blue row where the reference had «N предложенных новости»),
// then the channel's posts as the feed's cards, the pinned one first, and «N записей» at the end. ChannelData2k17 reads
// the page's data; this controller makes the header's models and texts (ChannelScreen2k17Strings) and does what is
// pressed. What the page does not have opens Telegram's screens: its profile (edit mode, admins, statistics, boosts,
// subscribers, the gifts) through `openTelegramProfile`, the channel's direct messages and its scheduled posts, the
// discussion group's chat, the join requests, the story viewer, the photo gallery, the share, QR code and report
// screens; the «фото» counter opens the reference's «Фотографии» (PhotoAlbums2k17Screen), «видео» and «аудио» its
// «Видео» and «Музыка» (Screens/MediaLists), the files', links', voice messages', GIFs' and polls' counters the
// channel's «Вложения» at that kind (ChatAttachments2k17Screen); a card's buttons open what the News feed's do
// (NewsPostOpener2k17), its comments the reference's «Запись» (PostScreen2k17).
//
// The page is the channel's chat too, as the user asked for the wall wherever a channel is opened: the app's hook opens
// it (the profile route's page) for a plain open of the channel's chat and finds it on the stack as the channel's chat
// screen (OldGramChatScreen); a jump to one of its posts (the gallery's «Показать в чате», a link to a post, «Перейти в
// канал») opens the post's «Запись» over the page (`oldGramShowMessage`). An account that may post has the reference's
// compose pencil («ЗАПИСЬ») in the header, which pushes the channel's 2к17 dialog (DialogScreen2k17 in its channel mode)
// with its field focused; the dialog is also «Сообщение» of a channel without direct messages, and shows a post whose
// content a «Запись» card cannot open itself (a document, music, a voice message, a poll…), at the post.
final class ChannelScreen2k17: ViewController, OldGramChatScreen {
    /// How often the dates of the cards on screen are shown again while the page is on screen.
    private static let dateUpdateInterval: Double = 30.0

    /// The channel: PostScreen2k17 pops back to this page instead of pushing another page of the same channel.
    let peerId: EnginePeer.Id

    private let context: AccountContext
    /// Telegram's own profile of the channel, opened without asking the design system again.
    private let openTelegramProfileImpl: OldGramOpenTelegramProfile
    private let data: ChannelData2k17
    /// The wall: the channel's posts.
    private let feed: NewsFeed2k17
    /// What the cards' buttons open.
    private let opener: NewsPostOpener2k17

    /// The channel: as the page was opened for it, then as the data reads it.
    private var peer: EnginePeer
    private var state: ChannelPage2k17State

    private var presentationData: PresentationData
    private var strings: ChannelScreen2k17Strings
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?
    private var feedStateDisposable: Disposable?
    /// The messages whose photo or video Telegram's media viewer shows, hidden in their cards meanwhile.
    private var hiddenMediaDisposable: Disposable?
    /// Shows the dates of the cards on screen again while the page is on screen («только что» becomes a time).
    private var dateTimer: SwiftSignalKit.Timer?
    /// The story viewer's loading, until it is pushed.
    private let storyOpenDisposable = MetaDisposable()
    /// A chat's peer being read (the direct messages, the discussion group) before its chat opens.
    private let peerDisposable = MetaDisposable()
    /// Telegram's built-in reactions being read for the reactions popup.
    private let reactionsDisposable = MetaDisposable()
    /// A jump to a post (`oldGramShowMessage`) whose post is being read or waits for the page to be on screen; nil for
    /// none.
    private var shownPostRequest: ChannelShownPost2k17Request?
    /// The post of `shownPostRequest` being read.
    private let shownPostDisposable = MetaDisposable()
    /// The «Запись» screens this page pushed, with their posts' messages: a jump to its post from one of them («Перейти
    /// в канал») comes back to the page rather than opening the post again.
    private var pushedPostScreens: [ChannelPushedPostScreen2k17] = []
    /// «Подписаться» was pressed and the join has not ended yet.
    private var isJoining = false
    /// Between viewDidAppear and viewDidDisappear: the posts on screen are kept current only then.
    private var isAppeared = false
    /// A check for new posts to take in is to run on the next turn of the main queue.
    private var isNewPostsCheckScheduled = false

    private var contentView: ChannelScreen2k17ContentView?

    /// `peer` is a broadcast channel; `openTelegramProfile` opens Telegram's own profile of it, bypassing 2к17.
    init(context: AccountContext, peer: EnginePeer, openTelegramProfile: @escaping OldGramOpenTelegramProfile) {
        self.context = context
        self.peerId = peer.id
        self.openTelegramProfileImpl = openTelegramProfile
        let data = ChannelData2k17(context: context, peerId: peer.id)
        self.data = data
        let state = data.currentState
        self.state = state
        self.peer = state.peer ?? peer
        self.feed = NewsFeed2k17(context: context, source: .channel(peer.id))
        self.opener = NewsPostOpener2k17(context: context)
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ChannelScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        self.opener.controller = self
        self.opener.mediaTransition = { [weak self] messageId in
            return self?.contentView?.listView.mediaTransition(messageId: messageId)
        }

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

        self.stateDisposable = (data.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.stateUpdated(state)
        })

        // The wall's state from the start (nothing is read before `start`, on the first appearance).
        self.feedStateDisposable = (self.feed.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.contentView?.listView.update(state: state)
            self.scheduleNewPostsCheck()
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
            self.contentView?.listView.update(hiddenMediaIds: messageIds)
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
        self.feedStateDisposable?.dispose()
        self.hiddenMediaDisposable?.dispose()
        self.dateTimer?.invalidate()
        self.storyOpenDisposable.dispose()
        self.peerDisposable.dispose()
        self.reactionsDisposable.dispose()
        self.shownPostDisposable.dispose()
    }

    // MARK: - OldGramChatScreen

    var oldGramChatPeerId: EnginePeer.Id {
        return self.peerId
    }

    /// The whole channel: a broadcast channel has no topics.
    var oldGramChatThreadId: Int64? {
        return nil
    }

    /// A jump to one of the channel's posts, which the app asks of this page (new, or on the stack, which it then comes
    /// back to): the post opens over the page once it is read and the page is on screen (`showRequestedPostIfReady`).
    /// Scheduled messages and others outside the history stay Telegram's, as in the dialog.
    func oldGramShowMessage(_ id: EngineMessage.Id) -> Bool {
        guard id.peerId == self.peerId, !Namespaces.Message.allNonRegular.contains(id.namespace) else {
            return false
        }
        self.requestPost(id)
        return true
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = profileScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = ChannelScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, headerModel: self.makeHeaderModel(), title: self.peer.compactDisplayTitle)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.morePressed = { [weak self] in
            self?.openMenu()
        }
        contentView.headerView.action = { [weak self] action in
            self?.headerActionPressed(action)
        }

        let listView = contentView.listView
        listView.postAction = { [weak self] action, post in
            self?.postActionPressed(action, post: post)
        }
        listView.nearEnd = { [weak self] in
            self?.loadMoreIfNeeded()
        }
        listView.refreshRequested = { [weak self] in
            self?.refreshPulled()
        }
        listView.visiblePostsChanged = { [weak self] ids in
            self?.visiblePostsChanged(ids)
        }
        listView.update(state: self.feed.currentState)
        listView.update(footerNotice: self.footerNotice())

        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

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
        // The wall is read once the page is really shown.
        self.startFeedIfNeeded()
        if self.feed.isStarted {
            self.feed.setVisiblePosts(self.contentView?.listView.visiblePostIds() ?? [])
        }
        self.contentView?.listView.updateDates()
        if self.dateTimer == nil {
            let dateTimer = SwiftSignalKit.Timer(timeout: ChannelScreen2k17.dateUpdateInterval, repeat: true, completion: { [weak self] in
                self?.contentView?.listView.updateDates()
            }, queue: Queue.mainQueue())
            self.dateTimer = dateTimer
            dateTimer.start()
        }
        // New posts that came while another screen was over the page.
        self.scheduleNewPostsCheck()
        // A post asked for while the page was not on screen (pushed for it, or come back to): over it now, on the next
        // turn, out of the navigation's transition.
        if self.shownPostRequest != nil {
            self.shownPostRequest?.hasAppeared = true
            DispatchQueue.main.async { [weak self] in
                self?.showRequestedPostIfReady()
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        // A screen is pushed over the page, or it is closed: no post is kept current meanwhile.
        self.isAppeared = false
        self.feed.setVisiblePosts([])
        self.dateTimer?.invalidate()
        self.dateTimer = nil
        // A mention, a link or a chat still being read is given up: its screen would come over another one.
        self.opener.cancel()
        self.peerDisposable.set(nil)
        // The reactions popup does not wait for the page to come back.
        self.reactionsDisposable.set(nil)
        self.contentView?.dismissReactionPicker(animated: false)
        // A post asked for is given up once the page has been on screen since and is left before the post is read: it
        // would come over another screen, or long after.
        if self.shownPostRequest?.hasAppeared == true {
            self.shownPostRequest = nil
            self.shownPostDisposable.set(nil)
        }
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the status bar the theme's style: this screen's bar is blue by
        // day too, so the white one goes back (MoreScreen2k17 does the same).
        self.setStatusBarStyle(.White, animated: false)
        self.strings = ChannelScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = profileScreen2k17Colors(theme: self.presentationData.theme).background
        }
        // The reactions popup is in the old colours: it goes.
        self.contentView?.dismissReactionPicker(animated: false)
        self.contentView?.update(presentationData: self.presentationData, strings: self.strings)
        self.updateContent()
    }

    // MARK: - The page's content

    private func stateUpdated(_ state: ChannelPage2k17State) {
        self.state = state
        if let peer = state.peer {
            self.peer = peer
        }
        self.updateContent()
        self.startFeedIfNeeded()
    }

    private func updateContent() {
        guard let contentView = self.contentView else {
            return
        }
        contentView.update(headerModel: self.makeHeaderModel(), title: self.peer.compactDisplayTitle)
        contentView.listView.update(footerNotice: self.footerNotice())
    }

    /// «Это закрытый канал» at the wall's end when the server does not let the account see the channel.
    private func footerNotice() -> String? {
        return self.state.isNotAccessible ? self.strings.privateChannelNotice : nil
    }

    /// The header block's model, from the data's state and the current texts.
    private func makeHeaderModel() -> ChannelHeader2k17Model {
        let state = self.state
        let peer = self.peer
        let strings = self.strings

        let isPublic = !(peer.addressName ?? "").isEmpty
        let top = ChannelHeaderTop2k17Model(
            peer: peer,
            name: peer.compactDisplayTitle,
            category: isPublic ? strings.publicChannel : strings.privateChannel,
            isVerified: peer.isVerified
        )

        // A channel the account cannot see has no buttons.
        var buttons: [ChannelHeaderButton2k17] = []
        if !state.isNotAccessible {
            buttons.append(ChannelHeaderButton2k17(kind: .message, title: strings.message, isPrimary: true))
            switch state.membership {
            case .subscribed:
                buttons.append(ChannelHeaderButton2k17(kind: .subscribed, title: strings.subscribed, isPrimary: false))
            case .canSubscribe:
                buttons.append(ChannelHeaderButton2k17(kind: .subscribe, title: strings.subscribe, isPrimary: true))
            case .cannotSubscribe:
                break
            }
        }

        // The counters known and above zero, in the decided order: the reference's (subscribers, photos, videos, audio),
        // the discussion after the subscribers, Telegram's other kinds of attachment after the audio, the gifts last. The
        // header's row scrolls sideways when they do not fit.
        let counts = state.counts
        let counterValues: [(ChannelCounter2k17Kind, Int?)] = [
            (.subscribers, counts.subscribers),
            (.discussion, state.discussion?.memberCount),
            (.photos, counts.photos),
            (.videos, counts.videos),
            (.audios, counts.audios),
            (.files, counts.files),
            (.links, counts.links),
            (.voice, counts.voice),
            (.gifs, counts.gifs),
            (.polls, counts.polls),
            (.gifts, counts.gifts)
        ]
        let counters = counterValues.compactMap { kind, count -> ChannelCounter2k17? in
            guard let count, count > 0 else {
                return nil
            }
            return ChannelCounter2k17(kind: kind, number: strings.counterNumber(count), caption: strings.counterCaption(kind, count: count))
        }

        let stories = state.stories.map { stories in
            return ChannelStoriesBlock2k17Model(stories: stories, title: strings.storiesTitle(count: stories.count), watchTitle: strings.watchStories)
        }

        let suggestion = state.suggestion.map { kind -> ChannelSuggestionRow2k17Model in
            let title: String
            switch kind {
            case .scheduledPosts:
                title = strings.scheduledPosts
            case let .joinRequests(count):
                title = strings.joinRequests(count: count)
            }
            return ChannelSuggestionRow2k17Model(kind: kind, title: title)
        }

        // The reference's compose pencil («ЗАПИСЬ»), as on the account's own page, for an account that may post.
        let composeTitle = state.canPost && !state.isNotAccessible ? strings.compose : nil

        return ChannelHeader2k17Model(top: top, buttons: buttons, counters: counters, composeTitle: composeTitle, stories: stories, suggestion: suggestion)
    }

    // MARK: - The header

    private func headerActionPressed(_ action: ChannelHeaderAction2k17) {
        switch action {
        case .avatar:
            self.openAvatar()
        case .info:
            self.push(ChannelDetailsScreen2k17(context: self.context, data: self.data))
        case let .button(kind):
            switch kind {
            case .message:
                self.openMessages()
            case .subscribe:
                self.subscribe()
            case .subscribed:
                self.openSubscriptionSheet()
            }
        case let .counter(kind):
            self.counterPressed(kind)
        case .compose:
            self.compose()
        case .stories:
            self.openActiveStories()
        case let .suggestion(kind):
            self.suggestionPressed(kind)
        }
    }

    /// The avatar: Telegram's gallery of the channel's photos, if it has any. No transition from the avatar: the gallery
    /// fades in, as on the person's page.
    private func openAvatar() {
        if self.peer.largeProfileImage == nil {
            return
        }
        let gallery = AvatarGalleryController(context: self.context, peer: self.peer, remoteEntries: nil, replaceRootController: { _, _ in
        })
        self.present(gallery, in: .window(.root), with: AvatarGalleryControllerPresentationArguments(transitionArguments: { _ in
            return nil
        }))
    }

    /// «Сообщение»: the channel's direct messages when it has them (Telegram's way to write to a channel), else the
    /// channel's chat as the 2к17 dialog: the app's own open of the channel's chat would come back to this page.
    private func openMessages() {
        if let directMessagesPeerId = self.state.directMessagesPeerId {
            self.openChat(peerId: directMessagesPeerId)
        } else {
            self.pushDialog(messageId: nil, focusesInput: false)
        }
    }

    /// «ЗАПИСЬ», the compose pencil: the channel's 2к17 dialog with its field focused, to post as the channel. A frozen
    /// account gets Telegram's explanation instead.
    private func compose() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.pushDialog(messageId: nil, focusesInput: true)
    }

    /// The channel's 2к17 dialog (DialogScreen2k17 in its channel mode) pushed over the page: at the post `messageId`
    /// (shown and marked, as the dialog shows a message it is opened at) when given, its field focused once it is on
    /// screen when `focusesInput`. Its way to Telegram's chat goes around the app's hook
    /// (`channelScreen2k17OpenTelegramChat`), which would bring it back to this page.
    private func pushDialog(messageId: EngineMessage.Id?, focusesInput: Bool) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        let dialog = DialogScreen2k17(context: self.context, peer: self.peer, openTelegramChat: channelScreen2k17OpenTelegramChat(context: self.context, peer: self.peer))
        if let messageId {
            let _ = dialog.oldGramShowMessage(messageId)
        }
        dialog.focusesInputOnAppear = focusesInput
        navigationController.pushViewController(dialog)
    }

    /// Telegram's own chat with the channel at the message `id`, pushed over the page (a post the page could not read):
    /// around the app's hook (`forceOpenChat`), which would bring the open back to this page.
    private func openTelegramChat(at id: EngineMessage.Id) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(self.peer), subject: .message(id: .id(id), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false, cachedAnchor: false), keepStack: .always, useExisting: false, forceOpenChat: true))
    }

    /// `peer`'s chat on the page's stack (the direct messages, the discussion group, the channel's scheduled posts); back
    /// from it comes back here.
    private func openChat(peer: EnginePeer, subject: ChatControllerSubject? = nil) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), subject: subject, keepStack: .always))
    }

    /// The chat of the peer `peerId` (the direct messages, the discussion group), once it is read from the store.
    private func openChat(peerId: EnginePeer.Id) {
        self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self, let peer else {
                return
            }
            self.openChat(peer: peer)
        }))
    }

    /// «Подписаться»: a frozen account gets Telegram's explanation; otherwise the channel is joined and the button turns
    /// into «Вы подписаны» by itself, or Telegram's toast, screen or alert says why not, as its chat does.
    private func subscribe() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if self.isJoining {
            return
        }
        self.isJoining = true
        let chatTitle = self.peer.compactDisplayTitle
        self.data.join(completion: { [weak self] result in
            guard let self else {
                return
            }
            self.isJoining = false
            self.joinEnded(result, chatTitle: chatTitle)
        })
    }

    private func joinEnded(_ result: ChannelJoinResult2k17, chatTitle: String) {
        let presentationData = self.presentationData
        switch result {
        case .joined:
            break
        case let .webView(webView):
            self.context.sharedContext.openJoinChatWebView(context: self.context, parentController: self, updatedPresentationData: nil, webView: webView, chatTitle: chatTitle)
        case .inviteRequestSent:
            // Telegram's toast for a channel's request (its link preview's and web app's wording for a channel).
            self.presentToast(.inviteRequestSent(title: presentationData.strings.MemberRequests_RequestToJoinSent, text: presentationData.strings.MemberRequests_RequestToJoinSentDescriptionChannel))
        case .tooMuchJoined:
            self.push(self.context.sharedContext.makeOldChannelsController(context: self.context, updatedPresentationData: nil, intent: .join, completed: { _ in
            }))
        case .tooMuchUsers:
            self.presentAlert(presentationData.strings.Conversation_UsersTooMuchError)
        case .failed:
            // A private channel (no public address) refuses a join without an invite link: said plainly.
            if (self.peer.addressName ?? "").isEmpty {
                self.presentAlert(self.strings.privateChannelJoinFailed)
            } else {
                self.presentAlert(presentationData.strings.Channel_ErrorAccessDenied)
            }
        }
    }

    /// «Вы подписаны»: the subscription's sheet: the notifications, whether the channel's posts are in «Новости» or in
    /// «Архив», «Отписаться» (after a question; not for the channel's creator, whose leaving is Telegram's ownership
    /// transfer).
    private func openSubscriptionSheet() {
        let strings = self.strings
        let state = self.state
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        let isMuted = state.isMuted
        items.append(ActionSheetButtonItem(title: isMuted ? strings.unmute : strings.mute, color: .accent, action: { [weak self, weak actionSheet] in
            actionSheet?.dismissAnimated()
            self?.data.setMuted(!isMuted)
        }))
        let isArchived = state.isArchived
        items.append(ActionSheetButtonItem(title: isArchived ? strings.showInNews : strings.hideFromNews, color: .accent, action: { [weak self, weak actionSheet] in
            actionSheet?.dismissAnimated()
            self?.data.setArchived(!isArchived)
        }))
        if !state.isCreator {
            items.append(ActionSheetButtonItem(title: strings.unsubscribe, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                guard let self else {
                    return
                }
                self.presentConfirmation(text: self.strings.unsubscribeConfirmation(channelTitle: self.peer.compactDisplayTitle), actionTitle: self.strings.unsubscribe, action: { [weak self] in
                    self?.data.leave()
                })
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    private func counterPressed(_ kind: ChannelCounter2k17Kind) {
        switch kind {
        case .subscribers:
            // Telegram shows a channel's subscribers to its admins only: on its profile, in the edit mode.
            if self.state.isAdmin {
                self.openTelegramProfile(mode: .generic, source: self)
            }
        case .discussion:
            if let discussion = self.state.discussion {
                self.openChat(peerId: discussion.peerId)
            }
        case .photos:
            // The reference's «Фотографии» of a community: the channel's profile photos and its posts' photos.
            self.push(PhotoAlbums2k17Screen.channel(context: self.context, peer: self.peer))
        case .videos:
            // The reference's «Видео» of a community: the channel's posts' videos, newest first.
            self.push(VideoList2k17Screen(context: self.context, peer: self.peer))
        case .audios:
            // The reference's «Музыка»: the channel's posts' music, newest first, played through Telegram's player.
            self.push(MusicList2k17Screen(context: self.context, peer: self.peer))
        case .files:
            self.openAttachments(.documents)
        case .links:
            self.openAttachments(.links)
        case .voice:
            self.openAttachments(.voice)
        case .gifs:
            self.openAttachments(.gifs)
        case .polls:
            self.openAttachments(.polls)
        case .gifts:
            self.openGifts()
        }
    }

    /// The channel's «Вложения» (the 2к17 attachments screen of a chat) at `kind`, its title menu offering the others.
    private func openAttachments(_ kind: ChatAttachments2k17Kind) {
        self.push(ChatAttachments2k17Screen(context: self.context, peer: self.peer, initialKind: kind))
    }

    /// The blue row: the scheduled posts (the channel's chat on them), the join requests (Telegram's list).
    private func suggestionPressed(_ kind: ChannelSuggestion2k17) {
        switch kind {
        case .scheduledPosts:
            self.openChat(peer: self.peer, subject: .scheduledMessages)
        case .joinRequests:
            self.push(inviteRequestsController(context: self.context, peerId: self.peerId))
        }
    }

    /// The stories block: Telegram's story viewer at the channel's active stories, growing out of the front thumbnail
    /// and going back into it while the header is on screen (it fades in and out otherwise).
    private func openActiveStories() {
        guard let stories = self.state.stories else {
            return
        }
        StoryContainerScreen.openPeerStoriesCustom(
            context: self.context,
            peerId: self.peerId,
            isHidden: stories.isHidden,
            singlePeer: true,
            parentController: self,
            transitionIn: { [weak self] in
                guard let thumbnailView = self?.storiesThumbnailView() else {
                    return nil
                }
                return StoryContainerScreen.TransitionIn(sourceView: thumbnailView, sourceRect: thumbnailView.bounds, sourceCornerRadius: thumbnailView.layer.cornerRadius, sourceIsAvatar: false)
            },
            transitionOut: { [weak self] _ in
                guard let thumbnailView = self?.storiesThumbnailView() else {
                    return nil
                }
                return StoryContainerScreen.TransitionOut(destinationView: thumbnailView, transitionView: nil, destinationRect: thumbnailView.bounds, destinationCornerRadius: thumbnailView.layer.cornerRadius, destinationIsAvatar: false, completed: {})
            },
            setFocusedItem: { _ in
            },
            setProgress: { [weak self] signal in
                // The viewer is pushed once its first story has loaded: the signal does that, so it is started here.
                self?.storyOpenDisposable.set(signal.start())
            }
        )
    }

    /// The stories block's front thumbnail, while the header is on screen.
    private func storiesThumbnailView() -> UIView? {
        guard let contentView = self.contentView, contentView.listView.isHeaderVisible, let thumbnailView = contentView.headerView.storiesThumbnailView, thumbnailView.window != nil else {
            return nil
        }
        return thumbnailView
    }

    /// Opens Telegram's own profile of the channel in `mode`, pushed over this page; `onPushed` gets the pushed screen a
    /// turn of the main queue later.
    /// The gifts counter: the channel's gifts in the reference's list (ProfileGiftsScreen2k17, as a person's), with
    /// «Отправить подарок»: Telegram's gift screen for the channel.
    private func openGifts() {
        self.push(ProfileGiftsScreen2k17(context: self.context, peer: self.peer, isMyProfile: false, sendGift: { [weak self] in
            self?.openGiftOptions()
        }))
    }

    /// «Отправить подарок»: Telegram's gift screen for the channel, as the person page opens it for a person.
    private func openGiftOptions() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let controller = self.context.sharedContext.makeGiftOptionsController(context: self.context, peerId: self.peer.id, premiumOptions: [], hasBirthday: false, completion: nil)
        controller.navigationPresentation = .modal
        self.push(controller)
    }

    private func openTelegramProfile(mode: PeerInfoControllerMode, source: ViewController?, onPushed: ((ViewController) -> Void)? = nil) {
        self.openTelegramProfileImpl(self.peer, mode, source, { [weak self] controller in
            guard let self else {
                return
            }
            self.push(controller)
            if let onPushed {
                Queue.mainQueue().justDispatch {
                    onPushed(controller)
                }
            }
        })
    }

    // MARK: - The bar's menu

    /// The channel's link: t.me/<username> for a public channel, an admin's invite link for a private one; nil for
    /// anyone else.
    private var channelLink: String? {
        if let addressName = self.peer.addressName, !addressName.isEmpty {
            return "https://t.me/\(addressName)"
        }
        if self.state.isAdmin, let inviteLink = self.state.inviteLink, !inviteLink.isEmpty {
            return inviteLink
        }
        return nil
    }

    /// "•••": the notifications, the link (copied, shared), the QR code of a public channel, the report (not for its
    /// admins) and Telegram's profile, where the admin's tools are.
    private func openMenu() {
        let strings = self.strings
        let state = self.state
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        let isMuted = state.isMuted
        items.append(ActionSheetButtonItem(title: isMuted ? strings.unmute : strings.mute, color: .accent, action: { [weak self, weak actionSheet] in
            actionSheet?.dismissAnimated()
            self?.data.setMuted(!isMuted)
        }))
        if let link = self.channelLink {
            items.append(ActionSheetButtonItem(title: strings.copyLink, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.copyLink(link)
            }))
            items.append(ActionSheetButtonItem(title: strings.share, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.shareLink(link)
            }))
        }
        if !(self.peer.addressName ?? "").isEmpty {
            items.append(ActionSheetButtonItem(title: strings.qrCode, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                guard let self else {
                    return
                }
                self.push(self.context.sharedContext.makeChatQrCodeScreen(context: self.context, peer: self.peer, threadId: nil, temporary: false))
            }))
        }
        if !state.isAdmin {
            items.append(ActionSheetButtonItem(title: strings.report, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.report()
            }))
        }
        items.append(ActionSheetButtonItem(title: strings.telegramProfile, color: .accent, action: { [weak self, weak actionSheet] in
            actionSheet?.dismissAnimated()
            self?.openTelegramProfile(mode: .generic, source: self)
        }))
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    private func copyLink(_ link: String) {
        UIPasteboard.general.string = link
        self.presentToast(.linkCopied(title: nil, text: self.strings.linkCopied))
    }

    /// Telegram's share sheet with the link, as its profile shares a channel's.
    private func shareLink(_ link: String) {
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(subject: .url(link), actionCompleted: { [weak self] in
            guard let self else {
                return
            }
            self.presentToast(.linkCopied(title: nil, text: self.strings.linkCopied))
        }))
        self.present(shareController, in: .window(.root))
    }

    /// Telegram's report screen for the channel; a reason that asks for the posts opens the channel's chat to choose
    /// them, as Telegram's profile does.
    private func report() {
        self.context.sharedContext.makeContentReportScreen(context: self.context, subject: .peer(self.peerId, sourceMessageId: nil), forceDark: false, present: { [weak self] controller in
            self?.push(controller)
        }, completion: {
        }, requestSelectMessages: { [weak self] title, option, message in
            self?.openChatForReporting(title: title, option: option, message: message)
        })
    }

    private func openChatForReporting(title: String, option: Data, message: String?) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(self.peer), keepStack: .always, reportReason: NavigateToChatControllerParams.ReportReason(title: title, option: option, message: message)))
    }

    // MARK: - The wall

    /// The wall is read from the page's first appearance on, unless the channel cannot be seen.
    private func startFeedIfNeeded() {
        if !self.isAppeared || self.feed.isStarted || self.state.isNotAccessible {
            return
        }
        self.feed.start()
    }

    /// The list's end is near: the next page, unless one is being read or there is none.
    private func loadMoreIfNeeded() {
        guard self.feed.isStarted else {
            return
        }
        let state = self.feed.currentState
        if state.canLoadMore && !state.isLoadingMore && !state.isRefreshing {
            self.feed.loadMore()
        }
    }

    /// Pull to refresh: the page's data and the wall again from the top. A refresh that has nothing to do (or ends before
    /// the feed reports it) lets the refresh control go after a moment rather than spin on.
    private func refreshPulled() {
        self.data.refresh()
        guard self.feed.isStarted else {
            self.contentView?.listView.endRefreshing()
            return
        }
        self.feed.refresh()
        Queue.mainQueue().after(0.5, { [weak self] in
            guard let self, !self.feed.currentState.isRefreshing else {
                return
            }
            self.contentView?.listView.endRefreshing()
        })
    }

    /// The posts on screen (and a margin) are kept current by the feed while the page is on screen.
    private func visiblePostsChanged(_ ids: [EngineMessage.Id]) {
        if self.isAppeared && self.feed.isStarted {
            self.feed.setVisiblePosts(ids)
        }
        self.scheduleNewPostsCheck()
    }

    /// Checks on the next turn of the main queue (not inside the list's update) whether new posts are to be taken in.
    private func scheduleNewPostsCheck() {
        if self.isNewPostsCheckScheduled {
            return
        }
        self.isNewPostsCheckScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            self.isNewPostsCheckScheduled = false
            self.takeInNewPostsIfNeeded()
        }
    }

    /// The wall has no «Свежие новости» pill (the reference's community page had none): posts newer than its top are
    /// taken in by a refresh once the header is on screen, so that nothing moves under a reader further down.
    private func takeInNewPostsIfNeeded() {
        guard self.isAppeared, self.feed.isStarted, let listView = self.contentView?.listView else {
            return
        }
        let state = self.feed.currentState
        if state.newPostsCount > 0 && !state.isRefreshing && listView.isHeaderVisible {
            self.feed.refresh()
        }
    }

    private func postActionPressed(_ action: NewsPostAction2k17, post: NewsFeedPost2k17) {
        switch action {
        case .channel:
            // The card's channel is this page's.
            self.contentView?.scrollToTop()
        case .forwardSource:
            self.opener.openForwardSource(post)
        case .more:
            self.opener.openPostMenu(post)
        case let .media(messageId):
            if let message = post.messages.first(where: { $0.id == messageId }) {
                self.opener.openMedia(message: message)
            }
        case let .link(link):
            self.opener.openLink(link, post: post)
        case .showMore:
            self.contentView?.listView.expandPost(id: post.id)
        case .webpage:
            self.opener.openWebpage(post)
        case .openInChannel:
            // A document, music, a voice message, a poll or what the card does not draw: the post in the channel's 2к17
            // dialog, which opens and plays them (the app's open of the channel at the post would come back here).
            self.pushDialog(messageId: post.messages.first?.id ?? post.id, focusesInput: false)
        case .like:
            self.openReactionPicker(post)
        case .comments:
            // As the News feed opens it (NewsPostOpener2k17.openComments), kept track of here.
            self.pushPostScreen(post: post, focusComments: true)
        case .share:
            self.opener.sharePost(post)
        }
    }

    /// The heart: the reactions popup over it, with the post's reactions and the others the channel allows (Telegram's
    /// built-in ones read first, from the device), as in the News feed. A frozen account gets Telegram's explanation
    /// instead.
    private func openReactionPicker(_ post: NewsFeedPost2k17) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if self.contentView?.isReactionPickerShown ?? true {
            return
        }
        let postId = post.id
        self.reactionsDisposable.set((self.context.engine.stickers.availableReactions()
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] availableReactions in
            guard let self, self.isAppeared, let contentView = self.contentView, !contentView.isReactionPickerShown else {
                return
            }
            // The post as the feed has it now (its reactions may have changed while the reactions were read).
            guard let post = self.feed.currentState.posts.first(where: { $0.id == postId }) else {
                return
            }
            let items = newsReactionPicker2k17Items(post: post, availableReactions: availableReactions)
            if items.isEmpty {
                return
            }
            let picker = NewsReactionPicker2k17View(context: self.context, items: items, presentationData: self.presentationData)
            picker.selected = { [weak self] reaction in
                guard let self, let post = self.feed.currentState.posts.first(where: { $0.id == postId }) else {
                    return
                }
                self.feed.setReaction(post: post, reaction: reaction)
            }
            contentView.presentReactionPicker(picker, postId: postId)
        }))
    }

    // MARK: - A jump to a post

    /// Reads the post with the message `id` for the jump (`oldGramShowMessage`), noting whether it comes from the post's
    /// own «Запись» screen on top of the page. A newer jump replaces one still pending.
    private func requestPost(_ id: EngineMessage.Id) {
        self.shownPostRequest = ChannelShownPost2k17Request(id: id, comesFromPostScreen: self.isPostScreenOnTop(showing: id), hasAppeared: self.isAppeared, messages: nil)
        self.shownPostDisposable.set((channelScreen2k17PostMessages(context: self.context, id: id)
        |> deliverOnMainQueue).start(next: { [weak self] messages in
            guard let self, var request = self.shownPostRequest, request.id == id else {
                return
            }
            request.messages = messages
            self.shownPostRequest = request
            // On the next turn: never inside the app's open that asked for the post, which then goes back to the page.
            DispatchQueue.main.async { [weak self] in
                self?.showRequestedPostIfReady()
            }
        }))
    }

    /// The post asked for, once it is read and the page is on screen on top of its stack: its «Запись» screen
    /// (PostScreen2k17) over the page; nothing more when the jump came from that very screen (its «Перейти в канал»: the
    /// app has come back to the page); a post whose content the «Запись» card hands to the channel
    /// (`channelScreen2k17HandsOffPost`) in the channel's 2к17 dialog, at the post, since its «Запись» screen would show
    /// the same card; a post the page could not read in Telegram's chat at it.
    private func showRequestedPostIfReady() {
        guard let request = self.shownPostRequest, let messages = request.messages, self.isAppeared, let navigationController = self.navigationController as? NavigationController, navigationController.viewControllers.last === self else {
            return
        }
        self.shownPostRequest = nil
        if messages.isEmpty {
            self.openTelegramChat(at: request.id)
        } else if channelScreen2k17HandsOffPost(messages) {
            self.pushDialog(messageId: request.id, focusesInput: false)
        } else if !request.comesFromPostScreen, let newest = messages.last {
            // The post screen reads the channel's reactions itself (its thread watches the post).
            let post = NewsFeedPost2k17(key: newest.index, messages: messages, channel: self.peer, allowedReactions: nil, maxReactionCount: nil)
            self.pushPostScreen(post: post, focusComments: false)
        }
    }

    /// The post's «Запись» screen pushed over the page, kept track of for `isPostScreenOnTop`; `focusComments` when
    /// opened from the post's comments button (scrolled to the newest comments, the field focused).
    private func pushPostScreen(post: NewsFeedPost2k17, focusComments: Bool) {
        let screen = PostScreen2k17(context: self.context, post: post, focusComments: focusComments)
        self.pushedPostScreens.removeAll(where: { $0.screen == nil })
        self.pushedPostScreens.append(ChannelPushedPostScreen2k17(screen: screen, messageIds: Set(post.messages.map { $0.id })))
        self.push(screen)
    }

    /// Whether the top of the page's stack, right over the page, is a «Запись» screen it pushed for the post with the
    /// message `id`.
    private func isPostScreenOnTop(showing id: EngineMessage.Id) -> Bool {
        self.pushedPostScreens.removeAll(where: { $0.screen == nil })
        guard let navigationController = self.navigationController as? NavigationController else {
            return false
        }
        let viewControllers = navigationController.viewControllers
        guard let index = viewControllers.firstIndex(where: { $0 === self }), index + 2 == viewControllers.count else {
            return false
        }
        let top = viewControllers[index + 1]
        return self.pushedPostScreens.contains(where: { $0.screen === top && $0.messageIds.contains(id) })
    }

    // MARK: - Sheets and toasts

    /// A frozen account can do none of what it asks: Telegram's screen about the freeze instead. True if it was shown.
    private func presentAccountFrozenInfoIfNeeded() -> Bool {
        if self.context.isFrozen {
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

    /// A sheet asking before a destructive action: `text`, then `actionTitle` in red, then Cancel.
    private func presentConfirmation(text: String, actionTitle: String, action: @escaping () -> Void) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: text, parseMarkdown: false),
                ActionSheetButtonItem(title: actionTitle, color: .destructive, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    action()
                })
            ]),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Telegram's alert with `text` and OK.
    private func presentAlert(_ text: String) {
        let presentationData = self.presentationData
        self.present(textAlertController(context: self.context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
    }

    private func presentToast(_ content: UndoOverlayContent) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }
}

// MARK: - Jumps to posts and the dialog

/// A jump to a post the page was asked for (ChannelScreen2k17.oldGramShowMessage).
private struct ChannelShownPost2k17Request {
    let id: EngineMessage.Id
    /// The jump came from the post's own «Запись» screen, on top of the page (its «Перейти в канал»).
    let comesFromPostScreen: Bool
    /// The page has been on screen since the jump was asked for: leaving it gives the jump up.
    var hasAppeared: Bool
    /// The post's messages once read (oldest first; empty: it could not be read); nil while being read.
    var messages: [EngineMessage]?
}

/// A «Запись» screen the page pushed, held weakly, with its post's messages.
private struct ChannelPushedPostScreen2k17 {
    weak var screen: PostScreen2k17?
    let messageIds: Set<EngineMessage.Id>
}

/// The post with the message `id`, as the «Запись» screen takes it: its every message (an album's) from the store,
/// oldest first, as the music list's «Перейти к записи» reads it; read from the server first when the device does not
/// have it (then its album is what the store has of it). Empty when it cannot be read (deleted, a private channel).
/// One value.
private func channelScreen2k17PostMessages(context: AccountContext, id: EngineMessage.Id) -> Signal<[EngineMessage], NoError> {
    let stored: Signal<[EngineMessage], NoError> = context.engine.data.get(TelegramEngine.EngineData.Item.Messages.MessageGroup(id: id))
    |> map { group -> [EngineMessage] in
        guard group.contains(where: { $0.id == id }) else {
            return []
        }
        return group.sorted(by: { $0.index < $1.index })
    }
    return stored
    |> mapToSignal { messages -> Signal<[EngineMessage], NoError> in
        if !messages.isEmpty {
            return .single(messages)
        }
        return context.engine.messages.getMessagesLoadIfNecessary([id])
        |> `catch` { _ -> Signal<GetMessagesResult, NoError> in
            return .single(.result([]))
        }
        |> mapToSignal { result -> Signal<[EngineMessage], NoError> in
            guard case let .result(loaded) = result else {
                // Still loading: the result follows.
                return .complete()
            }
            let found = loaded.filter({ $0.id == id }).map({ EngineMessage($0) })
            if found.isEmpty {
                return .single([])
            }
            return stored
            |> map { group -> [EngineMessage] in
                return group.isEmpty ? found : group
            }
        }
        |> take(1)
    }
}

/// Whether the «Запись» card hands the post's content to the channel's chat (its `.openInChannel`: a document, music, a
/// voice message, a poll, a sticker or another medium it does not draw, a rich text it shows as a line), or the post is
/// a service message, which the card does not draw: such a post is shown in the channel's 2к17 dialog, which opens,
/// plays or draws it, rather than on a «Запись» screen of the same card. Photos, videos, GIFs, round videos and link
/// previews the card shows itself. Follows NewsPostCard2k17View's reading of a post (NewsPostContent2k17).
private func channelScreen2k17HandsOffPost(_ messages: [EngineMessage]) -> Bool {
    for message in messages {
        var hasDrawnMedia = false
        for media in message.engineMedia {
            switch media {
            case .image, .webpage, .custom:
                hasDrawnMedia = true
            case let .file(file):
                if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
                    return true
                }
                if file.isAnimated || file.isVideo {
                    hasDrawnMedia = true
                } else {
                    // Music, a voice message, a document: rows that open the channel.
                    return true
                }
            case .poll, .action:
                return true
            default:
                return true
            }
        }
        if !hasDrawnMedia && message.richText != nil && message.text.isEmpty {
            return true
        }
    }
    return false
}

/// Telegram's own chat with the channel `peer`: the way to it (OldGramOpenTelegramChat) of the 2к17 dialog the page
/// pushes, a new chat pushed over `navigationController` with `inputText` in its field and the keyboard up, as the app's
/// own way for its dialogs does. `forceOpenChat` (which only Saved Messages reads otherwise) makes the app's hook leave
/// the open to Telegram's chat, as an open it treats as special: a plain one would come back to the channel's page.
private func channelScreen2k17OpenTelegramChat(context: AccountContext, peer: EnginePeer) -> OldGramOpenTelegramChat {
    return { navigationController, inputText in
        var inputState: ChatTextInputState?
        if let inputText, !inputText.isEmpty {
            inputState = ChatTextInputState(inputText: NSAttributedString(string: inputText))
        }
        context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), updateTextInputState: inputState, activateInput: .text, keepStack: .always, useExisting: false, forceOpenChat: true, showsUnreadChatsBackBadge: false))
    }
}

/// The page under the controller: the bar, and under it the wall's list, whose first row is the header block; the
/// reactions popup over the list while it is open. The header view is kept here (the list moves it into its first
/// row's cell): its frame is set here before its content, and its height goes to the list.
private final class ChannelScreen2k17ContentView: UIView {
    /// What the header was last shown with: the same again leaves it as it is.
    private struct HeaderParams: Equatable {
        let model: ChannelHeader2k17Model
        let width: CGFloat
        let leftInset: CGFloat
        let rightInset: CGFloat
    }

    private var presentationData: PresentationData
    private var colors: Tokens2k17.Profile.Colors
    private var strings: ChannelScreen2k17Strings
    private var headerModel: ChannelHeader2k17Model
    private var title: String
    private var shownHeaderParams: HeaderParams?
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let moreButton: MoreScreen2k17BarButton
    /// The header block, the list's first row; the controller wires its action.
    let headerView: ChannelHeader2k17View
    /// The wall; the controller wires its callbacks.
    let listView: NewsFeedList2k17View
    /// The reactions popup a post's heart opened, over the list (not over the bar); nil when none is shown.
    private var reactionPicker: NewsReactionPicker2k17View?

    var backPressed: (() -> Void)?
    var morePressed: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: ChannelScreen2k17Strings, headerModel: ChannelHeader2k17Model, title: String) {
        self.presentationData = presentationData
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.strings = strings
        self.headerModel = headerModel
        self.title = title

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.moreButton = MoreScreen2k17BarButton()

        self.headerView = ChannelHeader2k17View(context: context)
        self.listView = NewsFeedList2k17View(context: context, presentationData: presentationData, kind: .wall, headerView: self.headerView, headerHeight: ChannelHeader2k17View.height(model: headerModel))

        super.init(frame: CGRect())

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.moreButton.pressed = { [weak self] in
            self?.morePressed?()
        }

        // The list scrolls under the bar, which stays (the reference's community page did not hide it).
        self.addSubview(self.listView)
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

    func update(presentationData: PresentationData, strings: ChannelScreen2k17Strings) {
        self.presentationData = presentationData
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.strings = strings
        self.updateColors()
        self.listView.update(presentationData: presentationData)
        // The header in the new colours.
        self.updateHeader(force: true)
    }

    /// The header block's model and the bar's title, as the data reads the channel.
    func update(headerModel: ChannelHeader2k17Model, title: String) {
        self.headerModel = headerModel
        if self.title != title {
            self.title = title
            self.titleLabel.text = title
            if let currentLayout = self.currentLayout {
                self.layoutBar(layout: currentLayout)
            }
        }
        self.updateHeader(force: false)
    }

    func update(layout: ContainerViewLayout) {
        if let currentLayout = self.currentLayout, currentLayout.size != layout.size || currentLayout.safeInsets != layout.safeInsets {
            // The heart it came out of moves (a rotation): the reactions popup goes.
            self.dismissReactionPicker(animated: false)
        }
        self.currentLayout = layout

        let size = layout.size
        self.layoutBar(layout: layout)

        // The header first, so that the list lays its first row out at the header's height.
        self.updateHeader(force: false)

        // The wall, below the bar, its end clear of the home indicator.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let listSize = CGSize(width: size.width, height: max(0.0, size.height - barHeight))
        self.listView.frame = CGRect(origin: CGPoint(x: 0.0, y: barHeight), size: listSize)
        self.listView.update(size: listSize, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: bottomInset)
    }

    /// The header block at the width laid out: its frame (the first row's, at the top of its cell), its content, then
    /// its height for the list, which keeps the row on screen in place if it changed. Nothing if nothing changed, unless
    /// `force` (the colours).
    private func updateHeader(force: Bool) {
        guard let layout = self.currentLayout else {
            return
        }
        let params = HeaderParams(model: self.headerModel, width: layout.size.width, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
        if !force && self.shownHeaderParams == params {
            return
        }
        self.shownHeaderParams = params
        let height = ChannelHeader2k17View.height(model: params.model)
        self.headerView.frame = CGRect(x: 0.0, y: 0.0, width: params.width, height: height)
        self.headerView.update(model: params.model, presentationData: self.presentationData, leftInset: params.leftInset, rightInset: params.rightInset)
        self.listView.update(headerHeight: height)
    }

    /// The bar, the status bar's area above it in the bar's colour: More's, with "•••" where More has its gear, as on the
    /// person's page.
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

        // "•••", clear of a status island beside the bar (iPhone Duo) as the navigation bar's buttons are.
        let moreCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.Profile.Bar.moreCenterRightInset
        let moreCenterY = statusBarHeight + Tokens2k17.Profile.Bar.moreCenterY
        let moreTapSize = Tokens2k17.Profile.Bar.moreTapSize
        let moreFrame = CGRect(x: moreScreen2k17Round(moreCenterX - moreTapSize / 2.0), y: moreScreen2k17Round(moreCenterY - moreTapSize / 2.0), width: moreTapSize, height: moreTapSize)
        self.moreButton.frame = moreFrame

        // The title (the channel's full title), centred on the screen between the two buttons, as far from either edge
        // as the other's.
        let titleMinX = max(backFrame.maxX, leftInset + (size.width - rightInset - moreFrame.minX))
        let titleMaxX = min(moreFrame.minX, size.width - rightInset - (backFrame.maxX - leftInset))
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)
    }

    /// Colours, texts and glyphs for the current presentation data.
    private func updateColors() {
        let colors = self.colors
        // The page's grey behind everything (the list paints its own).
        self.backgroundColor = colors.background
        self.barView.backgroundColor = colors.more.barBackground
        self.titleLabel.textColor = colors.more.barForeground
        self.titleLabel.text = self.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.more.barForeground), accessibilityLabel: self.strings.back)
        self.moreButton.update(image: ProfileIcon2k17.more.image(color: colors.more.barForeground), accessibilityLabel: self.strings.more)
    }

    // MARK: Scrolling and the reactions popup

    func scrollToTop() {
        self.listView.scrollToTop()
    }

    var isReactionPickerShown: Bool {
        return self.reactionPicker != nil
    }

    /// Shows `picker` over the wall, coming out of the heart of the post `postId`; nothing if that post's heart is not
    /// on screen.
    func presentReactionPicker(_ picker: NewsReactionPicker2k17View, postId: EngineMessage.Id) {
        self.dismissReactionPicker(animated: false)
        guard let layout = self.currentLayout else {
            return
        }
        // Over everything but the bar: the list's area.
        picker.frame = self.listView.frame
        self.addSubview(picker)
        guard let anchor = self.listView.likeButtonFrame(postId: postId, in: picker) else {
            picker.removeFromSuperview()
            return
        }
        picker.update(anchor: anchor, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom))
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
}
