import Foundation
import UIKit
import AVFoundation
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import DirectMediaImageCache
import StoryContainerScreen

// OldGram: the picture of the 2к17 story viewer's card (StoryViewer2k17Screen): a story's photo, or its video with
// sound, and the next stories' media fetched ahead (StoryViewer2k17Preloader).
//
// A photo shows the best of its representations that is in at once (the cache's, read off the main queue), then a
// middle-sized one (fetched first, it is in quickly) and the largest; the story runs once the largest is in, or
// Tokens2k17.Stories.partialPhotoDelay after a smaller one, which the largest replaces as it comes. Until then the
// story's blurred inline thumbnail. A video streams: AVPlayer reads its file from Telegram's media box as it downloads
// (StoryViewer2k17VideoLoader, a resource loader serving the bytes the media box has, each range it asks for fetched
// first), the whole file downloading from its start meanwhile. A file that is all in already (or comes in before the
// stream starts, or after the stream failed) plays from a plaintext lease of it instead (the media box may keep it
// encrypted). Until the video plays, the blurred thumbnail and the video's preview picture (DirectMediaImageCache).
// Telegram's own video node (UniversalVideoNode) wants the account's Postbox, which 2к17 code never touches, so it is
// not used. Every wait is bounded: a picture or a video that is not in after Tokens2k17.Stories.loadTimeout, or a video
// that stalls that long, says so on the card and offers Telegram's viewer (`loadFailed`), while it goes on loading and
// runs if it comes in after all.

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
    /// Anything else (a kind this app version does not know, a video no player here opens): Telegram's viewer too.
    case unsupported
    /// A photo or a video that has not come in within Tokens2k17.Stories.loadTimeout (or a video stalled that long): the
    /// card says so and offers Telegram's viewer; it is still being loaded.
    case failed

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

/// A story video's bytes for AVPlayer, from Telegram's media box as they download: AVPlayer's requests (a custom URL
/// scheme) are answered chunk by chunk, each chunk fetched first (maximum priority) and handed over once it is in.
/// Everything runs on `queue`, the resource loader's.
private final class StoryViewer2k17VideoLoader: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "oldgram-story2k17"
    /// The bytes handed to AVPlayer at a time.
    private static let chunkSize: Int64 = 512 * 1024

    private final class Request {
        let loadingRequest: AVAssetResourceLoadingRequest
        var offset: Int64
        let end: Int64
        let dataDisposable = MetaDisposable()
        let fetchDisposable = MetaDisposable()

        init(loadingRequest: AVAssetResourceLoadingRequest, offset: Int64, end: Int64) {
            self.loadingRequest = loadingRequest
            self.offset = offset
            self.end = end
        }

        func dispose() {
            self.dataDisposable.dispose()
            self.fetchDisposable.dispose()
        }
    }

    let queue = Queue(name: "org.oldgram.StoryViewer2k17VideoLoader")
    private let engine: TelegramEngine
    private let reference: MediaResourceReference
    private let resource: EngineMediaResource
    private let size: Int64
    private let contentType: String
    private let userLocation: MediaResourceUserLocation
    private var requests: [ObjectIdentifier: Request] = [:]
    private var isInvalidated = false

    init(engine: TelegramEngine, reference: MediaResourceReference, size: Int64, mimeType: String, userLocation: MediaResourceUserLocation) {
        self.engine = engine
        self.reference = reference
        self.resource = EngineMediaResource(reference.resource)
        self.size = size
        self.contentType = mimeType.lowercased() == "video/quicktime" ? AVFileType.mov.rawValue : AVFileType.mp4.rawValue
        self.userLocation = userLocation

        super.init()
    }

    /// The URL AVPlayer opens: this loader's scheme, the type in its extension.
    var url: URL {
        let fileExtension = self.contentType == AVFileType.mov.rawValue ? "mov" : "mp4"
        let name = String(UInt64(bitPattern: Int64(self.resource.id.stringRepresentation.hashValue)))
        return URL(string: "\(StoryViewer2k17VideoLoader.scheme)://story/\(name).\(fileExtension)")!
    }

    /// Stops answering: every request still open fails, and nothing more is fetched for them.
    func invalidate() {
        self.queue.async {
            self.isInvalidated = true
            let requests = self.requests
            self.requests.removeAll()
            for (_, request) in requests {
                request.dispose()
                if !request.loadingRequest.isFinished && !request.loadingRequest.isCancelled {
                    request.loadingRequest.finishLoading(with: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError, userInfo: nil))
                }
            }
        }
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        if self.isInvalidated {
            return false
        }
        if let informationRequest = loadingRequest.contentInformationRequest {
            informationRequest.contentType = self.contentType
            informationRequest.contentLength = self.size
            informationRequest.isByteRangeAccessSupported = true
        }
        guard let dataRequest = loadingRequest.dataRequest else {
            loadingRequest.finishLoading()
            return true
        }
        let start = max(0, dataRequest.currentOffset != 0 ? dataRequest.currentOffset : dataRequest.requestedOffset)
        let end: Int64
        if dataRequest.requestsAllDataToEndOfResource {
            end = self.size
        } else {
            end = min(self.size, dataRequest.requestedOffset + Int64(dataRequest.requestedLength))
        }
        if start >= end {
            loadingRequest.finishLoading()
            return true
        }
        let request = Request(loadingRequest: loadingRequest, offset: start, end: end)
        self.requests[ObjectIdentifier(loadingRequest)] = request
        self.serveNextChunk(request)
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        self.requests.removeValue(forKey: ObjectIdentifier(loadingRequest))?.dispose()
    }

    /// The request's next chunk: fetched ahead of the rest of the file, handed over once it is all in, then the next.
    private func serveNextChunk(_ request: Request) {
        let id = ObjectIdentifier(request.loadingRequest)
        let chunkEnd = min(request.end, request.offset + StoryViewer2k17VideoLoader.chunkSize)
        let range = request.offset ..< chunkEnd
        request.fetchDisposable.set(self.engine.resources.fetch(reference: self.reference, userLocation: self.userLocation, userContentType: .story, range: (range, .maximum)).start())
        request.dataDisposable.set((self.engine.resources.rangeData(resource: self.resource, size: self.size, range: range)
        |> deliverOn(self.queue)).start(next: { [weak self, weak request] data, isComplete in
            guard let self, let request, isComplete, self.requests[id] === request else {
                return
            }
            if request.loadingRequest.isCancelled || request.loadingRequest.isFinished {
                self.requests.removeValue(forKey: id)?.dispose()
                return
            }
            if !data.isEmpty {
                request.loadingRequest.dataRequest?.respond(with: data)
            }
            request.offset = data.isEmpty ? request.end : request.offset + Int64(data.count)
            if request.offset >= request.end {
                self.requests.removeValue(forKey: id)?.dispose()
                request.loadingRequest.finishLoading()
            } else {
                self.serveNextChunk(request)
            }
        }))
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
    /// The stream's loader while the video streams; nil for a video played from its whole file.
    private var videoLoader: StoryViewer2k17VideoLoader?
    private var playerObservations: [NSKeyValueObservation] = []
    private var playbackEndObserver: NSObjectProtocol?
    /// Gives the file's plaintext lease back.
    private var releaseLease: (() -> Void)?
    private var audioSessionDisposable: Disposable?

    private let placeholderDisposable = MetaDisposable()
    private let contentDisposable = MetaDisposable()
    private let fetchDisposable = MetaDisposable()
    private let mediumFetchDisposable = MetaDisposable()
    private let priorityDisposable = MetaDisposable()

    private var key: Key?
    private(set) var kind: StoryViewer2k17MediaKind = .unsupported
    /// The story can run: its photo is in (the largest representation, or a smaller one for a while), its video is
    /// ready to play (or no player opened it).
    private(set) var isReady: Bool = false
    /// A video no player could open: the viewer offers Telegram's.
    private(set) var videoFailed: Bool = false
    /// The video should play and waits for its data.
    private(set) var isWaiting: Bool = false
    /// Nothing came in within Tokens2k17.Stories.loadTimeout, or the video stalled that long: the viewer offers
    /// Telegram's. Loading goes on, and the story runs if it comes in after all.
    private(set) var loadFailed: Bool = false
    private var fileDuration: Double?
    private var wantsPlaying: Bool = false
    /// The stream failed: the video plays once its whole file is in.
    private var streamFailed: Bool = false
    /// The video's file.
    private var videoResource: EngineMediaResource?
    /// The photo's picture shown, by its pixel count (0: the blurred thumbnail), and its largest representation's.
    private var shownPixelCount: Int64 = 0
    private var fullPixelCount: Int64 = 0
    /// The load timeout (nothing in yet), then the stall timeout (a video waiting while it should play).
    private var loadTimer: SwiftSignalKit.Timer?
    private var stallTimer: SwiftSignalKit.Timer?
    /// A smaller picture of the photo is shown: the story runs on it after Tokens2k17.Stories.partialPhotoDelay.
    private var partialPhotoTimer: SwiftSignalKit.Timer?

    /// `isReady`, `isWaiting`, `loadFailed` or `videoFailed` changed.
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
        self.mediumFetchDisposable.dispose()
        self.priorityDisposable.dispose()
        self.audioSessionDisposable?.dispose()
        self.loadTimer?.invalidate()
        self.stallTimer?.invalidate()
        self.partialPhotoTimer?.invalidate()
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

    /// The story is not in yet (or its video waits for data), and it has not been given up on: the spinner.
    var isLoading: Bool {
        if self.loadFailed || self.videoFailed {
            return false
        }
        if self.kind == .photo && self.shownPixelCount > 0 {
            // A picture of it is shown (the largest one is still coming).
            return false
        }
        return !self.isReady || self.isWaiting
    }

    /// The story's time runs: its picture is in, or its video plays.
    var isRunning: Bool {
        return self.isReady && !self.isWaiting && !self.loadFailed && !self.videoFailed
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
        self.imageView.image = nil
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
                    guard let self, let image, self.key == key, self.playerView == nil || self.playerView?.isHidden == true else {
                        return
                    }
                    self.imageView.image = image
                }))
            }
            self.startLoadTimer()
        case .liveStream, .unsupported, .failed:
            break
        }

        switch media {
        case let .image(image):
            self.loadPhoto(image, peer: peer, peerReference: peerReference, storyId: item.id, key: key)
        case let .file(file):
            self.loadVideo(file, peer: peer, peerReference: peerReference, storyId: item.id, key: key)
        default:
            break
        }
    }

    /// Runs (true) or stops a video; a photo has nothing to run.
    func setPlaying(_ playing: Bool) {
        self.wantsPlaying = playing
        self.applyPlaying()
        self.updateWaiting()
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

    // MARK: - The photo

    /// Every representation of a fair size already in shows as soon as it is read, a better one replacing it; the
    /// largest and a middle-sized one are fetched (the middle one is in quickly). The story runs once the largest is in,
    /// or a while after a smaller one.
    private func loadPhoto(_ image: TelegramMediaImage, peer: EnginePeer, peerReference: PeerReference, storyId: Int32, key: Key) {
        guard let largest = largestImageRepresentation(image.representations) else {
            self.setReady()
            return
        }
        let pixelCount: (TelegramMediaImageRepresentation) -> Int64 = { representation in
            return Int64(representation.dimensions.width) * Int64(representation.dimensions.height)
        }
        self.fullPixelCount = pixelCount(largest)
        let engine = self.context.engine
        let fetchReference: (TelegramMediaImageRepresentation) -> MediaResourceReference = { representation in
            return .media(media: .story(peer: peerReference, id: storyId, media: image), resource: representation.resource)
        }
        self.priorityDisposable.set(engine.resources.pushPriorityDownload(resourceId: EngineMediaResource(largest.resource).id.stringRepresentation, priority: 2))
        self.fetchDisposable.set(engine.resources.fetch(reference: fetchReference(largest), userLocation: .peer(peer.id), userContentType: .story).start())
        // The middle one: the smallest at least Tokens2k17.Stories.mediumPhotoSide on its longer side, if it is not the
        // largest.
        let mediumSide = Int32(Tokens2k17.Stories.mediumPhotoSide)
        let medium = image.representations
            .filter { max($0.dimensions.width, $0.dimensions.height) >= mediumSide && pixelCount($0) < pixelCount(largest) }
            .min(by: { pixelCount($0) < pixelCount($1) })
        if let medium {
            self.mediumFetchDisposable.set(engine.resources.fetch(reference: fetchReference(medium), userLocation: .peer(peer.id), userContentType: .story).start())
        }

        let minimumSide = Int32(Tokens2k17.Stories.minimumPhotoSide)
        let disposables = DisposableSet()
        for representation in image.representations where max(representation.dimensions.width, representation.dimensions.height) >= minimumSide || representation == largest {
            let count = pixelCount(representation)
            disposables.add((engine.resources.data(resource: EngineMediaResource(representation.resource))
            |> filter { $0.isComplete }
            |> take(1)
            |> deliverOn(Queue.concurrentDefaultQueue())
            |> map { data -> UIImage? in
                guard let bytes = data.read(), let image = UIImage(data: bytes) else {
                    return nil
                }
                return image.preparingForDisplay() ?? image
            }
            |> deliverOnMainQueue).start(next: { [weak self] decoded in
                guard let self, self.key == key else {
                    return
                }
                self.photoDecoded(decoded, pixelCount: count)
            }))
        }
        self.contentDisposable.set(disposables)
    }

    private func photoDecoded(_ image: UIImage?, pixelCount: Int64) {
        let isFull = pixelCount >= self.fullPixelCount
        guard let image else {
            // The largest one does not decode: the story runs on what it shows rather than waiting for ever.
            if isFull {
                self.setReady()
            }
            return
        }
        if pixelCount > self.shownPixelCount {
            self.shownPixelCount = pixelCount
            self.imageView.image = image
        }
        if isFull {
            self.setReady()
        } else if !self.isReady && self.partialPhotoTimer == nil {
            let timer = SwiftSignalKit.Timer(timeout: Tokens2k17.Stories.partialPhotoDelay, repeat: false, completion: { [weak self] in
                guard let self else {
                    return
                }
                self.partialPhotoTimer = nil
                self.setReady()
            }, queue: Queue.mainQueue())
            self.partialPhotoTimer = timer
            timer.start()
            // A picture is on the card: no spinner, and the wait is no longer a failure.
            self.loadFailed = false
            self.readyUpdated?()
        }
    }

    // MARK: - The video

    /// Streams the video while its whole file downloads; plays the whole file instead once it is in before the stream
    /// starts (a cached file), or after the stream failed.
    private func loadVideo(_ file: TelegramMediaFile, peer: EnginePeer, peerReference: PeerReference, storyId: Int32, key: Key) {
        let engine = self.context.engine
        let resourceReference = FileMediaReference.story(peer: peerReference, id: storyId, media: file).resourceReference(file.resource)
        let resource = EngineMediaResource(file.resource)
        self.priorityDisposable.set(engine.resources.pushPriorityDownload(resourceId: resource.id.stringRepresentation, priority: 2))
        // The whole file, from its start: the stream reads it as it comes in, and it is kept for the next time.
        self.fetchDisposable.set(engine.resources.fetch(reference: resourceReference, userLocation: .peer(peer.id), userContentType: .story).start())

        if let size = file.size, size > 0 {
            let loader = StoryViewer2k17VideoLoader(engine: engine, reference: resourceReference, size: size, mimeType: file.mimeType, userLocation: .peer(peer.id))
            let asset = AVURLAsset(url: loader.url)
            asset.resourceLoader.setDelegate(loader, queue: loader.queue.queue)
            self.setUpPlayer(item: AVPlayerItem(asset: asset), loader: loader, release: nil)
        }

        self.videoResource = resource
        self.subscribeWholeFile(key: key)
    }

    /// The file once it is all in: unless the stream plays already, a plaintext lease of it (the name gives AVPlayer its
    /// type), made off the main queue, plays it.
    private func subscribeWholeFile(key: Key) {
        guard let resource = self.videoResource else {
            return
        }
        self.contentDisposable.set((self.context.engine.resources.data(resource: resource)
        |> filter { $0.isComplete }
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] data in
            guard let self, self.key == key else {
                return
            }
            if self.isStreamPlaying {
                return
            }
            Queue.concurrentDefaultQueue().async { [weak self] in
                let lease = data.lease(fileName: "story.mp4")
                Queue.mainQueue().async { [weak self] in
                    guard let self, self.key == key, !self.isStreamPlaying else {
                        lease?.release()
                        return
                    }
                    self.wholeFileLoaded(lease.map { lease in
                        return (lease.path, {
                            lease.release()
                        })
                    })
                }
            }
        }))
    }

    /// The stream is ready to play and has not failed: the whole file is not needed for playing.
    private var isStreamPlaying: Bool {
        return self.videoLoader != nil && self.player != nil && self.isReady && !self.streamFailed
    }

    private func wholeFileLoaded(_ result: (path: String, release: () -> Void)?) {
        guard let result else {
            if self.videoLoader == nil || self.player == nil {
                self.videoFailed = true
                self.setReady()
            }
            return
        }
        let playerItem = AVPlayerItem(url: URL(fileURLWithPath: result.path))
        self.setUpPlayer(item: playerItem, loader: nil, release: result.release)
    }

    private func setUpPlayer(item playerItem: AVPlayerItem, loader: StoryViewer2k17VideoLoader?, release: (() -> Void)?) {
        self.tearDownPlayer()
        self.releaseLease = release
        self.videoLoader = loader

        let player = AVPlayer(playerItem: playerItem)
        player.actionAtItemEnd = .pause
        // A stream waits for enough data before it plays (and after a stall), which `updateWaiting` shortens; a local
        // file plays at once.
        player.automaticallyWaitsToMinimizeStalling = loader != nil
        self.player = player

        let playerView = StoryViewer2k17PlayerView()
        playerView.isUserInteractionEnabled = false
        playerView.isHidden = true
        playerView.playerLayer.videoGravity = .resizeAspectFill
        playerView.playerLayer.player = player
        playerView.frame = self.bounds
        self.playerView = playerView
        self.contentView.addSubview(playerView)

        let isStream = loader != nil
        self.playerObservations.append(playerItem.observe(\.status, options: [.initial, .new], changeHandler: { [weak self] item, _ in
            let status = item.status
            DispatchQueue.main.async {
                guard let self, self.player?.currentItem === item else {
                    return
                }
                switch status {
                case .readyToPlay:
                    self.playerView?.isHidden = false
                    self.setReady()
                case .failed:
                    self.playerFailed(isStream: isStream)
                default:
                    break
                }
            }
        }))
        self.playerObservations.append(player.observe(\.timeControlStatus, options: [.new], changeHandler: { [weak self] player, _ in
            DispatchQueue.main.async {
                guard let self, self.player === player else {
                    return
                }
                self.updateWaiting()
            }
        }))
        self.playerObservations.append(playerItem.observe(\.loadedTimeRanges, options: [.new], changeHandler: { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self, self.player?.currentItem === item else {
                    return
                }
                self.updateWaiting()
            }
        }))
        self.playbackEndObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: playerItem, queue: .main, using: { [weak self] _ in
            self?.playbackEnded?()
        })
        self.applyPlaying()
    }

    /// The stream failed: the whole file (its download goes on) plays once it is in. The whole file failed: no player
    /// here opens it.
    private func playerFailed(isStream: Bool) {
        self.tearDownPlayer()
        if isStream {
            self.streamFailed = true
            self.isReady = false
            self.updateWaiting()
            self.startLoadTimer()
            if let key = self.key {
                // Read again: the whole file may be in already, its first answer let go while the stream played.
                self.subscribeWholeFile(key: key)
            }
            self.readyUpdated?()
        } else {
            self.videoFailed = true
            self.setReady()
        }
    }

    /// Whether the video waits for its data while it should play; a stream that has some seconds in waits no longer
    /// (AVPlayer's own wait may ask for much more). A wait that lasts Tokens2k17.Stories.loadTimeout is a failure, which
    /// ends as the video plays again.
    private func updateWaiting() {
        var isWaiting = false
        if let player = self.player, self.isReady, !self.videoFailed {
            if self.wantsPlaying && player.timeControlStatus == .waitingToPlayAtSpecifiedRate {
                isWaiting = true
                if self.videoLoader != nil, let item = player.currentItem, self.hasStreamBuffer(player: player, item: item) {
                    player.playImmediately(atRate: 1.0)
                    isWaiting = false
                }
            }
            if player.timeControlStatus == .playing {
                self.setLoadFailed(false)
            }
        }
        if self.isWaiting != isWaiting {
            self.isWaiting = isWaiting
            if isWaiting {
                self.startStallTimer()
            } else {
                self.stallTimer?.invalidate()
                self.stallTimer = nil
            }
            self.readyUpdated?()
        }
    }

    /// The stream has Tokens2k17.Stories.streamStartBuffer seconds in from where it is, or all of the rest.
    private func hasStreamBuffer(player: AVPlayer, item: AVPlayerItem) -> Bool {
        let current = player.currentTime().seconds
        guard current.isFinite else {
            return false
        }
        var bufferedEnd = current
        for value in item.loadedTimeRanges {
            let range = value.timeRangeValue
            let start = range.start.seconds
            let end = (range.start + range.duration).seconds
            if start.isFinite && end.isFinite && start <= current + 0.1 && end > bufferedEnd {
                bufferedEnd = end
            }
        }
        let duration = item.duration.seconds.isFinite ? item.duration.seconds : (self.fileDuration ?? 0.0)
        if duration > 0.0 && bufferedEnd >= duration - 0.1 {
            return true
        }
        return bufferedEnd - current >= Tokens2k17.Stories.streamStartBuffer
    }

    // MARK: - States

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
        self.mediumFetchDisposable.set(nil)
        self.priorityDisposable.set(nil)
        self.loadTimer?.invalidate()
        self.loadTimer = nil
        self.stallTimer?.invalidate()
        self.stallTimer = nil
        self.partialPhotoTimer?.invalidate()
        self.partialPhotoTimer = nil
        self.tearDownPlayer()
        self.isReady = false
        self.isWaiting = false
        self.loadFailed = false
        self.videoFailed = false
        self.streamFailed = false
        self.videoResource = nil
        self.fileDuration = nil
        self.shownPixelCount = 0
        self.fullPixelCount = 0
    }

    private func setReady() {
        self.partialPhotoTimer?.invalidate()
        self.partialPhotoTimer = nil
        self.loadTimer?.invalidate()
        self.loadTimer = nil
        self.loadFailed = false
        if self.isReady {
            self.readyUpdated?()
            return
        }
        self.isReady = true
        self.applyPlaying()
        self.updateWaiting()
        self.readyUpdated?()
    }

    private func setLoadFailed(_ loadFailed: Bool) {
        if self.loadFailed == loadFailed {
            return
        }
        self.loadFailed = loadFailed
        self.readyUpdated?()
    }

    /// Nothing in within Tokens2k17.Stories.loadTimeout: a failure, unless a picture is shown by then.
    private func startLoadTimer() {
        self.loadTimer?.invalidate()
        let timer = SwiftSignalKit.Timer(timeout: Tokens2k17.Stories.loadTimeout, repeat: false, completion: { [weak self] in
            guard let self else {
                return
            }
            self.loadTimer = nil
            if !self.isReady && self.shownPixelCount == 0 {
                self.setLoadFailed(true)
            }
        }, queue: Queue.mainQueue())
        self.loadTimer = timer
        timer.start()
    }

    private func startStallTimer() {
        self.stallTimer?.invalidate()
        let timer = SwiftSignalKit.Timer(timeout: Tokens2k17.Stories.loadTimeout, repeat: false, completion: { [weak self] in
            guard let self else {
                return
            }
            self.stallTimer = nil
            if self.isWaiting {
                self.setLoadFailed(true)
            }
        }, queue: Queue.mainQueue())
        self.stallTimer = timer
        timer.start()
    }

    private func tearDownPlayer() {
        if let playbackEndObserver = self.playbackEndObserver {
            NotificationCenter.default.removeObserver(playbackEndObserver)
            self.playbackEndObserver = nil
        }
        for observation in self.playerObservations {
            observation.invalidate()
        }
        self.playerObservations = []
        self.player?.pause()
        self.player = nil
        self.playerView?.playerLayer.player = nil
        self.playerView?.removeFromSuperview()
        self.playerView = nil
        self.videoLoader?.invalidate()
        self.videoLoader = nil
        self.releaseLease?()
        self.releaseLease = nil
    }

    private func applyPlaying() {
        guard let player = self.player, self.isReady, !self.videoFailed else {
            return
        }
        if self.wantsPlaying {
            // Telegram's audio session for the sound, as its viewer begins a story: ambient (the ring/silent switch
            // decides, other apps' audio goes on). Taken away (a call, Telegram's player), the video goes on without its
            // sound rather than stopping for good; the next story asks for the session again.
            if self.audioSessionDisposable == nil {
                player.isMuted = false
                self.audioSessionDisposable = self.context.sharedContext.mediaManager.audioSession.push(audioSessionType: .ambient, activate: { _ in
                }, deactivate: { [weak self] _ in
                    Queue.mainQueue().async {
                        guard let self else {
                            return
                        }
                        self.audioSessionDisposable?.dispose()
                        self.audioSessionDisposable = nil
                        self.player?.isMuted = true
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

/// The next stories' media fetched ahead while one plays, as Telegram's viewer fetches them (preloadStoryMedia): a
/// photo's largest representation, a video's preview and the start of its file. Main thread only.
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
        var wanted: [String: StoryPreloadInfo] = [:]
        for (index, entry) in items.enumerated() {
            guard let peerReference = PeerReference(entry.peer), let mediaId = entry.media.id else {
                continue
            }
            let id = "\(entry.peer.id.toInt64())-\(entry.item.id)-\(mediaId.namespace)-\(mediaId.id)"
            wanted[id] = StoryPreloadInfo(peer: peerReference, storyId: entry.item.id, media: entry.media, reactions: [], priority: .top(position: index))
        }
        for id in Array(self.disposables.keys) where wanted[id] == nil {
            self.disposables.removeValue(forKey: id)?.dispose()
        }
        for (id, info) in wanted where self.disposables[id] == nil {
            self.disposables[id] = preloadStoryMedia(context: self.context, info: info).start()
        }
    }
}
