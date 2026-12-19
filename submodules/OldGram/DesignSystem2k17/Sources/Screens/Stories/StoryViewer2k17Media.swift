import Foundation
import UIKit
import AVFoundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import DirectMediaImageCache

// OldGram: the picture of the 2к17 story viewer's card (StoryViewer2k17Screen): a story's photo, or its video with
// sound, and the next stories' media fetched ahead (StoryViewer2k17Preloader).
//
// A photo is Telegram's largest representation, fetched through the story and decoded once it is all in; until then
// the story's blurred inline thumbnail. A video plays from its file once the file is all in (fetched through the story
// as Telegram's viewer fetches it), through AVPlayer from a plaintext lease of the file (the media box may keep it
// encrypted), with Telegram's audio session; until then the blurred thumbnail and the video's preview picture
// (DirectMediaImageCache). Telegram's own video node (UniversalVideoNode) wants the account's Postbox, which 2к17 code
// never touches, so it is not used: the video starts when its file is in rather than streaming, which the preloader
// makes up for by fetching the next stories' files while the current one plays.

/// The media of `item` the viewer shows, as Telegram's viewer chooses it (StoryItemContentComponent): the lighter
/// alternative when there is one, unless the account prefers high quality stories (Premium's setting) or the story is
/// its own.
func storyViewer2k17Media(item: EngineStoryItem, preferHighQuality: Bool) -> EngineMedia {
    if !preferHighQuality, !item.isMy, let alternative = item.alternativeMediaList.first {
        return alternative
    }
    return item.media
}

/// What the card shows for a story's media.
enum StoryViewer2k17MediaKind: Equatable {
    case photo
    case video
    /// A live stream: Telegram's viewer plays it (the card says so and offers it).
    case liveStream
    /// Anything else (a kind this app version does not know): Telegram's viewer too.
    case unsupported

    init(_ media: EngineMedia) {
        switch media {
        case .image:
            self = .photo
        case .file:
            self = .video
        case .liveStream:
            self = .liveStream
        default:
            self = .unsupported
        }
    }
}

/// The view an AVPlayer draws into.
private final class StoryViewer2k17PlayerView: UIView {
    override class var layerClass: AnyClass {
        return AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        return self.layer as! AVPlayerLayer
    }
}

/// The card's picture: `update` shows a story's media, `setPlaying` runs or stops a video. Main thread only.
final class StoryViewer2k17MediaView: UIView {
    /// What is shown: the story and its media.
    private struct Key: Equatable {
        let storyId: EngineStoryId
        let mediaId: EngineMedia.Id?
    }

    private let context: AccountContext
    private let imageCache: DirectMediaImageCache
    /// The picture and the video, in the view itself or, for a story its author keeps from being forwarded, in the
    /// hidden-from-screenshots canvas of a secure text field (Telegram's way: StoryItemImageView).
    private let contentView: UIView
    private var captureProtectionField: UITextField?
    private let imageView: UIImageView
    private var playerView: StoryViewer2k17PlayerView?
    private var player: AVPlayer?
    private var playerItemStatusObservation: NSKeyValueObservation?
    private var playbackEndObserver: NSObjectProtocol?
    /// Gives the file's plaintext lease back.
    private var releaseLease: (() -> Void)?
    private var audioSessionDisposable: Disposable?

    private let placeholderDisposable = MetaDisposable()
    private let contentDisposable = MetaDisposable()
    private let fetchDisposable = MetaDisposable()
    private let priorityDisposable = MetaDisposable()

    private var key: Key?
    private(set) var kind: StoryViewer2k17MediaKind = .unsupported
    /// The photo is decoded, or the video is ready to play (or failed to).
    private(set) var isReady: Bool = false
    /// A video the player could not open: the viewer offers Telegram's.
    private(set) var videoFailed: Bool = false
    private var fileDuration: Double?
    private var wantsPlaying: Bool = false

    /// `isReady` changed.
    var readyUpdated: (() -> Void)?
    /// The video played to its end.
    var playbackEnded: (() -> Void)?

    init(context: AccountContext) {
        self.context = context
        self.imageCache = profileHeader2k17ImageCache(context: context)
        self.contentView = UIView()
        self.contentView.isUserInteractionEnabled = false
        self.contentView.clipsToBounds = true
        self.imageView = UIImageView()
        self.imageView.contentMode = .scaleAspectFill
        self.imageView.clipsToBounds = true

        super.init(frame: CGRect())

        self.clipsToBounds = true
        self.isUserInteractionEnabled = false
        self.addSubview(self.contentView)
        self.contentView.addSubview(self.imageView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.placeholderDisposable.dispose()
        self.contentDisposable.dispose()
        self.fetchDisposable.dispose()
        self.priorityDisposable.dispose()
        self.audioSessionDisposable?.dispose()
        self.tearDownPlayer()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        if let captureProtectionField = self.captureProtectionField {
            captureProtectionField.frame = bounds
        }
        self.contentView.frame = bounds
        self.imageView.frame = bounds
        self.playerView?.frame = bounds
    }

    /// The video's progress, 0 … 1; nil for a photo or before the video plays.
    var videoProgress: Double? {
        guard let player = self.player, let item = player.currentItem, self.isReady, !self.videoFailed else {
            return nil
        }
        var duration = item.duration.seconds
        if !duration.isFinite || duration <= 0.0 {
            duration = self.fileDuration ?? 0.0
        }
        if duration <= 0.0 {
            return nil
        }
        let time = player.currentTime().seconds
        if !time.isFinite {
            return 0.0
        }
        return max(0.0, min(1.0, time / duration))
    }

    /// Shows `media` of `item` (of `peer`) at `size`; the same story and media again change nothing.
    func update(peer: EnginePeer, item: EngineStoryItem, media: EngineMedia, size: CGSize) {
        let key = Key(storyId: EngineStoryId(peerId: peer.id, id: item.id), mediaId: media.id)
        if self.key == key {
            return
        }
        self.key = key
        self.reset()
        self.setCaptureProtected(item.isForwardingDisabled)
        self.kind = StoryViewer2k17MediaKind(media)
        if case let .file(file) = media {
            self.fileDuration = file.duration
        }

        guard let peerReference = PeerReference(peer) else {
            // Nothing can be fetched: the story runs over its empty card rather than waiting for ever.
            self.setReady()
            return
        }

        // The blurred inline thumbnail at once; a video's preview picture over it once in.
        let pixelWidth = max(1, Int(ceil(max(size.width, 1.0) * UIScreenScale)))
        let aspectRatio = size.height > 0.0 ? size.width / size.height : Tokens2k17.Stories.cardAspect
        switch self.kind {
        case .photo, .video:
            let result = self.imageCache.getImage(peer: peerReference, story: item, media: media._asMedia(), width: pixelWidth, aspectRatio: aspectRatio, possibleWidths: [pixelWidth], includeBlurred: true, synchronous: false)
            self.imageView.image = result?.blurredImage
            if self.kind == .video, let loadSignal = result?.loadSignal {
                self.placeholderDisposable.set((loadSignal
                |> deliverOnMainQueue).start(next: { [weak self] image in
                    guard let self, let image, self.key == key, !self.isReady else {
                        return
                    }
                    self.imageView.image = image
                }))
            }
        case .liveStream, .unsupported:
            break
        }

        switch media {
        case let .image(image):
            guard let representation = largestImageRepresentation(image.representations) else {
                self.setReady()
                return
            }
            let resource = EngineMediaResource(representation.resource)
            self.priorityDisposable.set(self.context.engine.resources.pushPriorityDownload(resourceId: resource.id.stringRepresentation, priority: 2))
            self.fetchDisposable.set(self.context.engine.resources.fetch(reference: .media(media: .story(peer: peerReference, id: item.id, media: image), resource: representation.resource), userLocation: .peer(peer.id), userContentType: .story).start())
            self.contentDisposable.set((self.context.engine.resources.data(resource: resource)
            |> filter { $0.isComplete }
            |> take(1)
            |> deliverOn(Queue.concurrentDefaultQueue())
            |> map { data -> UIImage? in
                guard let bytes = data.read(), let image = UIImage(data: bytes) else {
                    return nil
                }
                return image.preparingForDisplay() ?? image
            }
            |> deliverOnMainQueue).start(next: { [weak self] image in
                guard let self, self.key == key else {
                    return
                }
                if let image {
                    self.imageView.image = image
                }
                self.setReady()
            }))
        case let .file(file):
            let fileReference = FileMediaReference.story(peer: peerReference, id: item.id, media: file)
            let resource = EngineMediaResource(file.resource)
            self.priorityDisposable.set(self.context.engine.resources.pushPriorityDownload(resourceId: resource.id.stringRepresentation, priority: 2))
            self.fetchDisposable.set(self.context.engine.resources.fetch(reference: fileReference.resourceReference(file.resource), userLocation: .peer(peer.id), userContentType: .story).start())
            // The file once it is all in, as a plaintext file AVPlayer can open (the name gives it its type).
            self.contentDisposable.set((self.context.engine.resources.data(resource: resource)
            |> filter { $0.isComplete }
            |> take(1)
            |> deliverOn(Queue.concurrentDefaultQueue())
            |> map { data -> (path: String, release: () -> Void)? in
                guard let lease = data.lease(fileName: "story.mp4") else {
                    return nil
                }
                return (lease.path, {
                    lease.release()
                })
            }
            |> deliverOnMainQueue).start(next: { [weak self] result in
                guard let self, self.key == key else {
                    result?.release()
                    return
                }
                guard let result else {
                    self.videoFailed = true
                    self.setReady()
                    return
                }
                self.setUpPlayer(path: result.path, release: result.release)
            }))
        default:
            break
        }
    }

    /// Runs (true) or stops a video; a photo has nothing to run.
    func setPlaying(_ playing: Bool) {
        self.wantsPlaying = playing
        self.applyPlaying()
    }

    /// The video back to its start.
    func rewind() {
        self.player?.seek(to: .zero)
    }

    /// Drops what is shown (the viewer closes).
    func clear() {
        self.key = nil
        self.reset()
        self.imageView.image = nil
    }

    /// Moves the picture into a secure text field's canvas (left out of screenshots and recordings) or back.
    private func setCaptureProtected(_ isProtected: Bool) {
        if isProtected == (self.captureProtectionField != nil) {
            return
        }
        if isProtected {
            let field = UITextField(frame: self.bounds)
            field.isSecureTextEntry = true
            field.isUserInteractionEnabled = false
            guard let canvas = field.layer.sublayers?.first else {
                // No canvas on this system: the picture stays as it is.
                return
            }
            self.captureProtectionField = field
            self.contentView.removeFromSuperview()
            self.layer.addSublayer(field.layer)
            canvas.addSublayer(self.contentView.layer)
        } else if let field = self.captureProtectionField {
            self.captureProtectionField = nil
            self.contentView.layer.removeFromSuperlayer()
            field.layer.removeFromSuperlayer()
            self.addSubview(self.contentView)
        }
        self.setNeedsLayout()
    }

    private func reset() {
        self.placeholderDisposable.set(nil)
        self.contentDisposable.set(nil)
        self.fetchDisposable.set(nil)
        self.priorityDisposable.set(nil)
        self.tearDownPlayer()
        self.isReady = false
        self.videoFailed = false
        self.fileDuration = nil
    }

    private func setReady() {
        if self.isReady {
            return
        }
        self.isReady = true
        self.applyPlaying()
        self.readyUpdated?()
    }

    private func setUpPlayer(path: String, release: @escaping () -> Void) {
        self.tearDownPlayer()
        self.releaseLease = release

        let playerItem = AVPlayerItem(url: URL(fileURLWithPath: path))
        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = false
        self.player = player

        let playerView = StoryViewer2k17PlayerView()
        playerView.isUserInteractionEnabled = false
        playerView.playerLayer.videoGravity = .resizeAspectFill
        playerView.playerLayer.player = player
        playerView.frame = self.bounds
        self.playerView = playerView
        self.contentView.addSubview(playerView)

        self.playerItemStatusObservation = playerItem.observe(\.status, options: [.initial, .new], changeHandler: { [weak self] item, _ in
            let status = item.status
            DispatchQueue.main.async {
                guard let self, self.player?.currentItem === item else {
                    return
                }
                switch status {
                case .readyToPlay:
                    self.setReady()
                case .failed:
                    self.videoFailed = true
                    self.playerView?.isHidden = true
                    self.setReady()
                default:
                    break
                }
            }
        })
        self.playbackEndObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: playerItem, queue: .main, using: { [weak self] _ in
            self?.playbackEnded?()
        })
    }

    private func tearDownPlayer() {
        if let playbackEndObserver = self.playbackEndObserver {
            NotificationCenter.default.removeObserver(playbackEndObserver)
            self.playbackEndObserver = nil
        }
        self.playerItemStatusObservation?.invalidate()
        self.playerItemStatusObservation = nil
        self.player?.pause()
        self.player = nil
        self.playerView?.playerLayer.player = nil
        self.playerView?.removeFromSuperview()
        self.playerView = nil
        self.releaseLease?()
        self.releaseLease = nil
    }

    private func applyPlaying() {
        guard let player = self.player, self.isReady, !self.videoFailed else {
            return
        }
        if self.wantsPlaying {
            // Telegram's audio session for the sound, as its viewer begins a story: ambient (the ring/silent switch
            // decides, other apps' audio goes on).
            // Taken away (a call, Telegram's player), the video stops; the next play asks for the session again.
            if self.audioSessionDisposable == nil {
                self.audioSessionDisposable = self.context.sharedContext.mediaManager.audioSession.push(audioSessionType: .ambient, activate: { _ in
                }, deactivate: { [weak self] _ in
                    Queue.mainQueue().async {
                        guard let self else {
                            return
                        }
                        self.audioSessionDisposable?.dispose()
                        self.audioSessionDisposable = nil
                        self.player?.pause()
                    }
                    return .complete()
                })
            }
            if player.rate == 0.0 {
                player.play()
            }
        } else if player.rate != 0.0 {
            player.pause()
        }
    }
}

/// The next stories' media fetched ahead while one plays: a photo's largest representation, a video's whole file.
/// Main thread only.
final class StoryViewer2k17Preloader {
    private let context: AccountContext
    private var disposables: [String: Disposable] = [:]

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        for (_, disposable) in self.disposables {
            disposable.dispose()
        }
    }

    /// Fetches these media (of these stories of these peers) and stops fetching any others.
    func update(items: [(peer: EnginePeer, item: EngineStoryItem, media: EngineMedia)]) {
        var wanted: [String: () -> Disposable] = [:]
        for (peer, item, media) in items {
            guard let peerReference = PeerReference(peer) else {
                continue
            }
            let context = self.context
            switch media {
            case let .image(image):
                if let representation = largestImageRepresentation(image.representations) {
                    let id = EngineMediaResource(representation.resource).id.stringRepresentation
                    wanted[id] = {
                        return context.engine.resources.fetch(reference: .media(media: .story(peer: peerReference, id: item.id, media: image), resource: representation.resource), userLocation: .peer(peer.id), userContentType: .story).start()
                    }
                }
            case let .file(file):
                let id = EngineMediaResource(file.resource).id.stringRepresentation
                wanted[id] = {
                    return context.engine.resources.fetch(reference: FileMediaReference.story(peer: peerReference, id: item.id, media: file).resourceReference(file.resource), userLocation: .peer(peer.id), userContentType: .story).start()
                }
            default:
                break
            }
        }
        for id in Array(self.disposables.keys) where wanted[id] == nil {
            self.disposables.removeValue(forKey: id)?.dispose()
        }
        for (id, start) in wanted where self.disposables[id] == nil {
            self.disposables[id] = start()
        }
    }
}
