import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PresentationDataUtils

// OldGram: a channel's «Музыка» in 2к17, as the 2018 reference app's music list showed it, pushed by the channel page's
// «аудио» counter (ChannelScreen2k17). More's blue bar with «Музыка» and the back chevron, then a row per track, newest
// first (MusicList2k17ListView's MusicList2k17Cell: the tile with the note or the album art, the title, the performer, the
// duration, the blue «•••»). The tracks are the channel's posts' music files (Telegram's `.music` tag, MediaList2k17Loader), read a page at a
// time as the list nears its end; the list's end spins while a page is read, then says how many there are. A row plays the
// track through Telegram's music player as a playlist of the channel's music (Telegram's openChatMessage, as the 2к17
// dialog's music rows play), or pauses and resumes it when it is the player's; the player's track shows a pause or a
// play glyph on its tile. The «•••» opens the reference's sheet in the 2к17 style: «Перейти к записи» (the post's
// «Запись», PostScreen2k17), «Поделиться» (Telegram's share sheet, as the News cards share), «Отмена». The reference's
// playlists, «Перемешать все» and the bar's search belonged to the account's own music and are left out. Metrics and
// colours are Tokens2k17.MediaLists', the texts MediaLists2k17Strings'.
final class MusicList2k17Screen: ViewController {
    private let context: AccountContext
    private let peer: EnginePeer
    private let loader: MediaList2k17Loader
    /// Telegram's openChatMessage, as the News cards open media: for a music file, its player with the channel's music.
    private let opener: NewsPostOpener2k17

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    private var playbackDisposable: Disposable?
    private var playback: MusicList2k17Playback?
    /// A post's album being read before its «Запись» opens.
    private let postDisposable = MetaDisposable()

    private var contentView: MusicList2k17ContentView?

    /// `peer` is the channel whose posts' music is listed.
    init(context: AccountContext, peer: EnginePeer) {
        self.context = context
        self.peer = peer
        self.loader = MediaList2k17Loader(context: context, peerId: peer.id, tag: .music)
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
        self.playbackDisposable?.dispose()
        self.postDisposable.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = mediaLists2k17Colors(theme: self.presentationData.theme).background

        let contentView = MusicList2k17ContentView(context: self.context, presentationData: self.presentationData)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.itemSelected = { [weak self] item in
            self?.play(item)
        }
        contentView.morePressed = { [weak self] item in
            self?.openMenu(item)
        }
        contentView.loadMore = { [weak self] in
            self?.loader.loadMore()
        }
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        contentView.update(playback: self.playback)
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

    /// A row: the player's track pauses or resumes; another track plays through Telegram's openChatMessage, which makes
    /// the channel's music (its `.music` messages, from this one) the player's playlist.
    private func play(_ item: MusicList2k17Item) {
        if let playback = self.playback, playback.messageId == item.message.id {
            self.context.sharedContext.mediaManager.playlistControl(.playback(.togglePlayPause), type: .music)
            return
        }
        self.opener.openMedia(message: item.message)
    }

    /// The «•••»: the reference's track sheet.
    private func openMenu(_ item: MusicList2k17Item) {
        let strings = MediaLists2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.goToPost, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.openPost(item.message)
                }),
                ActionSheetButtonItem(title: strings.share, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.share(item.message)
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

    /// «Перейти к записи»: the post's «Запись» (PostScreen2k17) with the post's every message (an album's), read from the
    /// store first; the message alone if it is in no album the store has.
    private func openPost(_ message: EngineMessage) {
        let peer = self.peer
        self.postDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Messages.MessageGroup(id: message.id))
        |> deliverOnMainQueue).start(next: { [weak self] group in
            guard let self else {
                return
            }
            var messages = group.sorted(by: { $0.index < $1.index })
            if !messages.contains(where: { $0.id == message.id }) {
                messages = [message]
            }
            guard let newest = messages.last else {
                return
            }
            // The post screen reads the channel's reactions itself (its thread watches the post).
            let post = NewsFeedPost2k17(key: newest.index, messages: messages, channel: peer, allowedReactions: nil, maxReactionCount: nil)
            self.push(PostScreen2k17(context: self.context, post: post, focusComments: false))
        }))
    }

    /// «Поделиться»: Telegram's share sheet with the track's message, as the News cards share a post.
    private func share(_ message: EngineMessage) {
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .messages([message._asMessage()]),
            externalShare: true
        ))
        self.present(shareController, in: .window(.root))
    }
}

/// The screen's content: the bar and the list (MusicList2k17ListView). Laid out across the full width; the content keeps
/// within the safe insets.
private final class MusicList2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: MediaLists2k17Strings
    private var colors: Tokens2k17.MediaLists.Colors

    private let barView: MediaLists2k17BarView
    private let listView: MusicList2k17ListView

    var backPressed: (() -> Void)?
    var itemSelected: ((MusicList2k17Item) -> Void)? {
        get {
            return self.listView.itemSelected
        }
        set {
            self.listView.itemSelected = newValue
        }
    }
    var morePressed: ((MusicList2k17Item) -> Void)? {
        get {
            return self.listView.morePressed
        }
        set {
            self.listView.morePressed = newValue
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

    init(context: AccountContext, presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = MediaLists2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = mediaLists2k17Colors(theme: presentationData.theme)

        self.barView = MediaLists2k17BarView()
        self.listView = MusicList2k17ListView(context: context, presentationData: presentationData)

        super.init(frame: CGRect())

        // VoiceOver reads the bar (the back button, the title), then the list.
        self.addSubview(self.barView)
        self.addSubview(self.listView)

        self.barView.backPressed = { [weak self] in
            self?.backPressed?()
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
        self.updateColors()
        self.listView.update(presentationData: presentationData)
    }

    func update(state: MediaList2k17State) {
        self.listView.update(state: state)
    }

    /// The player's track: the rows on screen show it at once; the others as they come on screen.
    func update(playback: MusicList2k17Playback?) {
        self.listView.update(playback: playback)
    }

    func scrollToTop() {
        self.listView.scrollToTop()
    }

    private func updateColors() {
        self.barView.update(title: self.strings.musicTitle, backLabel: self.strings.back, colors: self.colors.friends, showsSeparator: true)
        self.backgroundColor = self.colors.background
    }

    func update(layout: ContainerViewLayout) {
        let size = layout.size

        let barHeight = MediaLists2k17BarView.height(layout: layout)
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)
        self.barView.updateLayout(layout: layout)

        // The list under the bar (at night a hairline divides them, the bar and the rows being one colour); its end
        // scrolls clear of the home indicator.
        let listFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        self.listView.frame = listFrame
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.listView.updateLayout(size: listFrame.size, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: bottomInset)
    }
}
