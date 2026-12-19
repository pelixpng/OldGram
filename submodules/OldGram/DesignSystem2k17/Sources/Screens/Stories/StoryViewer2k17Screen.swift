import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import StoryContainerScreen
import UndoUI

// OldGram: the 2к17 story viewer, drawn like the reference app's of 2018 (Tokens2k17.Stories): black, the story's card
// with rounded corners under the status bar (StoryViewer2k17CardView), its progress segments, the author and the date,
// the ✕, and at the bottom the reply field, the megaphone (share) and «•••».
//
// What it shows comes from Telegram's story contents (StoryContentContext: a peer's active stories, a row of peers, a
// profile's list of stories), which read, page and order the stories, preload the next ones and mark them seen; the
// viewer only draws their state and asks them to move on. A photo stays 5 s, a video as long as it plays; at the end of
// a story the next one, after the author's last the next author's, after the last author the viewer closes. A tap on
// the left third goes back, anywhere else forward; a press pauses while it is held; a swipe down closes, a swipe to the
// side goes to the next or the previous author; the keyboard, a sheet or a screen over the viewer pause it. It is
// pushed over the 2к17 screens as Telegram's viewer is (a flat modal of their navigation controller), growing out of the
// thumbnail it was opened from and going back into the one of the story it closes on (StoryViewer2k17Transition), or
// fading in and out without one. Stories it cannot show (a live stream, a kind it does not know) say so and offer
// Telegram's viewer on the same content.
//
// No wait is endless or silent: the viewer is pushed once the first story is known and its media in, or after
// Tokens2k17.Stories.openWait whatever is in; a story not in yet shows the spinner (after Tokens2k17.Stories.spinnerDelay)
// over its blurred thumbnail; a story (or the viewer's first state) not in after Tokens2k17.Stories.loadTimeout says so
// on the card, a story's with «Открыть в Telegram» (StoryViewer2k17MediaView keeps loading it, and it runs if it comes).

/// Where the viewer grows out of and goes back into: a view on the screen under it, and that view's corner radius.
struct StoryViewer2k17Transition {
    let view: UIView
    let cornerRadius: CGFloat
}

final class StoryViewer2k17Screen: ViewController {
    private let context: AccountContext
    private let content: StoryContentContext
    private let transitionIn: StoryViewer2k17Transition?
    private let transitionOut: (EnginePeer.Id, Int32) -> StoryViewer2k17Transition?
    /// The avatar and the name open the author's page through this once the viewer has closed; nil: they do not (the
    /// viewer was opened from that page).
    var openAuthor: ((EnginePeer) -> Void)?

    private var presentationData: PresentationData
    private var strings: StoryViewer2k17Strings
    private var dateStrings: PostScreen2k17Strings
    private var colors: Tokens2k17.Stories.Colors

    private var stateDisposable: Disposable?
    private var presentationDataDisposable: Disposable?
    private let linkDisposable = MetaDisposable()
    private let focusedItemPromise = Promise<EngineStoryId?>(nil)
    /// The story on screen, nil once the viewer has closed.
    var focusedItem: Signal<EngineStoryId?, NoError> {
        return self.focusedItemPromise.get()
    }

    private var stateValue: StoryContentContextState?
    /// The story the progress runs for, and the one asked for and not shown yet (and when it was asked for: asked again
    /// after a second, if the content did not move).
    private var shownItemId: EngineStoryId?
    private var pendingItemId: EngineStoryId?
    private var pendingItemTimestamp: Double = 0.0
    /// The first state is waited for this long once the viewer is on screen (Tokens2k17.Stories.loadTimeout).
    private var stateTimer: SwiftSignalKit.Timer?
    private var progress: Double = 0.0
    private var seenIds = Set<EngineStoryId>()
    private var currentKind: StoryViewer2k17MediaKind = .unsupported
    /// The story on screen is a video (shown as such, or as not loaded in time: it keeps trying to play under the card's
    /// message, which goes as it plays).
    private var currentIsVideo = false

    private var didAppear = false
    private var isDismissing = false
    private var isPressed = false
    private var isKeyboardUp = false
    private var isPanning = false
    private var isSwitchingPeer = false
    private var isInBackground = false
    /// Another screen is over the viewer (Telegram's report screen), as Telegram's viewer tells it: it is not the top
    /// of its navigation controller.
    private var isCovered: Bool {
        if let navigationController = self.navigationController as? NavigationController, let topViewController = navigationController.topViewController {
            return topViewController !== self
        }
        return false
    }
    /// Sheets presented over the viewer and not dismissed yet.
    private var overlayCount = 0

    private var displayLink: CADisplayLink?
    private var lastTickTimestamp: CFTimeInterval?
    private var observers: [NSObjectProtocol] = []

    private var contentView: StoryViewer2k17ContentView?
    private let preloader: StoryViewer2k17Preloader

    init(context: AccountContext, content: StoryContentContext, transitionIn: StoryViewer2k17Transition?, transitionOut: @escaping (EnginePeer.Id, Int32) -> StoryViewer2k17Transition?) {
        self.context = context
        self.content = content
        self.transitionIn = transitionIn
        self.transitionOut = transitionOut
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = StoryViewer2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateStrings = PostScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = storyViewer2k17Colors(theme: presentationData.theme)
        self.preloader = StoryViewer2k17Preloader(context: context)

        super.init(navigationBarPresentationData: nil)

        self.statusBar.statusBarStyle = .White
        self.navigationPresentation = .standaloneFlatModal
        self.blocksBackgroundWhenInOverlay = true
        self.supportedOrientations = ViewControllerSupportedOrientations(regularSize: .all, compactSize: [.portrait])

        // As Telegram's viewer: other preloading waits while stories are on screen.
        context.sharedContext.hasPreloadBlockingContent.set(.single(true))

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                self.strings = StoryViewer2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                self.dateStrings = PostScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                self.colors = storyViewer2k17Colors(theme: presentationData.theme)
                self.contentView?.update(presentationData: presentationData, strings: self.strings, colors: self.colors)
                self.updateCard()
            }
        })

        self.stateDisposable = (content.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.apply(state: state)
        })

        self.observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
            guard let self else {
                return
            }
            self.isInBackground = true
            self.updatePlayback()
        }))
        self.observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main, using: { [weak self] _ in
            guard let self else {
                return
            }
            self.isInBackground = false
            self.updatePlayback()
        }))
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.stateDisposable?.dispose()
        self.presentationDataDisposable?.dispose()
        self.linkDisposable.dispose()
        self.stateTimer?.invalidate()
        self.displayLink?.invalidate()
        for observer in self.observers {
            NotificationCenter.default.removeObserver(observer)
        }
        self.focusedItemPromise.set(.single(nil))
        self.context.sharedContext.hasPreloadBlockingContent.set(.single(false))
    }

    override func displayNodeDidLoad() {
        super.displayNodeDidLoad()

        self.displayNode.backgroundColor = .clear

        let contentView = StoryViewer2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, colors: self.colors)
        self.contentView = contentView
        self.displayNode.view.addSubview(contentView)
        contentView.prepareForAnimationIn()

        let cardView = contentView.cardView
        cardView.closePressed = { [weak self] in
            self?.dismissViewer()
        }
        cardView.sharePressed = { [weak self] in
            self?.share()
        }
        cardView.morePressed = { [weak self] in
            self?.openMenu()
        }
        cardView.authorPressed = { [weak self] in
            self?.authorPressed()
        }
        cardView.openInTelegramPressed = { [weak self] in
            self?.openInTelegram()
        }
        cardView.dimPressed = { [weak self] in
            self?.view.endEditing(true)
        }
        cardView.fieldView.send = { [weak self] text in
            self?.sendReply(text)
        }
        cardView.mediaView.readyUpdated = { [weak self] in
            guard let self else {
                return
            }
            // The card's message (a story that did not load, a video no player opens) follows the media's state.
            self.updateCard()
            self.updatePreload()
            self.updatePlayback()
        }
        cardView.mediaView.playbackEnded = { [weak self] in
            self?.goForward()
        }

        contentView.tapped = { [weak self] isBack in
            guard let self else {
                return
            }
            if isBack {
                self.goBack()
            } else {
                self.goForward()
            }
        }
        contentView.pressChanged = { [weak self] isPressed in
            guard let self else {
                return
            }
            self.isPressed = isPressed
            self.updatePlayback()
        }
        contentView.panChanged = { [weak self] isPanning in
            guard let self else {
                return
            }
            self.isPanning = isPanning
            self.updatePlayback()
        }
        contentView.dismissRequested = { [weak self] in
            self?.dismissViewer()
        }
        contentView.canSwipeToPeer = { [weak self] direction in
            guard let self, let state = self.stateValue else {
                return false
            }
            switch direction {
            case .next:
                return state.nextSlice != nil
            case .previous:
                return state.previousSlice != nil
            }
        }
        contentView.peerSwipe = { [weak self] direction in
            self?.switchPeer(direction, isSwipe: true)
        }
        contentView.isEditingReply = { [weak self] in
            return self?.isKeyboardUp ?? false
        }

        let displayLink = CADisplayLink(target: StoryViewer2k17DisplayLinkTarget { [weak self] link in
            self?.tick(link)
        }, selector: #selector(StoryViewer2k17DisplayLinkTarget.tick(_:)))
        displayLink.isPaused = true
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink

        self.updateCard()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        // A phone with a notch or an island shows the status bar over the black above the card; one without hides it,
        // and the card takes the whole screen as the reference's did.
        let hasNotch = layout.safeInsets.top > 20.0 || (layout.statusBarHeight ?? 0.0) > 20.0
        if !self.isDismissing {
            self.statusBar.updateStatusBarStyle(hasNotch ? .White : .Hide, animated: false)
        }
        let topInset = hasNotch ? max(layout.safeInsets.top, layout.statusBarHeight ?? 0.0) : 0.0
        let bottomInset = hasNotch ? layout.intrinsicInsets.bottom : 0.0
        let keyboardHeight = layout.inputHeight ?? 0.0
        let isKeyboardUp = keyboardHeight > 0.0
        let isEditingReply = isKeyboardUp && (self.contentView?.cardView.fieldView.textField.isFirstResponder ?? false)
        self.isKeyboardUp = isKeyboardUp

        if let contentView = self.contentView {
            let hadCard = contentView.cardFrame.width > 0.0
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.cardView.setEditing(isEditingReply)
            contentView.update(size: layout.size, topInset: topInset, bottomInset: bottomInset, keyboardHeight: isEditingReply ? keyboardHeight : 0.0, transition: transition)
            if !hadCard {
                // The picture waits for the card's size.
                self.updateCard()
            }
        }
        self.updatePlayback()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        self.view.disablesInteractiveModalDismiss = true
        if !self.didAppear {
            self.didAppear = true
            self.contentView?.animateIn(from: self.transitionIn)
            if self.stateValue == nil {
                self.startStateTimer()
            }
        }
        self.updatePlayback()
    }

    /// Pushed before the content had its first state: after Tokens2k17.Stories.loadTimeout without one, the card says the
    /// stories did not load (the ✕ and a swipe close it).
    private func startStateTimer() {
        self.stateTimer?.invalidate()
        let timer = SwiftSignalKit.Timer(timeout: Tokens2k17.Stories.loadTimeout, repeat: false, completion: { [weak self] in
            guard let self else {
                return
            }
            self.stateTimer = nil
            if self.stateValue == nil {
                self.contentView?.cardView.setStoriesFailure(true)
                self.updatePlayback()
            }
        }, queue: Queue.mainQueue())
        self.stateTimer = timer
        timer.start()
    }

    override func inFocusUpdated(isInFocus: Bool) {
        super.inFocusUpdated(isInFocus: isInFocus)

        self.updatePlayback()
    }

    /// The ✕, Escape, a swipe down and the end of the last story close the viewer the same way: into the thumbnail of
    /// the story on screen, if its opener has one on screen, or fading out.
    override func dismiss(completion: (() -> Void)? = nil) {
        self.dismissViewer(completion: completion)
    }

    // MARK: - The state

    private func apply(state: StoryContentContextState) {
        if self.isDismissing {
            return
        }
        self.stateValue = state
        self.stateTimer?.invalidate()
        self.stateTimer = nil
        self.contentView?.cardView.setStoriesFailure(false)
        guard let slice = state.slice else {
            // Nothing left to show (the stories were deleted or expired meanwhile).
            if self.isNodeLoaded {
                self.dismissViewer()
            }
            return
        }
        let itemId = slice.item.id
        if itemId != self.shownItemId {
            self.shownItemId = itemId
            self.pendingItemId = nil
            self.progress = 0.0
            self.lastTickTimestamp = nil
            self.focusedItemPromise.set(.single(itemId))
        }
        self.updateCard()
        self.updatePreload()
        self.updatePlayback()
    }

    /// The author of the story on screen: the story's own peer when Telegram's list names one, else the slice's.
    private func author(_ slice: StoryContentContextState.FocusedSlice) -> EnginePeer {
        return slice.item.itemPeer ?? slice.peer
    }

    private func media(_ slice: StoryContentContextState.FocusedSlice) -> EngineMedia {
        return storyViewer2k17Media(item: slice.item.storyItem, preferHighQuality: slice.additionalPeerData.preferHighQualityStories)
    }

    /// The progress segments: the day's stories on a profile's list (Telegram splits it into days), else the author's.
    private func segments(_ slice: StoryContentContextState.FocusedSlice) -> (count: Int, index: Int) {
        if let dayCounters = slice.item.dayCounters {
            return (max(1, dayCounters.totalCount), dayCounters.position)
        }
        if let position = slice.item.position {
            return (max(1, slice.totalCount), position)
        }
        let index = slice.allItems.firstIndex(where: { $0.id == slice.item.id }) ?? 0
        return (max(1, max(slice.totalCount, slice.allItems.count)), index)
    }

    /// What can be done with the story on screen, as Telegram's viewer allows it.
    private struct Permissions {
        var canReply = false
        var canShare = false
        var canCopyLink = false
        var canReport = false
        var canDelete = false
    }

    private func permissions(_ slice: StoryContentContextState.FocusedSlice) -> Permissions {
        let accountPeerId = self.context.account.peerId
        let author = self.author(slice)
        let item = slice.item.storyItem
        let kind = StoryViewer2k17MediaKind(self.media(slice))
        let isOwn = author.id == accountPeerId
        var result = Permissions()

        // A reply goes to a person who is not the account (not a bot, not Telegram's service account), where messaging
        // needs neither Premium nor stars.
        if case let .user(user) = author, user.botInfo == nil, !isOwn, !author.isService, !slice.additionalPeerData.isPremiumRequiredForMessaging, slice.additionalPeerData.sendPaidMessageStars == nil, !item.isPending, kind == .photo || kind == .video {
            result.canReply = true
        }
        // Sharing: a public story whose forwarding is not restricted; a channel's only with a public link.
        var canShare = item.isPublic && !item.isForwardingDisabled && !item.isPending
        if case let .channel(channel) = author, channel.addressName == nil {
            canShare = false
        }
        result.canShare = canShare
        result.canCopyLink = !author.isService && item.isPublic && !item.isPending && (author.addressName != nil || !author.usernames.isEmpty)
        result.canReport = !author.isService && !isOwn && !item.isMy && !item.isPending
        if isOwn {
            result.canDelete = !item.isPending
        } else if case let .channel(channel) = author {
            result.canDelete = (item.isMy && channel.hasPermission(.postStories)) || channel.hasPermission(.deleteStories)
        }
        return result
    }

    private func updateCard() {
        guard let contentView = self.contentView, let slice = self.stateValue?.slice else {
            return
        }
        let author = self.author(slice)
        let item = slice.item.storyItem
        let media = self.media(slice)
        let mediaView = contentView.cardView.mediaView
        if contentView.cardFrame.width > 0.0 {
            mediaView.update(peer: author, item: item, media: media, size: contentView.cardFrame.size)
        }
        // A video no player here opens is offered to Telegram's viewer, as a story kind this one does not know; a story
        // that did not load in time says so and offers it too (it runs if it comes in after all).
        var kind = StoryViewer2k17MediaKind(media)
        self.currentIsVideo = kind == .video
        if kind == .video && mediaView.isReady && mediaView.videoFailed {
            kind = .unsupported
        } else if (kind == .photo || kind == .video) && mediaView.loadFailed {
            kind = .failed
        }
        self.currentKind = kind
        let segments = self.segments(slice)
        let permissions = self.permissions(slice)
        let model = StoryViewer2k17CardModel(
            author: author,
            name: author.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder),
            date: self.dateStrings.date(timestamp: item.timestamp, presentationData: self.presentationData, now: Date()),
            caption: item.text,
            segmentCount: segments.count,
            segmentIndex: segments.index,
            kind: kind,
            canReply: permissions.canReply,
            canShare: permissions.canShare,
            hasMenu: permissions.canCopyLink || permissions.canReport || permissions.canDelete,
            authorOpensPage: self.openAuthor != nil
        )
        contentView.cardView.update(model: model)
        contentView.relayoutCard()
        contentView.cardView.updateProgress(count: segments.count, index: segments.index, progress: CGFloat(self.progress))
    }

    /// The next story of the author and the next author's first are fetched once this one is in (not to share the
    /// network with it before).
    private func updatePreload() {
        guard let state = self.stateValue, let slice = state.slice else {
            self.preloader.update(items: [])
            return
        }
        if let mediaView = self.contentView?.cardView.mediaView, !mediaView.isReady {
            return
        }
        var items: [(peer: EnginePeer, item: EngineStoryItem, media: EngineMedia)] = []
        if let nextItemId = slice.nextItemId, let next = slice.allItems.first(where: { $0.id == nextItemId }) {
            items.append((next.itemPeer ?? slice.peer, next.storyItem, storyViewer2k17Media(item: next.storyItem, preferHighQuality: slice.additionalPeerData.preferHighQualityStories)))
        }
        if let nextSlice = state.nextSlice {
            items.append((self.author(nextSlice), nextSlice.item.storyItem, self.media(nextSlice)))
        }
        self.preloader.update(items: items)
    }

    // MARK: - Playback

    /// Whether the story runs: on screen, not closing, nothing over it, no press, keyboard, swipe or author change going
    /// on, the app in the foreground.
    private var shouldPlay: Bool {
        return self.didAppear && !self.isDismissing && !self.isCovered && self.overlayCount == 0 && !self.isPressed && !self.isKeyboardUp && !self.isPanning && !self.isSwitchingPeer && !self.isInBackground && self.stateValue?.slice != nil
    }

    private func updatePlayback() {
        guard let contentView = self.contentView else {
            return
        }
        let mediaView = contentView.cardView.mediaView
        let shouldPlay = self.shouldPlay
        mediaView.setPlaying(shouldPlay && self.currentIsVideo && !mediaView.videoFailed)
        self.displayLink?.isPaused = !shouldPlay
        if !shouldPlay {
            self.lastTickTimestamp = nil
        }
        // The spinner: while the first state is awaited (until it is given up on), and over a story not in yet or a
        // video waiting for its data.
        let isLoading: Bool
        if !self.didAppear || self.isDismissing {
            isLoading = false
        } else if self.stateValue == nil {
            isLoading = self.stateTimer != nil
        } else {
            let isMediaKind = self.currentKind == .photo || self.currentKind == .video
            isLoading = isMediaKind && mediaView.isLoading
        }
        contentView.cardView.setLoading(isLoading)
    }

    private func tick(_ link: CADisplayLink) {
        let timestamp = link.timestamp
        let delta = self.lastTickTimestamp.map { max(0.0, min(0.1, timestamp - $0)) } ?? 0.0
        self.lastTickTimestamp = timestamp
        guard self.shouldPlay, let slice = self.stateValue?.slice, let contentView = self.contentView else {
            return
        }
        let mediaView = contentView.cardView.mediaView
        guard mediaView.isRunning else {
            return
        }
        switch self.currentKind {
        case .photo:
            self.progress += delta / Tokens2k17.Stories.photoDuration
        case .video:
            if let videoProgress = mediaView.videoProgress {
                self.progress = videoProgress
            }
        case .liveStream, .unsupported, .failed:
            // Waits for a tap or Telegram's viewer.
            return
        }
        self.markSeenIfNeeded(slice)
        let segments = self.segments(slice)
        contentView.cardView.updateProgress(count: segments.count, index: segments.index, progress: CGFloat(min(1.0, self.progress)))
        if self.progress >= 1.0 {
            self.goForward()
        }
    }

    /// The story counts as seen once it has begun to play, as in Telegram's viewer.
    private func markSeenIfNeeded(_ slice: StoryContentContextState.FocusedSlice) {
        let id = EngineStoryId(peerId: self.author(slice).id, id: slice.item.storyItem.id)
        if self.seenIds.contains(id) {
            return
        }
        self.seenIds.insert(id)
        self.content.markAsSeen(id: id)
    }

    // MARK: - Navigation

    /// The next story; after the author's last, the next author's (or, with none, the viewer closes). While the
    /// author's next stories are being read, nothing happens until they are in.
    private func goForward() {
        guard !self.isDismissing, !self.isSwitchingPeer, let state = self.stateValue, let slice = state.slice else {
            return
        }
        if let nextItemId = slice.nextItemId {
            if self.isPending(nextItemId) {
                return
            }
            self.setPending(nextItemId)
            self.content.navigate(navigation: .item(.id(nextItemId)))
        } else if slice.item.position == nil || slice.item.position == slice.totalCount - 1 {
            if state.nextSlice != nil {
                self.switchPeer(.next, isSwipe: false)
            } else {
                self.dismissViewer()
            }
        }
    }

    /// The previous story; before the author's first, the previous author's; before the first author's first, this
    /// story again from its start.
    private func goBack() {
        guard !self.isDismissing, !self.isSwitchingPeer, let state = self.stateValue, let slice = state.slice else {
            return
        }
        if let previousItemId = slice.previousItemId {
            if self.isPending(previousItemId) {
                return
            }
            self.setPending(previousItemId)
            self.content.navigate(navigation: .item(.id(previousItemId)))
        } else if state.previousSlice != nil {
            self.switchPeer(.previous, isSwipe: false)
        } else {
            self.progress = 0.0
            self.lastTickTimestamp = nil
            self.contentView?.cardView.mediaView.rewind()
            let segments = self.segments(slice)
            self.contentView?.cardView.updateProgress(count: segments.count, index: segments.index, progress: 0.0)
        }
    }

    /// The story `id` was asked for less than a second ago and has not come: not asked again yet (the progress asks at
    /// every frame once it is full). A content that did not move is asked again after that.
    private func isPending(_ id: EngineStoryId) -> Bool {
        return self.pendingItemId == id && CACurrentMediaTime() - self.pendingItemTimestamp < 1.0
    }

    private func setPending(_ id: EngineStoryId) {
        self.pendingItemId = id
        self.pendingItemTimestamp = CACurrentMediaTime()
    }

    /// To the next or the previous author: the card slides out to the side and the author's card in from the other.
    private func switchPeer(_ direction: StoryContentContextNavigation.PeerDirection, isSwipe: Bool) {
        guard let contentView = self.contentView, !self.isSwitchingPeer else {
            return
        }
        self.isSwitchingPeer = true
        self.updatePlayback()
        contentView.animatePeerSwitch(toNext: direction == .next, switchContent: { [weak self] in
            self?.content.navigate(navigation: .peer(direction))
        }, completion: { [weak self] in
            guard let self else {
                return
            }
            self.isSwitchingPeer = false
            self.updatePlayback()
        })
    }

    /// Closes the viewer, into the thumbnail of the story on screen if its opener shows one.
    private func dismissViewer(completion: (() -> Void)? = nil) {
        if self.isDismissing {
            return
        }
        self.isDismissing = true
        self.updatePlayback()
        self.view.endEditing(true)
        self.statusBar.updateStatusBarStyle(.Ignore, animated: true)
        var target: StoryViewer2k17Transition?
        if let slice = self.stateValue?.slice {
            target = self.transitionOut(slice.peer.id, slice.item.storyItem.id)
        }
        let finish: () -> Void = { [weak self] in
            guard let self else {
                return
            }
            self.contentView?.cardView.mediaView.clear()
            self.focusedItemPromise.set(.single(nil))
            self.dismiss(animated: false)
            completion?()
        }
        if let contentView = self.contentView, self.didAppear {
            contentView.animateOut(to: target, completion: finish)
        } else {
            finish()
        }
    }

    // MARK: - Actions

    private func authorPressed() {
        guard let openAuthor = self.openAuthor, let slice = self.stateValue?.slice else {
            return
        }
        let author = self.author(slice)
        self.dismissViewer(completion: {
            openAuthor(author)
        })
    }

    /// The field's text as a reply to the story, sent to its author as Telegram's viewer sends one.
    private func sendReply(_ text: String) {
        guard let slice = self.stateValue?.slice, self.permissions(slice).canReply else {
            return
        }
        if self.context.isFrozen {
            self.view.endEditing(true)
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        let peerId = slice.item.peerId ?? self.author(slice).id
        let storyId = EngineStoryId(peerId: peerId, id: slice.item.storyItem.id)
        let _ = self.context.engine.messages.enqueueOutgoingMessage(to: peerId, replyTo: nil, storyId: storyId, content: .text(text, [])).start()
        self.contentView?.cardView.fieldView.textField.text = nil
        self.view.endEditing(true)
        self.presentToast(.info(title: nil, text: self.strings.messageSent, timeout: nil, customUndoText: nil))
    }

    /// The megaphone: Telegram's share sheet with the story, as its viewer's share opens it.
    private func share() {
        guard let slice = self.stateValue?.slice, self.permissions(slice).canShare else {
            return
        }
        let author = self.author(slice)
        let story = TelegramMediaStory(storyId: EngineStoryId(peerId: author.id, id: slice.item.storyItem.id), isMention: false)
        self.overlayCount += 1
        self.updatePlayback()
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .media(AnyMediaReference.standalone(media: story), nil),
            externalShare: false,
            dismissed: { [weak self] _ in
                self?.overlayDismissed()
            }
        ))
        self.present(shareController, in: .window(.root))
    }

    /// «•••»: the story's link, a report, the account's own story's removal; «Отмена».
    private func openMenu() {
        guard let slice = self.stateValue?.slice else {
            return
        }
        let permissions = self.permissions(slice)
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        if permissions.canCopyLink {
            items.append(ActionSheetButtonItem(title: strings.copyLink, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.copyLink(slice)
            }))
        }
        if permissions.canReport {
            items.append(ActionSheetButtonItem(title: strings.report, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.report(slice)
            }))
        }
        if permissions.canDelete {
            items.append(ActionSheetButtonItem(title: strings.delete, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.confirmDelete(slice)
            }))
        }
        if items.isEmpty {
            return
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.presentSheet(actionSheet)
    }

    private func copyLink(_ slice: StoryContentContextState.FocusedSlice) {
        let author = self.author(slice)
        self.linkDisposable.set((self.context.engine.messages.exportStoryLink(peerId: author.id, id: slice.item.storyItem.id)
        |> deliverOnMainQueue).start(next: { [weak self] link in
            guard let self, let link else {
                return
            }
            UIPasteboard.general.string = link
            self.presentToast(.linkCopied(title: nil, text: self.strings.linkCopied))
        }))
    }

    /// Telegram's report flow for the story, over the viewer (which waits under it).
    private func report(_ slice: StoryContentContextState.FocusedSlice) {
        let author = self.author(slice)
        self.context.sharedContext.makeContentReportScreen(context: self.context, subject: .stories(author.id, [slice.item.storyItem.id]), forceDark: true, present: { [weak self] controller in
            self?.push(controller)
        }, completion: {
        }, requestSelectMessages: nil)
    }

    private func confirmDelete(_ slice: StoryContentContextState.FocusedSlice) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: self.strings.deleteConfirmation, parseMarkdown: false),
                ActionSheetButtonItem(title: self.strings.delete, color: .destructive, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.delete(slice)
                })
            ]),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.presentSheet(actionSheet)
    }

    /// Deletes the story, as Telegram's viewer does: the viewer moves to the next story (or the previous one), or
    /// closes on the author's only one.
    private func delete(_ slice: StoryContentContextState.FocusedSlice) {
        let peerId = slice.peer.id
        let storyId = slice.item.storyItem.id
        if let current = self.stateValue?.slice, current.item.id == slice.item.id {
            if current.nextItemId != nil {
                self.content.navigate(navigation: .item(.next))
            } else if current.previousItemId != nil {
                self.content.navigate(navigation: .item(.previous))
            } else {
                self.dismissViewer()
            }
        }
        let _ = self.context.engine.messages.deleteStories(peerId: peerId, ids: [storyId]).start()
    }

    /// Telegram's viewer on the same content, in place of this one (for a story this one cannot show).
    private func openInTelegram() {
        guard let navigationController = self.navigationController as? NavigationController, !self.isDismissing else {
            return
        }
        self.isDismissing = true
        self.updatePlayback()
        self.contentView?.cardView.mediaView.clear()
        self.focusedItemPromise.set(.single(nil))
        let controller = StoryContainerScreen(context: self.context, content: self.content, transitionIn: nil, transitionOut: { _, _ in
            return nil
        })
        navigationController.pushViewController(controller)
        self.dismiss(animated: false)
    }

    private func cancelGroup(actionSheet: ActionSheetController) -> ActionSheetItemGroup {
        return ActionSheetItemGroup(items: [
            ActionSheetButtonItem(title: self.strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })
        ])
    }

    /// A sheet over the viewer, which waits under it.
    private func presentSheet(_ actionSheet: ActionSheetController) {
        self.overlayCount += 1
        self.updatePlayback()
        actionSheet.dismissed = { [weak self] _ in
            self?.overlayDismissed()
        }
        self.present(actionSheet, in: .window(.root))
    }

    private func overlayDismissed() {
        self.overlayCount = max(0, self.overlayCount - 1)
        self.updatePlayback()
    }

    private func presentToast(_ content: UndoOverlayContent) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }
}

/// The viewer's colours for a theme: Tokens2k17.Stories' day or night.
func storyViewer2k17Colors(theme: PresentationTheme) -> Tokens2k17.Stories.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Stories.night : Tokens2k17.Stories.day
}

/// The display link's target, so that the link does not keep the screen alive.
private final class StoryViewer2k17DisplayLinkTarget: NSObject {
    private let action: (CADisplayLink) -> Void

    init(_ action: @escaping (CADisplayLink) -> Void) {
        self.action = action
    }

    @objc func tick(_ link: CADisplayLink) {
        self.action(link)
    }
}

/// The screen under the controller: the black background and the card, and the gestures on them.
private final class StoryViewer2k17ContentView: UIView, UIGestureRecognizerDelegate {
    private enum PanMode {
        case none
        case dismiss
        case peer
    }

    private let backgroundView: UIView
    let cardView: StoryViewer2k17CardView
    /// The card's frame when nothing moves it.
    private(set) var cardFrame: CGRect = CGRect()
    private var barBottom: CGFloat = 0.0
    private var isAnimatingOut = false
    private var panMode: PanMode = .none
    private var tapRecognizer: UITapGestureRecognizer?
    private var pressRecognizer: UILongPressGestureRecognizer?
    private var panRecognizer: UIPanGestureRecognizer?

    /// A tap on the story: on its left third (true) or elsewhere.
    var tapped: ((Bool) -> Void)?
    var pressChanged: ((Bool) -> Void)?
    var panChanged: ((Bool) -> Void)?
    var dismissRequested: (() -> Void)?
    var canSwipeToPeer: ((StoryContentContextNavigation.PeerDirection) -> Bool)?
    var peerSwipe: ((StoryContentContextNavigation.PeerDirection) -> Void)?
    var isEditingReply: (() -> Bool)?

    init(context: AccountContext, presentationData: PresentationData, strings: StoryViewer2k17Strings, colors: Tokens2k17.Stories.Colors) {
        self.backgroundView = UIView()
        self.backgroundView.isUserInteractionEnabled = false
        self.cardView = StoryViewer2k17CardView(context: context, presentationData: presentationData, strings: strings, colors: colors)

        super.init(frame: CGRect())

        self.backgroundView.backgroundColor = colors.background
        self.addSubview(self.backgroundView)
        self.addSubview(self.cardView)

        let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(self.handleTap(_:)))
        let pressRecognizer = UILongPressGestureRecognizer(target: self, action: #selector(self.handlePress(_:)))
        pressRecognizer.minimumPressDuration = Tokens2k17.Stories.pauseDelay
        let panRecognizer = UIPanGestureRecognizer(target: self, action: #selector(self.handlePan(_:)))
        tapRecognizer.require(toFail: pressRecognizer)
        for recognizer in [tapRecognizer, pressRecognizer, panRecognizer] as [UIGestureRecognizer] {
            recognizer.delegate = self
            self.addGestureRecognizer(recognizer)
        }
        self.tapRecognizer = tapRecognizer
        self.pressRecognizer = pressRecognizer
        self.panRecognizer = panRecognizer
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData, strings: StoryViewer2k17Strings, colors: Tokens2k17.Stories.Colors) {
        self.backgroundView.backgroundColor = colors.background
        self.cardView.update(presentationData: presentationData, strings: strings, colors: colors)
    }

    /// Lays the screen out: the card under `topInset` at the reference's 9:16, as wide as the screen unless the height
    /// over `bottomInset` is short for that; the bottom bar over the keyboard while the reply is typed.
    func update(size: CGSize, topInset: CGFloat, bottomInset: CGFloat, keyboardHeight: CGFloat, transition: ContainedViewLayoutTransition) {
        self.backgroundView.frame = CGRect(origin: CGPoint(), size: size)

        let aspect = Tokens2k17.Stories.cardAspect
        let availableHeight = max(1.0, size.height - topInset - bottomInset)
        var cardWidth = size.width
        var cardHeight = floorToScreenPixels(cardWidth / aspect)
        if cardHeight > availableHeight {
            cardHeight = availableHeight
            cardWidth = min(size.width, floorToScreenPixels(availableHeight * aspect))
        }
        let cardFrame = CGRect(x: floorToScreenPixels((size.width - cardWidth) * 0.5), y: topInset, width: cardWidth, height: cardHeight)
        self.cardFrame = cardFrame

        var barBottom = cardHeight - Tokens2k17.Stories.barBottomInset
        if keyboardHeight > 0.0 {
            barBottom = min(barBottom, size.height - keyboardHeight - Tokens2k17.Stories.barKeyboardSpacing - cardFrame.minY)
        }
        self.barBottom = barBottom

        if self.isAnimatingOut {
            return
        }
        transition.animateView({
            self.applyCardLayout()
        })
    }

    /// The card at its frame again (its content changed).
    func relayoutCard() {
        if self.isAnimatingOut || self.cardFrame.width <= 0.0 {
            return
        }
        self.cardView.layout(size: self.cardFrame.size, barBottom: self.barBottom)
    }

    private func applyCardLayout() {
        self.cardView.bounds = CGRect(origin: CGPoint(), size: self.cardFrame.size)
        self.cardView.center = CGPoint(x: self.cardFrame.midX, y: self.cardFrame.midY)
        self.cardView.layout(size: self.cardFrame.size, barBottom: self.barBottom)
        self.cardView.layoutIfNeeded()
    }

    // MARK: - Transitions

    /// Hidden until `animateIn`.
    func prepareForAnimationIn() {
        self.backgroundView.alpha = 0.0
        self.cardView.alpha = 0.0
    }

    /// The card grows out of `source` (a thumbnail on the screen under), its overlays fading in; without one it fades in.
    func animateIn(from source: StoryViewer2k17Transition?) {
        UIView.animate(withDuration: 0.25, animations: {
            self.backgroundView.alpha = 1.0
        })
        let targetFrame = self.cardFrame
        if let source, source.view.window != nil, targetFrame.width > 0.0 {
            let sourceFrame = source.view.convert(source.view.bounds, to: self)
            self.cardView.alpha = 1.0
            self.cardView.transform = .identity
            self.cardView.frame = sourceFrame
            self.cardView.layer.cornerRadius = source.cornerRadius
            self.cardView.layout(size: sourceFrame.size, barBottom: sourceFrame.height - Tokens2k17.Stories.barBottomInset)
            self.cardView.layoutIfNeeded()
            self.cardView.overlayView.alpha = 0.0
            UIView.animate(withDuration: 0.35, delay: 0.0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0.0, options: [.allowUserInteraction], animations: {
                self.cardView.frame = targetFrame
                self.cardView.layer.cornerRadius = Tokens2k17.Stories.cardCornerRadius
                self.cardView.layout(size: targetFrame.size, barBottom: self.barBottom)
                self.cardView.layoutIfNeeded()
            })
            UIView.animate(withDuration: 0.2, delay: 0.15, options: [.allowUserInteraction], animations: {
                self.cardView.overlayView.alpha = 1.0
            })
        } else {
            self.cardView.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
            UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction], animations: {
                self.cardView.alpha = 1.0
                self.cardView.transform = .identity
            })
        }
    }

    /// The card shrinks into `target` (a thumbnail on the screen under), or fades out without one; then `completion`.
    func animateOut(to target: StoryViewer2k17Transition?, completion: @escaping () -> Void) {
        self.isAnimatingOut = true
        self.isUserInteractionEnabled = false
        let currentFrame = self.cardView.frame
        self.cardView.transform = .identity
        self.cardView.frame = currentFrame
        self.cardView.layout(size: currentFrame.size, barBottom: currentFrame.height - Tokens2k17.Stories.barBottomInset)
        self.cardView.layoutIfNeeded()
        UIView.animate(withDuration: 0.15, animations: {
            self.cardView.overlayView.alpha = 0.0
        })
        if let target, target.view.window != nil {
            let targetFrame = target.view.convert(target.view.bounds, to: self)
            UIView.animate(withDuration: 0.3, delay: 0.0, options: [.curveEaseInOut], animations: {
                self.cardView.frame = targetFrame
                self.cardView.layer.cornerRadius = target.cornerRadius
                self.cardView.layout(size: targetFrame.size, barBottom: targetFrame.height - Tokens2k17.Stories.barBottomInset)
                self.cardView.layoutIfNeeded()
                self.backgroundView.alpha = 0.0
            }, completion: { _ in
                completion()
            })
        } else {
            UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseIn], animations: {
                self.cardView.alpha = 0.0
                self.cardView.transform = CGAffineTransform(scaleX: 0.92, y: 0.92)
                self.backgroundView.alpha = 0.0
            }, completion: { _ in
                completion()
            })
        }
    }

    /// The card slides out towards the author it goes to, `switchContent` puts that author on it, and it slides in from
    /// the other side.
    func animatePeerSwitch(toNext: Bool, switchContent: @escaping () -> Void, completion: @escaping () -> Void) {
        let width = max(self.bounds.width, self.cardFrame.width)
        let outOffset: CGFloat = toNext ? -width : width
        UIView.animate(withDuration: 0.18, delay: 0.0, options: [.curveEaseIn, .beginFromCurrentState], animations: {
            self.cardView.transform = CGAffineTransform(translationX: outOffset, y: 0.0)
        }, completion: { _ in
            switchContent()
            self.cardView.transform = CGAffineTransform(translationX: -outOffset, y: 0.0)
            UIView.animate(withDuration: 0.24, delay: 0.0, options: [.curveEaseOut], animations: {
                self.cardView.transform = .identity
            }, completion: { _ in
                completion()
            })
        })
    }

    // MARK: - Gestures

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended else {
            return
        }
        if self.isEditingReply?() == true {
            self.endEditing(true)
            return
        }
        let point = recognizer.location(in: self.cardView)
        self.tapped?(point.x < self.cardView.bounds.width * Tokens2k17.Stories.backTapFraction)
    }

    @objc private func handlePress(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            self.pressChanged?(true)
        case .ended, .cancelled, .failed:
            self.pressChanged?(false)
        default:
            break
        }
    }

    @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        let velocity = recognizer.velocity(in: self)
        switch recognizer.state {
        case .began:
            if abs(velocity.y) > abs(velocity.x) {
                self.panMode = velocity.y > 0.0 ? .dismiss : .none
            } else {
                self.panMode = .peer
            }
            if self.panMode != .none {
                self.panChanged?(true)
            }
        case .changed:
            switch self.panMode {
            case .dismiss:
                let offset = max(0.0, translation.y)
                let fraction = min(1.0, offset / max(1.0, self.bounds.height))
                let scale = 1.0 - fraction * 0.25
                self.cardView.transform = CGAffineTransform(translationX: translation.x * 0.25, y: offset).scaledBy(x: scale, y: scale)
                self.backgroundView.alpha = max(0.0, 1.0 - fraction * 1.5)
            case .peer:
                var offset = translation.x
                let direction: StoryContentContextNavigation.PeerDirection = offset < 0.0 ? .next : .previous
                if self.canSwipeToPeer?(direction) != true {
                    offset *= 0.25
                }
                self.cardView.transform = CGAffineTransform(translationX: offset, y: 0.0)
            case .none:
                break
            }
        case .ended, .cancelled:
            let isEnded = recognizer.state == .ended
            switch self.panMode {
            case .dismiss:
                if isEnded && (translation.y > Tokens2k17.Stories.dismissDistance || velocity.y > Tokens2k17.Stories.dismissVelocity) {
                    self.dismissRequested?()
                } else {
                    self.snapBack()
                }
            case .peer:
                let fraction = translation.x / max(1.0, self.cardView.bounds.width)
                var direction: StoryContentContextNavigation.PeerDirection?
                if fraction <= -Tokens2k17.Stories.peerSwipeFraction || velocity.x < -Tokens2k17.Stories.peerSwipeVelocity {
                    direction = .next
                } else if fraction >= Tokens2k17.Stories.peerSwipeFraction || velocity.x > Tokens2k17.Stories.peerSwipeVelocity {
                    direction = .previous
                }
                if isEnded, let direction {
                    if self.canSwipeToPeer?(direction) == true {
                        self.peerSwipe?(direction)
                    } else {
                        // Past the first or the last author: the viewer closes, as Telegram's does.
                        self.dismissRequested?()
                    }
                } else {
                    self.snapBack()
                }
            case .none:
                break
            }
            if self.panMode != .none {
                self.panChanged?(false)
            }
            self.panMode = .none
        default:
            break
        }
    }

    private func snapBack() {
        UIView.animate(withDuration: 0.3, delay: 0.0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0.0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            self.cardView.transform = .identity
            self.backgroundView.alpha = 1.0
        })
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if self.isAnimatingOut {
            return false
        }
        if gestureRecognizer === self.panRecognizer, let panRecognizer = self.panRecognizer {
            if self.isEditingReply?() == true {
                return false
            }
            let velocity = panRecognizer.velocity(in: self)
            if abs(velocity.y) > abs(velocity.x) {
                return velocity.y > 0.0
            }
            return true
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        let point = touch.location(in: self.cardView)
        if !self.cardView.bounds.contains(point) {
            // The black around the card: only the swipes.
            return gestureRecognizer === self.panRecognizer
        }
        return !self.cardView.isControl(at: point)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        let pair = [gestureRecognizer, otherGestureRecognizer]
        return pair.contains(where: { $0 === self.pressRecognizer }) && pair.contains(where: { $0 === self.panRecognizer })
    }
}

extension StoryViewer2k17Screen {
    /// Opens the viewer on `content` over `parentController`, as Telegram's openPeerStoriesCustom opens its own: pushed
    /// once the first story is known and its media in, or after Tokens2k17.Stories.openWait whatever is in (the viewer
    /// then shows the spinner over what is not, and says so if it does not come), growing out of `transitionIn`'s view
    /// and going back into `transitionOut`'s (the story's peer and id). Content known to have no story opens nothing.
    /// `configure` sets the new viewer up before it is pushed. The returned signal does it when started; disposing it
    /// before then cancels the opening.
    static func open(context: AccountContext, content: StoryContentContext, parentController: ViewController, transitionIn: @escaping () -> StoryViewer2k17Transition?, transitionOut: @escaping (EnginePeer.Id, Int32) -> StoryViewer2k17Transition?, configure: ((StoryViewer2k17Screen) -> Void)? = nil) -> Signal<Never, NoError> {
        let firstStateReady: Signal<StoryContentContextState?, NoError> = content.state
        |> take(1)
        |> mapToSignal { state -> Signal<StoryContentContextState?, NoError> in
            guard let slice = state.slice else {
                return .single(state)
            }
            return waitUntilStoryMediaPreloaded(context: context, peerId: (slice.item.itemPeer ?? slice.peer).id, storyItem: slice.item.storyItem)
            |> map { _ -> StoryContentContextState? in
            }
            |> then(.single(state))
        }
        return firstStateReady
        |> timeout(Tokens2k17.Stories.openWait, queue: .mainQueue(), alternate: .single(nil))
        |> take(1)
        |> deliverOnMainQueue
        |> map { [weak parentController] state -> Void in
            guard let parentController else {
                return
            }
            if let state, state.slice == nil {
                // Nothing to show (the stories expired or were deleted meanwhile).
                return
            }
            let screen = StoryViewer2k17Screen(context: context, content: content, transitionIn: transitionIn(), transitionOut: transitionOut)
            configure?(screen)
            parentController.push(screen)
        }
        |> ignoreValues
    }

    /// Opens the viewer on `peerId`'s active stories alone (a person's or a channel's page), as `open` does.
    /// `isHidden`: Telegram keeps the peer's stories in its archive (its hidden story subscriptions).
    static func openPeerStories(context: AccountContext, peerId: EnginePeer.Id, isHidden: Bool, parentController: ViewController, transitionIn: @escaping () -> StoryViewer2k17Transition?, transitionOut: @escaping (EnginePeer.Id, Int32) -> StoryViewer2k17Transition?, configure: ((StoryViewer2k17Screen) -> Void)? = nil) -> Signal<Never, NoError> {
        let content = StoryContentContextImpl(context: context, isHidden: isHidden, focusedPeerId: peerId, singlePeer: true)
        return StoryViewer2k17Screen.open(context: context, content: content, parentController: parentController, transitionIn: transitionIn, transitionOut: transitionOut, configure: configure)
    }
}
