import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData

// OldGram: a channel's «Видео» in 2к17, as the 2018 reference app's video list of a community showed it, pushed by the
// channel page's «видео» counter (ChannelScreen2k17). More's blue bar with «Видео» and the back chevron (no «Править»:
// the channel's videos are its posts'); under it Friends' grey band with the «Поиск» field (FriendsSearchBand2k17View),
// which filters the videos read so far by their titles as it is typed; then a row per video, newest first
// (VideoList2k17ListView's VideoList2k17Cell: the thumbnail with the duration, the title, the channel's name, the view
// count). The videos are the channel's posts' videos (Telegram's `.video` tag, MediaList2k17Loader), read a page at a
// time as the list nears its end; the list's end spins while a page is read, then says how many there are. A row opens
// Telegram's media viewer at the video, paging through the channel's media, flying out of the thumbnail and back into it
// (NewsPostOpener2k17.openMedia), the thumbnail hidden while it shows. Metrics and colours are Tokens2k17.MediaLists',
// the texts MediaLists2k17Strings'.
final class VideoList2k17Screen: ViewController {
    private let context: AccountContext
    private let peer: EnginePeer
    private let loader: MediaList2k17Loader
    /// Telegram's media viewer, as the News cards open a video.
    private let opener: NewsPostOpener2k17

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    /// The messages whose video Telegram's media viewer shows, hidden in their rows meanwhile.
    private var hiddenMediaDisposable: Disposable?
    private var hiddenMessageIds = Set<EngineMessage.Id>()

    private var contentView: VideoList2k17ContentView?

    /// `peer` is the channel whose posts' videos are listed.
    init(context: AccountContext, peer: EnginePeer) {
        self.context = context
        self.peer = peer
        self.loader = MediaList2k17Loader(context: context, peerId: peer.id, tag: .video)
        self.opener = NewsPostOpener2k17(context: context)
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.opener.controller = self
        self.opener.mediaTransition = { [weak self] messageId in
            return self?.contentView?.cell(messageId: messageId)?.mediaTransition()
        }

        self.loader.updated = { [weak self] in
            guard let self else {
                return
            }
            self.contentView?.update(state: self.loader.currentState)
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = mediaLists2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData)
            }
        })

        // Telegram's media viewer hides the video it shows in its source, as a chat does.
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
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.hiddenMediaDisposable?.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = mediaLists2k17Colors(theme: self.presentationData.theme).background

        let contentView = VideoList2k17ContentView(context: self.context, peer: self.peer, presentationData: self.presentationData)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.itemSelected = { [weak self] item in
            self?.open(item)
        }
        contentView.loadMore = { [weak self] in
            self?.loader.loadMore()
        }
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        contentView.update(hiddenMessageIds: self.hiddenMessageIds)
        contentView.update(state: self.loader.currentState)

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // The search's keyboard goes with the screen; the text stays for its return.
        self.contentView?.endSearchEditing()
    }

    /// A row: Telegram's media viewer at the video, the next page being the older media, as the list is ordered.
    private func open(_ item: VideoList2k17Item) {
        self.contentView?.endSearchEditing()
        self.opener.openMedia(message: item.message, reverseGalleryOrder: true)
    }
}

/// The screen's content: the bar, the search band under it, the list (VideoList2k17ListView). Laid out across the full
/// width; the content keeps within the safe insets.
private final class VideoList2k17ContentView: UIView {
    private let peer: EnginePeer
    private var presentationData: PresentationData
    private var strings: MediaLists2k17Strings
    private var colors: Tokens2k17.MediaLists.Colors
    /// The channel's name, the rows' grey line.
    private var channelTitle: String

    private let barView: MediaLists2k17BarView
    private let searchBandView: FriendsSearchBand2k17View
    private let bandSeparatorView: UIView
    private let listView: VideoList2k17ListView

    var backPressed: (() -> Void)?
    var itemSelected: ((VideoList2k17Item) -> Void)? {
        get {
            return self.listView.itemSelected
        }
        set {
            self.listView.itemSelected = newValue
        }
    }
    /// The list nears the end of the rows read, and more can be read.
    var loadMore: (() -> Void)? {
        get {
            return self.listView.loadMore
        }
        set {
            self.listView.loadMore = newValue
        }
    }

    init(context: AccountContext, peer: EnginePeer, presentationData: PresentationData) {
        self.peer = peer
        self.presentationData = presentationData
        self.strings = MediaLists2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = mediaLists2k17Colors(theme: presentationData.theme)
        self.channelTitle = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)

        self.barView = MediaLists2k17BarView()
        self.searchBandView = FriendsSearchBand2k17View(frame: CGRect())
        self.bandSeparatorView = UIView()
        self.bandSeparatorView.isUserInteractionEnabled = false
        self.listView = VideoList2k17ListView(context: context, presentationData: presentationData)

        super.init(frame: CGRect())

        self.listView.subtitle = { [weak self] _ in
            return self?.channelTitle ?? ""
        }

        // VoiceOver reads the bar (the back button, the title), the search field, then the list.
        self.addSubview(self.barView)
        self.addSubview(self.searchBandView)
        self.addSubview(self.bandSeparatorView)
        self.addSubview(self.listView)

        self.barView.backPressed = { [weak self] in
            self?.backPressed?()
        }
        self.searchBandView.queryChanged = { [weak self] query in
            self?.listView.update(queryWords: friendsScreen2k17SearchWords(query))
        }

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = MediaLists2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = mediaLists2k17Colors(theme: presentationData.theme)
        self.channelTitle = self.peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        self.updateColors()
        self.listView.update(presentationData: presentationData)
    }

    func update(state: MediaList2k17State) {
        self.listView.update(state: state)
    }

    func update(hiddenMessageIds: Set<EngineMessage.Id>) {
        self.listView.update(hiddenMessageIds: hiddenMessageIds)
    }

    /// The row of `messageId`, if it is on screen.
    func cell(messageId: EngineMessage.Id) -> VideoList2k17Cell? {
        return self.listView.cell(messageId: messageId)
    }

    func scrollToTop() {
        self.listView.scrollToTop()
    }

    func endSearchEditing() {
        self.searchBandView.endSearchEditing()
    }

    private func updateColors() {
        let friends = self.colors.friends
        self.barView.update(title: self.strings.videoTitle, backLabel: self.strings.back, colors: friends, showsSeparator: false)
        self.searchBandView.update(strings: self.strings.searchBand, colors: friends, isDark: self.presentationData.theme.overallDarkAppearance)
        self.bandSeparatorView.backgroundColor = self.colors.bandSeparator
        self.backgroundColor = self.colors.background
    }

    func update(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        let barHeight = MediaLists2k17BarView.height(layout: layout)
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)
        self.barView.updateLayout(layout: layout)

        // The search band under the bar, its resting field 8 pt from both sides, a hairline along its bottom.
        let bandFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: Tokens2k17.Friends.searchBandHeight)
        self.searchBandView.frame = bandFrame
        self.searchBandView.updateLayout(leftInset: leftInset, rightInset: rightInset, fieldRightInset: Tokens2k17.MediaLists.Video.searchFieldRightInset)
        self.bandSeparatorView.frame = CGRect(x: 0.0, y: bandFrame.maxY - UIScreenPixel, width: size.width, height: UIScreenPixel)

        // The list under the band; its end scrolls clear of the home indicator and of the keyboard.
        let listFrame = CGRect(x: 0.0, y: bandFrame.maxY, width: size.width, height: max(0.0, size.height - bandFrame.maxY))
        self.listView.frame = listFrame
        let keyboardTop = size.height - (layout.inputHeight ?? 0.0)
        let bottomInset = max(max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom), listFrame.maxY - keyboardTop)
        self.listView.updateLayout(size: listFrame.size, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)
    }
}
