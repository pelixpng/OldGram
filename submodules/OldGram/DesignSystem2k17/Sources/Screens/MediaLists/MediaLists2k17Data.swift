import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import UniversalMediaPlayer

// OldGram: the data of a channel's «Видео» and «Музыка» in 2к17 (VideoList2k17Screen, MusicList2k17Screen): the channel's
// posts with a video or a music file, newest first, read as PhotoAlbumChannelMedia2k17Loader reads its photos: a history
// view of the channel with Telegram's `.video` or `.music` tag (the tags the channel page counts, ChannelData2k17), which
// fetches what is not stored by itself, its window growing by a page as the list nears its end; the count is the tag's
// summary. Each message gives one row (an album's every video or track is a row of its own). The music list also follows
// Telegram's music player: which of the channel's tracks it has, playing or paused. The loader reads any chat (a forum
// topic's too) with any tag: a chat's «Вложения» (ChatAttachments2k17Screen) read their kinds with it. No Postbox type is
// named: the history view's entries are passed through as engine messages, as NewsFeed2k17 does.

/// A chat's messages with one kind of media (a channel's posts), as the loader reads them.
struct MediaList2k17State {
    /// The messages read so far, newest first.
    var messages: [EngineMessage] = []
    /// The tag's whole count (the server's), nil while not known.
    var totalCount: Int? = nil
    /// True until the first view is in.
    var isLoading: Bool = true
    /// More messages can be read (MediaList2k17Loader.loadMore).
    var canLoadMore: Bool = false
}

/// A chat's messages with Telegram's `tag` (.video, .music, any other), newest first; a forum topic's with `threadId`.
/// Main thread only.
final class MediaList2k17Loader {
    /// The history view's first window, and how much it grows by for the next page.
    private static let pageSize: Int = 50

    private let context: AccountContext
    private let peerId: EnginePeer.Id
    private let tag: EngineMessage.Tags
    /// A forum topic's messages only; nil for the whole chat.
    private let threadId: Int64?

    /// The latest state.
    private(set) var currentState = MediaList2k17State()
    /// The state changed (on the main queue).
    var updated: (() -> Void)?

    /// The history view's window: the newest `windowCount` messages.
    private var windowCount: Int = MediaList2k17Loader.pageSize
    /// The window the latest view came for (the next page is asked for only once the current window's view is in).
    private var viewWindowCount: Int?
    private var messages: [EngineMessage] = []
    private var isViewLoading = true
    private var hasEarlier = false
    /// How many messages the view had when the window last grew: a larger window that brings none more (a gap the
    /// server does not fill) ends the reading, rather than growing again and again.
    private var messageCountAtLastGrowth: Int?
    /// The tag's count by its summary; nil while not counted.
    private var tagCount: Int?

    private let viewDisposable = MetaDisposable()
    private var countDisposable: Disposable?

    /// `threadId`: a forum topic's messages (its id), nil for the whole chat.
    init(context: AccountContext, peerId: EnginePeer.Id, tag: EngineMessage.Tags, threadId: Int64? = nil) {
        self.context = context
        self.peerId = peerId
        self.tag = tag
        self.threadId = threadId

        self.countDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.MessageCount(peerId: peerId, threadId: threadId, tag: tag))
        |> deliverOnMainQueue).start(next: { [weak self] count in
            guard let self else {
                return
            }
            self.tagCount = count
            self.update()
        })

        self.subscribeView()
    }

    deinit {
        self.viewDisposable.dispose()
        self.countDisposable?.dispose()
    }

    /// Reads the next page, once the current window's view is in, nothing is being fetched, and there is more.
    func loadMore() {
        guard self.viewWindowCount == self.windowCount, !self.isViewLoading, self.hasEarlier, !self.isStalled else {
            return
        }
        self.messageCountAtLastGrowth = self.messages.count
        self.windowCount += MediaList2k17Loader.pageSize
        self.subscribeView()
    }

    /// The window's last growth brought no message, its view being in and nothing fetched.
    private var isStalled: Bool {
        guard let messageCountAtLastGrowth = self.messageCountAtLastGrowth, self.viewWindowCount == self.windowCount, !self.isViewLoading else {
            return false
        }
        return self.messages.count <= messageCountAtLastGrowth
    }

    /// Follows the chat's (the topic's) history view of the tag with the current window, replacing the previous view: the
    /// messages shown so far stay until the new view comes.
    private func subscribeView() {
        let windowCount = self.windowCount
        let signal = self.context.account.viewTracker.aroundMessageHistoryViewForLocation(
            .peer(peerId: self.peerId, threadId: self.threadId),
            index: .upperBound,
            anchorIndex: .upperBound,
            count: windowCount,
            fixedCombinedReadStates: nil,
            tag: .tag(self.tag)
        )
        |> map { history -> (messages: [EngineMessage], isLoading: Bool, hasEarlier: Bool) in
            let view = history.0
            return (view.entries.map { EngineMessage($0.message) }, view.isLoading, view.earlierId != nil || view.holeEarlier)
        }
        |> deliverOnMainQueue
        self.viewDisposable.set(signal.start(next: { [weak self] page in
            guard let self, self.windowCount == windowCount else {
                return
            }
            self.viewWindowCount = windowCount
            self.messages = page.messages
            self.isViewLoading = page.isLoading
            self.hasEarlier = page.hasEarlier
            self.update()
        }))
    }

    private func update() {
        var state = MediaList2k17State()
        // The view's entries are oldest first.
        state.messages = self.messages.reversed()
        state.totalCount = self.tagCount
        let isFirstViewIn = self.viewWindowCount != nil
        // An empty chat is known as soon as its count says so, whatever the view still fetches.
        state.isLoading = !isFirstViewIn || (self.isViewLoading && self.messages.isEmpty && state.totalCount != 0)
        state.canLoadMore = isFirstViewIn && (self.isViewLoading || self.hasEarlier) && !self.isStalled && state.totalCount != 0
        self.currentState = state
        self.updated?()
    }
}

/// The first line of `text` with words in it, trimmed; nil for none.
private func mediaLists2k17FirstLine(_ text: String) -> String? {
    for line in text.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
    }
    return nil
}

/// `name` trimmed; nil when empty.
private func mediaLists2k17Nonempty(_ name: String?) -> String? {
    guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
        return nil
    }
    return trimmed
}

/// The post's view count, nil when Telegram does not know it.
private func mediaLists2k17ViewCount(_ message: EngineMessage) -> Int? {
    for attribute in message.attributes {
        if let attribute = attribute as? ViewCountMessageAttribute {
            return attribute.count
        }
    }
    return nil
}

/// The file's duration in whole seconds, nil when not known.
private func mediaLists2k17Duration(_ file: TelegramMediaFile) -> Int? {
    guard let duration = file.duration, duration > 0.0 else {
        return nil
    }
    return Int(duration.rounded())
}

// MARK: - Videos

/// A video's row.
struct VideoList2k17Item {
    let message: EngineMessage
    let file: TelegramMediaFile
    /// The post's text's first line (an album's text, which one of its messages carries), else the file's name, else
    /// «Видео».
    let title: String
    /// The title's words, for the search (friendsScreen2k17SearchWords).
    let searchWords: [String]
    /// The duration in seconds, nil when not known.
    let duration: Int?
    /// The post's views, nil when not known.
    let viewCount: Int?
    /// The video is under a spoiler: its thumbnail is blurred.
    let hasSpoiler: Bool
    /// The picture's size, for the thumbnail's crop.
    let dimensions: CGSize?
}

/// The video file of a message: a video that is not a GIF, a round video or a sticker.
private func videoList2k17File(_ message: EngineMessage) -> TelegramMediaFile? {
    for media in message.engineMedia {
        if case let .file(file) = media, file.isVideo, !file.isInstantVideo, !file.isAnimated, !file.isVideoSticker {
            return file
        }
    }
    return nil
}

/// The rows of `messages` (newest first), in their order; a message with no video gives none.
func videoList2k17Items(messages: [EngineMessage], strings: MediaLists2k17Strings) -> [VideoList2k17Item] {
    // An album's text is on one of its messages: every video of the album takes it.
    var albumTexts: [Int64: String] = [:]
    for message in messages {
        if let groupingKey = message.groupingKey, albumTexts[groupingKey] == nil, let line = mediaLists2k17FirstLine(message.text) {
            albumTexts[groupingKey] = line
        }
    }
    var items: [VideoList2k17Item] = []
    for message in messages {
        guard let file = videoList2k17File(message) else {
            continue
        }
        var title = mediaLists2k17FirstLine(message.text)
        if title == nil, let groupingKey = message.groupingKey {
            title = albumTexts[groupingKey]
        }
        let resolvedTitle = title ?? mediaLists2k17Nonempty(file.fileName) ?? strings.untitledVideo
        items.append(VideoList2k17Item(
            message: message,
            file: file,
            title: resolvedTitle,
            searchWords: friendsScreen2k17SearchWords(resolvedTitle),
            duration: mediaLists2k17Duration(file),
            viewCount: mediaLists2k17ViewCount(message),
            hasSpoiler: message.attributes.contains(where: { $0 is MediaSpoilerMessageAttribute }),
            dimensions: file.dimensions?.cgSize
        ))
    }
    return items
}

/// Whether every word of the query begins a word of the video's title. An empty query matches every video.
func videoList2k17Matches(_ item: VideoList2k17Item, queryWords: [String]) -> Bool {
    for queryWord in queryWords {
        if !item.searchWords.contains(where: { $0.hasPrefix(queryWord) }) {
            return false
        }
    }
    return true
}

// MARK: - Music

/// A track's row.
struct MusicList2k17Item {
    let message: EngineMessage
    let file: TelegramMediaFile
    /// The file's title, else its name, else «Аудиозапись».
    let title: String
    /// The file's performer, nil when it has none.
    let performer: String?
    /// The duration in seconds, nil when not known.
    let duration: Int?
}

/// The rows of `messages` (newest first), in their order; a message with no music file gives none.
func musicList2k17Items(messages: [EngineMessage], strings: MediaLists2k17Strings) -> [MusicList2k17Item] {
    var items: [MusicList2k17Item] = []
    for message in messages {
        var musicFile: TelegramMediaFile?
        for media in message.engineMedia {
            if case let .file(file) = media, file.isMusic {
                musicFile = file
                break
            }
        }
        guard let file = musicFile else {
            continue
        }
        var title: String?
        var performer: String?
        for attribute in file.attributes {
            if case let .Audio(_, _, audioTitle, audioPerformer, _) = attribute {
                title = mediaLists2k17Nonempty(audioTitle)
                performer = mediaLists2k17Nonempty(audioPerformer)
                break
            }
        }
        items.append(MusicList2k17Item(
            message: message,
            file: file,
            title: title ?? mediaLists2k17Nonempty(file.fileName) ?? strings.untitledTrack,
            performer: performer,
            duration: mediaLists2k17Duration(file)
        ))
    }
    return items
}

/// What Telegram's music player has of the channel's tracks: the track, and whether it plays.
struct MusicList2k17Playback: Equatable {
    let messageId: EngineMessage.Id
    let isPlaying: Bool
}

/// The music player's track while it is one of `peerId`'s messages, for the account of `context`; nil otherwise.
func musicList2k17Playback(context: AccountContext, peerId: EnginePeer.Id) -> Signal<MusicList2k17Playback?, NoError> {
    let accountId = context.account.id
    return context.sharedContext.mediaManager.musicMediaPlayerState
    |> map { value -> MusicList2k17Playback? in
        guard let value, value.0.id == accountId, value.2 == .music, case let .state(state) = value.1 else {
            return nil
        }
        guard let itemId = state.item.id as? PeerMessagesMediaPlaylistItemId, itemId.messageId.peerId == peerId else {
            return nil
        }
        let isPlaying: Bool
        switch state.status.status {
        case .playing:
            isPlaying = true
        case let .buffering(_, whilePlaying, _, _):
            isPlaying = whilePlaying
        case .paused:
            isPlaying = false
        }
        return MusicList2k17Playback(messageId: itemId.messageId, isPlaying: isPlaying)
    }
    |> distinctUntilChanged
}
