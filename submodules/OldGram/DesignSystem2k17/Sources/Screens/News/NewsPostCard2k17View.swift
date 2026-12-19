import Foundation
import UIKit
import CoreText
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import PhotoResources
import TextFormat
import MosaicLayout
import TelegramStringFormatting
import LocalizedPeerData
import PersistentStringHash

// OldGram: a channel post of the 2к17 News feed (NewsFeedList2k17View), as the reference app of 2018 drew a post of its
// news feed: the wall's white card (ProfilePostCard2k17View's header, text and footer, Tokens2k17.Profile.Post) with
// what a channel post carries under the header: a repost's header row for a forwarded post, the text with its links,
// the reference's cut of a long text and «Показать полностью…», the photos and videos (one across the card at its
// aspect, several in Telegram's mosaic), a link's card, a poll's card, audio and document rows, one grey line for any
// other media, the author's signature, and the footer: likes (the post's reactions), comments (its discussion), shares
// and views. Metrics and colours are in Tokens2k17.NewsFeed (and Tokens2k17.Profile.Post), the new glyphs in
// NewsFeedIcon2k17. The card reports what was pressed (NewsPostAction2k17); the screen does it.

/// The card's colours for `theme`: night for a dark theme, day otherwise.
func newsPostCard2k17Colors(theme: PresentationTheme) -> Tokens2k17.NewsFeed.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.NewsFeed.night : Tokens2k17.NewsFeed.day
}

/// Transparent contents for a control that draws nothing itself, so that all of it gets touches: a layer that renders
/// nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
private let newsPostCard2k17TransparentContents: CGImage? = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
    context.clear(CGRect(origin: CGPoint(), size: size))
})?.cgImage

/// `text`'s width in `font`, rounded up to a whole point, as the reference sized its labels.
private func newsPostCard2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

/// The frame of a label of `lineCount` lines in `font`, its first baseline at `firstBaseline`, from `x`, `width` wide:
/// UILabel puts its first baseline the font's ascender under its top and its lines the font's line height apart.
private func newsPostCard2k17MultilineFrame(font: UIFont, x: CGFloat, firstBaseline: CGFloat, width: CGFloat, lineCount: Int) -> CGRect {
    let height = ceil(font.lineHeight * CGFloat(max(1, lineCount)))
    return CGRect(x: x, y: moreScreen2k17Round(firstBaseline - font.ascender), width: max(0.0, width), height: height)
}

/// The number of lines `text` takes in `font` in a column `width` wide, at most `maxLines`.
private func newsPostCard2k17LineCount(_ text: String, font: UIFont, width: CGFloat, maxLines: Int) -> Int {
    if text.isEmpty || width <= 0.0 {
        return 1
    }
    let height = (text as NSString).boundingRect(with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], attributes: [.font: font], context: nil).height
    let lines = Int((height / font.lineHeight).rounded())
    return max(1, min(maxLines, lines))
}

// MARK: - Photos

/// The pixels of a picture `dimensions` big drawn aspect-filled into a box `size` points big on this screen: what its
/// representation must have for it to be sharp there.
func newsPostCard2k17PhotoPixelSize(dimensions: CGSize, size: CGSize) -> CGSize {
    let filled = dimensions.aspectFilled(size)
    return CGSize(width: ceil(filled.width * UIScreenScale), height: ceil(filled.height * UIScreenScale))
}

/// Telegram's picture of a photo for a box whose picture takes `pixelSize` pixels, sharp at that size. Telegram's grid
/// picture (mediaGridMessagePhoto: the blurred stand-in, then the photo as it comes in) shows until the representation
/// for that size is on the device, then that representation itself, decoded at the size it is drawn. The grid picture
/// alone is made for a chat's small media tiles and decodes every photo at 400 px at most, which made a photo across
/// the card soft on a 2x or 3x screen. The representation is the one Telegram's chats load for such a size (the smallest
/// at least as big, else the largest; of a progressive one, the bytes that size needs), fetched at once.
func newsPostCard2k17Photo(context: AccountContext, userLocation: MediaResourceUserLocation, photoReference: ImageMediaReference, pixelSize: CGSize) -> Signal<(TransformImageArguments) -> DrawingContext?, NoError> {
    let gridPicture = mediaGridMessagePhoto(account: context.account, userLocation: userLocation, photoReference: photoReference, fullRepresentationSize: pixelSize)
    let resources = context.engine.resources
    let representations = photoReference.media.representations

    // The representation's bytes once they are all on the device, nil until then (at once, and while they load).
    let fullData: Signal<Data?, NoError>
    if let representation = progressiveImageRepresentation(representations), let range = representationFetchRangeForDisplayAtSize(representation: representation, dimension: Int(pixelSize.width)), let byteSize = representation.progressiveSizes.last {
        let data = resources.rangeData(resource: EngineMediaResource(representation.resource), size: Int64(byteSize), range: range)
        |> map { data, isComplete -> Data? in
            return isComplete ? data : nil
        }
        let fetch = resources.fetch(reference: photoReference.resourceReference(representation.resource), userLocation: userLocation, userContentType: .image, range: (range, .default), statsCategory: .image)
        fullData = newsPostCard2k17WhileFetching(.single(nil) |> then(data), fetch: fetch)
    } else if let representation = photoReference.media.representationForDisplayAtSize(PixelDimensions(width: Int32(min(pixelSize.width, 10000.0)), height: Int32(min(pixelSize.height, 10000.0)))) {
        let data = resources.data(resource: EngineMediaResource(representation.resource))
        |> map { data -> Data? in
            return data.isComplete ? data.read() : nil
        }
        let fetch = resources.fetch(reference: photoReference.resourceReference(representation.resource), userLocation: userLocation, userContentType: .image, statsCategory: .image)
        fullData = newsPostCard2k17WhileFetching(data, fetch: fetch)
    } else {
        return gridPicture
    }

    return fullData
    |> distinctUntilChanged(isEqual: { lhs, rhs in
        return (lhs == nil) == (rhs == nil)
    })
    |> mapToSignal { data -> Signal<(TransformImageArguments) -> DrawingContext?, NoError> in
        if let data {
            return .single(newsPostCard2k17PhotoDrawing(data: data))
        } else {
            return gridPicture
        }
    }
}

/// `data`'s values while `fetch` runs (it is started with the subscription and stopped with it).
private func newsPostCard2k17WhileFetching<T, E>(_ data: Signal<Data?, NoError>, fetch: Signal<T, E>) -> Signal<Data?, NoError> {
    return Signal { subscriber in
        let fetchDisposable = fetch.start()
        let dataDisposable = data.start(next: { value in
            subscriber.putNext(value)
        }, completed: {
            subscriber.putCompletion()
        })
        return ActionDisposable {
            fetchDisposable.dispose()
            dataDisposable.dispose()
        }
    }
}

/// Draws a photo's file aspect-filled into the picture's box (as the grid picture does), decoded at the pixels it takes
/// there: sharp, and no more pixels decoded than are shown.
private func newsPostCard2k17PhotoDrawing(data: Data) -> (TransformImageArguments) -> DrawingContext? {
    return { arguments in
        guard let context = DrawingContext(size: arguments.drawingSize, scale: arguments.scale ?? 0.0, opaque: arguments.corners.isEmpty && arguments.intrinsicInsets == .zero, clear: true) else {
            return nil
        }
        let drawingRect = arguments.drawingRect
        let fittedSize = arguments.imageSize.aspectFilled(arguments.boundingSize).fitted(arguments.imageSize)
        let fittedRect = CGRect(origin: CGPoint(x: drawingRect.origin.x + (drawingRect.size.width - fittedSize.width) / 2.0, y: drawingRect.origin.y + (drawingRect.size.height - fittedSize.height) / 2.0), size: fittedSize)

        var image: CGImage?
        var orientation: UIImage.Orientation = .up
        if let source = CGImageSourceCreateWithData(data as CFData, nil) {
            let maxPixelSize = max(1, Int(ceil(max(fittedSize.width, fittedSize.height) * context.scale)))
            let options: [CFString: Any] = [
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true
            ]
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            orientation = imageOrientationFromSource(source)
        }

        context.withFlippedContext { c in
            c.setBlendMode(.copy)
            c.setFillColor((arguments.emptyColor ?? UIColor.white).cgColor)
            c.fill(drawingRect)
            if let image {
                c.interpolationQuality = .high
                drawImage(context: c, image: image, orientation: orientation, in: fittedRect)
            }
        }
        addCorners(context, arguments: arguments)
        return context
    }
}

// MARK: - Strings

/// The card's own texts, in Russian and English as the other 2к17 screens' are (Telegram's language packs know nothing
/// about the reference's words).
struct NewsPostCard2k17Strings {
    let isRussian: Bool

    /// Under a cut text: the reference's `wall_expand_text`.
    let showMore: String
    /// The date of a post under a minute old.
    let justNow: String
    /// A poll card's kinds (the line under the question), and the card's name for VoiceOver.
    let poll: String
    let publicPoll: String
    let anonymousPoll: String
    let quiz: String
    let anonymousQuiz: String
    /// Rows: a voice message's title, a music file's title and performer when the file has none, a document's name
    /// when it has none.
    let voiceMessage: String
    let audio: String
    let unknownArtist: String
    let document: String
    /// The link card's button: an article Telegram can show as Instant View, any other page.
    let read: String
    let open: String
    /// A GIF's badge.
    let gif: String
    /// What VoiceOver says for the footer, "•••", a photo, a video and a repost's header.
    let like: String
    let comments: String
    let share: String
    let views: String
    let more: String
    let photo: String
    let video: String
    let repost: String
    /// After the date of a channel wall's pinned post: «сегодня в 12:04 · закреплена».
    let pinned: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.showMore = "Показать полностью…"
            self.justNow = "только что"
            self.poll = "Опрос"
            self.publicPoll = "Открытое голосование"
            self.anonymousPoll = "Анонимное голосование"
            self.quiz = "Викторина"
            self.anonymousQuiz = "Анонимная викторина"
            self.voiceMessage = "Голосовое сообщение"
            self.audio = "Аудиозапись"
            self.unknownArtist = "Неизвестный исполнитель"
            self.document = "Документ"
            self.read = "Читать"
            self.open = "Открыть"
            self.gif = "GIF"
            self.like = "Мне нравится"
            self.comments = "Комментарии"
            self.share = "Поделиться"
            self.views = "Просмотры"
            self.more = "Ещё"
            self.photo = "Фотография"
            self.video = "Видеозапись"
            self.repost = "Репост"
            self.pinned = "закреплена"
        } else {
            self.showMore = "Show more…"
            self.justNow = "just now"
            self.poll = "Poll"
            self.publicPoll = "Public poll"
            self.anonymousPoll = "Anonymous poll"
            self.quiz = "Quiz"
            self.anonymousQuiz = "Anonymous quiz"
            self.voiceMessage = "Voice message"
            self.audio = "Audio"
            self.unknownArtist = "Unknown artist"
            self.document = "Document"
            self.read = "Read"
            self.open = "Open"
            self.gif = "GIF"
            self.like = "Like"
            self.comments = "Comments"
            self.share = "Share"
            self.views = "Views"
            self.more = "More"
            self.photo = "Photo"
            self.video = "Video"
            self.repost = "Repost"
            self.pinned = "pinned"
        }
    }

    /// A footer count as the reference's feed wrote it: as it is under 1000, then thousands with one decimal ("1,3K",
    /// "10,9K", "62,6K", the decimal dropped when it is 0), whole thousands from 100K, millions the same way ("1,2M").
    func counter(_ count: Int) -> String {
        let separator = self.isRussian ? "," : "."
        func scaled(_ value: Int, unit: Int, suffix: String) -> String {
            if value >= unit * 100 {
                return "\(value / unit)\(suffix)"
            }
            let tenths = value / (unit / 10)
            if tenths % 10 == 0 {
                return "\(tenths / 10)\(suffix)"
            }
            return "\(tenths / 10)\(separator)\(tenths % 10)\(suffix)"
        }
        if count < 1000 {
            return "\(max(0, count))"
        }
        if count < 1000000 {
            return scaled(count, unit: 1000, suffix: "K")
        }
        return scaled(count, unit: 1000000, suffix: "M")
    }

    /// `count` with its digits grouped in threes: "1 843" (a no-break space), "1,843".
    func groupedNumber(_ count: Int) -> String {
        let digits = String(max(0, count))
        let separator: Character = self.isRussian ? "\u{00a0}" : ","
        var result = ""
        for (index, character) in digits.enumerated() {
            if index != 0 && (digits.count - index) % 3 == 0 {
                result.append(separator)
            }
            result.append(character)
        }
        return result
    }

    /// A poll's votes: «1 843 голоса», "1,843 votes".
    func votes(_ count: Int) -> String {
        let number = self.groupedNumber(count)
        if self.isRussian {
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                return "\(number) голос"
            case .few:
                return "\(number) голоса"
            case .many:
                return "\(number) голосов"
            }
        } else {
            return count == 1 ? "\(number) vote" : "\(number) votes"
        }
    }

    /// A share of a poll's votes: «44 %» (the reference put a space before the sign).
    func percent(_ value: Int) -> String {
        return "\(value)\u{00a0}%"
    }

    /// A document's size as the reference wrote it: «84 КБ», «1,8 МБ», «45,6 МБ».
    func fileSize(_ size: Int64) -> String {
        let separator = self.isRussian ? "," : "."
        let units = self.isRussian ? ["Б", "КБ", "МБ", "ГБ"] : ["B", "KB", "MB", "GB"]
        if size < 1024 {
            return "\(max(0, size)) \(units[0])"
        }
        if size < 1024 * 1024 {
            return "\(size / 1024) \(units[1])"
        }
        let unitIndex = size < 1024 * 1024 * 1024 ? 2 : 3
        let unit = unitIndex == 2 ? Int64(1024 * 1024) : Int64(1024 * 1024 * 1024)
        let tenths = size * 10 / unit
        if tenths % 10 == 0 {
            return "\(tenths / 10) \(units[unitIndex])"
        }
        return "\(tenths / 10)\(separator)\(tenths % 10) \(units[unitIndex])"
    }

    /// A duration: "3:34", "1:02:03".
    func duration(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let rest = seconds % 60
        let restString = rest < 10 ? "0\(rest)" : "\(rest)"
        if hours > 0 {
            let minutesString = minutes < 10 ? "0\(minutes)" : "\(minutes)"
            return "\(hours):\(minutesString):\(restString)"
        }
        return "\(minutes):\(restString)"
    }

    /// The date line of a post at `timestamp`, seen at `now`: «только что» under a minute (the reference's), then
    /// NotificationsDateFormatter2k17's «сегодня в 14:20», «вчера в 16:33», «15 дек в 21:13».
    func date(timestamp: Int32, presentationData: PresentationData, now: Date) -> String {
        let age = now.timeIntervalSince1970 - TimeInterval(timestamp)
        if age >= -60.0 && age < 60.0 {
            return self.justNow
        }
        return NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat).string(timestamp: timestamp, now: now)
    }
}

// MARK: - Content

/// A photo or a video of the post (an album's item).
private struct NewsPostVisualMedia2k17 {
    enum Kind {
        case photo
        case video(duration: Int?)
        case gif
    }

    let message: EngineMessage
    let media: EngineMedia
    let dimensions: CGSize
    let kind: Kind
    /// Telegram's spoiler over the media: drawn blurred (the viewer shows it clear).
    let hasSpoiler: Bool
}

/// A row under the text: a music file, a voice message, a document, or a link without a picture.
private enum NewsPostRowItem2k17 {
    case audio(message: EngineMessage, file: TelegramMediaFile)
    case voice(message: EngineMessage, file: TelegramMediaFile)
    case document(message: EngineMessage, file: TelegramMediaFile)
    case link(content: TelegramMediaWebpageLoadedContent)
}

/// What a post shows, read from its messages (oldest first): the parts of its card.
private struct NewsPostContent2k17 {
    /// The post's text: the first message with one (an album's caption), with its entities.
    var text: String = ""
    var entities: [MessageTextEntity] = []
    /// A forwarded post's original: its author or channel (nil for an account that hides itself, known only by
    /// `forwardName`), and its date.
    var isForwarded = false
    var forwardPeer: EnginePeer?
    var forwardName: String?
    var forwardDate: Int32 = 0
    var visualMedia: [NewsPostVisualMedia2k17] = []
    /// A link's preview with a picture: the link's card.
    var webpage: (message: EngineMessage, content: TelegramMediaWebpageLoadedContent, image: TelegramMediaImage)?
    var poll: (message: EngineMessage, poll: TelegramMediaPoll)?
    var rows: [NewsPostRowItem2k17] = []
    /// A message with media the card does not draw (a location, a contact, a sticker, a story…), or a rich-text
    /// message without plain text: one grey line saying what it is.
    var infoMessage: EngineMessage?
    /// The author's signature of a channel that signs its posts.
    var signature: String?

    init(post: NewsFeedPost2k17) {
        var linkRows: [NewsPostRowItem2k17] = []
        for message in post.messages {
            if self.text.isEmpty {
                let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    self.text = message.text
                    self.entities = message.textEntitiesAttribute?.entities ?? []
                }
            }
            if !self.isForwarded, let forwardInfo = message.forwardInfo {
                self.isForwarded = true
                self.forwardPeer = (forwardInfo.source ?? forwardInfo.author).map { EnginePeer($0) }
                self.forwardName = forwardInfo.authorSignature
                self.forwardDate = forwardInfo.date
            }
            if self.signature == nil, let attribute = message.attributes.lazy.compactMap({ $0 as? AuthorSignatureMessageAttribute }).first, !attribute.signature.isEmpty {
                self.signature = attribute.signature
            }
            let hasSpoiler = message.attributes.contains(where: { $0 is MediaSpoilerMessageAttribute })
            var hasDrawnMedia = false
            for media in message.engineMedia {
                switch media {
                case let .image(image):
                    if let dimensions = largestImageRepresentation(image.representations)?.dimensions.cgSize, dimensions.width > 0.0, dimensions.height > 0.0 {
                        self.visualMedia.append(NewsPostVisualMedia2k17(message: message, media: media, dimensions: dimensions, kind: .photo, hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    }
                case let .file(file):
                    if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
                        break
                    }
                    var dimensions = file.dimensions?.cgSize ?? CGSize()
                    if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
                        // The reference's video box, 16:9; a round video is square.
                        dimensions = file.isInstantVideo ? CGSize(width: 1.0, height: 1.0) : CGSize(width: 16.0, height: 9.0)
                    }
                    if file.isAnimated {
                        self.visualMedia.append(NewsPostVisualMedia2k17(message: message, media: media, dimensions: dimensions, kind: .gif, hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    } else if file.isVideo {
                        self.visualMedia.append(NewsPostVisualMedia2k17(message: message, media: media, dimensions: dimensions, kind: .video(duration: file.duration.map { Int($0) }), hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    } else if file.isVoice {
                        self.rows.append(.voice(message: message, file: file))
                        hasDrawnMedia = true
                    } else if file.isMusic {
                        self.rows.append(.audio(message: message, file: file))
                        hasDrawnMedia = true
                    } else {
                        self.rows.append(.document(message: message, file: file))
                        hasDrawnMedia = true
                    }
                case let .webpage(webpage):
                    // A pending preview shows nothing until it loads (the message changes then).
                    if case let .Loaded(content) = webpage.content {
                        // The card for a page with a large picture (Telegram's flag; without it, a picture at least
                        // 400 px wide and not taller than wide), else a row: a site's icon or a channel's avatar would
                        // not fill the reference's 2:1 picture.
                        var largeImage: TelegramMediaImage?
                        if let image = content.image, let dimensions = largestImageRepresentation(image.representations)?.dimensions.cgSize, dimensions.width > 0.0, dimensions.height > 0.0 {
                            if content.isMediaLargeByDefault ?? (dimensions.width >= 400.0 && dimensions.width >= dimensions.height) {
                                largeImage = image
                            }
                        }
                        if self.webpage == nil, let largeImage {
                            self.webpage = (message, content, largeImage)
                        } else if linkRows.isEmpty {
                            linkRows.append(.link(content: content))
                        }
                    }
                    hasDrawnMedia = true
                case let .poll(poll):
                    if self.poll == nil {
                        self.poll = (message, poll)
                    }
                    hasDrawnMedia = true
                case .action, .custom:
                    hasDrawnMedia = true
                default:
                    break
                }
            }
            if !hasDrawnMedia && self.infoMessage == nil {
                if !message.engineMedia.isEmpty || (message.richText != nil && message.text.isEmpty) {
                    self.infoMessage = message
                }
            }
        }
        // A link without a picture comes first among the rows, as it is the post's own text's.
        self.rows = linkRows + self.rows
    }
}

// MARK: - Text

/// A post's text laid out in the reference's 20 pt lines: CoreText's line breaks over Telegram's attributed string (its
/// entities' links, fonts and spoilers), and the reference's cut of a long text.
private final class NewsPostTextLayout2k17 {
    struct Line {
        let line: CTLine
        /// What to add to an index into the line's own string to get one into `string`: 0 for a line typeset from
        /// `string`, the cut line's start for the cut line (made from a part of `string` and «…»).
        let indexOffset: Int
    }

    /// The whole text, with its attributes (the links' targets among them).
    let string: NSAttributedString
    let lines: [Line]
    /// The text was cut (the reference showed «Показать полностью…» under it).
    let isTruncated: Bool
    /// The spoilers still concealed, in `string`: drawn as filled rects; a tap on one reveals the post's.
    let concealedSpoilers: [NSRange]

    init(string: NSAttributedString, concealedSpoilers: [NSRange], width: CGFloat, isExpanded: Bool, baseAttributes: [NSAttributedString.Key: Any]) {
        self.string = string
        self.concealedSpoilers = concealedSpoilers

        let typesetter = CTTypesetterCreateWithAttributedString(string as CFAttributedString)
        let length = string.length
        let lineLimit = isExpanded ? Int.max : Tokens2k17.NewsFeed.Post.collapsedLineLimit + 1
        var ranges: [CFRange] = []
        var location = 0
        while location < length && ranges.count < lineLimit {
            let count = CTTypesetterSuggestLineBreak(typesetter, location, Double(width))
            if count <= 0 {
                break
            }
            ranges.append(CFRange(location: location, length: count))
            location += count
        }

        let collapsedLines = Tokens2k17.NewsFeed.Post.collapsedLines
        if !isExpanded && ranges.count > Tokens2k17.NewsFeed.Post.collapsedLineLimit {
            // The reference's cut: the first lines whole, the last one the rest of its paragraph, cut with «…» at the
            // column's width (inside a word if it must), or ended with «…» when the paragraph ends on it.
            var lines: [Line] = ranges.prefix(collapsedLines - 1).map { Line(line: CTTypesetterCreateLine(typesetter, $0), indexOffset: 0) }
            let start = ranges[collapsedLines - 1].location
            let nsString = string.string as NSString
            let newline = nsString.range(of: "\n", options: [], range: NSRange(location: start, length: length - start))
            let end = newline.location == NSNotFound ? length : newline.location
            let rest = string.attributedSubstring(from: NSRange(location: start, length: end - start))
            let token = NSAttributedString(string: "\u{2026}", attributes: baseAttributes)
            let tokenLine = CTLineCreateWithAttributedString(token as CFAttributedString)
            let restLine = CTLineCreateWithAttributedString(rest as CFAttributedString)
            let restWidth = CGFloat(CTLineGetTypographicBounds(restLine, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(restLine))
            var lastLine = restLine
            if restWidth <= width {
                // The paragraph ends on this line: «…» after its last character.
                let lastVisible = (rest.string as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards)
                let visibleLength = lastVisible.location == NSNotFound ? 0 : lastVisible.location + lastVisible.length
                let ended = NSMutableAttributedString(attributedString: rest.attributedSubstring(from: NSRange(location: 0, length: visibleLength)))
                ended.append(token)
                lastLine = CTLineCreateWithAttributedString(ended as CFAttributedString)
            }
            if CGFloat(CTLineGetTypographicBounds(lastLine, nil, nil, nil)) > width, let truncated = CTLineCreateTruncatedLine(lastLine, Double(width), .end, tokenLine) {
                lastLine = truncated
            }
            lines.append(Line(line: lastLine, indexOffset: start))
            self.lines = lines
            self.isTruncated = true
        } else {
            self.lines = ranges.map { Line(line: CTTypesetterCreateLine(typesetter, $0), indexOffset: 0) }
            self.isTruncated = false
        }
    }
}

/// What a tap on the text hit.
private enum NewsPostTextItem2k17 {
    case link(NewsPostLink2k17)
    case spoiler
}

/// Whether a text link shows something else than its target (Telegram asks before opening such a link): the shown
/// text is not the URL, give or take its scheme, "www." and a trailing slash.
private func newsPostCard2k17IsConcealed(url: String, text: String) -> Bool {
    func normalized(_ value: String) -> String {
        var value = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for prefix in ["https://", "http://", "mailto:", "tel:"] {
            if value.hasPrefix(prefix) {
                value = String(value.dropFirst(prefix.count))
                break
            }
        }
        if value.hasPrefix("www.") {
            value = String(value.dropFirst(4))
        }
        while value.hasSuffix("/") {
            value = String(value.dropLast())
        }
        return value
    }
    return normalized(url) != normalized(text)
}

/// The text: its lines drawn one under the other, Profile.Post.textLineHeight apart, each baseline where the reference
/// has it (UILabel would set its own 17.9 pt lines). It takes touches only over a link or a concealed spoiler, so that
/// the rest of it is the card's.
private final class NewsPostText2k17View: UIView {
    private var layout: NewsPostTextLayout2k17?
    private var firstBaseline: CGFloat = 0.0
    private var spoilerColor: UIColor?

    var itemPressed: ((NewsPostTextItem2k17) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isOpaque = false
        self.backgroundColor = .clear
        self.contentMode = .redraw
        self.isAccessibilityElement = true
        self.accessibilityTraits = .staticText

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(layout: NewsPostTextLayout2k17?, firstBaseline: CGFloat, spoilerColor: UIColor) {
        if self.layout === layout && self.firstBaseline == firstBaseline && self.spoilerColor == spoilerColor {
            return
        }
        self.layout = layout
        self.firstBaseline = firstBaseline
        self.spoilerColor = spoilerColor
        // VoiceOver does not read a concealed spoiler either.
        if let layout {
            let text = NSMutableString(string: layout.string.string)
            for range in layout.concealedSpoilers.reversed() {
                text.replaceCharacters(in: range, with: "\u{2026}")
            }
            self.accessibilityLabel = text as String
        } else {
            self.accessibilityLabel = nil
        }
        self.setNeedsDisplay()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        return self.item(at: point) != nil
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        if recognizer.state == .ended, let item = self.item(at: recognizer.location(in: self)) {
            self.itemPressed?(item)
        }
    }

    /// The link or concealed spoiler under `point`, if any.
    private func item(at point: CGPoint) -> NewsPostTextItem2k17? {
        guard let layout = self.layout else {
            return nil
        }
        let lineHeight = Tokens2k17.Profile.Post.textLineHeight
        let baselineInLine = Tokens2k17.NewsFeed.Post.textBaselineInLine
        let lineIndex = Int(floor((point.y - (self.firstBaseline - baselineInLine)) / lineHeight))
        if lineIndex < 0 || lineIndex >= layout.lines.count {
            return nil
        }
        let line = layout.lines[lineIndex]
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line.line, nil, nil, nil))
        if point.x < 0.0 || point.x > lineWidth {
            return nil
        }
        var index = CTLineGetStringIndexForPosition(line.line, CGPoint(x: point.x, y: 0.0))
        if index == kCFNotFound {
            return nil
        }
        // The caret's index nearest to x: the character under x is the one before it when the caret is right of x.
        if CTLineGetOffsetForStringIndex(line.line, index, nil) > point.x {
            index -= 1
        }
        let lineRange = CTLineGetStringRange(line.line)
        if index < lineRange.location || index >= lineRange.location + lineRange.length {
            return nil
        }
        let stringIndex = index + line.indexOffset
        let string = layout.string
        if stringIndex < 0 || stringIndex >= string.length {
            return nil
        }
        if layout.concealedSpoilers.contains(where: { NSLocationInRange(stringIndex, $0) }) {
            return .spoiler
        }
        var range = NSRange()
        if let url = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.URL), at: stringIndex, effectiveRange: &range) as? String {
            let text = (string.string as NSString).substring(with: range)
            return .link(.url(url, concealed: newsPostCard2k17IsConcealed(url: url, text: text)))
        }
        if let mention = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerMention), at: stringIndex, effectiveRange: nil) as? TelegramPeerMention {
            return .link(.peerMention(mention.peerId))
        }
        if let mention = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerTextMention), at: stringIndex, effectiveRange: nil) as? String {
            return .link(.mention(mention))
        }
        if let hashtag = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.Hashtag), at: stringIndex, effectiveRange: nil) as? TelegramHashtag {
            return .link(.hashtag(hashtag.hashtag))
        }
        if let command = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.BotCommand), at: stringIndex, effectiveRange: nil) as? String {
            return .link(.botCommand(command))
        }
        return nil
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let layout = self.layout else {
            return
        }
        let lineHeight = Tokens2k17.Profile.Post.textLineHeight
        context.saveGState()
        // UIKit's y axis goes down: the text matrix flips the glyphs back, as Telegram's TextNode draws them.
        context.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
        for (index, line) in layout.lines.enumerated() {
            let baseline = self.firstBaseline + CGFloat(index) * lineHeight
            if let spoilerColor = self.spoilerColor {
                self.drawSpoilers(context: context, layout: layout, line: line, baseline: baseline, color: spoilerColor)
            }
            context.textPosition = CGPoint(x: 0.0, y: baseline)
            CTLineDraw(line.line, context)
            self.drawDecorations(context: context, line: line.line, baseline: baseline)
        }
        context.restoreGState()
    }

    /// The concealed spoilers' rects on `line`: their glyphs are drawn clear over them.
    private func drawSpoilers(context: CGContext, layout: NewsPostTextLayout2k17, line: NewsPostTextLayout2k17.Line, baseline: CGFloat, color: UIColor) {
        if layout.concealedSpoilers.isEmpty {
            return
        }
        let lineRange = CTLineGetStringRange(line.line)
        let lineStart = lineRange.location + line.indexOffset
        let lineEnd = lineStart + lineRange.length
        context.setFillColor(color.cgColor)
        for spoiler in layout.concealedSpoilers {
            let start = max(spoiler.location, lineStart)
            let end = min(spoiler.location + spoiler.length, lineEnd)
            if start >= end {
                continue
            }
            let x0 = CTLineGetOffsetForStringIndex(line.line, start - line.indexOffset, nil)
            let x1 = CTLineGetOffsetForStringIndex(line.line, end - line.indexOffset, nil)
            let spoilerRect = CGRect(x: min(x0, x1), y: baseline - 14.0, width: abs(x1 - x0), height: 18.0)
            let radius = Tokens2k17.NewsFeed.Post.spoilerCornerRadius
            context.addPath(CGPath(roundedRect: spoilerRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
    }

    /// Underlines and strikethroughs (CoreText draws neither), in their runs' colours.
    private func drawDecorations(context: CGContext, line: CTLine, baseline: CGFloat) {
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else {
            return
        }
        for run in runs {
            guard let attributes = CTRunGetAttributes(run) as? [NSAttributedString.Key: Any] else {
                continue
            }
            let underline = (attributes[.underlineStyle] as? NSNumber)?.intValue ?? 0
            let strikethrough = (attributes[.strikethroughStyle] as? NSNumber)?.intValue ?? 0
            if underline == 0 && strikethrough == 0 {
                continue
            }
            let runRange = CTRunGetStringRange(run)
            let x0 = CTLineGetOffsetForStringIndex(line, runRange.location, nil)
            let x1 = CTLineGetOffsetForStringIndex(line, runRange.location + runRange.length, nil)
            let color = (attributes[.foregroundColor] as? UIColor) ?? UIColor.black
            context.setFillColor(color.cgColor)
            if underline != 0 {
                context.fill(CGRect(x: min(x0, x1), y: baseline + 1.5, width: abs(x1 - x0), height: 1.0))
            }
            if strikethrough != 0 {
                context.fill(CGRect(x: min(x0, x1), y: baseline - 5.0, width: abs(x1 - x0), height: 1.0))
            }
        }
    }
}

// MARK: - Layout

/// What the parts of a card are, for its frames.
private enum NewsPostPart2k17 {
    case header
    case text
    case repost
    case media
    case card
    case rows
}

/// A card's frames for a post and width: the static height and the card's layout share it, so that they always agree.
/// The frames are in the card, inside its safe insets.
private final class NewsPostCard2k17Layout {
    let text: NewsPostTextLayout2k17?
    /// The text's view, and its first baseline from the view's top.
    let textFrame: CGRect
    let textFirstBaselineInView: CGFloat
    /// «Показать полностью…»'s baseline, under a cut text.
    let showMoreBaseline: CGFloat?
    let repostFrame: CGRect?
    /// The photos and videos: their block, and each one's frame in it, in the content's order.
    let mediaFrame: CGRect?
    let tileFrames: [CGRect]
    let linkFrame: CGRect?
    let linkTitleLineCount: Int
    let pollFrame: CGRect?
    let pollQuestionLineCount: Int
    let rowFrames: [CGRect]
    let infoFrame: CGRect?
    let signerFrame: CGRect?
    let separatorFrame: CGRect?
    let footerTop: CGFloat
    let height: CGFloat

    init(content: NewsPostContent2k17, text: NewsPostTextLayout2k17?, strings: NewsPostCard2k17Strings, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        let postTokens = Tokens2k17.NewsFeed.Post.self
        let lineHeight = Tokens2k17.Profile.Post.textLineHeight
        let textInset = Tokens2k17.Profile.Post.textInset
        let contentWidth = max(0.0, width - leftInset - rightInset)
        let columnWidth = max(0.0, contentWidth - textInset * 2.0)

        var cursor = postTokens.headerBottom
        var lastPart = NewsPostPart2k17.header

        // A forwarded post: the original's header row first; the text and media are the original's.
        if content.isForwarded {
            let top = cursor + postTokens.mediaSpacing
            self.repostFrame = CGRect(x: leftInset, y: top, width: contentWidth, height: Tokens2k17.NewsFeed.Repost.height)
            cursor = top + Tokens2k17.NewsFeed.Repost.height
            lastPart = .repost
        } else {
            self.repostFrame = nil
        }

        // The text, in 20 pt lines; a cut text ends with «Показать полностью…» on the next line.
        self.text = text
        if let text, !text.lines.isEmpty {
            let textTop = cursor + postTokens.textSpacing
            let firstBaseline = textTop + postTokens.textBaselineInLine
            let lastBaseline = firstBaseline + CGFloat(text.lines.count - 1) * lineHeight
            // The view starts a line above the first baseline, so that tall glyphs (emoji) are not cut, and ends half a
            // line under the last one, for the descenders; it draws nothing else.
            self.textFrame = CGRect(x: leftInset + textInset, y: firstBaseline - lineHeight, width: columnWidth, height: lastBaseline + lineHeight / 2.0 - (firstBaseline - lineHeight))
            self.textFirstBaselineInView = lineHeight
            if text.isTruncated {
                let showMoreBaseline = lastBaseline + postTokens.showMoreBelowLastBaseline
                self.showMoreBaseline = showMoreBaseline
                cursor = showMoreBaseline - postTokens.textBaselineInLine + postTokens.showMoreLineHeight
            } else {
                self.showMoreBaseline = nil
                cursor = textTop + CGFloat(text.lines.count) * lineHeight
            }
            lastPart = .text
        } else {
            self.textFrame = CGRect()
            self.textFirstBaselineInView = 0.0
            self.showMoreBaseline = nil
        }

        // The photos and videos across the card.
        if !content.visualMedia.isEmpty {
            let top = cursor + postTokens.mediaSpacing
            let tileFrames: [CGRect]
            let blockHeight: CGFloat
            if content.visualMedia.count == 1, let item = content.visualMedia.first {
                let ratio = min(Tokens2k17.NewsFeed.Media.maxHeightRatio, max(Tokens2k17.NewsFeed.Media.minHeightRatio, item.dimensions.height / item.dimensions.width))
                blockHeight = floorToScreenPixels(contentWidth * ratio)
                tileFrames = [CGRect(x: 0.0, y: 0.0, width: contentWidth, height: blockHeight)]
            } else {
                let (items, size) = chatMessageBubbleMosaicLayout(maxSize: CGSize(width: contentWidth, height: contentWidth), itemSizes: content.visualMedia.map { $0.dimensions }, spacing: Tokens2k17.NewsFeed.Media.gridSpacing, fillWidth: true)
                tileFrames = items.map { $0.0 }
                blockHeight = ceil(size.height)
            }
            self.mediaFrame = CGRect(x: leftInset, y: top, width: contentWidth, height: blockHeight)
            self.tileFrames = tileFrames
            cursor = top + blockHeight
            lastPart = .media
        } else {
            self.mediaFrame = nil
            self.tileFrames = []
        }

        // The link's card: its picture, the title (up to two lines) and the domain beside the button.
        let cardInset = Tokens2k17.NewsFeed.BorderedCard.cardInset
        let cardWidth = max(0.0, contentWidth - cardInset * 2.0)
        if let webpage = content.webpage {
            let link = Tokens2k17.NewsFeed.Link.self
            let top = cursor + postTokens.cardSpacing
            let buttonTitle = webpage.content.instantPage != nil ? strings.read : strings.open
            let buttonWidth = newsPostCard2k17TextWidth(buttonTitle, font: link.buttonFont) + link.buttonPadding * 2.0
            let titleWidth = max(0.0, cardWidth - link.textLeft - link.buttonSpacing - buttonWidth - link.buttonRightInset)
            let lineCount = newsPostCard2k17LineCount(newsPostCard2k17LinkTitle(webpage.content), font: link.titleFont, width: titleWidth, maxLines: link.titleMaxLines)
            let lastTitleBaseline = link.photoHeight + link.titleFirstBaseline + CGFloat(lineCount - 1) * link.titleLineHeight
            let height = ceil(lastTitleBaseline + link.domainBelowTitle + link.bottomInset)
            self.linkFrame = CGRect(x: leftInset + cardInset, y: top, width: cardWidth, height: height)
            self.linkTitleLineCount = lineCount
            cursor = top + height
            lastPart = .card
        } else {
            self.linkFrame = nil
            self.linkTitleLineCount = 0
        }

        // The poll's card: the question, the kind and the votes, an answer under another.
        if let poll = content.poll {
            let tokens = Tokens2k17.NewsFeed.Poll.self
            let top = cursor + postTokens.cardSpacing
            let questionCount = newsPostCard2k17LineCount(poll.poll.text, font: tokens.questionFont, width: max(0.0, cardWidth - tokens.textLeft * 2.0), maxLines: 4)
            let lastQuestionBaseline = tokens.questionFirstBaseline + CGFloat(questionCount - 1) * tokens.questionLineHeight
            let answersTop = moreScreen2k17Round(lastQuestionBaseline + tokens.subtitleBelowQuestion + tokens.answersBelowSubtitle)
            let height = answersTop + CGFloat(poll.poll.options.count) * tokens.answerPitch - (tokens.answerPitch - tokens.answerHeight) + tokens.bottomInset
            self.pollFrame = CGRect(x: leftInset + cardInset, y: top, width: cardWidth, height: max(answersTop, height))
            self.pollQuestionLineCount = questionCount
            cursor = top + max(answersTop, height)
            lastPart = .card
        } else {
            self.pollFrame = nil
            self.pollQuestionLineCount = 0
        }

        // The rows: links without a picture, music, voice messages, documents.
        if !content.rows.isEmpty {
            let rows = Tokens2k17.NewsFeed.Rows.self
            let top = cursor + postTokens.rowsSpacing
            self.rowFrames = (0 ..< content.rows.count).map { index in
                return CGRect(x: leftInset + textInset, y: top + CGFloat(index) * rows.rowPitch, width: columnWidth, height: rows.rowHeight)
            }
            cursor = top + CGFloat(content.rows.count - 1) * rows.rowPitch + rows.rowHeight
            lastPart = .rows
        } else {
            self.rowFrames = []
        }

        // Any other media: one grey line, in the text's place when there is no text, else under the rest.
        if content.infoMessage != nil {
            let top = cursor + (lastPart == .header || lastPart == .repost ? postTokens.textSpacing : postTokens.mediaSpacing)
            self.infoFrame = CGRect(x: leftInset + textInset, y: top, width: columnWidth, height: lineHeight)
            cursor = top + lineHeight
            lastPart = .text
        } else {
            self.infoFrame = nil
        }

        // The author's signature.
        if content.signature != nil {
            let top = cursor + postTokens.signerSpacing
            self.signerFrame = CGRect(x: leftInset + textInset, y: top, width: columnWidth, height: Tokens2k17.NewsFeed.Signer.height)
            cursor = top + Tokens2k17.NewsFeed.Signer.height
            lastPart = .rows
        } else {
            self.signerFrame = nil
        }

        // The hairline over the footer, unless a picture or a bordered card meets it.
        let separatorSpacing: CGFloat?
        switch lastPart {
        case .text, .repost:
            separatorSpacing = postTokens.textSeparatorSpacing
        case .rows:
            separatorSpacing = postTokens.rowsSeparatorSpacing
        case .header, .media, .card:
            separatorSpacing = nil
        }
        if lastPart == .header {
            // Never made (the feed drops empty posts): the header and the footer, a photo's space apart.
            cursor += postTokens.mediaSpacing
        }
        if let separatorSpacing {
            let separatorTop = moreScreen2k17Round(cursor + separatorSpacing)
            self.separatorFrame = CGRect(x: leftInset + textInset, y: separatorTop, width: columnWidth, height: UIScreenPixel)
            self.footerTop = moreScreen2k17Round(separatorTop + Tokens2k17.Profile.Post.separatorToFooter)
        } else {
            self.separatorFrame = nil
            self.footerTop = moreScreen2k17Round(cursor)
        }
        self.height = self.footerTop + Tokens2k17.Profile.Post.footerHeight
    }
}

/// A link card's title: the page's title, else its site's name, else its address.
private func newsPostCard2k17LinkTitle(_ content: TelegramMediaWebpageLoadedContent) -> String {
    if let title = content.title, !title.isEmpty {
        return title
    }
    if let websiteName = content.websiteName, !websiteName.isEmpty {
        return websiteName
    }
    return content.displayUrl
}

/// A link's domain, as the reference showed it under the title ("example.com"): the shown address's host.
private func newsPostCard2k17LinkDomain(_ content: TelegramMediaWebpageLoadedContent) -> String {
    var value = content.displayUrl
    for prefix in ["https://", "http://"] {
        if value.lowercased().hasPrefix(prefix) {
            value = String(value.dropFirst(prefix.count))
        }
    }
    if let slash = value.firstIndex(of: "/") {
        value = String(value[..<slash])
    }
    if value.isEmpty, let websiteName = content.websiteName {
        return websiteName
    }
    return value
}

/// What a card's layout depends on (not its counters): a cached layout is used again while it is the same.
private struct NewsPostCard2k17LayoutKey: Equatable {
    let width: CGFloat
    let leftInset: CGFloat
    let rightInset: CGFloat
    let isExpanded: Bool
    let isDark: Bool
    let languageCode: String
    let spoilersRevealed: Bool
    let messageIds: [EngineMessage.Id]
    let texts: [String]
    let entities: [[MessageTextEntity]]
    let media: [[EngineMedia]]
    let isForwarded: Bool
    let signature: String?
}

/// The layouts made, per post (one each: the list asks for a post's height in one width at a time). Main thread only.
private var newsPostCard2k17LayoutCache: [EngineMessage.Id: (key: NewsPostCard2k17LayoutKey, layout: NewsPostCard2k17Layout)] = [:]

/// The posts whose spoilers were revealed by a tap, for as long as the app runs. Main thread only.
private var newsPostCard2k17RevealedSpoilers = Set<EngineMessage.Id>()

/// The bold italic of the text's size.
private let newsPostCard2k17BoldItalicFont: UIFont = {
    let base = Tokens2k17.Profile.Post.textFont
    if let descriptor = base.fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) {
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }
    return Tokens2k17.NewsFeed.Post.boldFont
}()

/// `post`'s layout in a list `width` wide whose content keeps `leftInset` and `rightInset` from its edges: the cached one
/// while nothing it depends on changed.
private func newsPostCard2k17Layout(post: NewsFeedPost2k17, content: NewsPostContent2k17, isExpanded: Bool, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, presentationData: PresentationData) -> NewsPostCard2k17Layout {
    let spoilersRevealed = newsPostCard2k17RevealedSpoilers.contains(post.id)
    let key = NewsPostCard2k17LayoutKey(
        width: width,
        leftInset: leftInset,
        rightInset: rightInset,
        isExpanded: isExpanded,
        isDark: presentationData.theme.overallDarkAppearance,
        languageCode: presentationData.strings.baseLanguageCode,
        spoilersRevealed: spoilersRevealed,
        messageIds: post.messages.map { $0.id },
        texts: post.messages.map { $0.text },
        entities: post.messages.map { $0.textEntitiesAttribute?.entities ?? [] },
        media: post.messages.map { $0.engineMedia },
        isForwarded: content.isForwarded,
        signature: content.signature
    )
    if let cached = newsPostCard2k17LayoutCache[post.id], cached.key == key {
        return cached.layout
    }

    let colors = newsPostCard2k17Colors(theme: presentationData.theme)
    let strings = NewsPostCard2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
    let columnWidth = max(0.0, width - leftInset - rightInset - Tokens2k17.Profile.Post.textInset * 2.0)

    var textLayout: NewsPostTextLayout2k17?
    if !content.text.isEmpty && columnWidth > 0.0 {
        let font = Tokens2k17.Profile.Post.textFont
        let string = NSMutableAttributedString(attributedString: stringWithAppliedEntities(content.text, entities: content.entities, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat, baseColor: colors.post.postText, linkColor: colors.link, baseFont: font, linkFont: font, boldFont: Tokens2k17.NewsFeed.Post.boldFont, italicFont: Tokens2k17.NewsFeed.Post.italicFont, boldItalicFont: newsPostCard2k17BoldItalicFont, fixedFont: Tokens2k17.NewsFeed.Post.fixedFont, blockQuoteFont: font, underlineLinks: false, message: nil))
        // The text without its trailing white space (the reference's labels had none).
        let trimmedEnd = (string.string as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards)
        if trimmedEnd.location != NSNotFound && trimmedEnd.location + trimmedEnd.length < string.length {
            string.deleteCharacters(in: NSRange(location: trimmedEnd.location + trimmedEnd.length, length: string.length - trimmedEnd.location - trimmedEnd.length))
        }
        var concealedSpoilers: [NSRange] = []
        if !spoilersRevealed {
            string.enumerateAttribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.Spoiler), in: NSRange(location: 0, length: string.length), options: []) { value, range, _ in
                if value != nil {
                    concealedSpoilers.append(range)
                }
            }
            for range in concealedSpoilers {
                string.addAttribute(.foregroundColor, value: UIColor.clear, range: range)
            }
        }
        if string.length != 0 {
            textLayout = NewsPostTextLayout2k17(string: string, concealedSpoilers: concealedSpoilers, width: columnWidth, isExpanded: isExpanded, baseAttributes: [.font: font, .foregroundColor: colors.post.postText])
        }
    }

    let layout = NewsPostCard2k17Layout(content: content, text: textLayout, strings: strings, width: width, leftInset: leftInset, rightInset: rightInset)
    if newsPostCard2k17LayoutCache.count >= 1000 {
        newsPostCard2k17LayoutCache.removeAll()
    }
    newsPostCard2k17LayoutCache[post.id] = (key, layout)
    return layout
}

// MARK: - Card

/// A channel post's white card: header (the channel's avatar, name, verified badge and date, "•••"), a forwarded post's
/// repost header, the text, the photos and videos, a link's or a poll's card, rows, a grey line for other media, the
/// author's signature, the footer (likes, comments, shares, views). Hairlines along its top and bottom edges inside it.
final class NewsPostCard2k17View: UIView {
    private let context: AccountContext

    private let headerButton: NewsPostHeader2k17Button
    private let moreButton: MoreScreen2k17BarButton
    private let repostButton: NewsPostRepost2k17Button
    private let textView: NewsPostText2k17View
    private let showMoreButton: NewsPostLine2k17Button
    private let mediaView: UIView
    private var tiles: [NewsPostMediaTile2k17View] = []
    private let linkCardView: NewsPostLinkCard2k17View
    private let pollView: NewsPostPoll2k17View
    private var rowViews: [NewsPostRow2k17View] = []
    private let infoButton: NewsPostLine2k17Button
    private let signerView: NewsPostSigner2k17View
    private let separatorView: UIView
    private let likeButton: NewsPostFooter2k17Button
    private let commentsButton: NewsPostFooter2k17Button
    private let shareButton: NewsPostFooter2k17Button
    private let viewsIconView: UIImageView
    private let viewsLabel: UILabel
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    /// The last update's; nil before it.
    private var post: NewsFeedPost2k17?
    private var content: NewsPostContent2k17?
    private var isExpanded = false
    private var presentationData: PresentationData?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    private var hiddenMediaIds = Set<EngineMessage.Id>()

    var action: ((NewsPostAction2k17) -> Void)?

    /// `showsMoreButton`: false for the card on top of the «Запись» screen (PostScreen2k17), whose «•••» is in the
    /// screen's bar, as the reference had it there; the header then runs to where the «•••» would be.
    init(context: AccountContext, showsMoreButton: Bool = true) {
        self.context = context

        self.headerButton = NewsPostHeader2k17Button()
        self.moreButton = MoreScreen2k17BarButton()
        self.moreButton.isHidden = !showsMoreButton
        self.repostButton = NewsPostRepost2k17Button()
        self.textView = NewsPostText2k17View()
        self.showMoreButton = NewsPostLine2k17Button()
        self.mediaView = UIView()
        self.mediaView.clipsToBounds = true
        self.linkCardView = NewsPostLinkCard2k17View()
        self.pollView = NewsPostPoll2k17View()
        self.infoButton = NewsPostLine2k17Button()
        self.signerView = NewsPostSigner2k17View()
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false
        self.likeButton = NewsPostFooter2k17Button()
        self.commentsButton = NewsPostFooter2k17Button()
        self.shareButton = NewsPostFooter2k17Button()
        self.viewsIconView = UIImageView()
        self.viewsIconView.isUserInteractionEnabled = false
        self.viewsLabel = UILabel()
        self.viewsLabel.font = Tokens2k17.Profile.Post.viewsCountFont
        self.viewsLabel.numberOfLines = 1
        self.viewsLabel.isAccessibilityElement = true
        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.headerButton)
        self.addSubview(self.moreButton)
        self.addSubview(self.repostButton)
        self.addSubview(self.showMoreButton)
        self.addSubview(self.mediaView)
        self.addSubview(self.linkCardView)
        self.addSubview(self.pollView)
        self.addSubview(self.infoButton)
        self.addSubview(self.signerView)
        self.addSubview(self.separatorView)
        self.addSubview(self.likeButton)
        self.addSubview(self.commentsButton)
        self.addSubview(self.shareButton)
        self.addSubview(self.viewsIconView)
        self.addSubview(self.viewsLabel)
        // The text over the header and the repost row, whose views its first line's ink reaches into; it takes touches
        // only over its links.
        self.addSubview(self.textView)
        // The card's hairlines over the footer's buttons, whose white would hide the bottom one.
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.headerButton.pressed = { [weak self] in
            self?.action?(.channel)
        }
        self.moreButton.pressed = { [weak self] in
            self?.action?(.more)
        }
        self.repostButton.pressed = { [weak self] in
            self?.action?(.forwardSource)
        }
        self.textView.itemPressed = { [weak self] item in
            guard let self else {
                return
            }
            switch item {
            case let .link(link):
                self.action?(.link(link))
            case .spoiler:
                self.revealSpoilers()
            }
        }
        self.showMoreButton.pressed = { [weak self] in
            self?.action?(.showMore)
        }
        self.linkCardView.pressed = { [weak self] in
            self?.action?(.webpage)
        }
        self.pollView.pressed = { [weak self] in
            self?.action?(.openInChannel)
        }
        self.infoButton.pressed = { [weak self] in
            self?.action?(.openInChannel)
        }
        self.likeButton.pressed = { [weak self] in
            self?.action?(.like)
        }
        self.commentsButton.pressed = { [weak self] in
            self?.action?(.comments)
        }
        self.shareButton.pressed = { [weak self] in
            self?.action?(.share)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The card's height for `post` (its hairlines in it) in a list `width` wide whose content keeps `leftInset` and
    /// `rightInset` from its edges.
    static func height(post: NewsFeedPost2k17, isExpanded: Bool, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, presentationData: PresentationData) -> CGFloat {
        let content = NewsPostContent2k17(post: post)
        return newsPostCard2k17Layout(post: post, content: content, isExpanded: isExpanded, width: width, leftInset: leftInset, rightInset: rightInset, presentationData: presentationData).height
    }

    /// The node showing `messageId`'s photo or video, for the gallery's transition; nil if the card does not show it.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        guard let tile = self.tiles.first(where: { !$0.isHidden && $0.messageId == messageId }) else {
            return nil
        }
        let imageNode = tile.imageNode
        return (node: imageNode, rect: imageNode.bounds, snapshot: { [weak imageNode] in
            return (imageNode?.view.snapshotContentTree(unhide: true), nil)
        })
    }

    /// The heart's button in `view`'s coordinates, for the reaction picker to come out of; nil when the card has no heart
    /// (the channel allows no reaction) or shows no post.
    func likeButtonFrame(in view: UIView) -> CGRect? {
        if self.post == nil || self.likeButton.isHidden {
            return nil
        }
        // The frame of the layout to come, if the card was just updated.
        self.layoutIfNeeded()
        return self.likeButton.convert(self.likeButton.bounds, to: view)
    }

    /// Hides the photos and videos of the messages in `ids` while the gallery shows them.
    func setHiddenMedia(_ ids: Set<EngineMessage.Id>) {
        if self.hiddenMediaIds == ids {
            return
        }
        self.hiddenMediaIds = ids
        for tile in self.tiles {
            tile.isMediaHidden = tile.messageId.flatMap { ids.contains($0) } ?? false
        }
    }

    /// Before a reused cell shows another post: drops the pictures and cancels their loads.
    func prepareForReuse() {
        for tile in self.tiles {
            tile.reset()
        }
        self.linkCardView.reset()
        self.hiddenMediaIds = []
        self.post = nil
        self.content = nil
    }

    func update(post: NewsFeedPost2k17, isExpanded: Bool, presentationData: PresentationData, leftInset: CGFloat, rightInset: CGFloat) {
        self.post = post
        self.isExpanded = isExpanded
        self.presentationData = presentationData
        self.leftInset = leftInset
        self.rightInset = rightInset

        let content = NewsPostContent2k17(post: post)
        self.content = content
        let colors = newsPostCard2k17Colors(theme: presentationData.theme)
        let strings = NewsPostCard2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        let now = Date()

        self.backgroundColor = colors.post.blockBackground
        self.mediaView.backgroundColor = colors.post.blockBackground
        self.topSeparatorView.backgroundColor = colors.post.separator
        self.bottomSeparatorView.backgroundColor = colors.post.separator
        self.separatorView.backgroundColor = colors.post.separator

        // The header: the channel, the post's date (an album's: its newest message's). A channel wall's pinned post (listed
        // first) says so after it, «сегодня в 12:04 · закреплена»: the reference marked its pinned post, but none of
        // the mock's pages has one, so the reference's own mark could not be seen; this one is in the date's line and
        // colour, so heights do not change.
        let channelName = post.channel.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        var date = strings.date(timestamp: post.messages.last?.timestamp ?? post.key.timestamp, presentationData: presentationData, now: now)
        if post.isPinned {
            date += " · " + strings.pinned
        }
        self.headerButton.update(context: self.context, theme: presentationData.theme, peer: post.channel, name: channelName, date: date, isVerified: post.channel.isVerified, colors: colors)
        self.moreButton.update(image: ProfileIcon2k17.more.image(color: colors.post.postMore), accessibilityLabel: strings.more)

        // A forwarded post's original.
        self.repostButton.isHidden = !content.isForwarded
        if content.isForwarded {
            let forwardPeer: EnginePeer
            let forwardName: String
            if let peer = content.forwardPeer {
                forwardPeer = peer
                forwardName = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
            } else {
                forwardName = content.forwardName ?? ""
                forwardPeer = newsPostCard2k17NamedPeer(name: forwardName)
            }
            let forwardDate = strings.date(timestamp: content.forwardDate, presentationData: presentationData, now: now)
            self.repostButton.update(context: self.context, theme: presentationData.theme, peer: forwardPeer, name: forwardName, date: forwardDate, isVerified: content.forwardPeer?.isVerified ?? false, colors: colors, accessibilityPrefix: strings.repost)
        }

        self.showMoreButton.update(text: strings.showMore, font: Tokens2k17.NewsFeed.Post.showMoreFont, textColor: colors.link, backgroundColor: colors.post.blockBackground)

        // The photos and videos: a tile each, made as needed.
        while self.tiles.count < content.visualMedia.count {
            let tile = NewsPostMediaTile2k17View()
            tile.pressed = { [weak self] messageId in
                self?.action?(.media(messageId))
            }
            self.mediaView.addSubview(tile)
            self.tiles.append(tile)
        }
        for (index, tile) in self.tiles.enumerated() {
            if index < content.visualMedia.count {
                tile.isHidden = false
                tile.update(context: self.context, item: content.visualMedia[index], colors: colors, strings: strings)
                tile.isMediaHidden = self.hiddenMediaIds.contains(content.visualMedia[index].message.id)
            } else {
                tile.isHidden = true
                tile.reset()
            }
        }

        if let webpage = content.webpage {
            self.linkCardView.isHidden = false
            self.linkCardView.update(context: self.context, message: webpage.message, content: webpage.content, image: webpage.image, colors: colors, strings: strings)
        } else {
            self.linkCardView.isHidden = true
            self.linkCardView.reset()
        }

        if let poll = content.poll {
            self.pollView.isHidden = false
            self.pollView.update(poll: poll.poll, colors: colors, strings: strings)
        } else {
            self.pollView.isHidden = true
        }

        // The rows.
        while self.rowViews.count < content.rows.count {
            let rowView = NewsPostRow2k17View()
            self.addSubview(rowView)
            self.rowViews.append(rowView)
        }
        for (index, rowView) in self.rowViews.enumerated() {
            if index < content.rows.count {
                rowView.isHidden = false
                let row = content.rows[index]
                self.updateRow(rowView, row: row, presentationData: presentationData, colors: colors, strings: strings, now: now)
            } else {
                rowView.isHidden = true
            }
        }

        // Any other media: what Telegram calls it, in grey.
        if let infoMessage = content.infoMessage {
            self.infoButton.isHidden = false
            let contentSettings = self.context.currentContentSettings.with { $0 }
            // What the media is (not the message's text, which the card shows already): Telegram's words for it.
            let kind = messageContentKind(contentSettings: contentSettings, message: infoMessage, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: self.context.account.peerId)
            let text = foldLineBreaks(stringForMediaKind(kind, strings: presentationData.strings).0.string)
            self.infoButton.update(text: text, font: Tokens2k17.Profile.Post.textFont, textColor: colors.attachmentSubtitle, backgroundColor: colors.post.blockBackground)
        } else {
            self.infoButton.isHidden = true
        }

        if let signature = content.signature {
            self.signerView.isHidden = false
            self.signerView.update(name: signature, colors: colors)
        } else {
            self.signerView.isHidden = true
        }

        self.updateFooter(post: post, colors: colors, strings: strings)

        self.setNeedsLayout()
    }

    private func updateRow(_ rowView: NewsPostRow2k17View, row: NewsPostRowItem2k17, presentationData: PresentationData, colors: Tokens2k17.NewsFeed.Colors, strings: NewsPostCard2k17Strings, now: Date) {
        switch row {
        case let .audio(_, file):
            var title: String?
            var performer: String?
            for attribute in file.attributes {
                if case let .Audio(_, _, audioTitle, audioPerformer, _) = attribute {
                    title = audioTitle
                    performer = audioPerformer
                }
            }
            let rowTitle = (title?.isEmpty == false ? title : nil) ?? file.fileName ?? strings.audio
            let rowSubtitle = (performer?.isEmpty == false ? performer : nil) ?? strings.unknownArtist
            let duration = file.duration.map { strings.duration(Int($0)) }
            rowView.update(icon: NewsFeedIcon2k17.audioPlay.image(color: colors.audioPlay), title: rowTitle, subtitle: rowSubtitle, duration: duration, colors: colors)
            rowView.pressed = { [weak self] in
                self?.action?(.openInChannel)
            }
        case let .voice(message, file):
            let duration = file.duration.map { strings.duration(Int($0)) }
            rowView.update(icon: NewsFeedIcon2k17.audioPlay.image(color: colors.audioPlay), title: strings.voiceMessage, subtitle: strings.date(timestamp: message.timestamp, presentationData: presentationData, now: now), duration: duration, colors: colors)
            rowView.pressed = { [weak self] in
                self?.action?(.openInChannel)
            }
        case let .document(message, file):
            let date = strings.date(timestamp: message.timestamp, presentationData: presentationData, now: now)
            let subtitle: String
            if let size = file.size {
                subtitle = "\(strings.fileSize(size)) · \(date)"
            } else {
                subtitle = date
            }
            rowView.update(icon: NewsFeedIcon2k17.document.image(color: colors.rowIconGlyph, backgroundColor: colors.rowIconBackground), title: file.fileName ?? strings.document, subtitle: subtitle, duration: nil, colors: colors)
            rowView.pressed = { [weak self] in
                self?.action?(.openInChannel)
            }
        case let .link(content):
            rowView.update(icon: NewsFeedIcon2k17.link.image(color: colors.rowIconGlyph, backgroundColor: colors.rowIconBackground), title: newsPostCard2k17LinkTitle(content), subtitle: newsPostCard2k17LinkDomain(content), duration: nil, colors: colors)
            rowView.pressed = { [weak self] in
                self?.action?(.webpage)
            }
        }
    }

    /// The footer: the likes (every reaction but paid stars, the heart filled red when the account reacted; no heart for
    /// a channel that allows no reaction), the comments (only for a channel with a discussion, with their count, 0
    /// included), the shares (not for a protected channel), the views on the right. The reference showed no count of
    /// nothing for likes and shares: a post nobody liked had the heart alone.
    private func updateFooter(post: NewsFeedPost2k17, colors: Tokens2k17.NewsFeed.Colors, strings: NewsPostCard2k17Strings) {
        var likeCount = 0
        var isLiked = false
        // An album's reactions are on one of its messages (the chat shows the group's first one's).
        if let reactions = post.reactionsMessage?.effectiveReactions(isTags: false) {
            for reaction in reactions {
                if case .stars = reaction.value {
                    continue
                }
                likeCount += Int(reaction.count)
                if reaction.isSelected {
                    isLiked = true
                }
            }
        }
        self.likeButton.isHidden = post.areReactionsDisabled
        let likeIcon = isLiked ? ProfileIcon2k17.likeFilled.image(color: colors.post.likedGlyph) : ProfileIcon2k17.like.image(color: colors.post.footerGlyph)
        self.likeButton.update(icon: likeIcon, count: likeCount > 0 ? strings.counter(likeCount) : nil, countColor: isLiked ? colors.likedCount : colors.post.footerCount, backgroundColor: colors.post.blockBackground, accessibilityLabel: strings.like, isSelected: isLiked)

        let replies = post.messages.lazy.compactMap({ $0.attributes.lazy.compactMap({ $0 as? ReplyThreadMessageAttribute }).first }).first
        if let replies, replies.commentsPeerId != nil {
            self.commentsButton.isHidden = false
            let count = Int(replies.count)
            self.commentsButton.update(icon: NewsFeedIcon2k17.comment.image(color: colors.post.footerGlyph), count: strings.counter(count), countColor: colors.post.footerCount, backgroundColor: colors.post.blockBackground, accessibilityLabel: strings.comments, isSelected: false)
        } else {
            self.commentsButton.isHidden = true
        }

        let isCopyProtected = post.messages.contains(where: { $0._asMessage().isCopyProtected() })
        self.shareButton.isHidden = isCopyProtected
        let forwards = post.messages.lazy.compactMap({ $0.attributes.lazy.compactMap({ $0 as? ForwardCountMessageAttribute }).first }).first?.count ?? 0
        self.shareButton.update(icon: ProfileIcon2k17.share.image(color: colors.post.footerGlyph), count: forwards > 0 ? strings.counter(forwards) : nil, countColor: colors.post.footerCount, backgroundColor: colors.post.blockBackground, accessibilityLabel: strings.share, isSelected: false)

        if let views = post.messages.lazy.compactMap({ $0.attributes.lazy.compactMap({ $0 as? ViewCountMessageAttribute }).first }).first?.count {
            self.viewsIconView.isHidden = false
            self.viewsLabel.isHidden = false
            self.viewsIconView.image = ProfileIcon2k17.views.image(color: colors.post.viewsGlyph)
            self.viewsLabel.text = strings.counter(views)
            self.viewsLabel.textColor = colors.post.viewsCount
            self.viewsLabel.accessibilityLabel = strings.views
            self.viewsLabel.accessibilityValue = "\(views)"
        } else {
            self.viewsIconView.isHidden = true
            self.viewsLabel.isHidden = true
        }
    }

    /// A tap on a concealed spoiler: the post's spoilers stay revealed from now on.
    private func revealSpoilers() {
        guard let post = self.post, let presentationData = self.presentationData else {
            return
        }
        newsPostCard2k17RevealedSpoilers.insert(post.id)
        self.update(post: post, isExpanded: self.isExpanded, presentationData: presentationData, leftInset: self.leftInset, rightInset: self.rightInset)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let post = self.post, let content = self.content, let presentationData = self.presentationData else {
            return
        }
        let size = self.bounds.size
        let leftInset = self.leftInset
        let rightInset = self.rightInset
        let colors = newsPostCard2k17Colors(theme: presentationData.theme)
        let layout = newsPostCard2k17Layout(post: post, content: content, isExpanded: self.isExpanded, width: size.width, leftInset: leftInset, rightInset: rightInset, presentationData: presentationData)

        // "•••": its square's right edge moreRightInset from the right edge, its top moreTop; the tap target centred on it.
        let moreSquare = ProfileIcon2k17.squareSize
        let moreTapSize = Tokens2k17.Profile.Post.moreTapSize
        let moreCenter = CGPoint(x: size.width - rightInset - Tokens2k17.Profile.Post.moreRightInset - moreSquare / 2.0, y: Tokens2k17.Profile.Post.moreTop + moreSquare / 2.0)
        self.moreButton.frame = CGRect(x: moreCenter.x - moreTapSize / 2.0, y: moreCenter.y - moreTapSize / 2.0, width: moreTapSize, height: moreTapSize)
        // The avatar, the name and the date: from the left safe inset to the "•••"'s tap target (to the "•••"'s right
        // edge when the card has none), the header's height.
        let headerMaxX = self.moreButton.isHidden ? size.width - rightInset - Tokens2k17.Profile.Post.moreRightInset : self.moreButton.frame.minX
        self.headerButton.frame = CGRect(x: leftInset, y: 0.0, width: max(0.0, headerMaxX - leftInset), height: Tokens2k17.NewsFeed.Post.headerBottom)

        if let repostFrame = layout.repostFrame {
            self.repostButton.frame = repostFrame
        }

        self.textView.isHidden = layout.text == nil
        self.textView.frame = layout.textFrame
        self.textView.update(layout: layout.text, firstBaseline: layout.textFirstBaselineInView, spoilerColor: colors.spoiler)

        if let showMoreBaseline = layout.showMoreBaseline {
            self.showMoreButton.isHidden = false
            let textWidth = newsPostCard2k17TextWidth(self.showMoreButton.text, font: Tokens2k17.NewsFeed.Post.showMoreFont)
            let lineTop = showMoreBaseline - Tokens2k17.NewsFeed.Post.textBaselineInLine
            self.showMoreButton.frame = CGRect(x: leftInset + Tokens2k17.Profile.Post.textInset, y: lineTop, width: min(layout.textFrame.width, textWidth) + Tokens2k17.NewsFeed.Post.showMoreTapPadding, height: Tokens2k17.NewsFeed.Post.showMoreLineHeight)
        } else {
            self.showMoreButton.isHidden = true
        }

        if let mediaFrame = layout.mediaFrame {
            self.mediaView.isHidden = false
            self.mediaView.frame = mediaFrame
            for (index, tile) in self.tiles.enumerated() where index < layout.tileFrames.count && index < content.visualMedia.count {
                let tileFrame = layout.tileFrames[index]
                tile.frame = tileFrame
                tile.updateLayout(item: content.visualMedia[index], size: tileFrame.size)
            }
        } else {
            self.mediaView.isHidden = true
        }

        if let linkFrame = layout.linkFrame {
            self.linkCardView.frame = linkFrame
            self.linkCardView.updateLayout(titleLineCount: layout.linkTitleLineCount, colors: colors)
        }
        if let pollFrame = layout.pollFrame {
            self.pollView.frame = pollFrame
            self.pollView.updateLayout(questionLineCount: layout.pollQuestionLineCount)
        }
        for (index, rowView) in self.rowViews.enumerated() where index < layout.rowFrames.count {
            rowView.frame = layout.rowFrames[index]
        }
        if let infoFrame = layout.infoFrame {
            self.infoButton.frame = infoFrame
        }
        if let signerFrame = layout.signerFrame {
            self.signerView.frame = signerFrame
        }

        if let separatorFrame = layout.separatorFrame {
            self.separatorView.isHidden = false
            self.separatorView.frame = separatorFrame
        } else {
            self.separatorView.isHidden = true
        }

        // The footer: likes, comments and shares side by side from the left safe inset, each in the next of the
        // reference's slots, a button not shown leaving no gap (shares in the comments' slot when the channel has none,
        // everything a slot to the left when it allows no reaction); the views at the right. The buttons shown are the
        // last update's, so the slots are worked out here each time, never cached with the post's layout.
        let footerHeight = Tokens2k17.Profile.Post.footerHeight
        let footerTop = layout.footerTop
        let buttonWidth = Tokens2k17.Profile.Post.footerButtonWidth
        var slot = 0
        for button in [self.likeButton, self.commentsButton, self.shareButton] where !button.isHidden {
            button.frame = CGRect(x: leftInset + buttonWidth * CGFloat(slot), y: footerTop, width: buttonWidth, height: footerHeight)
            slot += 1
        }

        if !self.viewsLabel.isHidden {
            let labelWidth = newsPostCard2k17TextWidth(self.viewsLabel.text ?? "", font: Tokens2k17.Profile.Post.viewsCountFont)
            let labelMaxX = size.width - rightInset - Tokens2k17.Profile.Post.viewsRightInset
            let labelX = labelMaxX - labelWidth
            self.viewsLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.viewsCountFont, x: labelX, baseline: footerTop + Tokens2k17.Profile.Post.countBaseline, maxX: labelMaxX)
            let glyphSize = Tokens2k17.Profile.Post.footerGlyphSize
            self.viewsIconView.frame = CGRect(x: labelX - glyphSize, y: footerTop + floorToScreenPixels((footerHeight - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
        }

        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

/// A stand-in user named `name`, for a repost whose author hides their account and is known only by name: the id
/// Telegram's chat gives one (ChatMessageBubbleItemNode), so that the avatar's colour and letters are the same as there.
private func newsPostCard2k17NamedPeer(name: String) -> EnginePeer {
    let id = EnginePeer.Id(namespace: Namespaces.Peer.Empty, id: EnginePeer.Id.Id._internalFromInt64Value(Int64(name.persistentHashValue % 32)))
    return .user(TelegramUser(id: id, accessHash: nil, firstName: name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil))
}

// MARK: - Parts

/// A control that dims while pressed, as the bar buttons of the time did; it draws the card's white (or transparent
/// contents), so that all of it gets touches.
private class NewsPostDimming2k17Control: UIControl {
    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.layer.contents = newsPostCard2k17TransparentContents
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true

        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }
}

/// The header's channel: the avatar, the name with its verified badge, and the date under it, one button (the reference
/// opened the author's page from any of them).
private final class NewsPostHeader2k17Button: NewsPostDimming2k17Control {
    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let verifiedView: UIImageView
    private let dateLabel: UILabel
    private var nameWidth: CGFloat = 0.0

    override init(frame: CGRect) {
        // The placeholder's initials in the proportion the wall's 47 pt avatars have theirs.
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 18.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Profile.Post.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.verifiedView = UIImageView()
        self.verifiedView.isUserInteractionEnabled = false

        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.Profile.Post.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.lineBreakMode = .byTruncatingTail
        self.dateLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.nameLabel)
        self.addSubview(self.verifiedView)
        self.addSubview(self.dateLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, name: String, date: String, isVerified: Bool, colors: Tokens2k17.NewsFeed.Colors) {
        let avatarSize = Tokens2k17.Profile.Post.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        self.nameLabel.text = name
        self.nameLabel.textColor = colors.post.postAuthor
        self.nameWidth = newsPostCard2k17TextWidth(name, font: Tokens2k17.Profile.Post.nameFont)
        self.verifiedView.isHidden = !isVerified
        if isVerified {
            self.verifiedView.image = NewsFeedIcon2k17.verified.image(color: colors.verified)
        }
        self.dateLabel.text = date
        self.dateLabel.textColor = colors.post.postDate

        self.accessibilityLabel = name
        self.accessibilityValue = date
        self.setNeedsLayout()
    }

    /// Its frame starts at the card's left safe inset and top.
    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.bounds.width
        let avatarSize = Tokens2k17.Profile.Post.avatarSize
        self.avatarNode.frame = CGRect(x: Tokens2k17.Profile.Post.avatarLeft, y: Tokens2k17.Profile.Post.avatarTop, width: avatarSize, height: avatarSize)

        let textX = Tokens2k17.Profile.Post.headerTextLeft
        let post = Tokens2k17.NewsFeed.Post.self
        let badgeSpace = self.verifiedView.isHidden ? 0.0 : post.verifiedSpacing + post.verifiedSize
        let nameWidth = max(0.0, min(self.nameWidth, width - textX - badgeSpace))
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.nameFont, x: textX, baseline: Tokens2k17.Profile.Post.nameBaseline, maxX: textX + nameWidth)
        if !self.verifiedView.isHidden {
            let top = Tokens2k17.Profile.Post.nameBaseline - post.nameLabelTopAboveBaseline + post.verifiedTopInLabel
            self.verifiedView.frame = CGRect(x: textX + nameWidth + post.verifiedSpacing, y: top, width: post.verifiedSize, height: post.verifiedSize)
        }
        self.dateLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.dateFont, x: textX, baseline: Tokens2k17.Profile.Post.dateBaseline, maxX: width)
    }
}

/// A forwarded post's original, the reference's repost header: its avatar (40), the repost arrow, its name (with a
/// verified badge) and its date under them; a tap opens it.
private final class NewsPostRepost2k17Button: NewsPostDimming2k17Control {
    private let avatarNode: AvatarNode
    private let arrowView: UIImageView
    private let nameLabel: UILabel
    private let verifiedView: UIImageView
    private let dateLabel: UILabel
    private var nameWidth: CGFloat = 0.0

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 16.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.arrowView = UIImageView()
        self.arrowView.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.NewsFeed.Repost.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.verifiedView = UIImageView()
        self.verifiedView.isUserInteractionEnabled = false

        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.NewsFeed.Repost.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.lineBreakMode = .byTruncatingTail
        self.dateLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.arrowView)
        self.addSubview(self.nameLabel)
        self.addSubview(self.verifiedView)
        self.addSubview(self.dateLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, name: String, date: String, isVerified: Bool, colors: Tokens2k17.NewsFeed.Colors, accessibilityPrefix: String) {
        let avatarSize = Tokens2k17.NewsFeed.Repost.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
        self.arrowView.image = NewsFeedIcon2k17.repost.image(color: colors.repostGlyph)

        self.nameLabel.text = name
        self.nameLabel.textColor = colors.post.postAuthor
        self.nameWidth = newsPostCard2k17TextWidth(name, font: Tokens2k17.NewsFeed.Repost.nameFont)
        self.verifiedView.isHidden = !isVerified
        if isVerified {
            self.verifiedView.image = NewsFeedIcon2k17.verified.image(color: colors.verified)
        }
        self.dateLabel.text = date
        self.dateLabel.textColor = colors.post.postDate

        self.accessibilityLabel = "\(accessibilityPrefix): \(name)"
        self.accessibilityValue = date
        self.setNeedsLayout()
    }

    /// Its frame starts at the card's left safe inset and the row's top.
    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.bounds.width
        let repost = Tokens2k17.NewsFeed.Repost.self
        let post = Tokens2k17.NewsFeed.Post.self
        self.avatarNode.frame = CGRect(x: Tokens2k17.Profile.Post.avatarLeft, y: 0.0, width: repost.avatarSize, height: repost.avatarSize)
        let arrowSize = NewsFeedIcon2k17.repost.size
        self.arrowView.frame = CGRect(x: repost.arrowLeft, y: repost.arrowTop, width: arrowSize.width, height: arrowSize.height)

        let maxX = width - Tokens2k17.Profile.Post.textInset
        let badgeSpace = self.verifiedView.isHidden ? 0.0 : post.verifiedSpacing + post.verifiedSize
        let nameWidth = max(0.0, min(self.nameWidth, maxX - repost.nameLeft - badgeSpace))
        self.nameLabel.frame = moreScreen2k17TextFrame(font: repost.nameFont, x: repost.nameLeft, baseline: repost.nameBaseline, maxX: repost.nameLeft + nameWidth)
        if !self.verifiedView.isHidden {
            let top = repost.nameBaseline - post.nameLabelTopAboveBaseline + post.verifiedTopInLabel
            self.verifiedView.frame = CGRect(x: repost.nameLeft + nameWidth + post.verifiedSpacing, y: top, width: post.verifiedSize, height: post.verifiedSize)
        }
        self.dateLabel.frame = moreScreen2k17TextFrame(font: repost.dateFont, x: repost.dateLeft, baseline: repost.dateBaseline, maxX: maxX)
    }
}

/// A one-line button: «Показать полностью…» in the author's blue, or the grey line of media the card does not draw.
private final class NewsPostLine2k17Button: NewsPostDimming2k17Control {
    private let label: UILabel
    private(set) var text: String = ""
    private var font: UIFont = Tokens2k17.Profile.Post.textFont

    override init(frame: CGRect) {
        self.label = UILabel()
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail
        self.label.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, font: UIFont, textColor: UIColor, backgroundColor: UIColor) {
        self.text = text
        self.font = font
        self.label.text = text
        self.label.font = font
        self.label.textColor = textColor
        self.backgroundColor = backgroundColor
        self.accessibilityLabel = text
        self.setNeedsLayout()
    }

    /// Its frame is a 20 pt line of the text.
    override func layoutSubviews() {
        super.layoutSubviews()

        self.label.frame = moreScreen2k17TextFrame(font: self.font, x: 0.0, baseline: Tokens2k17.NewsFeed.Post.textBaselineInLine, maxX: self.bounds.width)
    }
}

/// A photo or a video of the post: Telegram's picture of it (a node, so that the gallery can fly out of it and back),
/// a video's play button and duration, a GIF's badge.
private final class NewsPostMediaTile2k17View: UIView {
    let imageNode: TransformImageNode
    private let playView: UIImageView
    private let badgeView: UIView
    private let badgeLabel: UILabel

    /// The message and media shown, and whether its picture is the blurred one.
    private(set) var messageId: EngineMessage.Id?
    private var mediaId: EngineMedia.Id?
    private var isBlurred = false
    private var layoutSize: CGSize?
    private var layoutPlaceholder: UIColor?
    /// The colour under the picture until it is in: a photo's placeholder, a video's dark box.
    private var placeholderColor: UIColor?
    /// A photo (not a spoiler's) whose picture is loaded by `updateLayout`, at the size the tile shows it.
    private var photo: (context: AccountContext, reference: ImageMediaReference, peerId: EnginePeer.Id)?
    /// The pixels the photo's picture now loaded is for: a larger tile (the card wider, turned to landscape) loads it
    /// again for its size, a smaller one keeps it.
    private var photoPixelSize: CGSize?

    var pressed: ((EngineMessage.Id) -> Void)?

    /// The gallery shows this media: the picture and its badges are hidden.
    var isMediaHidden = false {
        didSet {
            if self.isMediaHidden != oldValue {
                self.imageNode.isHidden = self.isMediaHidden
                self.playView.alpha = self.isMediaHidden ? 0.0 : 1.0
                self.badgeView.alpha = self.isMediaHidden ? 0.0 : 1.0
            }
        }
    }

    override init(frame: CGRect) {
        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false

        self.playView = UIImageView()
        self.playView.isUserInteractionEnabled = false

        self.badgeView = UIView()
        self.badgeView.isUserInteractionEnabled = false
        self.badgeView.layer.cornerRadius = Tokens2k17.NewsFeed.Media.badgeCornerRadius
        self.badgeLabel = UILabel()
        self.badgeLabel.font = Tokens2k17.NewsFeed.Media.durationFont
        self.badgeLabel.textAlignment = .center
        self.badgeLabel.numberOfLines = 1

        super.init(frame: frame)

        self.clipsToBounds = true
        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]

        self.addSubview(self.imageNode.view)
        self.addSubview(self.playView)
        self.badgeView.addSubview(self.badgeLabel)
        self.addSubview(self.badgeView)

        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        if let messageId = self.messageId {
            self.pressed?(messageId)
        }
    }

    /// Drops the picture and cancels its load.
    func reset() {
        self.imageNode.reset()
        self.messageId = nil
        self.mediaId = nil
        self.layoutSize = nil
        self.photo = nil
        self.photoPixelSize = nil
        self.isMediaHidden = false
    }

    /// The tile's media: its placeholder colour, its badges, its picture's load when it is another media.
    func update(context: AccountContext, item: NewsPostVisualMedia2k17, colors: Tokens2k17.NewsFeed.Colors, strings: NewsPostCard2k17Strings) {
        self.messageId = item.message.id
        switch item.kind {
        case .photo:
            self.placeholderColor = colors.photoPlaceholder
            self.playView.isHidden = true
            self.badgeView.isHidden = true
            self.accessibilityLabel = strings.photo
            self.accessibilityValue = nil
        case let .video(duration):
            self.placeholderColor = colors.videoBackground
            self.playView.isHidden = false
            self.playView.image = NewsFeedIcon2k17.videoPlay.image(color: colors.videoPlayGlyph, backgroundColor: colors.videoPlayBackground)
            if let duration {
                self.badgeView.isHidden = false
                self.badgeLabel.text = strings.duration(duration)
            } else {
                self.badgeView.isHidden = true
            }
            self.accessibilityLabel = strings.video
            self.accessibilityValue = duration.flatMap { strings.duration($0) }
        case .gif:
            self.placeholderColor = colors.videoBackground
            self.playView.isHidden = true
            self.badgeView.isHidden = false
            self.badgeLabel.text = strings.gif
            self.accessibilityLabel = strings.gif
            self.accessibilityValue = nil
        }
        // The placeholder's colour, which also lets all of the tile get touches.
        self.backgroundColor = self.placeholderColor
        self.badgeView.backgroundColor = colors.videoBadgeBackground
        self.badgeLabel.textColor = colors.videoBadgeForeground

        let mediaId: EngineMedia.Id?
        switch item.media {
        case let .image(image):
            mediaId = image.imageId
        case let .file(file):
            mediaId = file.fileId
        default:
            mediaId = nil
        }
        if self.mediaId != mediaId || self.isBlurred != item.hasSpoiler || mediaId == nil {
            self.mediaId = mediaId
            self.isBlurred = item.hasSpoiler
            self.layoutSize = nil
            self.photo = nil
            self.photoPixelSize = nil
            let reference = MessageReference(item.message._asMessage())
            switch item.media {
            case let .image(image):
                let photoReference: ImageMediaReference = .message(message: reference, media: image)
                if item.hasSpoiler {
                    // A spoiler is drawn blurred: Telegram's grid picture of its thumbnail is all it needs.
                    let side = Tokens2k17.NewsFeed.Media.representationSide
                    self.imageNode.setSignal(mediaGridMessagePhoto(account: context.account, userLocation: .peer(item.message.id.peerId), photoReference: photoReference, fullRepresentationSize: CGSize(width: side, height: side), blurred: true), attemptSynchronously: false)
                } else {
                    // Loaded by updateLayout, which knows the size it is shown at (newsPostCard2k17Photo).
                    self.photo = (context, photoReference, item.message.id.peerId)
                }
            case let .file(file):
                self.imageNode.setSignal(chatMessageVideoThumbnail(account: context.account, userLocation: .peer(item.message.id.peerId), fileReference: .message(message: reference, media: file), blurred: item.hasSpoiler), attemptSynchronously: false)
            default:
                self.imageNode.reset()
            }
        }
        self.setNeedsLayout()
    }

    /// Lays the picture out at `size` (centre-cropped to it), the badges in their corners.
    func updateLayout(item: NewsPostVisualMedia2k17, size: CGSize) {
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.imageNode.frame = bounds
        if let photo = self.photo, size.width > 0.0, size.height > 0.0 {
            let pixelSize = newsPostCard2k17PhotoPixelSize(dimensions: item.dimensions, size: size)
            if let current = self.photoPixelSize, current.width >= pixelSize.width, current.height >= pixelSize.height {
                // The picture loaded is big enough: it is drawn at the new size from the same file.
            } else {
                self.photoPixelSize = pixelSize
                self.imageNode.setSignal(newsPostCard2k17Photo(context: photo.context, userLocation: .peer(photo.peerId), photoReference: photo.reference, pixelSize: pixelSize), attemptSynchronously: false)
            }
        }
        let placeholderColor = self.placeholderColor ?? UIColor.clear
        if self.layoutSize != size || self.layoutPlaceholder != placeholderColor {
            self.layoutSize = size
            self.layoutPlaceholder = placeholderColor
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: item.dimensions.aspectFilled(size), boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: placeholderColor))
            apply()
        }

        let media = Tokens2k17.NewsFeed.Media.self
        let playSize = media.playSize
        self.playView.frame = CGRect(x: floorToScreenPixels((size.width - playSize) / 2.0), y: floorToScreenPixels((size.height - playSize) / 2.0), width: playSize, height: playSize)

        if !self.badgeView.isHidden {
            let isGif: Bool
            if case .gif = item.kind {
                isGif = true
            } else {
                isGif = false
            }
            let text = self.badgeLabel.text ?? ""
            let padding = isGif ? media.gifPadding : media.durationPadding
            let height = isGif ? media.gifHeight : media.durationHeight
            let baseline = isGif ? media.gifBaseline : media.durationBaseline
            let textWidth = newsPostCard2k17TextWidth(text, font: media.durationFont)
            let badgeWidth = textWidth + padding * 2.0
            self.badgeView.frame = CGRect(x: size.width - media.badgeInset - badgeWidth, y: size.height - media.badgeInset - height, width: badgeWidth, height: height)
            self.badgeLabel.frame = moreScreen2k17TextFrame(font: media.durationFont, x: 0.0, baseline: baseline, maxX: badgeWidth)
        }
    }
}

/// A link's preview with a picture, the reference's link card: the picture across its top, the title and the domain
/// under it, the button on the right; one button that opens the page.
private final class NewsPostLinkCard2k17View: NewsPostDimming2k17Control {
    private let imageNode: TransformImageNode
    private let titleLabel: UILabel
    private let domainLabel: UILabel
    private let buttonView: UIView
    private let buttonLabel: UILabel

    private var imageId: EngineMedia.Id?
    private var imageDimensions = CGSize()
    private var layoutSize: CGSize?
    /// The picture, loaded by `updateLayout` at the size the card shows it (newsPostCard2k17Photo), and the pixels the
    /// load now running is for (a larger card loads it again for its size).
    private var photo: (context: AccountContext, reference: ImageMediaReference, peerId: EnginePeer.Id)?
    private var photoPixelSize: CGSize?

    override init(frame: CGRect) {
        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.NewsFeed.Link.titleFont
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.domainLabel = UILabel()
        self.domainLabel.font = Tokens2k17.NewsFeed.Link.domainFont
        self.domainLabel.numberOfLines = 1
        self.domainLabel.lineBreakMode = .byTruncatingTail
        self.domainLabel.isUserInteractionEnabled = false

        self.buttonView = UIView()
        self.buttonView.isUserInteractionEnabled = false
        self.buttonView.layer.cornerRadius = Tokens2k17.NewsFeed.Link.buttonCornerRadius
        self.buttonView.layer.borderWidth = Tokens2k17.NewsFeed.Link.buttonBorderWidth
        self.buttonLabel = UILabel()
        self.buttonLabel.font = Tokens2k17.NewsFeed.Link.buttonFont
        self.buttonLabel.textAlignment = .center
        self.buttonLabel.numberOfLines = 1

        super.init(frame: frame)

        self.clipsToBounds = true
        self.layer.cornerRadius = Tokens2k17.NewsFeed.BorderedCard.cornerRadius
        self.layer.borderWidth = Tokens2k17.NewsFeed.BorderedCard.borderWidth

        self.addSubview(self.imageNode.view)
        self.addSubview(self.titleLabel)
        self.addSubview(self.domainLabel)
        self.buttonView.addSubview(self.buttonLabel)
        self.addSubview(self.buttonView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reset() {
        self.imageNode.reset()
        self.imageId = nil
        self.layoutSize = nil
        self.photo = nil
        self.photoPixelSize = nil
    }

    func update(context: AccountContext, message: EngineMessage, content: TelegramMediaWebpageLoadedContent, image: TelegramMediaImage, colors: Tokens2k17.NewsFeed.Colors, strings: NewsPostCard2k17Strings) {
        self.backgroundColor = colors.post.blockBackground
        self.layer.borderColor = colors.cardBorder.cgColor
        self.imageNode.backgroundColor = colors.photoPlaceholder

        let title = newsPostCard2k17LinkTitle(content)
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.linkTitle
        let domain = newsPostCard2k17LinkDomain(content)
        self.domainLabel.text = domain
        self.domainLabel.textColor = colors.attachmentSubtitle
        self.buttonLabel.text = content.instantPage != nil ? strings.read : strings.open
        self.buttonLabel.textColor = colors.linkButton
        self.buttonView.layer.borderColor = colors.linkButton.cgColor

        self.accessibilityLabel = title
        self.accessibilityValue = domain

        if self.imageId != image.imageId {
            self.imageId = image.imageId
            self.imageDimensions = largestImageRepresentation(image.representations)?.dimensions.cgSize ?? CGSize(width: 1.0, height: 1.0)
            self.layoutSize = nil
            // Loaded by updateLayout, which knows the size it is shown at. (Telegram's link snippet picture is a 120 px
            // thumbnail, made for a chat's small preview: soft across the card.)
            self.photo = (context, .message(message: MessageReference(message._asMessage()), media: image), message.id.peerId)
            self.photoPixelSize = nil
        }
        self.setNeedsLayout()
    }

    func updateLayout(titleLineCount: Int, colors: Tokens2k17.NewsFeed.Colors) {
        let link = Tokens2k17.NewsFeed.Link.self
        let size = self.bounds.size

        let imageSize = CGSize(width: size.width, height: link.photoHeight)
        self.imageNode.frame = CGRect(origin: CGPoint(), size: imageSize)
        if let photo = self.photo, imageSize.width > 0.0, imageSize.height > 0.0 {
            let pixelSize = newsPostCard2k17PhotoPixelSize(dimensions: self.imageDimensions, size: imageSize)
            if let current = self.photoPixelSize, current.width >= pixelSize.width, current.height >= pixelSize.height {
                // The picture loaded is big enough: it is drawn at the new size from the same file.
            } else {
                self.photoPixelSize = pixelSize
                self.imageNode.setSignal(newsPostCard2k17Photo(context: photo.context, userLocation: .peer(photo.peerId), photoReference: photo.reference, pixelSize: pixelSize), attemptSynchronously: false)
            }
        }
        if self.layoutSize != imageSize {
            self.layoutSize = imageSize
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: self.imageDimensions.aspectFilled(imageSize), boundingSize: imageSize, intrinsicInsets: UIEdgeInsets(), emptyColor: colors.photoPlaceholder))
            apply()
        }

        let buttonWidth = newsPostCard2k17TextWidth(self.buttonLabel.text ?? "", font: link.buttonFont) + link.buttonPadding * 2.0
        let textTop = link.photoHeight
        let buttonFrame = CGRect(x: size.width - link.buttonRightInset - buttonWidth, y: floorToScreenPixels(textTop + (size.height - textTop - link.buttonHeight) / 2.0), width: buttonWidth, height: link.buttonHeight)
        self.buttonView.frame = buttonFrame
        self.buttonLabel.frame = moreScreen2k17TextFrame(font: link.buttonFont, x: 0.0, baseline: link.buttonBaseline, maxX: buttonWidth)

        let titleMaxX = buttonFrame.minX - link.buttonSpacing
        self.titleLabel.numberOfLines = titleLineCount
        self.titleLabel.frame = newsPostCard2k17MultilineFrame(font: link.titleFont, x: link.textLeft, firstBaseline: textTop + link.titleFirstBaseline, width: titleMaxX - link.textLeft, lineCount: titleLineCount)
        let lastTitleBaseline = textTop + link.titleFirstBaseline + CGFloat(max(0, titleLineCount - 1)) * link.titleLineHeight
        self.domainLabel.frame = moreScreen2k17TextFrame(font: link.domainFont, x: link.textLeft, baseline: lastTitleBaseline + link.domainBelowTitle, maxX: titleMaxX)
    }
}

/// A poll, the reference's poll card: the question, its kind and votes, the answers with their shares of the votes once
/// known (the account voted, or the poll is closed). It does not vote: a tap opens the post in its channel.
private final class NewsPostPoll2k17View: NewsPostDimming2k17Control {
    private let questionLabel: UILabel
    private let subtitleLabel: UILabel
    private var answerViews: [NewsPostPollAnswer2k17View] = []

    override init(frame: CGRect) {
        self.questionLabel = UILabel()
        self.questionLabel.font = Tokens2k17.NewsFeed.Poll.questionFont
        self.questionLabel.lineBreakMode = .byTruncatingTail
        self.questionLabel.isUserInteractionEnabled = false

        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = Tokens2k17.NewsFeed.Poll.subtitleFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail
        self.subtitleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.cornerRadius = Tokens2k17.NewsFeed.BorderedCard.cornerRadius
        self.layer.borderWidth = Tokens2k17.NewsFeed.BorderedCard.borderWidth

        self.addSubview(self.questionLabel)
        self.addSubview(self.subtitleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(poll: TelegramMediaPoll, colors: Tokens2k17.NewsFeed.Colors, strings: NewsPostCard2k17Strings) {
        self.backgroundColor = colors.post.blockBackground
        self.layer.borderColor = colors.cardBorder.cgColor

        self.questionLabel.text = poll.text
        self.questionLabel.textColor = colors.attachmentTitle

        let isAnonymous = poll.publicity == .anonymous
        var subtitle: String
        switch poll.kind {
        case .poll:
            subtitle = isAnonymous ? strings.anonymousPoll : strings.publicPoll
        case .quiz:
            subtitle = isAnonymous ? strings.anonymousQuiz : strings.quiz
        }
        let totalVoters = Int(poll.results.totalVoters ?? 0)
        if totalVoters > 0 {
            subtitle += ", " + strings.votes(totalVoters)
        }
        self.subtitleLabel.text = subtitle
        self.subtitleLabel.textColor = colors.attachmentSubtitle

        while self.answerViews.count < poll.options.count {
            let answerView = NewsPostPollAnswer2k17View()
            self.addSubview(answerView)
            self.answerViews.append(answerView)
        }
        while self.answerViews.count > poll.options.count {
            self.answerViews.removeLast().removeFromSuperview()
        }
        // The shares: known once the server sends each answer's voters (to an account that voted, or for a closed poll).
        let voters = poll.results.voters
        var answerLabels: [String] = []
        for (index, option) in poll.options.enumerated() {
            let optionVoters = voters?.first(where: { $0.opaqueIdentifier == option.opaqueIdentifier })
            var fraction: CGFloat?
            if voters != nil && totalVoters > 0 {
                fraction = CGFloat(Int(optionVoters?.count ?? 0)) / CGFloat(totalVoters)
            }
            let percent = fraction.flatMap { strings.percent(Int(($0 * 100.0).rounded())) }
            self.answerViews[index].update(text: option.text, fraction: fraction, percent: percent, isSelected: optionVoters?.selected ?? false, colors: colors)
            answerLabels.append([option.text, percent].compactMap { $0 }.joined(separator: " "))
        }

        self.accessibilityLabel = "\(strings.poll): \(poll.text)"
        self.accessibilityValue = ([subtitle] + answerLabels).joined(separator: ", ")
        self.setNeedsLayout()
    }

    func updateLayout(questionLineCount: Int) {
        let poll = Tokens2k17.NewsFeed.Poll.self
        let size = self.bounds.size
        self.questionLabel.numberOfLines = questionLineCount
        self.questionLabel.frame = newsPostCard2k17MultilineFrame(font: poll.questionFont, x: poll.textLeft, firstBaseline: poll.questionFirstBaseline, width: size.width - poll.textLeft * 2.0, lineCount: questionLineCount)
        let lastQuestionBaseline = poll.questionFirstBaseline + CGFloat(max(0, questionLineCount - 1)) * poll.questionLineHeight
        let subtitleBaseline = lastQuestionBaseline + poll.subtitleBelowQuestion
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: poll.subtitleFont, x: poll.textLeft, baseline: subtitleBaseline, maxX: size.width - poll.textLeft)
        let answersTop = moreScreen2k17Round(subtitleBaseline + poll.answersBelowSubtitle)
        for (index, answerView) in self.answerViews.enumerated() {
            answerView.frame = CGRect(x: poll.answerInset, y: answersTop + CGFloat(index) * poll.answerPitch, width: max(0.0, size.width - poll.answerInset * 2.0), height: poll.answerHeight)
        }
    }
}

/// A poll's answer: the track, its fill to the answer's share, the text, the voted check and the percentage.
private final class NewsPostPollAnswer2k17View: UIView {
    private let fillView: UIView
    private let textLabel: UILabel
    private let percentLabel: UILabel
    private let checkView: UIImageView
    private var fraction: CGFloat?

    override init(frame: CGRect) {
        self.fillView = UIView()
        self.textLabel = UILabel()
        self.textLabel.font = Tokens2k17.NewsFeed.Poll.answerFont
        self.textLabel.numberOfLines = 1
        self.textLabel.lineBreakMode = .byTruncatingTail
        self.percentLabel = UILabel()
        self.percentLabel.font = Tokens2k17.NewsFeed.Poll.percentFont
        self.percentLabel.numberOfLines = 1
        self.checkView = UIImageView()

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.layer.cornerRadius = Tokens2k17.NewsFeed.Poll.answerCornerRadius
        self.addSubview(self.fillView)
        self.addSubview(self.textLabel)
        self.addSubview(self.checkView)
        self.addSubview(self.percentLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, fraction: CGFloat?, percent: String?, isSelected: Bool, colors: Tokens2k17.NewsFeed.Colors) {
        self.fraction = fraction
        self.backgroundColor = colors.pollTrack
        self.fillView.backgroundColor = colors.pollFill
        self.fillView.isHidden = fraction == nil
        self.textLabel.text = text
        self.textLabel.textColor = colors.pollAnswer
        self.percentLabel.text = percent
        self.percentLabel.textColor = colors.pollPercent
        self.percentLabel.isHidden = percent == nil
        self.checkView.isHidden = !isSelected
        if isSelected {
            self.checkView.image = NewsFeedIcon2k17.pollCheck.image(color: colors.pollCheck)
        }
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let poll = Tokens2k17.NewsFeed.Poll.self
        let size = self.bounds.size
        self.fillView.frame = CGRect(x: 0.0, y: 0.0, width: floorToScreenPixels(size.width * min(1.0, max(0.0, self.fraction ?? 0.0))), height: size.height)

        var textMaxX = size.width - poll.percentRightInset
        if !self.percentLabel.isHidden {
            let percentWidth = newsPostCard2k17TextWidth(self.percentLabel.text ?? "", font: poll.percentFont)
            let percentMaxX = size.width - poll.percentRightInset
            self.percentLabel.frame = moreScreen2k17TextFrame(font: poll.percentFont, x: percentMaxX - percentWidth, baseline: poll.percentBaseline, maxX: percentMaxX)
            textMaxX = percentMaxX - percentWidth - poll.answerTextSpacing
        }
        if !self.checkView.isHidden {
            let checkX = textMaxX + poll.answerTextSpacing - poll.checkSpacing - poll.checkSize
            self.checkView.frame = CGRect(x: checkX, y: poll.checkTop, width: poll.checkSize, height: poll.checkSize)
            textMaxX = checkX - poll.answerTextSpacing
        }
        self.textLabel.frame = moreScreen2k17TextFrame(font: poll.answerFont, x: poll.answerTextLeft, baseline: poll.answerTextBaseline, maxX: max(poll.answerTextLeft, textMaxX))
    }
}

/// A row under the text (the reference's audio, document and page rows): the 40 pt icon, the title and the grey
/// subtitle, an audio's duration on the right.
private final class NewsPostRow2k17View: NewsPostDimming2k17Control {
    private let iconView: UIImageView
    private let titleLabel: UILabel
    private let subtitleLabel: UILabel
    private let durationLabel: UILabel

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.NewsFeed.Rows.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = Tokens2k17.NewsFeed.Rows.subtitleFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail
        self.subtitleLabel.isUserInteractionEnabled = false

        self.durationLabel = UILabel()
        self.durationLabel.font = Tokens2k17.NewsFeed.Rows.subtitleFont
        self.durationLabel.numberOfLines = 1
        self.durationLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.iconView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.subtitleLabel)
        self.addSubview(self.durationLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(icon: UIImage, title: String, subtitle: String, duration: String?, colors: Tokens2k17.NewsFeed.Colors) {
        self.backgroundColor = colors.post.blockBackground
        self.iconView.image = icon
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.attachmentTitle
        self.subtitleLabel.text = subtitle
        self.subtitleLabel.textColor = colors.attachmentSubtitle
        self.durationLabel.text = duration
        self.durationLabel.textColor = colors.attachmentSubtitle
        self.durationLabel.isHidden = duration == nil

        self.accessibilityLabel = title
        self.accessibilityValue = [subtitle, duration].compactMap { $0 }.joined(separator: ", ")
        self.setNeedsLayout()
    }

    /// Its frame starts at the card's text inset.
    override func layoutSubviews() {
        super.layoutSubviews()

        let rows = Tokens2k17.NewsFeed.Rows.self
        let width = self.bounds.width
        self.iconView.frame = CGRect(x: 0.0, y: 0.0, width: rows.iconSize, height: rows.iconSize)

        // The row's left edge is the card's text inset: the texts' left edge and the duration's right edge are the
        // card's, moved into the row.
        let textX = rows.textLeft - Tokens2k17.Profile.Post.textInset
        let maxX = width + Tokens2k17.Profile.Post.textInset - rows.durationRightInset
        var textMaxX = maxX
        if !self.durationLabel.isHidden {
            let durationWidth = newsPostCard2k17TextWidth(self.durationLabel.text ?? "", font: rows.subtitleFont)
            self.durationLabel.frame = moreScreen2k17TextFrame(font: rows.subtitleFont, x: maxX - durationWidth, baseline: rows.subtitleBaseline, maxX: maxX)
            textMaxX = maxX - durationWidth - rows.durationSpacing
        }
        self.titleLabel.frame = moreScreen2k17TextFrame(font: rows.titleFont, x: textX, baseline: rows.titleBaseline, maxX: textMaxX)
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: rows.subtitleFont, x: textX, baseline: rows.subtitleBaseline, maxX: textMaxX)
    }
}

/// The author's signature: the reference's signer row, the person glyph and the name in the author's blue.
private final class NewsPostSigner2k17View: UIView {
    private let iconView: UIImageView
    private let nameLabel: UILabel

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.NewsFeed.Signer.font
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.isAccessibilityElement = true
        self.accessibilityTraits = .staticText
        self.addSubview(self.iconView)
        self.addSubview(self.nameLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(name: String, colors: Tokens2k17.NewsFeed.Colors) {
        self.iconView.image = NewsFeedIcon2k17.signer.image(color: colors.repostGlyph)
        self.nameLabel.text = name
        self.nameLabel.textColor = colors.post.postAuthor
        self.accessibilityLabel = name
        self.setNeedsLayout()
    }

    /// Its frame starts at the card's text inset.
    override func layoutSubviews() {
        super.layoutSubviews()

        let signer = Tokens2k17.NewsFeed.Signer.self
        self.iconView.frame = CGRect(x: 0.0, y: signer.iconTop, width: signer.iconSize, height: signer.iconSize)
        let textX = signer.textLeft - Tokens2k17.Profile.Post.textInset
        self.nameLabel.frame = moreScreen2k17TextFrame(font: signer.font, x: textX, baseline: signer.nameBaseline, maxX: self.bounds.width)
    }
}

/// A footer button (like, comments, share): the glyph's square and the count after it, if any. The glyph and the count
/// dim while it is pressed.
private final class NewsPostFooter2k17Button: UIControl {
    private let iconView: UIImageView
    private let countLabel: UILabel

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        self.countLabel = UILabel()
        self.countLabel.font = Tokens2k17.Profile.Post.countFont
        self.countLabel.numberOfLines = 1
        self.countLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.iconView)
        self.addSubview(self.countLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true

        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.iconView.layer.removeAllAnimations()
                self.countLabel.layer.removeAllAnimations()
                self.iconView.alpha = Tokens2k17.More.highlightedAlpha
                self.countLabel.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.iconView.alpha = 1.0
                    self.countLabel.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(icon: UIImage, count: String?, countColor: UIColor, backgroundColor: UIColor, accessibilityLabel: String, isSelected: Bool) {
        // The card's white, so that all of the button gets touches.
        self.backgroundColor = backgroundColor
        self.iconView.image = icon
        self.countLabel.text = count
        self.countLabel.textColor = countColor
        self.countLabel.isHidden = count == nil

        self.accessibilityLabel = accessibilityLabel
        self.accessibilityValue = count
        self.accessibilityTraits = isSelected ? [.button, .selected] : .button
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let glyphSize = Tokens2k17.Profile.Post.footerGlyphSize
        self.iconView.frame = CGRect(x: Tokens2k17.Profile.Post.footerGlyphLeft, y: floorToScreenPixels((size.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)

        // The count keeps its whole width, even past the button's edge (a long number in a narrow button).
        let countX = Tokens2k17.Profile.Post.footerCountLeft
        let countWidth = newsPostCard2k17TextWidth(self.countLabel.text ?? "", font: Tokens2k17.Profile.Post.countFont)
        self.countLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.countFont, x: countX, baseline: Tokens2k17.Profile.Post.countBaseline, maxX: countX + countWidth)
    }
}
