import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import StoryContainerScreen
import UndoUI
import OverlayStatusController
import PresentationDataUtils

// OldGram: the 2к17 News tab (Новости), as the reference's news screen: More's blue bar with the title and the story
// camera on the left, then on the grey background the white block of stories (NewsStoriesView2k17): the camera's circle
// ("История") and the stories of the account and of the people and channels it follows (NewsStories2k17), an unseen one
// ringed in blue. Under it, the 2018 reference's news feed («По времени публикации»): every post of the broadcast
// channels the account is subscribed to, newest first (NewsFeed2k17 reads them, NewsFeedList2k17View lists them,
// NewsPostCard2k17View draws each as the reference's card). The reference's "Запись" and "Эфир" block above the stories
// is left out. The camera (in the bar or in the row) opens Telegram's story camera; a column opens Telegram's story
// viewer at that peer's stories, which goes on to the next peers in the row's order (NewsStoriesViewerContent2k17).
//
// The title is «Новости ⌄» (MessagesTitleButton2k17, as the Messages tab's): it opens the reference's title menu
// (NewsMenu2k17View) with «Новости» and «Архив». The news has the stories and posts of what is in the main chat list, the
// archive the same of what is in Telegram's archive (the hidden stories too), so that neither has the other's; the
// title names the one shown («Архив ⌄»), and the choice is remembered (NewsSettings2k17). Each has its own feed and
// stories, the archive's made the first time it is shown; switching shows the other from the list's top.
//
// The feed is read from the tab's first appearance on (not when the tab bar makes the screen), reads nothing as read,
// and keeps the posts on screen current only while the tab is on screen. A card's avatar and name open the channel's 2к17
// page (ChannelScreen2k17); its other buttons open Telegram's screens: the channel's chat («Перейти в канал»), the post in
// its channel (a document, a poll), the media viewer
// (a photo, a video), a link's target (Telegram's resolver, with its alert before a link that shows other text, a
// mention's peer, a hashtag's search), the link preview's page or Instant View, the share sheet; the comments open the
// reference's «Запись» screen (PostScreen2k17: the post and its comments in the reference's two-level threads); the
// heart opens the reactions popup over the feed (NewsReactionPicker2k17View: the post's reactions with their counts,
// then the others its channel allows; a tap sets the account's reaction or takes its own back). Metrics and colours are
// in Tokens2k17.News (the stories) and the card's tokens, the glyph in NewsIcon2k17, the texts in NewsScreen2k17Strings.
public final class NewsScreen2k17: ViewController {
    /// How long a wait goes on before Telegram's spinner covers the screen.
    private static let progressDelay: Double = 0.25
    /// How often the dates of the cards on screen are shown again while the tab is on screen.
    private static let dateUpdateInterval: Double = 30.0

    private let context: AccountContext
    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    /// The news' stories row; its account's story count is the camera's limit in both feeds.
    private let newsStories: NewsStories2k17
    /// The archive's stories row, made the first time the archive is shown.
    private var archiveStories: NewsStories2k17?
    /// The story viewer's loading, until it is pushed.
    private let storyOpenDisposable = MetaDisposable()

    /// The posts of the main chat list's channels under the stories.
    private let newsFeed: NewsFeed2k17
    private var newsFeedStateDisposable: Disposable?
    /// The posts of the archive's channels, made the first time the archive is shown.
    private var archiveFeed: NewsFeed2k17?
    private var archiveFeedStateDisposable: Disposable?
    /// The archive is shown rather than the news (the title menu's choice).
    private var showsArchive: Bool
    /// The posts of the feed not shown whose whole text was shown, for its return.
    private var otherFeedExpandedPostIds = Set<EngineMessage.Id>()
    /// The title's menu is open.
    private var isMenuOpen = false
    /// Between viewDidAppear and viewDidDisappear: the posts on screen are kept current only then.
    private var isAppeared = false
    /// The messages whose photo or video Telegram's media viewer shows, hidden in their cards meanwhile.
    private var hiddenMediaDisposable: Disposable?
    /// Shows the dates of the cards on screen again while the tab is on screen («только что» becomes a time).
    private var dateTimer: SwiftSignalKit.Timer?
    /// A post's link being made.
    private let linkDisposable = MetaDisposable()
    /// A link being resolved and opened.
    private let urlDisposable = MetaDisposable()
    /// A mentioned peer being read.
    private let peerDisposable = MetaDisposable()
    /// Telegram's built-in reactions being read for the reactions popup.
    private let reactionsDisposable = MetaDisposable()

    private var contentView: NewsScreen2k17ContentView?

    public init(context: AccountContext) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.showsArchive = NewsSettings2k17.showsArchive
        self.newsStories = NewsStories2k17(context: context, archived: false)
        self.newsFeed = NewsFeed2k17(context: context, archived: false)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White
        // The tab bar controller is ready only once every tab's item has an image. TabBar2k17 draws its own icons;
        // this one is for Telegram's bar.
        self.tabBarItem.image = TabBar2k17Icon.news.image(color: UIColor.black).withRenderingMode(.alwaysTemplate)
        self.tabBarItem.title = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).title

        // A tap on the selected tab's item, or on the status bar: the title's menu closes, the feed scrolls to its top.
        self.scrollToTop = { [weak self] in
            guard let self else {
                return
            }
            if self.isMenuOpen {
                self.setMenuOpen(false)
            }
            self.contentView?.scrollToTop()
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
        self.setUp(stories: self.newsStories)
        // The feed's state from the start (nothing is read before `start`).
        self.newsFeedStateDisposable = self.subscribeState(of: self.newsFeed)
        if self.showsArchive {
            self.makeArchive()
        }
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

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.storyOpenDisposable.dispose()
        self.newsFeedStateDisposable?.dispose()
        self.archiveFeedStateDisposable?.dispose()
        self.hiddenMediaDisposable?.dispose()
        self.dateTimer?.invalidate()
        self.linkDisposable.dispose()
        self.urlDisposable.dispose()
        self.peerDisposable.dispose()
        self.reactionsDisposable.dispose()
    }

    override public func displayNodeDidLoad() {
        self.displayNode.backgroundColor = profileScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = NewsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, showsArchive: self.showsArchive, stories: self.stories.stories ?? [], cameraPressed: { [weak self] fromRow in
            guard let self else {
                return
            }
            if self.isMenuOpen {
                self.setMenuOpen(false)
            }
            self.openCamera(fromRow: fromRow)
        }, storyPressed: { [weak self] story in
            self?.openStories(peerId: story.peer.id)
        }, titlePressed: { [weak self] in
            guard let self else {
                return
            }
            self.setMenuOpen(!self.isMenuOpen)
        }, menuSelected: { [weak self] showsArchive in
            self?.setShowsArchive(showsArchive)
        }, menuDismissRequested: { [weak self] in
            self?.setMenuOpen(false)
        })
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
        listView.freshNewsPressed = { [weak self] in
            self?.freshNewsPressed()
        }
        listView.visiblePostsChanged = { [weak self] ids in
            self?.visiblePostsChanged(ids)
        }
        listView.switchFeed(state: self.feed.currentState, expandedPostIds: [], isArchive: self.showsArchive)
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

        super.displayNodeDidLoad()
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    override public func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        self.isAppeared = true
        // The feed is read once News is really shown, not when the tab bar makes the screen.
        self.feed.start()
        self.feed.setVisiblePosts(self.contentView?.listView.visiblePostIds() ?? [])
        self.contentView?.listView.updateDates()
        if self.dateTimer == nil {
            let dateTimer = SwiftSignalKit.Timer(timeout: NewsScreen2k17.dateUpdateInterval, repeat: true, completion: { [weak self] in
                self?.contentView?.listView.updateDates()
            }, queue: Queue.mainQueue())
            self.dateTimer = dateTimer
            dateTimer.start()
        }
    }

    override public func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // Another tab is selected, or a screen is pushed over this one: the title's menu closes.
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        // Another tab is selected, or a screen is pushed over this one: no post is kept current meanwhile.
        self.isAppeared = false
        self.feed.setVisiblePosts([])
        self.dateTimer?.invalidate()
        self.dateTimer = nil
        // A mention still being read is given up: its screen would come over another tab.
        self.cancelOpenings()
        // The reactions popup does not wait for the tab to come back.
        self.reactionsDisposable.set(nil)
        self.contentView?.dismissReactionPicker(animated: false)
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the tab bar the theme's status bar (TelegramRootController),
        // dark by day, whatever the tab: this tab's bar is blue by day too, so while it is the current tab the white one
        // goes back on the tab bar (MoreScreen2k17 does the same).
        self.setStatusBarStyle(.White, animated: false)
        let title = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).title
        if self.tabBarItem.title != title {
            self.tabBarItem.title = title
        }
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = profileScreen2k17Colors(theme: self.presentationData.theme).background
        }
        // The reactions popup is in the old colours: it goes.
        self.contentView?.dismissReactionPicker(animated: false)
        self.contentView?.update(presentationData: self.presentationData)
    }

    /// The story camera, as Telegram's chat list opens it (ChatListController.openStoryCamera): a frozen account gets
    /// Telegram's explanation instead; at the story limit, without Premium where Telegram wants it, or during a call, a
    /// sheet says why it does not open. `fromRow`: the row's circle rather than the bar's button, which the camera grows
    /// out of.
    private func openCamera(fromRow: Bool) {
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        let strings = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let limit = Int(self.context.userLimits.maxExpiringStoriesCount)
        if self.newsStories.accountStoryCount >= limit {
            self.presentNotice(strings.storyLimit(limit), strings: strings)
            return
        }
        let _ = (self.context.engine.data.get(TelegramEngine.EngineData.Item.Configuration.App())
        |> deliverOnMainQueue).start(next: { [weak self] appConfiguration in
            guard let self else {
                return
            }
            switch StoriesConfiguration.with(appConfiguration: appConfiguration).posting {
            case .disabled:
                return
            case .premium:
                if !self.context.isPremium {
                    self.presentNotice(strings.premiumOnly, strings: strings)
                    return
                }
            case .enabled:
                break
            }
            if let callManager = self.context.sharedContext.callManager, callManager.hasActiveCall || callManager.hasActiveGroupCall {
                self.presentNotice(strings.duringCall, strings: strings)
                return
            }
            guard let rootController = self.navigationController as? TelegramRootControllerInterface else {
                return
            }
            var transitionIn: StoryCameraTransitionIn?
            if let sourceView = self.contentView?.cameraSourceView(fromRow: fromRow) {
                transitionIn = StoryCameraTransitionIn(sourceView: sourceView, sourceRect: sourceView.bounds, sourceCornerRadius: sourceView.bounds.height * 0.5, useFillAnimation: false)
            }
            let coordinator = rootController.openStoryCamera(mode: .photo, customTarget: nil, resumeLiveStream: false, transitionIn: transitionIn, transitionedIn: {}, transitionOut: { _, _ in
                return nil
            })
            coordinator?.animateIn()
        })
    }

    /// Why the camera does not open, on a sheet with OK.
    private func presentNotice(_ text: String, strings: NewsScreen2k17Strings) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: text, parseMarkdown: false)
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.ok, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// The 2к17 story viewer (StoryViewer2k17Screen) at `peerId`'s stories; it goes on to the next peers of the row
    /// shown, in its order, and to no other (NewsStoriesViewerContent2k17). It grows out of the column's avatar and goes
    /// back into it (the row scrolled so that it is on screen), while the stories block is on screen; otherwise it fades
    /// in and out. The author's avatar and name in it open the author's page, as a post's peer does (openPeer).
    private func openStories(peerId: EnginePeer.Id) {
        NewsScreen2k17.openRowStories(
            context: self.context,
            stories: self.stories.stories ?? [],
            peerId: peerId,
            parentController: self,
            transitionIn: { [weak self] in
                guard let self, let avatarView = self.contentView?.storyAvatarView(peerId: peerId, scrollIntoView: false) else {
                    return nil
                }
                return StoryViewer2k17Transition(view: avatarView, cornerRadius: avatarView.bounds.height * 0.5)
            },
            transitionOut: { [weak self] peerId in
                guard let self, let avatarView = self.contentView?.storyAvatarView(peerId: peerId, scrollIntoView: true) else {
                    return nil
                }
                return StoryViewer2k17Transition(view: avatarView, cornerRadius: avatarView.bounds.height * 0.5)
            },
            openAuthor: { [weak self] peer in
                self?.openPeer(peer)
            },
            setProgress: { signal in
                // The viewer is pushed once its first story has loaded: the signal does that, so it is started here.
                self.storyOpenDisposable.set(signal.start())
            }
        )
    }

    // MARK: - The title's menu and the two feeds

    /// The feed shown: the archive's or the news'.
    private var feed: NewsFeed2k17 {
        if self.showsArchive, let archiveFeed = self.archiveFeed {
            return archiveFeed
        }
        return self.newsFeed
    }

    /// The stories row shown: the archive's or the news'.
    private var stories: NewsStories2k17 {
        if self.showsArchive, let archiveStories = self.archiveStories {
            return archiveStories
        }
        return self.newsStories
    }

    /// The row's columns follow `stories` while it is the row shown.
    private func setUp(stories: NewsStories2k17) {
        stories.updated = { [weak self, weak stories] in
            guard let self, let stories, stories === self.stories else {
                return
            }
            self.contentView?.update(stories: stories.stories ?? [])
        }
    }

    /// The list follows `feed`'s state while it is the feed shown.
    private func subscribeState(of feed: NewsFeed2k17) -> Disposable {
        return (feed.state
        |> deliverOnMainQueue).start(next: { [weak self, weak feed] state in
            guard let self, let feed, feed === self.feed else {
                return
            }
            self.contentView?.listView.update(state: state)
        })
    }

    /// The archive's stories and feed, once: nothing of the archive is read before it is first shown.
    private func makeArchive() {
        if self.archiveFeed != nil {
            return
        }
        let archiveStories = NewsStories2k17(context: self.context, archived: true)
        self.archiveStories = archiveStories
        self.setUp(stories: archiveStories)
        let archiveFeed = NewsFeed2k17(context: self.context, archived: true)
        self.archiveFeed = archiveFeed
        self.archiveFeedStateDisposable = self.subscribeState(of: archiveFeed)
    }

    /// The title's menu opens or closes.
    private func setMenuOpen(_ isOpen: Bool) {
        if isOpen {
            // The reactions popup does not stay under the menu.
            self.reactionsDisposable.set(nil)
            self.contentView?.dismissReactionPicker(animated: false)
        }
        self.isMenuOpen = isOpen
        self.contentView?.setMenu(isOpen: isOpen, showsArchive: self.showsArchive)
    }

    /// A row of the title's menu: the menu closes, and the archive or the news is shown, its stories row and its feed
    /// from the top; the feed left keeps nothing current meanwhile, and its posts whose whole text was shown are kept
    /// for its return.
    private func setShowsArchive(_ showsArchive: Bool) {
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        if showsArchive == self.showsArchive {
            return
        }
        let previousFeed = self.feed
        NewsSettings2k17.showsArchive = showsArchive
        self.showsArchive = showsArchive
        if showsArchive {
            self.makeArchive()
        }
        let feed = self.feed
        previousFeed.setVisiblePosts([])
        if self.isAppeared {
            feed.start()
        }
        self.storyOpenDisposable.set(nil)
        guard let contentView = self.contentView else {
            return
        }
        // The list first, so that the layout after the title's change measures the feed shown.
        let expandedPostIds = contentView.listView.expandedPostIds
        contentView.listView.switchFeed(state: feed.currentState, expandedPostIds: self.otherFeedExpandedPostIds, isArchive: showsArchive)
        self.otherFeedExpandedPostIds = expandedPostIds
        contentView.update(showsArchive: showsArchive, stories: self.stories.stories ?? [])
        if self.isAppeared {
            feed.setVisiblePosts(contentView.listView.visiblePostIds())
        }
    }

    // MARK: - The feed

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

    /// Pull to refresh: the feed again from the top. A refresh that has nothing to do (or ends before the feed reports
    /// it) lets the refresh control go after a moment rather than spin on.
    private func refreshPulled() {
        let feed = self.feed
        guard feed.isStarted else {
            self.contentView?.listView.endRefreshing()
            return
        }
        feed.refresh()
        Queue.mainQueue().after(0.5, { [weak self, weak feed] in
            guard let self, let feed, feed === self.feed, !feed.currentState.isRefreshing else {
                return
            }
            self.contentView?.listView.endRefreshing()
        })
    }

    /// «Свежие новости»: the feed again from the top, the list scrolled up to it.
    private func freshNewsPressed() {
        self.contentView?.listView.scrollToTop()
        self.feed.refresh()
    }

    /// The posts on screen (and a margin) are kept current by the feed while the tab is on screen.
    private func visiblePostsChanged(_ ids: [EngineMessage.Id]) {
        if self.isAppeared && self.feed.isStarted {
            self.feed.setVisiblePosts(ids)
        }
    }

    private func postActionPressed(_ action: NewsPostAction2k17, post: NewsFeedPost2k17) {
        switch action {
        case .channel:
            self.openChannel(post.channel)
        case .forwardSource:
            self.openForwardSource(post)
        case .more:
            self.openPostMenu(post)
        case let .media(messageId):
            if let message = post.messages.first(where: { $0.id == messageId }) {
                let _ = self.openMedia(message: message)
            }
        case let .link(link):
            self.openLink(link, post: post)
        case .showMore:
            self.contentView?.listView.expandPost(id: post.id)
        case .webpage:
            self.openWebpage(post)
        case .openInChannel:
            self.openInChannel(post)
        case .like:
            self.openReactionPicker(post)
        case .comments:
            self.openComments(post)
        case .share:
            self.sharePost(post)
        }
    }

    // MARK: Opening

    /// The channel's 2к17 page (its avatar and name on the card, the reference's «перейти в сообщество»), which the app
    /// opens for Telegram's profile of a broadcast channel (ChannelScreen2k17), on the tab's stack.
    private func openChannel(_ channel: EnginePeer) {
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
    /// app opens for such an open (its hook), else Telegram's chat at it, showing the stored post at once while its
    /// surroundings load (`cachedAnchor`), as Telegram's News opens a post.
    private func openInChannel(_ post: NewsFeedPost2k17) {
        self.openMessage(peer: post.channel, messageId: post.messages.first?.id ?? post.id)
    }

    /// `peer`'s chat at `messageId`, highlighted: the 2к17 dialog where the app shows it there, else Telegram's chat
    /// (`cachedAnchor` is its way to show the stored message first; the app's hook does not mind it).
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

    /// A peer a post names (a mention, a forward's author): a person's or a broadcast channel's page (the 2к17 pages,
    /// which the app opens for Telegram's profile of them; newsPost2k17OpensPage), a group's chat.
    private func openPeer(_ peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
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

    /// A peer a resolved link opens, the way the link asks (its chat, at a message, its profile, a bot's start), as
    /// Telegram's chat opens one.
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

    /// A link in a post's text.
    private func openLink(_ link: NewsPostLink2k17, post: NewsFeedPost2k17) {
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
            self.push(self.context.sharedContext.makeHashtagSearchController(context: self.context, peer: post.channel, query: hashtag, stories: false, forceDark: false))
        case .botCommand:
            // A command means nothing outside a chat with the bot: a channel post's does nothing, as in the channel.
            break
        }
    }

    /// A link's target through Telegram's resolver: an alert first for a link whose text shows something else
    /// (`concealed`), its spinner while it resolves, then whatever the link is (a site, a chat, a post, a sticker set).
    private func openUrl(_ url: String, concealed: Bool) {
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
        }, dismissInput: {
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

    /// A photo or video of a post: Telegram's media viewer at it, flying out of the card's picture and back into it (the
    /// picture hidden meanwhile), paging through the channel's media as a chat's viewer does. False if Telegram has no
    /// viewer for it.
    private func openMedia(message: EngineMessage) -> Bool {
        guard let navigationController = self.navigationController as? NavigationController else {
            return false
        }
        return self.context.sharedContext.openChatMessage(OpenChatMessageParams(context: self.context, chatLocation: .peer(id: message.id.peerId), chatFilterTag: nil, chatLocationContextHolder: nil, message: message._asMessage(), standalone: false, reverseMessageGalleryOrder: false, navigationController: navigationController, dismissInput: {
        }, present: { [weak self] controller, arguments, _ in
            self?.present(controller, in: .window(.root), with: arguments)
        }, transitionNode: { [weak self] messageId, _, _ in
            guard let transition = self?.contentView?.listView.mediaTransition(messageId: messageId) else {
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
                self.push(controller)
                return
            }
            if content.file == nil, content.image == nil || content.isMediaLargeByDefault != false, let embedUrl = content.embedUrl, !embedUrl.isEmpty, self.openMedia(message: message) {
                return
            }
            self.openUrl(content.url, concealed: false)
            return
        }
    }

    /// The post's comments: the reference's «Запись» screen (PostScreen2k17), pushed at once with the post on top while
    /// its comment thread is read, scrolled to the newest comments with the field focused, as the reference opened it
    /// from the comments button.
    private func openComments(_ post: NewsFeedPost2k17) {
        self.push(PostScreen2k17(context: self.context, post: post, focusComments: true))
    }

    /// Gives up the mention still being read: nothing opens.
    private func cancelOpenings() {
        self.peerDisposable.set(nil)
    }

    /// Telegram's spinner over the screen, shown only once a wait has lasted NewsScreen2k17.progressDelay; disposing of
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
        |> delay(NewsScreen2k17.progressDelay, queue: Queue.mainQueue())).start()
    }

    // MARK: The footer and the menu

    /// The heart: the reactions popup over it, with the post's reactions and the others its channel allows (Telegram's
    /// built-in ones read first, from the device). A frozen account gets Telegram's explanation instead. The reaction
    /// chosen becomes the account's (in place of its own), its own chosen is taken back; the card follows, its messages
    /// being watched.
    private func openReactionPicker(_ post: NewsFeedPost2k17) {
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        if self.contentView?.isReactionPickerShown ?? true {
            return
        }
        let postId = post.id
        let feed = self.feed
        self.reactionsDisposable.set((self.context.engine.stickers.availableReactions()
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self, weak feed] availableReactions in
            guard let self, let feed, feed === self.feed, self.isAppeared, !self.isMenuOpen, let contentView = self.contentView, !contentView.isReactionPickerShown else {
                return
            }
            // The post as the feed has it now (its reactions may have changed while the reactions were read).
            guard let post = feed.currentState.posts.first(where: { $0.id == postId }) else {
                return
            }
            let items = newsReactionPicker2k17Items(post: post, availableReactions: availableReactions)
            if items.isEmpty {
                return
            }
            let picker = NewsReactionPicker2k17View(context: self.context, items: items, presentationData: self.presentationData)
            picker.selected = { [weak feed] reaction in
                guard let feed, let post = feed.currentState.posts.first(where: { $0.id == postId }) else {
                    return
                }
                feed.setReaction(post: post, reaction: reaction)
            }
            contentView.presentReactionPicker(picker, postId: postId)
        }))
    }

    /// Telegram's share sheet with the post's messages (an album's all), as the media viewer forwards them.
    private func sharePost(_ post: NewsFeedPost2k17) {
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .messages(post.messages.map { $0._asMessage() }),
            externalShare: true
        ))
        self.present(shareController, in: .window(.root))
    }

    /// A post's "•••", as the reference's sheet without what Telegram has no use for («Пожаловаться», «Это не
    /// интересно», «Скрыть новости источника»): «Скопировать ссылку», «Перейти в канал», «Отмена».
    private func openPostMenu(_ post: NewsFeedPost2k17) {
        let strings = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.copyLink, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.copyLink(post)
                }),
                ActionSheetButtonItem(title: strings.goToChannel, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.openInChannel(post)
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// The post's link, copied, with a toast: t.me/<username>/<id> for a public channel at once, otherwise the link
    /// Telegram makes for it (a private channel's t.me/c/… one, for its members).
    private func copyLink(_ post: NewsFeedPost2k17) {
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
        let strings = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        self.presentToast(.linkCopied(title: nil, text: strings.linkCopied))
    }

    private func presentToast(_ content: UndoOverlayContent) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }
}

/// The News screen's colours for `theme`: night for a dark theme, day otherwise.
func newsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.News.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.News.night : Tokens2k17.News.day
}

/// The screen under the root's tab bar: the bar, and under it the feed's list, whose first row is the stories block;
/// the title's menu, while it is open, between them.
private final class NewsScreen2k17ContentView: UIView {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var colors: Tokens2k17.News.Colors
    private var strings: NewsScreen2k17Strings
    private var stories: [NewsStory2k17]
    /// The archive is shown: the title says «Архив».
    private var showsArchive: Bool

    private let barView: UIView
    /// «Новости ⌄» or «Архив ⌄»: it opens and closes the menu.
    private let titleButton: MessagesTitleButton2k17
    /// The title's menu while it is open (or closing).
    private var menuView: NewsMenu2k17View?
    private let menuSelected: (Bool) -> Void
    private let menuDismissRequested: () -> Void
    private let cameraButton: MoreScreen2k17BarButton
    private let storiesView: NewsStoriesView2k17
    private let storiesBlockView: MoreScreen2k17BlockView
    /// The feed, the stories block its first row; the controller wires its callbacks.
    let listView: NewsFeedList2k17View
    /// The reactions popup a post's heart opened, over the feed (not over the bar); nil when none is shown.
    private var reactionPicker: NewsReactionPicker2k17View?

    private var currentLayout: ContainerViewLayout?

    init(context: AccountContext, presentationData: PresentationData, showsArchive: Bool, stories: [NewsStory2k17], cameraPressed: @escaping (Bool) -> Void, storyPressed: @escaping (NewsStory2k17) -> Void, titlePressed: @escaping () -> Void, menuSelected: @escaping (Bool) -> Void, menuDismissRequested: @escaping () -> Void) {
        self.context = context
        self.presentationData = presentationData
        self.colors = newsScreen2k17Colors(theme: presentationData.theme)
        self.strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.stories = stories
        self.showsArchive = showsArchive
        self.menuSelected = menuSelected
        self.menuDismissRequested = menuDismissRequested

        self.barView = UIView()

        self.titleButton = MessagesTitleButton2k17(frame: CGRect())
        self.titleButton.pressed = titlePressed

        self.cameraButton = MoreScreen2k17BarButton()
        self.cameraButton.pressed = {
            cameraPressed(false)
        }

        self.storiesView = NewsStoriesView2k17()
        self.storiesView.cameraPressed = {
            cameraPressed(true)
        }
        self.storiesView.storyPressed = storyPressed
        self.storiesBlockView = MoreScreen2k17BlockView(rowViews: [self.storiesView])

        self.listView = NewsFeedList2k17View(context: context, presentationData: presentationData, storiesBlockView: self.storiesBlockView, storiesBlockHeight: Tokens2k17.News.storiesBlockHeight)

        super.init(frame: CGRect())

        // The list scrolls under the bar, which also hides the «Свежие новости» pill when it goes up.
        self.addSubview(self.listView)
        self.addSubview(self.barView)
        self.barView.addSubview(self.titleButton)
        self.barView.addSubview(self.cameraButton)

        self.updateContent()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.colors = newsScreen2k17Colors(theme: presentationData.theme)
        self.strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.updateContent()
        self.listView.update(presentationData: presentationData)
        if let menuView = self.menuView {
            self.updateMenu(menuView)
        }
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(stories: [NewsStory2k17]) {
        self.stories = stories
        self.storiesView.update(context: self.context, theme: self.presentationData.theme, colors: self.colors, strings: self.strings, stories: stories)
    }

    /// The other feed is shown (the menu's choice): the title names it, the stories row is its own, from its start.
    func update(showsArchive: Bool, stories: [NewsStory2k17]) {
        self.showsArchive = showsArchive
        self.updateContent()
        self.update(stories: stories)
        self.storiesView.scrollToStart()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    /// The title's menu opens under the bar, the feed shown checked, or closes.
    func setMenu(isOpen: Bool, showsArchive: Bool) {
        self.titleButton.isOpen = isOpen
        if isOpen {
            let menuView: NewsMenu2k17View
            let isNew: Bool
            if let current = self.menuView {
                menuView = current
                isNew = false
            } else {
                menuView = NewsMenu2k17View(frame: CGRect())
                menuView.selected = self.menuSelected
                menuView.dismissRequested = self.menuDismissRequested
                // Under the bar, which it slides out from under, and over the feed. It takes no touches above the bar's
                // bottom edge, where the bar's title closes it and the camera opens.
                self.insertSubview(menuView, belowSubview: self.barView)
                self.menuView = menuView
                isNew = true
            }
            self.updateMenu(menuView)
            if let currentLayout = self.currentLayout {
                self.layoutMenu(menuView, layout: currentLayout)
            }
            if isNew {
                menuView.animateIn()
            }
        } else if let menuView = self.menuView {
            self.menuView = nil
            menuView.animateOut(completion: { [weak menuView] in
                menuView?.removeFromSuperview()
            })
        }
    }

    private func updateMenu(_ menuView: NewsMenu2k17View) {
        menuView.update(strings: self.strings, colors: newsMenu2k17Colors(theme: self.presentationData.theme), isDark: self.presentationData.theme.overallDarkAppearance, showsArchive: self.showsArchive)
    }

    private func layoutMenu(_ menuView: NewsMenu2k17View, layout: ContainerViewLayout) {
        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        menuView.frame = CGRect(origin: CGPoint(), size: layout.size)
        menuView.updateLayout(size: layout.size, top: barHeight, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
    }

    func scrollToTop() {
        self.listView.scrollToTop()
    }

    var isReactionPickerShown: Bool {
        return self.reactionPicker != nil
    }

    /// Shows `picker` over the feed, coming out of the heart of the post `postId`; nothing if that post's heart is not
    /// on screen.
    func presentReactionPicker(_ picker: NewsReactionPicker2k17View, postId: EngineMessage.Id) {
        self.dismissReactionPicker(animated: false)
        guard let layout = self.currentLayout else {
            return
        }
        // Over everything but the bar: the feed's area (the tab bar is the root's, over this view).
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

    /// Where the story camera grows out of: the row's circle (while the stories block is on screen), or the bar's button.
    func cameraSourceView(fromRow: Bool) -> UIView? {
        if fromRow {
            return self.listView.isStoriesRowVisible ? self.storiesView.cameraView : nil
        }
        return self.cameraButton
    }

    /// The avatar of `peerId`'s column, while the stories block is on screen: the feed is not scrolled to it.
    func storyAvatarView(peerId: EnginePeer.Id, scrollIntoView: Bool) -> UIView? {
        if !self.listView.isStoriesRowVisible {
            return nil
        }
        return self.storiesView.avatarView(peerId: peerId, scrollIntoView: scrollIntoView)
    }

    /// Colours, texts and images for the current presentation data.
    private func updateContent() {
        let colors = self.colors
        self.barView.backgroundColor = colors.more.barBackground
        self.titleButton.update(title: self.showsArchive ? self.strings.archive : self.strings.title, color: colors.more.barForeground, hint: self.strings.titleHint)
        self.cameraButton.update(image: NewsIcon2k17.camera(size: Tokens2k17.News.barCameraSize, color: colors.cameraGlyph), accessibilityLabel: self.strings.camera)
        self.storiesBlockView.update(colors: colors.more)
        self.storiesView.update(context: self.context, theme: self.presentationData.theme, colors: colors, strings: self.strings, stories: self.stories)
    }

    func update(layout: ContainerViewLayout) {
        if let currentLayout = self.currentLayout, currentLayout.size != layout.size || currentLayout.safeInsets != layout.safeInsets {
            // The heart it came out of moves (a rotation): the reactions popup goes.
            self.dismissReactionPicker(animated: false)
        }
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        // The bar, the status bar's area above it in the bar's colour.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        // The camera, where More has its gear, on the left.
        let tapSize = Tokens2k17.More.gearTapSize
        let cameraCenterX = leftInset + Tokens2k17.News.cameraCenterLeftInset
        let cameraCenterY = statusBarHeight + Tokens2k17.More.gearCenterY
        let cameraFrame = CGRect(x: moreScreen2k17Round(cameraCenterX - tapSize / 2.0), y: moreScreen2k17Round(cameraCenterY - tapSize / 2.0), width: tapSize, height: tapSize)
        self.cameraButton.frame = cameraFrame

        // The title with its chevron; it keeps as far from the right safe edge as the camera is from the left one. As
        // the reference's, the title alone is centred on the screen, the chevron after it. Its button is the bar's
        // height under the status bar.
        let titleMinX = cameraFrame.maxX
        let titleMaxX = size.width - rightInset - (cameraFrame.maxX - leftInset)
        let chevronWidth = Tokens2k17.Messages.Menu.titleChevronSpacing + Tokens2k17.Messages.Menu.titleChevronSize.width
        let titleButtonWidth = min(self.titleButton.contentWidth, max(0.0, titleMaxX - titleMinX))
        let titleWidth = max(0.0, titleButtonWidth - chevronWidth)
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX - chevronWidth)
        self.titleButton.frame = CGRect(x: titleX, y: statusBarHeight, width: titleButtonWidth, height: Tokens2k17.More.barHeight)

        // The stories block, laid out for the width here; the list puts it in its first row, the full width.
        let blockHeight = Tokens2k17.News.storiesBlockHeight
        self.storiesBlockView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: blockHeight)
        self.storiesBlockView.updateLayout()
        self.storiesView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: blockHeight)
        self.storiesView.updateLayout(size: CGSize(width: size.width, height: blockHeight), leftInset: leftInset, rightInset: rightInset)

        // The feed, below the bar, scrolling under the tab bar.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let listSize = CGSize(width: size.width, height: max(0.0, size.height - barHeight))
        self.listView.frame = CGRect(origin: CGPoint(x: 0.0, y: barHeight), size: listSize)
        self.listView.update(size: listSize, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)

        if let menuView = self.menuView {
            self.layoutMenu(menuView, layout: layout)
        }
    }
}
