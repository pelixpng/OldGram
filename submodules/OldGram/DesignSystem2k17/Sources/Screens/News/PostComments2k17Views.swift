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

// OldGram: the rows and the input bar of the 2к17 «Запись» screen (PostScreen2k17), a channel post's comments in the
// reference's two-level threads (its 2019 threads in the 2018 look, the user's design): a comment row
// (PostCommentRow2k17View) of level 1 (a comment to the post) or 2 (an answer in its thread, with the answered name in
// the dative after the author's), «— Показать N ответов» (PostCommentsShowReplies2k17View), the thread's «Комментарий»
// row (PostCommentsThreadField2k17View), «Показать ещё K из M комментариев» over the first thread
// (PostCommentsShowOlder2k17View), and the reference's 2018 input bar (PostCommentInputBar2k17View). Metrics and
// colours are in Tokens2k17.PostComments, the glyphs in PostCommentsIcon2k17, the texts in PostScreen2k17Strings. The
// views report what was pressed; the screen does it.

/// The comments' colours for `theme`: night for a dark theme, day otherwise.
func postComments2k17Colors(theme: PresentationTheme) -> Tokens2k17.PostComments.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.PostComments.night : Tokens2k17.PostComments.day
}

/// Transparent contents for a control that draws nothing itself, so that all of it gets touches: a layer that renders
/// nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
private let postComments2k17TransparentContents: CGImage? = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
    context.clear(CGRect(origin: CGPoint(), size: size))
})?.cgImage

/// `text`'s width in `font`, rounded up to a whole point.
private func postComments2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

// MARK: - A comment's content

/// A photo or a video of a comment (an album's item).
private struct PostCommentVisualMedia2k17 {
    enum Kind {
        case photo
        case video(duration: Int?)
        case gif(size: Int64?)
    }

    let message: EngineMessage
    let media: EngineMedia
    let dimensions: CGSize
    let kind: Kind
    /// Telegram's spoiler over the media: drawn blurred (the viewer shows it clear).
    let hasSpoiler: Bool
}

/// What a comment row shows, read from its messages (oldest first).
private struct PostCommentContent2k17 {
    /// The text: the first message with one (an album's caption), with its entities.
    var text: String = ""
    var entities: [MessageTextEntity] = []
    var visualMedia: [PostCommentVisualMedia2k17] = []
    /// A message with media the row does not draw (a sticker, a voice message, a file, a poll, a location…): one grey
    /// line saying what it is, which opens it.
    var infoMessage: EngineMessage?

    init(comment: NewsComment2k17) {
        for message in comment.messages {
            if self.text.isEmpty && !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.text = message.text
                self.entities = message.textEntitiesAttribute?.entities ?? []
            }
            let hasSpoiler = message.attributes.contains(where: { $0 is MediaSpoilerMessageAttribute })
            var hasDrawnMedia = false
            var hasOtherMedia = false
            for media in message.engineMedia {
                switch media {
                case let .image(image):
                    if let dimensions = largestImageRepresentation(image.representations)?.dimensions.cgSize, dimensions.width > 0.0, dimensions.height > 0.0 {
                        self.visualMedia.append(PostCommentVisualMedia2k17(message: message, media: media, dimensions: dimensions, kind: .photo, hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    }
                case let .file(file):
                    if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
                        hasOtherMedia = true
                        break
                    }
                    var dimensions = file.dimensions?.cgSize ?? CGSize()
                    if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
                        dimensions = file.isInstantVideo ? CGSize(width: 1.0, height: 1.0) : CGSize(width: 16.0, height: 9.0)
                    }
                    if file.isAnimated {
                        self.visualMedia.append(PostCommentVisualMedia2k17(message: message, media: media, dimensions: dimensions, kind: .gif(size: file.size), hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    } else if file.isVideo {
                        self.visualMedia.append(PostCommentVisualMedia2k17(message: message, media: media, dimensions: dimensions, kind: .video(duration: file.duration.map { Int($0) }), hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    } else {
                        hasOtherMedia = true
                    }
                case .webpage, .action:
                    // A link's preview: the link is in the text.
                    break
                default:
                    hasOtherMedia = true
                }
            }
            if hasOtherMedia && !hasDrawnMedia && self.infoMessage == nil {
                self.infoMessage = message
            }
        }
    }
}

// MARK: - Text

/// A comment's text in the design's 18 pt lines: CoreText's line breaks over Telegram's attributed string (its entities'
/// links, fonts and spoilers). Comments are shown whole.
private final class PostCommentTextLayout2k17 {
    let string: NSAttributedString
    let lines: [CTLine]
    /// The spoilers still concealed: drawn as filled rects; a tap on one reveals the comment's.
    let concealedSpoilers: [NSRange]

    init(string: NSAttributedString, concealedSpoilers: [NSRange], width: CGFloat) {
        self.string = string
        self.concealedSpoilers = concealedSpoilers
        let typesetter = CTTypesetterCreateWithAttributedString(string as CFAttributedString)
        let length = string.length
        var lines: [CTLine] = []
        var location = 0
        while location < length {
            let count = CTTypesetterSuggestLineBreak(typesetter, location, Double(width))
            if count <= 0 {
                break
            }
            lines.append(CTTypesetterCreateLine(typesetter, CFRange(location: location, length: count)))
            location += count
        }
        self.lines = lines
    }
}

/// What a tap on the text hit.
private enum PostCommentTextItem2k17 {
    case link(NewsPostLink2k17)
    case spoiler
}

/// Whether a text link shows something else than its target (Telegram asks before opening such a link), as the feed's
/// card decides it.
private func postComments2k17IsConcealed(url: String, text: String) -> Bool {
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

/// The text: its lines drawn one under the other, Row.textLineHeight apart. It takes touches only over a link or a
/// concealed spoiler, so that the rest of it is the row's (its sheet).
private final class PostCommentText2k17View: UIView {
    private var layout: PostCommentTextLayout2k17?
    private var firstBaseline: CGFloat = 0.0
    private var spoilerColor: UIColor?

    var itemPressed: ((PostCommentTextItem2k17) -> Void)?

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

    func update(layout: PostCommentTextLayout2k17?, firstBaseline: CGFloat, spoilerColor: UIColor) {
        if self.layout === layout && self.firstBaseline == firstBaseline && self.spoilerColor == spoilerColor {
            return
        }
        self.layout = layout
        self.firstBaseline = firstBaseline
        self.spoilerColor = spoilerColor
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
    private func item(at point: CGPoint) -> PostCommentTextItem2k17? {
        guard let layout = self.layout else {
            return nil
        }
        let row = Tokens2k17.PostComments.Row.self
        let lineIndex = Int(floor((point.y - (self.firstBaseline - row.textBaselineInLine)) / row.textLineHeight))
        if lineIndex < 0 || lineIndex >= layout.lines.count {
            return nil
        }
        let line = layout.lines[lineIndex]
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        if point.x < 0.0 || point.x > lineWidth {
            return nil
        }
        var index = CTLineGetStringIndexForPosition(line, CGPoint(x: point.x, y: 0.0))
        if index == kCFNotFound {
            return nil
        }
        // The caret's index nearest to x: the character under x is the one before it when the caret is right of x.
        if CTLineGetOffsetForStringIndex(line, index, nil) > point.x {
            index -= 1
        }
        let lineRange = CTLineGetStringRange(line)
        if index < lineRange.location || index >= lineRange.location + lineRange.length {
            return nil
        }
        let string = layout.string
        if index < 0 || index >= string.length {
            return nil
        }
        if layout.concealedSpoilers.contains(where: { NSLocationInRange(index, $0) }) {
            return .spoiler
        }
        var range = NSRange()
        if let url = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.URL), at: index, effectiveRange: &range) as? String {
            let text = (string.string as NSString).substring(with: range)
            return .link(.url(url, concealed: postComments2k17IsConcealed(url: url, text: text)))
        }
        if let mention = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerMention), at: index, effectiveRange: nil) as? TelegramPeerMention {
            return .link(.peerMention(mention.peerId))
        }
        if let mention = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerTextMention), at: index, effectiveRange: nil) as? String {
            return .link(.mention(mention))
        }
        if let hashtag = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.Hashtag), at: index, effectiveRange: nil) as? TelegramHashtag {
            return .link(.hashtag(hashtag.hashtag))
        }
        if let command = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.BotCommand), at: index, effectiveRange: nil) as? String {
            return .link(.botCommand(command))
        }
        return nil
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let layout = self.layout else {
            return
        }
        let lineHeight = Tokens2k17.PostComments.Row.textLineHeight
        context.saveGState()
        // UIKit's y axis goes down: the text matrix flips the glyphs back, as Telegram's TextNode draws them.
        context.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
        for (index, line) in layout.lines.enumerated() {
            let baseline = self.firstBaseline + CGFloat(index) * lineHeight
            if baseline - lineHeight > rect.maxY || baseline + lineHeight < rect.minY {
                continue
            }
            if let spoilerColor = self.spoilerColor {
                self.drawSpoilers(context: context, layout: layout, line: line, baseline: baseline, color: spoilerColor)
            }
            context.textPosition = CGPoint(x: 0.0, y: baseline)
            CTLineDraw(line, context)
            self.drawDecorations(context: context, line: line, baseline: baseline)
        }
        context.restoreGState()
    }

    /// The concealed spoilers' rects on `line`: their glyphs are drawn clear over them.
    private func drawSpoilers(context: CGContext, layout: PostCommentTextLayout2k17, line: CTLine, baseline: CGFloat, color: UIColor) {
        if layout.concealedSpoilers.isEmpty {
            return
        }
        let lineRange = CTLineGetStringRange(line)
        let lineStart = lineRange.location
        let lineEnd = lineStart + lineRange.length
        context.setFillColor(color.cgColor)
        for spoiler in layout.concealedSpoilers {
            let start = max(spoiler.location, lineStart)
            let end = min(spoiler.location + spoiler.length, lineEnd)
            if start >= end {
                continue
            }
            let x0 = CTLineGetOffsetForStringIndex(line, start, nil)
            let x1 = CTLineGetOffsetForStringIndex(line, end, nil)
            let spoilerRect = CGRect(x: min(x0, x1), y: baseline - 13.0, width: abs(x1 - x0), height: 17.0)
            let radius = Tokens2k17.PostComments.Row.spoilerCornerRadius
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

// MARK: - A comment row's layout

/// A row's frames for a comment and width: the static height and the row's layout share it, so that they always agree.
private final class PostCommentRowLayout2k17 {
    let avatarFrame: CGRect
    /// The text column's left edge and width.
    let columnLeft: CGFloat
    let columnWidth: CGFloat
    let nameBaseline: CGFloat
    let text: PostCommentTextLayout2k17?
    /// The text's view, and its first baseline from the view's top.
    let textFrame: CGRect
    let textFirstBaselineInView: CGFloat
    /// The photos and videos: their block, and each one's frame in it, in the content's order.
    let mediaFrame: CGRect?
    let tileFrames: [CGRect]
    /// The grey line of other media: a text line's frame (its baseline Row.textBaselineInLine under its top).
    let infoFrame: CGRect?
    let dateBaseline: CGFloat
    let height: CGFloat

    init(content: PostCommentContent2k17, text: PostCommentTextLayout2k17?, isReply: Bool, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        let row = Tokens2k17.PostComments.Row.self
        let avatarSize = isReply ? row.replyAvatarSize : row.avatarSize
        let avatarLeft = isReply ? row.replyAvatarLeft : row.avatarLeft
        self.avatarFrame = CGRect(x: leftInset + avatarLeft, y: row.avatarTop, width: avatarSize, height: avatarSize)
        let columnLeft = leftInset + (isReply ? row.replyTextLeft : row.textLeft)
        let columnWidth = max(0.0, width - rightInset - row.textRightInset - columnLeft)
        self.columnLeft = columnLeft
        self.columnWidth = columnWidth
        self.nameBaseline = row.nameBaseline

        // The last line drawn under the name (the text's, the grey line's), if any.
        var lastBaseline: CGFloat?

        self.text = text
        if let text, !text.lines.isEmpty {
            let firstBaseline = row.nameBaseline + row.textBelowName
            let last = firstBaseline + CGFloat(text.lines.count - 1) * row.textLineHeight
            // The view starts a line above the first baseline, so that tall glyphs (emoji) are not cut, and ends half a
            // line under the last one, for the descenders.
            self.textFrame = CGRect(x: columnLeft, y: firstBaseline - row.textLineHeight, width: columnWidth, height: last - firstBaseline + row.textLineHeight * 1.5)
            self.textFirstBaselineInView = row.textLineHeight
            lastBaseline = last
        } else {
            self.textFrame = CGRect()
            self.textFirstBaselineInView = 0.0
        }

        // The photos and videos: one at its aspect in a small square, several in Telegram's mosaic.
        if !content.visualMedia.isEmpty {
            let top: CGFloat
            if let lastBaseline {
                top = lastBaseline + row.mediaBelowText
            } else {
                top = row.nameBaseline + row.mediaBelowName
            }
            var tileFrames: [CGRect]
            var blockSize: CGSize
            if content.visualMedia.count == 1, let item = content.visualMedia.first {
                let side = min(row.mediaMaxSide, columnWidth)
                let scale = min(side / item.dimensions.width, side / item.dimensions.height)
                var size = CGSize(width: floorToScreenPixels(item.dimensions.width * scale), height: floorToScreenPixels(item.dimensions.height * scale))
                size.width = min(side, max(min(row.mediaMinSide, side), size.width))
                size.height = min(side, max(row.mediaMinSide, size.height))
                blockSize = size
                tileFrames = [CGRect(origin: CGPoint(), size: size)]
            } else {
                let side = min(row.albumMaxSide, columnWidth)
                let (items, size) = chatMessageBubbleMosaicLayout(maxSize: CGSize(width: side, height: side), itemSizes: content.visualMedia.map { $0.dimensions }, spacing: row.mediaSpacing, fillWidth: false)
                tileFrames = items.map { $0.0 }
                blockSize = CGSize(width: ceil(size.width), height: ceil(size.height))
            }
            if blockSize.width <= 0.0 || blockSize.height <= 0.0 {
                blockSize = CGSize(width: row.mediaMinSide, height: row.mediaMinSide)
                tileFrames = tileFrames.map { _ in CGRect(origin: CGPoint(), size: blockSize) }
            }
            self.mediaFrame = CGRect(x: columnLeft, y: top, width: blockSize.width, height: blockSize.height)
            self.tileFrames = tileFrames
            self.infoFrame = nil
            self.dateBaseline = top + blockSize.height + row.dateBelowMedia
        } else {
            self.mediaFrame = nil
            self.tileFrames = []
            if content.infoMessage != nil {
                let baseline = lastBaseline.map { $0 + row.infoBelowText } ?? (row.nameBaseline + row.textBelowName)
                self.infoFrame = CGRect(x: columnLeft, y: baseline - row.textBaselineInLine, width: columnWidth, height: row.textLineHeight)
                lastBaseline = baseline
            } else {
                self.infoFrame = nil
            }
            if let lastBaseline {
                self.dateBaseline = lastBaseline + row.dateBelowText
            } else {
                self.dateBaseline = row.nameBaseline + row.textBelowName
            }
        }

        self.height = ceil(max(self.dateBaseline + row.bottomInset, self.avatarFrame.maxY + row.avatarTop))
    }
}

/// What a row's layout depends on: a cached layout is used again while it is the same.
private struct PostCommentRowLayout2k17Key: Equatable {
    let isReply: Bool
    let width: CGFloat
    let leftInset: CGFloat
    let rightInset: CGFloat
    let isDark: Bool
    let languageCode: String
    let spoilersRevealed: Bool
    let messageIds: [EngineMessage.Id]
    let texts: [String]
    let entities: [[MessageTextEntity]]
    let media: [[EngineMedia]]
}

/// The layouts made, per row (one each: the list asks for a row's height in one width at a time). Main thread only.
private var postCommentRow2k17LayoutCache: [UInt32: (key: PostCommentRowLayout2k17Key, layout: PostCommentRowLayout2k17)] = [:]

/// The comments whose spoilers were revealed by a tap, for as long as the app runs. Main thread only.
private var postCommentRow2k17RevealedSpoilers = Set<UInt32>()

/// The bold italic of the text's size.
private let postCommentRow2k17BoldItalicFont: UIFont = {
    let base = Tokens2k17.PostComments.Row.textFont
    if let descriptor = base.fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) {
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }
    return Tokens2k17.PostComments.Row.boldFont
}()

/// `comment`'s layout in a list `width` wide whose content keeps `leftInset` and `rightInset` from its edges: the
/// cached one while nothing it depends on changed.
private func postCommentRow2k17Layout(comment: NewsComment2k17, content: PostCommentContent2k17, isReply: Bool, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, presentationData: PresentationData) -> PostCommentRowLayout2k17 {
    let spoilersRevealed = postCommentRow2k17RevealedSpoilers.contains(comment.stableId)
    let key = PostCommentRowLayout2k17Key(
        isReply: isReply,
        width: width,
        leftInset: leftInset,
        rightInset: rightInset,
        isDark: presentationData.theme.overallDarkAppearance,
        languageCode: presentationData.strings.baseLanguageCode,
        spoilersRevealed: spoilersRevealed,
        messageIds: comment.messages.map { $0.id },
        texts: comment.messages.map { $0.text },
        entities: comment.messages.map { $0.textEntitiesAttribute?.entities ?? [] },
        media: comment.messages.map { $0.engineMedia }
    )
    if let cached = postCommentRow2k17LayoutCache[comment.stableId], cached.key == key {
        return cached.layout
    }

    let row = Tokens2k17.PostComments.Row.self
    let colors = postComments2k17Colors(theme: presentationData.theme)
    let columnLeft = leftInset + (isReply ? row.replyTextLeft : row.textLeft)
    let columnWidth = max(0.0, width - rightInset - row.textRightInset - columnLeft)

    var textLayout: PostCommentTextLayout2k17?
    if !content.text.isEmpty && columnWidth > 0.0 {
        let font = row.textFont
        let string = NSMutableAttributedString(attributedString: stringWithAppliedEntities(content.text, entities: content.entities, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat, baseColor: colors.text, linkColor: colors.link, baseFont: font, linkFont: font, boldFont: row.boldFont, italicFont: row.italicFont, boldItalicFont: postCommentRow2k17BoldItalicFont, fixedFont: row.fixedFont, blockQuoteFont: font, underlineLinks: false, message: nil))
        // The text without its trailing white space.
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
            textLayout = PostCommentTextLayout2k17(string: string, concealedSpoilers: concealedSpoilers, width: columnWidth)
        }
    }

    let layout = PostCommentRowLayout2k17(content: content, text: textLayout, isReply: isReply, width: width, leftInset: leftInset, rightInset: rightInset)
    if postCommentRow2k17LayoutCache.count >= 2000 {
        postCommentRow2k17LayoutCache.removeAll()
    }
    postCommentRow2k17LayoutCache[comment.stableId] = (key, layout)
    return layout
}

// MARK: - A comment row

/// A comment row, level 1 or 2: the author's avatar and name (with the answered name in the dative and an anonymous
/// admin's title after it, in grey), the text with its links, the photos and videos, a grey line for other media, then
/// the date and «Ответить» on one line with the heart on its right. A tap anywhere else opens the comment's sheet
/// (`.menu`), as the reference's did; a long press too.
final class PostCommentRow2k17View: UIView {
    private let context: AccountContext

    private let backgroundControl: PostCommentRowBackground2k17Control
    private let avatarButton: PostCommentsDimming2k17Control
    private let avatarNode: AvatarNode
    private var avatarIsReply: Bool?
    private let nameLabel: UILabel
    private let nameButton: PostCommentsDimming2k17Control
    private let textView: PostCommentText2k17View
    private let mediaView: UIView
    private var tiles: [PostCommentMediaTile2k17View] = []
    private let infoButton: PostCommentsDimming2k17Control
    private let infoLabel: UILabel
    private let dateLabel: UILabel
    private let replyButton: PostCommentsDimming2k17Control
    private let replyLabel: UILabel
    private let likeButton: PostCommentsDimming2k17Control
    private let likeIconView: UIImageView
    private let likeCountLabel: UILabel
    private let failedButton: PostCommentsDimming2k17Control
    private let failedIconView: UIImageView

    /// The last update's; nil before it.
    private var comment: NewsComment2k17?
    private var content: PostCommentContent2k17?
    private var isReply = false
    private var presentationData: PresentationData?
    private var strings: PostScreen2k17Strings?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    private var nameWidth: CGFloat = 0.0
    private var hiddenMediaIds = Set<EngineMessage.Id>()

    var action: ((NewsCommentAction2k17) -> Void)?

    /// The discussion allows no reaction (paid ones aside): no heart. Not part of `update`, so set it before it (or
    /// update again); false by default.
    var areReactionsDisabled = false {
        didSet {
            if self.areReactionsDisabled != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    init(context: AccountContext) {
        self.context = context

        self.backgroundControl = PostCommentRowBackground2k17Control()
        self.avatarButton = PostCommentsDimming2k17Control()
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.PostComments.Row.avatarPlaceholderFontSize))
        self.avatarNode.isUserInteractionEnabled = false
        self.nameLabel = UILabel()
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false
        self.nameButton = PostCommentsDimming2k17Control()
        self.textView = PostCommentText2k17View()
        self.mediaView = UIView()
        self.mediaView.clipsToBounds = true
        self.mediaView.layer.cornerRadius = Tokens2k17.PostComments.Row.mediaCornerRadius
        self.mediaView.layer.cornerCurve = .continuous
        self.infoButton = PostCommentsDimming2k17Control()
        self.infoLabel = UILabel()
        self.infoLabel.font = Tokens2k17.PostComments.Row.textFont
        self.infoLabel.numberOfLines = 1
        self.infoLabel.lineBreakMode = .byTruncatingTail
        self.infoLabel.isUserInteractionEnabled = false
        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.PostComments.Row.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.lineBreakMode = .byTruncatingTail
        self.dateLabel.isUserInteractionEnabled = false
        self.replyButton = PostCommentsDimming2k17Control()
        self.replyLabel = UILabel()
        self.replyLabel.font = Tokens2k17.PostComments.Row.replyButtonFont
        self.replyLabel.numberOfLines = 1
        self.replyLabel.isUserInteractionEnabled = false
        self.likeButton = PostCommentsDimming2k17Control()
        self.likeIconView = UIImageView()
        self.likeIconView.isUserInteractionEnabled = false
        self.likeCountLabel = UILabel()
        self.likeCountLabel.font = Tokens2k17.PostComments.Row.likeCountFont
        self.likeCountLabel.numberOfLines = 1
        self.likeCountLabel.isUserInteractionEnabled = false
        self.failedButton = PostCommentsDimming2k17Control()
        self.failedIconView = UIImageView()
        self.failedIconView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.backgroundControl)
        self.avatarButton.addSubview(self.avatarNode.view)
        self.addSubview(self.avatarButton)
        self.addSubview(self.nameLabel)
        self.addSubview(self.nameButton)
        self.addSubview(self.mediaView)
        self.infoButton.addSubview(self.infoLabel)
        self.addSubview(self.infoButton)
        self.addSubview(self.dateLabel)
        self.replyButton.addSubview(self.replyLabel)
        self.addSubview(self.replyButton)
        self.likeButton.addSubview(self.likeIconView)
        self.likeButton.addSubview(self.likeCountLabel)
        self.addSubview(self.likeButton)
        self.failedButton.addSubview(self.failedIconView)
        self.addSubview(self.failedButton)
        // The text over the name, which its first line's emoji may reach into; it takes touches only over its links.
        self.addSubview(self.textView)

        self.backgroundControl.pressed = { [weak self] in
            self?.action?(.menu)
        }
        self.avatarButton.pressed = { [weak self] in
            self?.action?(.author)
        }
        self.nameButton.pressed = { [weak self] in
            self?.action?(.author)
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
        self.infoButton.pressed = { [weak self] in
            guard let self, let message = self.content?.infoMessage else {
                return
            }
            self.action?(.media(message.id))
        }
        self.replyButton.pressed = { [weak self] in
            self?.action?(.reply)
        }
        self.likeButton.pressed = { [weak self] in
            self?.action?(.like)
        }
        self.failedButton.pressed = { [weak self] in
            self?.action?(.resend)
        }

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(self.longPressed(_:)))
        self.addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began {
            self.action?(.menu)
        }
    }

    /// The row's height for `comment` (level 2 when `isReply`) in a list `width` wide whose content keeps `leftInset`
    /// and `rightInset` from its edges.
    static func height(comment: NewsComment2k17, isReply: Bool, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, presentationData: PresentationData) -> CGFloat {
        let content = PostCommentContent2k17(comment: comment)
        return postCommentRow2k17Layout(comment: comment, content: content, isReply: isReply, width: width, leftInset: leftInset, rightInset: rightInset, presentationData: presentationData).height
    }

    /// The node showing `messageId`'s photo or video, for the gallery's transition; nil if the row does not show it.
    func mediaTransition(messageId: EngineMessage.Id) -> NewsPostMediaTransition2k17? {
        guard let tile = self.tiles.first(where: { !$0.isHidden && $0.messageId == messageId }) else {
            return nil
        }
        let imageNode = tile.imageNode
        return (node: imageNode, rect: imageNode.bounds, snapshot: { [weak imageNode] in
            return (imageNode?.view.snapshotContentTree(unhide: true), nil)
        })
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

    /// Before a reused cell shows another comment: drops the pictures and cancels their loads.
    func prepareForReuse() {
        for tile in self.tiles {
            tile.reset()
        }
        self.hiddenMediaIds = []
        self.comment = nil
        self.content = nil
        self.backgroundControl.isHighlighted = false
    }

    func update(comment: NewsComment2k17, isReply: Bool, presentationData: PresentationData, strings: PostScreen2k17Strings, leftInset: CGFloat, rightInset: CGFloat) {
        self.comment = comment
        self.isReply = isReply
        self.presentationData = presentationData
        self.strings = strings
        self.leftInset = leftInset
        self.rightInset = rightInset

        let content = PostCommentContent2k17(comment: comment)
        self.content = content
        let colors = postComments2k17Colors(theme: presentationData.theme)
        let feedStrings = NewsPostCard2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        let row = Tokens2k17.PostComments.Row.self

        self.backgroundColor = colors.background
        self.backgroundControl.update(color: colors.background, highlightedColor: colors.highlightedBackground)
        self.mediaView.backgroundColor = colors.background

        // The avatar: a reply's is smaller, its placeholder's initials too.
        if self.avatarIsReply != isReply {
            self.avatarIsReply = isReply
            self.avatarNode.font = avatarPlaceholderFont(size: isReply ? row.replyAvatarPlaceholderFontSize : row.avatarPlaceholderFontSize)
        }
        let avatarSize = isReply ? row.replyAvatarSize : row.avatarSize
        if let author = comment.author {
            self.avatarButton.isHidden = false
            self.avatarNode.setPeer(context: self.context, theme: presentationData.theme, peer: author, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
        } else {
            self.avatarButton.isHidden = true
        }

        // The name, an anonymous admin's title, whom it answers.
        let name = comment.author?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? ""
        let nameString = NSMutableAttributedString(string: name, attributes: [.font: row.nameFont, .foregroundColor: colors.name])
        var suffixes: [String] = []
        if let signature = comment.authorSignature, !signature.isEmpty {
            suffixes.append(signature)
        }
        if let reply = comment.replyTo, let replyName = reply.authorName, !replyName.isEmpty {
            suffixes.append(strings.replyTarget(replyName, isCommunity: reply.isCommunity))
        }
        for suffix in suffixes {
            nameString.append(NSAttributedString(string: " " + suffix, attributes: [.font: row.nameSuffixFont, .foregroundColor: colors.secondaryText]))
        }
        self.nameLabel.attributedText = nameString
        self.nameWidth = postComments2k17TextWidth(name, font: row.nameFont)
        self.avatarButton.accessibilityLabel = name
        self.nameButton.accessibilityLabel = name
        self.nameButton.isHidden = comment.author == nil

        // The photos and videos: a tile each, made as needed.
        while self.tiles.count < content.visualMedia.count {
            let tile = PostCommentMediaTile2k17View()
            tile.pressed = { [weak self] messageId in
                self?.action?(.media(messageId))
            }
            self.mediaView.addSubview(tile)
            self.tiles.append(tile)
        }
        for (index, tile) in self.tiles.enumerated() {
            if index < content.visualMedia.count {
                tile.isHidden = false
                tile.update(context: self.context, item: content.visualMedia[index], colors: colors, strings: feedStrings)
                tile.isMediaHidden = self.hiddenMediaIds.contains(content.visualMedia[index].message.id)
            } else {
                tile.isHidden = true
                tile.reset()
            }
        }

        // Any other media: what Telegram calls it, in grey.
        if let infoMessage = content.infoMessage {
            self.infoButton.isHidden = false
            let contentSettings = self.context.currentContentSettings.with { $0 }
            let kind = messageContentKind(contentSettings: contentSettings, message: infoMessage, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: self.context.account.peerId)
            let text = foldLineBreaks(stringForMediaKind(kind, strings: presentationData.strings).0.string)
            self.infoLabel.text = text
            self.infoLabel.textColor = colors.info
            self.infoButton.accessibilityLabel = text
        } else {
            self.infoButton.isHidden = true
        }

        // The date line: the date (or the comment's sending state) and «Ответить».
        if comment.isFailed {
            self.dateLabel.text = strings.notSent
            self.dateLabel.textColor = colors.failed
        } else if comment.isSending {
            self.dateLabel.text = strings.sending
            self.dateLabel.textColor = colors.secondaryText
        } else {
            self.dateLabel.text = strings.date(timestamp: comment.message.timestamp, presentationData: presentationData, now: Date())
            self.dateLabel.textColor = colors.secondaryText
        }
        self.replyLabel.text = strings.reply
        self.replyLabel.textColor = colors.replyButton
        self.replyButton.accessibilityLabel = strings.reply

        // The heart: filled red when the account liked it, its count when anybody did.
        if comment.isLiked {
            self.likeIconView.image = PostCommentsIcon2k17.likeFilled.image(color: colors.liked)
        } else {
            self.likeIconView.image = PostCommentsIcon2k17.like.image(color: colors.likeGlyph)
        }
        self.likeCountLabel.text = comment.likeCount > 0 ? feedStrings.counter(comment.likeCount) : nil
        self.likeCountLabel.textColor = comment.isLiked ? colors.liked : colors.secondaryText
        self.likeButton.accessibilityLabel = strings.likeAccessibility
        self.likeButton.accessibilityValue = comment.likeCount > 0 ? "\(comment.likeCount)" : nil
        self.likeButton.accessibilityTraits = comment.isLiked ? [.button, .selected] : .button

        self.failedIconView.image = PostCommentsIcon2k17.failed.image(color: colors.failed)
        self.failedButton.accessibilityLabel = strings.resendAccessibility

        self.setNeedsLayout()
    }

    /// A tap on a concealed spoiler: the comment's spoilers stay revealed from now on.
    private func revealSpoilers() {
        guard let comment = self.comment, let presentationData = self.presentationData, let strings = self.strings else {
            return
        }
        postCommentRow2k17RevealedSpoilers.insert(comment.stableId)
        self.update(comment: comment, isReply: self.isReply, presentationData: presentationData, strings: strings, leftInset: self.leftInset, rightInset: self.rightInset)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let comment = self.comment, let content = self.content, let presentationData = self.presentationData else {
            return
        }
        let size = self.bounds.size
        let row = Tokens2k17.PostComments.Row.self
        let colors = postComments2k17Colors(theme: presentationData.theme)
        let layout = postCommentRow2k17Layout(comment: comment, content: content, isReply: self.isReply, width: size.width, leftInset: self.leftInset, rightInset: self.rightInset, presentationData: presentationData)

        self.backgroundControl.frame = CGRect(origin: CGPoint(), size: size)

        self.avatarButton.frame = layout.avatarFrame
        self.avatarNode.frame = CGRect(origin: CGPoint(), size: layout.avatarFrame.size)

        // The name line, the whole column wide; its tap target the name's width (the grey part is the row's).
        let columnMaxX = layout.columnLeft + layout.columnWidth
        self.nameLabel.frame = moreScreen2k17TextFrame(font: row.nameFont, x: layout.columnLeft, baseline: layout.nameBaseline, maxX: columnMaxX)
        let nameTapWidth = min(self.nameWidth, layout.columnWidth)
        self.nameButton.frame = CGRect(x: layout.columnLeft, y: layout.nameBaseline - row.replyTapHeight / 2.0 - 4.0, width: nameTapWidth, height: row.replyTapHeight)

        self.textView.isHidden = layout.text == nil
        self.textView.frame = layout.textFrame
        self.textView.update(layout: layout.text, firstBaseline: layout.textFirstBaselineInView, spoilerColor: colors.spoiler)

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

        if let infoFrame = layout.infoFrame {
            self.infoButton.frame = infoFrame
            self.infoLabel.frame = moreScreen2k17TextFrame(font: row.textFont, x: 0.0, baseline: row.textBaselineInLine, maxX: infoFrame.width)
        }

        // The heart (with its count) at the right of the date's line, or a failed comment's mark; nothing while sending.
        let dateBaseline = layout.dateBaseline
        let rightEdge = size.width - self.rightInset - row.likeRightInset
        let heartCenterY = dateBaseline - row.likeAboveDateBaseline + row.likeSize / 2.0
        var trailingMinX = rightEdge
        self.likeButton.isHidden = comment.isSending || comment.isFailed || self.areReactionsDisabled
        if !self.likeButton.isHidden {
            let countText = self.likeCountLabel.text ?? ""
            let countWidth = countText.isEmpty ? 0.0 : postComments2k17TextWidth(countText, font: row.likeCountFont)
            let heartX = countText.isEmpty ? rightEdge - row.likeSize : rightEdge - countWidth - row.likeCountSpacing - row.likeSize
            let contentWidth = rightEdge - heartX
            let tapWidth = max(row.likeTapWidth, contentWidth + row.replyTapPadding * 2.0)
            let buttonFrame = CGRect(x: rightEdge - contentWidth - (tapWidth - contentWidth) / 2.0, y: heartCenterY - row.replyTapHeight / 2.0, width: tapWidth, height: row.replyTapHeight)
            self.likeButton.frame = buttonFrame
            self.likeIconView.frame = CGRect(x: heartX - buttonFrame.minX, y: heartCenterY - row.likeSize / 2.0 - buttonFrame.minY, width: row.likeSize, height: row.likeSize)
            if countText.isEmpty {
                self.likeCountLabel.isHidden = true
            } else {
                self.likeCountLabel.isHidden = false
                let countFrame = moreScreen2k17TextFrame(font: row.likeCountFont, x: rightEdge - countWidth, baseline: dateBaseline + row.likeCountBelowDateBaseline, maxX: rightEdge)
                self.likeCountLabel.frame = countFrame.offsetBy(dx: -buttonFrame.minX, dy: -buttonFrame.minY)
            }
            trailingMinX = heartX
        }
        self.failedButton.isHidden = !comment.isFailed
        if comment.isFailed {
            let side = row.failedSize
            let buttonSide = row.likeTapWidth
            let iconFrame = CGRect(x: rightEdge - side, y: heartCenterY - side / 2.0, width: side, height: side)
            self.failedButton.frame = CGRect(x: iconFrame.midX - buttonSide / 2.0, y: iconFrame.midY - buttonSide / 2.0, width: buttonSide, height: buttonSide)
            self.failedIconView.frame = CGRect(x: (buttonSide - side) / 2.0, y: (buttonSide - side) / 2.0, width: side, height: side)
            trailingMinX = iconFrame.minX
        }

        // The date, and «Ответить» after it (not for a comment not sent yet), short of the heart.
        let lineMaxX = max(layout.columnLeft, trailingMinX - 8.0)
        let showsReply = !comment.isSending && !comment.isFailed
        let replyWidth = postComments2k17TextWidth(self.replyLabel.text ?? "", font: row.replyButtonFont)
        let dateText = self.dateLabel.text ?? ""
        let dateMaxWidth = max(0.0, lineMaxX - layout.columnLeft - (showsReply ? replyWidth + row.replyButtonSpacing : 0.0))
        let dateWidth = min(postComments2k17TextWidth(dateText, font: row.dateFont), dateMaxWidth)
        self.dateLabel.frame = moreScreen2k17TextFrame(font: row.dateFont, x: layout.columnLeft, baseline: dateBaseline, maxX: layout.columnLeft + dateWidth)
        self.replyButton.isHidden = !showsReply
        if showsReply {
            let replyX = layout.columnLeft + dateWidth + row.replyButtonSpacing
            let buttonFrame = CGRect(x: replyX - row.replyTapPadding, y: dateBaseline - 4.0 - row.replyTapHeight / 2.0, width: replyWidth + row.replyTapPadding * 2.0, height: row.replyTapHeight)
            self.replyButton.frame = buttonFrame
            let labelFrame = moreScreen2k17TextFrame(font: row.replyButtonFont, x: replyX, baseline: dateBaseline, maxX: replyX + replyWidth)
            self.replyLabel.frame = labelFrame.offsetBy(dx: -buttonFrame.minX, dy: -buttonFrame.minY)
        }
    }
}

// MARK: - Parts

/// A control that dims while pressed, as the bar buttons of the time did; transparent contents, so that all of it gets
/// touches.
private class PostCommentsDimming2k17Control: UIControl {
    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.layer.contents = postComments2k17TransparentContents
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

/// The row behind a comment's parts: grey while pressed, a tap opens the comment's sheet.
private final class PostCommentRowBackground2k17Control: UIControl {
    var pressed: (() -> Void)?
    private var color: UIColor = .clear
    private var highlightedColor: UIColor = .clear

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isAccessibilityElement = false
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(color: UIColor, highlightedColor: UIColor) {
        self.color = color
        self.highlightedColor = highlightedColor
        self.backgroundColor = self.isHighlighted ? highlightedColor : color
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.backgroundColor = self.highlightedColor
            } else {
                UIView.animate(withDuration: 0.3, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.backgroundColor = self.color
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }
}

/// A photo or a video of a comment: Telegram's picture of it (a node, so that the gallery can fly out of it and back),
/// a video's play triangle and duration, a GIF's badge.
private final class PostCommentMediaTile2k17View: UIView {
    let imageNode: TransformImageNode
    private let badgeView: UIView
    private let badgePlayView: UIImageView
    private let badgeLabel: UILabel

    private(set) var messageId: EngineMessage.Id?
    private var mediaId: EngineMedia.Id?
    private var isBlurred = false
    private var layoutSize: CGSize?
    private var layoutPlaceholder: UIColor?
    private var placeholderColor: UIColor?
    private var isVideo = false

    var pressed: ((EngineMessage.Id) -> Void)?

    /// The gallery shows this media: the picture and its badge are hidden.
    var isMediaHidden = false {
        didSet {
            if self.isMediaHidden != oldValue {
                self.imageNode.isHidden = self.isMediaHidden
                self.badgeView.alpha = self.isMediaHidden ? 0.0 : 1.0
            }
        }
    }

    override init(frame: CGRect) {
        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false

        self.badgeView = UIView()
        self.badgeView.isUserInteractionEnabled = false
        self.badgeView.layer.cornerRadius = Tokens2k17.PostComments.Row.badgeCornerRadius
        self.badgePlayView = UIImageView()
        self.badgeLabel = UILabel()
        self.badgeLabel.font = Tokens2k17.PostComments.Row.badgeFont
        self.badgeLabel.numberOfLines = 1

        super.init(frame: frame)

        self.clipsToBounds = true
        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]

        self.addSubview(self.imageNode.view)
        self.badgeView.addSubview(self.badgePlayView)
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
        self.isMediaHidden = false
    }

    /// The tile's media: its placeholder colour, its badge, its picture's load when it is another media.
    func update(context: AccountContext, item: PostCommentVisualMedia2k17, colors: Tokens2k17.PostComments.Colors, strings: NewsPostCard2k17Strings) {
        self.messageId = item.message.id
        switch item.kind {
        case .photo:
            self.placeholderColor = colors.photoPlaceholder
            self.badgeView.isHidden = true
            self.isVideo = false
            self.accessibilityLabel = strings.photo
            self.accessibilityValue = nil
        case let .video(duration):
            self.placeholderColor = colors.videoBackground
            self.isVideo = true
            self.badgeView.isHidden = false
            self.badgeLabel.text = duration.map { strings.duration($0) }
            self.accessibilityLabel = strings.video
            self.accessibilityValue = duration.map { strings.duration($0) }
        case let .gif(size):
            self.placeholderColor = colors.videoBackground
            self.isVideo = false
            self.badgeView.isHidden = false
            // As the reference had it in 2018: «GIF · 400 КБ».
            if let size, size > 0 {
                self.badgeLabel.text = "\(strings.gif) · \(strings.fileSize(size))"
            } else {
                self.badgeLabel.text = strings.gif
            }
            self.accessibilityLabel = strings.gif
            self.accessibilityValue = nil
        }
        self.backgroundColor = self.placeholderColor
        self.badgeView.backgroundColor = colors.badgeBackground
        self.badgeLabel.textColor = colors.badgeForeground
        self.badgePlayView.isHidden = !self.isVideo
        self.badgePlayView.image = PostCommentsIcon2k17.play.image(color: colors.badgeForeground)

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
            let reference = MessageReference(item.message._asMessage())
            switch item.media {
            case let .image(image):
                let side = Tokens2k17.NewsFeed.Media.representationSide
                self.imageNode.setSignal(mediaGridMessagePhoto(account: context.account, userLocation: .peer(item.message.id.peerId), photoReference: .message(message: reference, media: image), fullRepresentationSize: CGSize(width: side, height: side), blurred: item.hasSpoiler), attemptSynchronously: false)
            case let .file(file):
                self.imageNode.setSignal(chatMessageVideoThumbnail(account: context.account, userLocation: .peer(item.message.id.peerId), fileReference: .message(message: reference, media: file), blurred: item.hasSpoiler), attemptSynchronously: false)
            default:
                self.imageNode.reset()
            }
        }
        self.setNeedsLayout()
    }

    /// Lays the picture out at `size` (centre-cropped to it), the badge in its corner.
    func updateLayout(item: PostCommentVisualMedia2k17, size: CGSize) {
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.imageNode.frame = bounds
        let placeholderColor = self.placeholderColor ?? UIColor.clear
        if self.layoutSize != size || self.layoutPlaceholder != placeholderColor {
            self.layoutSize = size
            self.layoutPlaceholder = placeholderColor
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: item.dimensions.aspectFilled(size), boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: placeholderColor))
            apply()
        }

        let row = Tokens2k17.PostComments.Row.self
        let text = self.badgeLabel.text ?? ""
        if self.badgeView.isHidden || (text.isEmpty && !self.isVideo) {
            self.badgeView.isHidden = true
            return
        }
        let playSize = PostCommentsIcon2k17.play.size
        let textWidth = text.isEmpty ? 0.0 : postComments2k17TextWidth(text, font: row.badgeFont)
        var contentWidth = textWidth
        if self.isVideo {
            contentWidth += playSize.width + (text.isEmpty ? 0.0 : row.badgePlaySpacing)
        }
        let badgeWidth = min(size.width - row.badgeInset * 2.0, contentWidth + row.badgePadding * 2.0)
        self.badgeView.frame = CGRect(x: size.width - row.badgeInset - badgeWidth, y: size.height - row.badgeInset - row.badgeHeight, width: max(0.0, badgeWidth), height: row.badgeHeight)
        var x = row.badgePadding
        if self.isVideo {
            self.badgePlayView.frame = CGRect(x: x, y: floorToScreenPixels((row.badgeHeight - playSize.height) / 2.0), width: playSize.width, height: playSize.height)
            x += playSize.width + row.badgePlaySpacing
        }
        self.badgeLabel.frame = moreScreen2k17TextFrame(font: row.badgeFont, x: x, baseline: row.badgeBaseline, maxX: max(x, badgeWidth - row.badgePadding))
    }
}

// MARK: - «Показать N ответов»

/// «— Показать N ответов» under a thread's first answer: a tap shows the rest of the thread in place.
final class PostCommentsShowReplies2k17View: UIControl {
    static let height: CGFloat = Tokens2k17.PostComments.ShowReplies.height

    private let dashView: UIView
    private let label: UILabel
    private var leftInset: CGFloat = 0.0

    override init(frame: CGRect) {
        self.dashView = UIView()
        self.dashView.isUserInteractionEnabled = false
        self.label = UILabel()
        self.label.font = Tokens2k17.PostComments.ShowReplies.font
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail
        self.label.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
        self.addSubview(self.dashView)
        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(count: Int, presentationData: PresentationData, strings: PostScreen2k17Strings, leftInset: CGFloat) {
        let colors = postComments2k17Colors(theme: presentationData.theme)
        self.leftInset = leftInset
        // The list's colour, which also lets all of the row get touches.
        self.backgroundColor = colors.background
        self.dashView.backgroundColor = colors.dash
        self.label.textColor = colors.showReplies
        self.label.text = strings.showReplies(count)
        self.accessibilityLabel = self.label.text
        self.setNeedsLayout()
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            let alpha: CGFloat = self.isHighlighted ? Tokens2k17.More.highlightedAlpha : 1.0
            if self.isHighlighted {
                self.label.layer.removeAllAnimations()
                self.label.alpha = alpha
                self.dashView.alpha = alpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.label.alpha = alpha
                    self.dashView.alpha = alpha
                })
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.PostComments.ShowReplies.self
        self.dashView.frame = CGRect(x: self.leftInset + tokens.dashLeft, y: moreScreen2k17Round(tokens.baseline - tokens.dashAboveBaseline - tokens.dashThickness / 2.0), width: tokens.dashWidth, height: tokens.dashThickness)
        let x = self.leftInset + tokens.textLeft
        self.label.frame = moreScreen2k17TextFrame(font: tokens.font, x: x, baseline: tokens.baseline, maxX: max(x, self.bounds.width - self.leftInset - Tokens2k17.PostComments.Row.textRightInset))
    }
}

// MARK: - The thread's «Комментарий»

/// A thread's «Комментарий» row: the account's avatar and a pill; a tap starts a reply to the thread's first comment in
/// the input bar. Its content keeps `leftInset` from both sides.
final class PostCommentsThreadField2k17View: UIControl {
    static let height: CGFloat = Tokens2k17.PostComments.ThreadField.height

    private let context: AccountContext
    private let avatarNode: AvatarNode
    private let pillView: UIView
    private let placeholderLabel: UILabel
    private var leftInset: CGFloat = 0.0

    init(context: AccountContext) {
        self.context = context
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.PostComments.Row.replyAvatarPlaceholderFontSize))
        self.avatarNode.isUserInteractionEnabled = false
        self.pillView = UIView()
        self.pillView.isUserInteractionEnabled = false
        self.pillView.layer.cornerRadius = Tokens2k17.PostComments.ThreadField.pillHeight / 2.0
        self.pillView.layer.borderWidth = Tokens2k17.PostComments.ThreadField.borderWidth
        self.placeholderLabel = UILabel()
        self.placeholderLabel.font = Tokens2k17.PostComments.ThreadField.placeholderFont
        self.placeholderLabel.numberOfLines = 1
        self.placeholderLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
        self.addSubview(self.avatarNode.view)
        self.addSubview(self.pillView)
        self.pillView.addSubview(self.placeholderLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(accountPeer: EnginePeer?, presentationData: PresentationData, strings: PostScreen2k17Strings, leftInset: CGFloat) {
        let colors = postComments2k17Colors(theme: presentationData.theme)
        let tokens = Tokens2k17.PostComments.ThreadField.self
        self.leftInset = leftInset
        self.backgroundColor = colors.background
        if let accountPeer {
            self.avatarNode.isHidden = false
            self.avatarNode.setPeer(context: self.context, theme: presentationData.theme, peer: accountPeer, displayDimensions: CGSize(width: tokens.avatarSize, height: tokens.avatarSize))
        } else {
            self.avatarNode.isHidden = true
        }
        self.pillView.backgroundColor = colors.threadFieldBackground
        self.pillView.layer.borderColor = colors.threadFieldBorder.cgColor
        self.placeholderLabel.text = strings.placeholder
        self.placeholderLabel.textColor = colors.placeholder
        self.accessibilityLabel = strings.placeholder
        self.setNeedsLayout()
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            let alpha: CGFloat = self.isHighlighted ? Tokens2k17.More.highlightedAlpha : 1.0
            if self.isHighlighted {
                self.pillView.layer.removeAllAnimations()
                self.pillView.alpha = alpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.pillView.alpha = alpha
                })
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.PostComments.ThreadField.self
        let pillCenterY = tokens.pillTop + tokens.pillHeight / 2.0
        self.avatarNode.frame = CGRect(x: self.leftInset + tokens.avatarLeft, y: moreScreen2k17Round(pillCenterY - tokens.avatarSize / 2.0), width: tokens.avatarSize, height: tokens.avatarSize)
        let pillX = self.leftInset + tokens.pillLeft
        let pillWidth = max(tokens.pillHeight, self.bounds.width - self.leftInset - tokens.pillRightInset - pillX)
        self.pillView.frame = CGRect(x: pillX, y: tokens.pillTop, width: pillWidth, height: tokens.pillHeight)
        self.placeholderLabel.frame = moreScreen2k17TextFrame(font: tokens.placeholderFont, x: tokens.placeholderLeft, baseline: tokens.placeholderBaseline, maxX: max(tokens.placeholderLeft, pillWidth - tokens.placeholderLeft))
    }
}

// MARK: - «Показать ещё»

/// «Показать ещё K из M комментариев» over the first thread: a tap loads older comments; a spinner while they load.
final class PostCommentsShowOlder2k17View: UIControl {
    static let height: CGFloat = Tokens2k17.PostComments.ShowOlder.height

    private let label: UILabel
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView
    private let activityIndicator: UIActivityIndicatorView
    private var color: UIColor = .clear
    private var highlightedColor: UIColor = .clear

    override init(frame: CGRect) {
        self.label = UILabel()
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail
        self.label.textAlignment = .center
        self.label.isUserInteractionEnabled = false
        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false
        self.activityIndicator = UIActivityIndicatorView(style: .medium)
        self.activityIndicator.hidesWhenStopped = true
        self.activityIndicator.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
        self.addSubview(self.label)
        self.addSubview(self.activityIndicator)
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(hidden: Int, total: Int, isLoading: Bool, presentationData: PresentationData, strings: PostScreen2k17Strings) {
        let colors = postComments2k17Colors(theme: presentationData.theme)
        let tokens = Tokens2k17.PostComments.ShowOlder.self
        self.color = colors.showOlderBackground
        self.highlightedColor = colors.highlightedBackground
        self.backgroundColor = self.isHighlighted ? self.highlightedColor : self.color
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator

        let string = NSMutableAttributedString()
        for part in strings.showOlder(hidden: hidden, total: total) {
            string.append(NSAttributedString(string: part.text, attributes: [.font: part.isNumber ? tokens.numberFont : tokens.font, .foregroundColor: colors.showOlderText]))
        }
        self.label.attributedText = string
        self.accessibilityLabel = string.string

        self.activityIndicator.color = colors.spinner
        self.label.isHidden = isLoading
        self.isEnabled = !isLoading
        if isLoading {
            self.activityIndicator.startAnimating()
        } else {
            self.activityIndicator.stopAnimating()
        }
        self.setNeedsLayout()
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.backgroundColor = self.highlightedColor
            } else {
                UIView.animate(withDuration: 0.3, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.backgroundColor = self.color
                })
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.PostComments.ShowOlder.self
        let size = self.bounds.size
        self.label.frame = moreScreen2k17TextFrame(font: tokens.numberFont, x: tokens.sideInset, baseline: tokens.baseline, maxX: max(tokens.sideInset, size.width - tokens.sideInset))
        let indicatorSize = self.activityIndicator.intrinsicContentSize
        self.activityIndicator.frame = CGRect(x: floorToScreenPixels((size.width - indicatorSize.width) / 2.0), y: floorToScreenPixels((size.height - indicatorSize.height) / 2.0), width: indicatorSize.width, height: indicatorSize.height)
        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

// MARK: - The input bar

/// The field's text view: its keyboard is the emoji one while `isEmojiMode` (the smile's button), if one is enabled.
private final class PostCommentInputTextView2k17: UITextView {
    var isEmojiMode = false

    override var textInputMode: UITextInputMode? {
        if self.isEmojiMode, let mode = UITextInputMode.activeInputModes.first(where: { $0.primaryLanguage == "emoji" }) {
            return mode
        }
        return super.textInputMode
    }
}

/// A line of the top row: a text in grey, or a button of a blue text.
private final class PostCommentInputBarLabel2k17Button: PostCommentsDimming2k17Control {
    let label: UILabel

    override init(frame: CGRect) {
        self.label = UILabel()
        self.label.font = Tokens2k17.PostComments.InputBar.topRowFont
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail
        self.label.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// The reference's 2018 input bar under the comments: the paperclip, the field (a pill growing with its text up to six
/// lines, the smile at its right end), the round send button; above them, when needed, a row saying whom the comment
/// answers («ответ Александру ×») and as whom it is written («от своего имени»). In place of the field: «Вступить» for
/// a discussion only its members may write in, the reason when the account may not write. The bar's background is its
/// `backgroundColor`; it draws nothing under its bounds.
// OldGram: the 2к17 dialog (DialogScreen2k17) uses this bar too, with the reference dialog's differences, which only it
// sets: its own placeholder («Написать сообщение»), a microphone in place of the disabled send button while the field is
// empty, a panel over the field's row (the message answered), a callback on every change of the text (its typing), slow
// mode's countdown in the send button's place (the field stays editable) and its own titles for the «Вступить» button
// («Вступить в беседу», «Подписаться», a channel's notifications); in a bot's chat, a button left of the paperclip (the
// commands' «/», or the bot's web app menu as a pill: `leadingButton`), the reply keyboard's toggle in the field left of
// the smile (`fieldButton`) and a callback when the field begins editing (the bot's keyboard goes).
final class PostCommentInputBar2k17View: UIView, UITextViewDelegate {
    /// The button left of the paperclip (the dialog's bots): a glyph (Tokens2k17.PostComments.InputBar.glyphSize square)
    /// or a title in a pill.
    enum LeadingButton {
        case glyph(UIImage, accessibilityLabel: String)
        case title(String)
    }

    private let context: AccountContext

    private let separatorView: UIView
    private let replyPrefixLabel: UILabel
    private let replyTargetButton: PostCommentInputBarLabel2k17Button
    private let cancelReplyButton: PostCommentsDimming2k17Control
    private let cancelReplyIconView: UIImageView
    private let fromLabel: UILabel
    private let sendAsButton: PostCommentInputBarLabel2k17Button
    private let attachButton: PostCommentsDimming2k17Control
    private let attachIconView: UIImageView
    private let fieldView: UIView
    private let textView: PostCommentInputTextView2k17
    private let placeholderLabel: UILabel
    private let emojiButton: PostCommentsDimming2k17Control
    private let emojiIconView: UIImageView
    private let sendButton: PostCommentsDimming2k17Control
    private let sendIconView: UIImageView
    /// The send button's slow mode countdown (`countdown`), in place of its glyph.
    private let countdownLabel: UILabel
    private let joinButton: PostCommentInputBarLabel2k17Button
    private let restrictedLabel: UILabel
    /// The dialog's bot buttons (hidden without them): left of the paperclip (a glyph, or a pill with a title), and in
    /// the field left of the smile.
    private let leadingControl: PostCommentsDimming2k17Control
    private let leadingIconView: UIImageView
    private let leadingPillView: UIView
    private let leadingPillLabel: UILabel
    private let fieldControl: PostCommentsDimming2k17Control
    private let fieldIconView: UIImageView

    private var composer: NewsCommentsComposer2k17 = .hidden
    private var sendAsName: String?
    private var replyToName: String?
    private var presentationData: PresentationData?
    private var strings: PostScreen2k17Strings?
    private var slowmodeTimer: SwiftSignalKit.Timer?
    /// The height last reported through heightChanged (or laid out), to tell when the text changes it.
    private var reportedHeight: CGFloat?
    /// The send button's glyph for the current colours.
    private var sendImage: UIImage?
    /// The panel over the field's row (setAccessory) and its height; 0 without one.
    private var accessoryView: UIView?
    private var accessoryHeight: CGFloat = 0.0

    var sendPressed: ((String) -> Void)?
    var attachPressed: (() -> Void)?
    var sendAsPressed: (() -> Void)?
    var cancelReplyPressed: (() -> Void)?
    var joinPressed: (() -> Void)?
    var heightChanged: (() -> Void)?

    /// The field's placeholder in place of PostScreen2k17Strings.placeholder (outside slow mode): the dialog's «Написать
    /// сообщение». Nil keeps the comments' one.
    var placeholderOverride: String? {
        didSet {
            if self.placeholderOverride != oldValue {
                self.textView.accessibilityLabel = self.placeholderOverride ?? self.strings?.placeholder
                self.updateFieldState()
            }
        }
    }
    /// While the field is empty (or only spaces), this glyph (the dialog's microphone, Tokens2k17.PostComments.InputBar
    /// .sendSize square) is in the send button's place, enabled, and a tap on it calls `microphonePressed`. Nil leaves the
    /// comments' disabled send button there.
    var microphone: (image: UIImage, accessibilityLabel: String)? {
        didSet {
            self.updateFieldState()
        }
    }
    var microphonePressed: (() -> Void)?
    /// While set (the dialog's slow mode), this text («0:45»: grey, the field's font) is in the send button's place, in
    /// place of the send glyph and the microphone alike, the field still editable; a tap on it calls `countdownPressed`
    /// and sends nothing. Nil: the send button (or the microphone).
    var countdown: (text: String, accessibilityLabel: String)? {
        didSet {
            if self.countdown?.text != oldValue?.text || self.countdown?.accessibilityLabel != oldValue?.accessibilityLabel {
                self.updateFieldState()
            }
        }
    }
    var countdownPressed: (() -> Void)?
    /// The «Вступить» button's title (`.join`) in place of PostScreen2k17Strings.join / joinRequest: the dialog's
    /// «Вступить в беседу», «Подписаться», a channel's «Выключить уведомления». Nil keeps the comments' one.
    var joinTitleOverride: String? {
        didSet {
            if self.joinTitleOverride != oldValue {
                self.updateJoinTitle()
            }
        }
    }
    /// The field's text changed: typed, pasted, or set through `text`.
    var textUpdated: ((String) -> Void)?
    /// The dialog's bot: the button left of the paperclip (the commands' «/», the web app menu). Nil: none, the
    /// paperclip at the bar's left as on the post screen.
    var leadingButton: LeadingButton? {
        didSet {
            self.updateLeadingButton()
            self.reportHeightIfChanged()
            self.setNeedsLayout()
        }
    }
    var leadingButtonPressed: (() -> Void)?
    /// The dialog's bot: a glyph (Tokens2k17.PostComments.InputBar.glyphSize square) in the field left of the smile, the
    /// reply keyboard's toggle. Nil: none.
    var fieldButton: (image: UIImage, accessibilityLabel: String)? {
        didSet {
            self.fieldIconView.image = self.fieldButton?.image
            self.fieldControl.accessibilityLabel = self.fieldButton?.accessibilityLabel
            self.reportHeightIfChanged()
            self.setNeedsLayout()
        }
    }
    var fieldButtonPressed: (() -> Void)?
    /// The field began editing (the dialog puts a bot's keyboard away for the system's), and ended it (a bot's
    /// persistent keyboard comes back).
    var editingBegan: (() -> Void)?
    var editingEnded: (() -> Void)?

    /// The field's text; setting it (the screen clears it after sending) updates the placeholder, the send button and
    /// the bar's height.
    var text: String {
        get {
            return self.textView.text ?? ""
        }
        set {
            if self.textView.text == newValue {
                return
            }
            self.textView.text = newValue
            self.textChanged()
        }
    }

    init(context: AccountContext) {
        self.context = context

        let bar = Tokens2k17.PostComments.InputBar.self
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false
        self.replyPrefixLabel = UILabel()
        self.replyPrefixLabel.font = bar.topRowFont
        self.replyPrefixLabel.isUserInteractionEnabled = false
        self.replyTargetButton = PostCommentInputBarLabel2k17Button()
        self.cancelReplyButton = PostCommentsDimming2k17Control()
        self.cancelReplyIconView = UIImageView()
        self.cancelReplyIconView.isUserInteractionEnabled = false
        self.fromLabel = UILabel()
        self.fromLabel.font = bar.topRowFont
        self.fromLabel.isUserInteractionEnabled = false
        self.sendAsButton = PostCommentInputBarLabel2k17Button()
        self.attachButton = PostCommentsDimming2k17Control()
        self.attachIconView = UIImageView()
        self.attachIconView.isUserInteractionEnabled = false
        self.fieldView = UIView()
        self.fieldView.layer.cornerRadius = bar.fieldCornerRadius
        self.fieldView.layer.borderWidth = bar.fieldBorderWidth
        self.fieldView.clipsToBounds = true
        self.textView = PostCommentInputTextView2k17(frame: CGRect(), textContainer: nil)
        self.textView.backgroundColor = .clear
        self.textView.font = bar.textFont
        self.textView.textContainer.lineFragmentPadding = 0.0
        self.textView.textContainerInset = UIEdgeInsets(top: bar.textFirstBaseline - bar.textFont.ascender, left: 0.0, bottom: bar.fieldMinHeight - (bar.textFirstBaseline - bar.textFont.ascender) - bar.textFont.lineHeight, right: 0.0)
        self.textView.scrollsToTop = false
        self.textView.showsHorizontalScrollIndicator = false
        self.placeholderLabel = UILabel()
        self.placeholderLabel.font = bar.textFont
        self.placeholderLabel.numberOfLines = 1
        self.placeholderLabel.lineBreakMode = .byTruncatingTail
        self.placeholderLabel.isUserInteractionEnabled = false
        self.emojiButton = PostCommentsDimming2k17Control()
        self.emojiIconView = UIImageView()
        self.emojiIconView.isUserInteractionEnabled = false
        self.sendButton = PostCommentsDimming2k17Control()
        self.sendIconView = UIImageView()
        self.sendIconView.isUserInteractionEnabled = false
        self.countdownLabel = UILabel()
        self.countdownLabel.font = bar.textFont
        self.countdownLabel.textAlignment = .center
        self.countdownLabel.numberOfLines = 1
        // An hour's slow mode («1:00:00») is a little wider than the slot.
        self.countdownLabel.adjustsFontSizeToFitWidth = true
        self.countdownLabel.minimumScaleFactor = Tokens2k17.DialogBar.SlowMode.countdownMinimumScaleFactor
        self.countdownLabel.isUserInteractionEnabled = false
        self.countdownLabel.isHidden = true
        self.joinButton = PostCommentInputBarLabel2k17Button()
        self.joinButton.label.font = bar.joinFont
        self.joinButton.label.textAlignment = .center
        self.restrictedLabel = UILabel()
        self.restrictedLabel.font = bar.restrictedFont
        self.restrictedLabel.textAlignment = .center
        self.restrictedLabel.numberOfLines = 2
        self.restrictedLabel.lineBreakMode = .byTruncatingTail
        self.leadingControl = PostCommentsDimming2k17Control()
        self.leadingControl.isHidden = true
        self.leadingIconView = UIImageView()
        self.leadingIconView.isUserInteractionEnabled = false
        self.leadingPillView = UIView()
        self.leadingPillView.isUserInteractionEnabled = false
        self.leadingPillView.layer.cornerRadius = Tokens2k17.DialogBots.InputButtons.menuHeight / 2.0
        self.leadingPillLabel = UILabel()
        self.leadingPillLabel.font = Tokens2k17.DialogBots.InputButtons.menuFont
        self.leadingPillLabel.textAlignment = .center
        self.leadingPillLabel.lineBreakMode = .byTruncatingTail
        self.leadingPillLabel.isUserInteractionEnabled = false
        self.fieldControl = PostCommentsDimming2k17Control()
        self.fieldControl.isHidden = true
        self.fieldIconView = UIImageView()
        self.fieldIconView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.textView.delegate = self

        self.addSubview(self.replyPrefixLabel)
        self.addSubview(self.replyTargetButton)
        self.cancelReplyButton.addSubview(self.cancelReplyIconView)
        self.addSubview(self.cancelReplyButton)
        self.addSubview(self.fromLabel)
        self.addSubview(self.sendAsButton)
        self.attachButton.addSubview(self.attachIconView)
        self.addSubview(self.attachButton)
        self.addSubview(self.fieldView)
        self.fieldView.addSubview(self.placeholderLabel)
        self.fieldView.addSubview(self.textView)
        self.emojiButton.addSubview(self.emojiIconView)
        self.addSubview(self.emojiButton)
        self.leadingControl.addSubview(self.leadingIconView)
        self.leadingPillView.addSubview(self.leadingPillLabel)
        self.leadingControl.addSubview(self.leadingPillView)
        self.addSubview(self.leadingControl)
        self.fieldControl.addSubview(self.fieldIconView)
        self.addSubview(self.fieldControl)
        self.sendButton.addSubview(self.sendIconView)
        self.sendButton.addSubview(self.countdownLabel)
        self.addSubview(self.sendButton)
        self.addSubview(self.joinButton)
        self.addSubview(self.restrictedLabel)
        self.addSubview(self.separatorView)

        self.replyTargetButton.pressed = { [weak self] in
            self?.cancelReplyPressed?()
        }
        self.cancelReplyButton.pressed = { [weak self] in
            self?.cancelReplyPressed?()
        }
        self.sendAsButton.pressed = { [weak self] in
            self?.sendAsPressed?()
        }
        self.attachButton.pressed = { [weak self] in
            self?.attachPressed?()
        }
        self.emojiButton.pressed = { [weak self] in
            self?.toggleEmojiKeyboard()
        }
        self.leadingControl.pressed = { [weak self] in
            self?.leadingButtonPressed?()
        }
        self.fieldControl.pressed = { [weak self] in
            self?.fieldButtonPressed?()
        }
        self.sendButton.pressed = { [weak self] in
            guard let self else {
                return
            }
            if self.countdown != nil && self.isFieldEditable {
                // Slow mode: nothing is sent; the screen says when it can be.
                self.countdownPressed?()
                return
            }
            let text = self.text
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.sendPressed?(text)
            } else if self.microphone != nil {
                self.microphonePressed?()
            }
        }
        self.joinButton.pressed = { [weak self] in
            self?.joinPressed?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.slowmodeTimer?.invalidate()
    }

    func update(composer: NewsCommentsComposer2k17, sendAsName: String?, replyToName: String?, presentationData: PresentationData, strings: PostScreen2k17Strings) {
        self.composer = composer
        self.sendAsName = sendAsName
        self.replyToName = replyToName
        self.presentationData = presentationData
        self.strings = strings

        let colors = postComments2k17Colors(theme: presentationData.theme)
        self.backgroundColor = colors.barBackground
        self.separatorView.backgroundColor = colors.barSeparator

        // The row above the field.
        self.replyPrefixLabel.text = strings.replyPrefix
        self.replyPrefixLabel.textColor = colors.barSecondaryText
        if let replyToName {
            let target = strings.isRussian ? postScreen2k17RussianDative(replyToName) : strings.replyTarget(replyToName, isCommunity: false)
            self.replyTargetButton.label.text = target
            self.replyTargetButton.accessibilityLabel = "\(strings.replyPrefix) \(target)"
        }
        self.replyTargetButton.label.textColor = colors.barAccent
        self.cancelReplyIconView.image = PostCommentsIcon2k17.cancel.image(color: colors.cancelGlyph)
        self.cancelReplyButton.accessibilityLabel = strings.cancelReply
        self.fromLabel.text = strings.from
        self.fromLabel.textColor = colors.barSecondaryText
        self.sendAsButton.label.text = sendAsName
        self.sendAsButton.label.textColor = colors.barAccent
        self.sendAsButton.accessibilityLabel = sendAsName.map { "\(strings.from) \($0)" }

        // The row.
        self.attachIconView.image = PostCommentsIcon2k17.attach.image(color: colors.attachGlyph)
        self.attachButton.accessibilityLabel = strings.attach
        self.fieldView.backgroundColor = colors.fieldBackground
        self.fieldView.layer.borderColor = colors.fieldBorder.cgColor
        self.textView.textColor = colors.fieldText
        self.textView.tintColor = colors.caret
        self.textView.keyboardAppearance = presentationData.theme.overallDarkAppearance ? .dark : .default
        self.textView.typingAttributes = [.font: Tokens2k17.PostComments.InputBar.textFont, .foregroundColor: colors.fieldText]
        self.placeholderLabel.textColor = colors.placeholder
        self.textView.accessibilityLabel = self.placeholderOverride ?? strings.placeholder
        self.emojiIconView.image = PostCommentsIcon2k17.smile.image(color: colors.smileGlyph)
        self.emojiButton.accessibilityLabel = strings.emoji
        // The glyph and its VoiceOver name are set by updateFieldState: the send button's, or the microphone's.
        self.sendImage = PostCommentsIcon2k17.send.image(color: colors.sendBackground, secondaryColor: colors.sendArrow)
        self.countdownLabel.textColor = colors.barSecondaryText
        self.joinButton.label.textColor = colors.barAccent
        self.restrictedLabel.textColor = colors.barSecondaryText
        let botColors = dialogBots2k17Colors(theme: presentationData.theme)
        self.leadingPillView.backgroundColor = botColors.menuBackground
        self.leadingPillLabel.textColor = botColors.menuTitle

        switch composer {
        case .join:
            self.updateJoinTitle()
        case let .restricted(reason):
            self.restrictedLabel.text = reason.isEmpty ? strings.restricted : reason
        default:
            break
        }

        self.updateSlowmode()
        self.updateFieldState()
        self.reportedHeight = nil
        self.setNeedsLayout()
    }

    /// The bar's height for `width` (it grows with the text up to six lines), the bottom safe inset not included; 0
    /// when it is hidden.
    func height(width: CGFloat) -> CGFloat {
        let bar = Tokens2k17.PostComments.InputBar.self
        switch self.composer {
        case .hidden:
            return 0.0
        case .join, .restricted:
            return bar.rowHeight
        case .slowmode, .available:
            return (self.hasTopRow ? bar.topRowHeight : 0.0) + self.accessoryHeight + self.fieldHeight(width: width) + bar.fieldVerticalInset * 2.0
        }
    }

    /// Puts `view` over the field's row, the bar's full width and `height` tall, under the row above the field if there
    /// is one (the dialog's panel of the message answered); nil takes it away. It is shown with the field only. The bar's
    /// height counts it: heightChanged is called when it changes the height.
    func setAccessory(_ view: UIView?, height: CGFloat) {
        if self.accessoryView !== view {
            self.accessoryView?.removeFromSuperview()
            self.accessoryView = view
            if let view {
                self.insertSubview(view, belowSubview: self.separatorView)
            }
        }
        self.accessoryHeight = view == nil ? 0.0 : height
        self.setNeedsLayout()
        self.reportHeightIfChanged()
    }

    func focus() {
        if self.isFieldEditable {
            self.textView.becomeFirstResponder()
        }
    }

    func unfocus() {
        if self.textView.isFirstResponder {
            self.textView.resignFirstResponder()
        }
    }

    // MARK: State

    /// The field is shown (writing is possible, now or after slow mode).
    private var showsField: Bool {
        switch self.composer {
        case .available, .slowmode:
            return true
        case .hidden, .join, .restricted:
            return false
        }
    }

    /// Slow mode's end, while it is still to come.
    private var slowmodeUntil: Int32? {
        if case let .slowmode(until) = self.composer, until > Int32(Date().timeIntervalSince1970) {
            return until
        }
        return nil
    }

    private var isFieldEditable: Bool {
        return self.showsField && self.slowmodeUntil == nil
    }

    private var hasTopRow: Bool {
        return self.showsField && (self.replyToName != nil || self.sendAsName != nil)
    }

    /// The slow mode's placeholder, counting down each second until the field may be written in again.
    private func updateSlowmode() {
        if self.slowmodeUntil != nil {
            if self.slowmodeTimer == nil {
                let timer = SwiftSignalKit.Timer(timeout: 1.0, repeat: true, completion: { [weak self] in
                    guard let self else {
                        return
                    }
                    if self.slowmodeUntil == nil {
                        self.slowmodeTimer?.invalidate()
                        self.slowmodeTimer = nil
                    }
                    self.updateFieldState()
                }, queue: Queue.mainQueue())
                self.slowmodeTimer = timer
                timer.start()
            }
        } else {
            self.slowmodeTimer?.invalidate()
            self.slowmodeTimer = nil
        }
    }

    /// The «Вступить» button's title: the override, else the comments' «Вступить» (or «Подать заявку»).
    private func updateJoinTitle() {
        guard case let .join(isRequest) = self.composer, let strings = self.strings else {
            return
        }
        self.joinButton.label.text = self.joinTitleOverride ?? (isRequest ? strings.joinRequest : strings.join)
        self.joinButton.accessibilityLabel = self.joinButton.label.text
    }

    /// The placeholder, whether the field may be written in, the send button.
    private func updateFieldState() {
        guard let strings = self.strings else {
            return
        }
        if let until = self.slowmodeUntil {
            let remaining = until - Int32(Date().timeIntervalSince1970)
            self.placeholderLabel.text = strings.slowmode(strings.slowmodeTime(remaining))
        } else {
            self.placeholderLabel.text = self.placeholderOverride ?? strings.placeholder
        }
        let isEditable = self.isFieldEditable
        self.textView.isEditable = isEditable
        if !isEditable && self.textView.isFirstResponder {
            self.textView.resignFirstResponder()
        }
        self.placeholderLabel.isHidden = !self.textView.text.isEmpty
        let isEmpty = self.textView.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let canSend = isEditable && !isEmpty
        let countdown = isEditable ? self.countdown : nil
        self.countdownLabel.isHidden = countdown == nil
        self.sendIconView.isHidden = countdown != nil
        if let countdown {
            // Slow mode's countdown in the send button's place, a tap on it saying why nothing goes.
            self.countdownLabel.text = countdown.text
            self.sendButton.isEnabled = true
            self.sendButton.accessibilityLabel = countdown.accessibilityLabel
        } else if let microphone = self.microphone, isEditable, isEmpty {
            // The dialog's microphone in the send button's place.
            self.sendIconView.image = microphone.image
            self.sendButton.isEnabled = true
            self.sendIconView.alpha = 1.0
            self.sendButton.accessibilityLabel = microphone.accessibilityLabel
        } else {
            self.sendIconView.image = self.sendImage
            self.sendButton.isEnabled = canSend
            self.sendIconView.alpha = canSend ? 1.0 : Tokens2k17.PostComments.InputBar.sendDisabledAlpha
            self.sendButton.accessibilityLabel = strings.send
        }
        self.attachButton.isEnabled = isEditable
        self.attachIconView.alpha = isEditable ? 1.0 : Tokens2k17.PostComments.InputBar.sendDisabledAlpha
        self.emojiButton.isEnabled = isEditable
        self.leadingControl.isEnabled = isEditable
        self.fieldControl.isEnabled = isEditable
    }

    /// The button left of the paperclip: its glyph or its pill's title.
    private func updateLeadingButton() {
        switch self.leadingButton {
        case let .glyph(image, accessibilityLabel)?:
            self.leadingIconView.image = image
            self.leadingIconView.isHidden = false
            self.leadingPillView.isHidden = true
            self.leadingControl.accessibilityLabel = accessibilityLabel
        case let .title(title)?:
            self.leadingIconView.isHidden = true
            self.leadingPillView.isHidden = false
            self.leadingPillLabel.text = title
            self.leadingControl.accessibilityLabel = title
        case nil:
            break
        }
    }

    /// The room the button left of the paperclip takes: none without one.
    private var leadingWidth: CGFloat {
        let buttons = Tokens2k17.DialogBots.InputButtons.self
        switch self.leadingButton {
        case .glyph?:
            return buttons.leadingWidth
        case let .title(title)?:
            return buttons.menuSideInset + self.leadingPillWidth(title)
        case nil:
            return 0.0
        }
    }

    private func leadingPillWidth(_ title: String) -> CGFloat {
        let buttons = Tokens2k17.DialogBots.InputButtons.self
        return min(buttons.menuMaxWidth, postComments2k17TextWidth(title, font: buttons.menuFont) + buttons.menuPadding * 2.0)
    }

    /// The room the glyph in the field takes left of the smile: none without one.
    private var fieldButtonWidth: CGFloat {
        return self.fieldButton == nil ? 0.0 : Tokens2k17.DialogBots.InputButtons.fieldButtonWidth
    }

    /// The field's height for a bar `width` wide: a line's, and fieldLineHeight more for each more line of the text, at
    /// most six lines'.
    private func fieldHeight(width: CGFloat) -> CGFloat {
        let bar = Tokens2k17.PostComments.InputBar.self
        let fieldWidth = max(0.0, width - self.leadingWidth - bar.attachWidth - bar.sendSize)
        let textWidth = max(1.0, fieldWidth - bar.textLeft - bar.textRightInset - self.fieldButtonWidth)
        let text = self.textView.text ?? ""
        var lineCount = 1
        if !text.isEmpty {
            let height = (text as NSString).boundingRect(with: CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], attributes: [.font: bar.textFont], context: nil).height
            lineCount = max(1, Int((height / bar.textFont.lineHeight).rounded()))
            // A last empty line (the text ends with a line break) is the caret's line too.
            if text.hasSuffix("\n") {
                lineCount += 1
            }
        }
        let maxLines = Int(((bar.fieldMaxHeight - bar.fieldMinHeight) / bar.fieldLineHeight).rounded()) + 1
        let lines = CGFloat(min(lineCount, maxLines) - 1)
        return ceilToScreenPixels(bar.fieldMinHeight + lines * bar.textFont.lineHeight)
    }

    private func textChanged() {
        self.updateFieldState()
        self.reportHeightIfChanged()
        self.setNeedsLayout()
        self.textUpdated?(self.text)
    }

    /// Calls heightChanged when the bar's height is no longer the one last reported.
    private func reportHeightIfChanged() {
        let height = self.height(width: self.bounds.width)
        if self.reportedHeight != height {
            self.reportedHeight = height
            self.heightChanged?()
        }
    }

    private func toggleEmojiKeyboard() {
        if !self.isFieldEditable {
            return
        }
        self.textView.isEmojiMode = !self.textView.isEmojiMode
        if self.textView.isFirstResponder {
            self.textView.reloadInputViews()
        } else {
            self.textView.becomeFirstResponder()
        }
    }

    // MARK: UITextViewDelegate

    func textViewDidChange(_ textView: UITextView) {
        self.textChanged()
        // Keep the caret in sight once the field scrolls.
        if let range = textView.selectedTextRange {
            textView.scrollRectToVisible(textView.caretRect(for: range.end), animated: false)
        }
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        // Telegram's limit of a message's text.
        let current = (textView.text ?? "") as NSString
        return current.length - range.length + (text as NSString).length <= 4096 || (text as NSString).length < range.length
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        self.editingBegan?()
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        self.textView.isEmojiMode = false
        self.editingEnded?()
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let bar = Tokens2k17.PostComments.InputBar.self
        self.separatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)

        let showsField = self.showsField
        let hasTopRow = self.hasTopRow
        let isJoin: Bool
        if case .join = self.composer {
            isJoin = true
        } else {
            isJoin = false
        }
        let isRestricted: Bool
        if case .restricted = self.composer {
            isRestricted = true
        } else {
            isRestricted = false
        }
        self.joinButton.isHidden = !isJoin
        self.restrictedLabel.isHidden = !isRestricted
        for view in [self.attachButton, self.fieldView, self.emojiButton, self.sendButton] as [UIView] {
            view.isHidden = !showsField
        }
        self.leadingControl.isHidden = !showsField || self.leadingButton == nil
        self.fieldControl.isHidden = !showsField || self.fieldButton == nil

        if isJoin {
            self.joinButton.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: bar.rowHeight)
            self.joinButton.label.frame = CGRect(x: bar.restrictedSideInset, y: 0.0, width: max(0.0, size.width - bar.restrictedSideInset * 2.0), height: bar.rowHeight)
        }
        if isRestricted {
            self.restrictedLabel.frame = CGRect(x: bar.restrictedSideInset, y: 0.0, width: max(0.0, size.width - bar.restrictedSideInset * 2.0), height: bar.rowHeight)
        }

        // The top row: «ответ Александру ×», then «от своего имени».
        let showsReply = hasTopRow && self.replyToName != nil
        let showsSendAs = hasTopRow && self.sendAsName != nil
        self.replyPrefixLabel.isHidden = !showsReply
        self.replyTargetButton.isHidden = !showsReply
        self.cancelReplyButton.isHidden = !showsReply
        self.fromLabel.isHidden = !showsSendAs
        self.sendAsButton.isHidden = !showsSendAs
        if hasTopRow {
            let font = bar.topRowFont
            let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
            let tapTop = bar.topRowHeight - bar.topRowTapHeight
            var x = bar.topRowTextLeft
            func placeLabel(_ label: UILabel) {
                let width = postComments2k17TextWidth(label.text ?? "", font: font)
                label.frame = moreScreen2k17TextFrame(font: font, x: x, baseline: bar.topRowBaseline, maxX: x + width)
                x += width + spaceWidth
            }
            func placeButton(_ button: PostCommentInputBarLabel2k17Button, maxWidth: CGFloat) {
                let width = min(maxWidth, postComments2k17TextWidth(button.label.text ?? "", font: font))
                button.frame = CGRect(x: x, y: tapTop, width: width, height: bar.topRowTapHeight)
                button.label.frame = moreScreen2k17TextFrame(font: font, x: 0.0, baseline: bar.topRowBaseline - tapTop, maxX: width)
                x += width + spaceWidth
            }
            let maxX = size.width - bar.topRowTextLeft
            if showsReply {
                placeLabel(self.replyPrefixLabel)
                let reserved = bar.cancelSpacing + bar.cancelSize + (showsSendAs ? spaceWidth + 60.0 : 0.0)
                placeButton(self.replyTargetButton, maxWidth: max(0.0, maxX - x - reserved))
                x -= spaceWidth
                let cancelX = x + bar.cancelSpacing
                let cancelCenterY = bar.topRowBaseline - 4.5
                let buttonSide = bar.topRowTapHeight
                self.cancelReplyButton.frame = CGRect(x: cancelX + bar.cancelSize / 2.0 - buttonSide / 2.0, y: cancelCenterY - buttonSide / 2.0, width: buttonSide, height: buttonSide)
                self.cancelReplyIconView.frame = CGRect(x: (buttonSide - bar.cancelSize) / 2.0, y: (buttonSide - bar.cancelSize) / 2.0, width: bar.cancelSize, height: bar.cancelSize)
                x = cancelX + bar.cancelSize + spaceWidth * 2.0
            }
            if showsSendAs {
                placeLabel(self.fromLabel)
                placeButton(self.sendAsButton, maxWidth: max(0.0, maxX - x))
            }
        }

        // The panel over the field's row (the dialog's), under the row above it.
        if let accessoryView = self.accessoryView {
            accessoryView.isHidden = !showsField
            accessoryView.frame = CGRect(x: 0.0, y: hasTopRow ? bar.topRowHeight : 0.0, width: size.width, height: self.accessoryHeight)
        }

        // The row: kept at the bar's bottom, the field growing upwards.
        if showsField {
            let rowTop = (hasTopRow ? bar.topRowHeight : 0.0) + self.accessoryHeight
            let fieldHeight = max(bar.fieldMinHeight, size.height - rowTop - bar.fieldVerticalInset * 2.0)
            let rowBottom = rowTop + fieldHeight + bar.fieldVerticalInset * 2.0
            let buttonTop = rowBottom - bar.rowHeight

            // The dialog's bot button left of the paperclip, which moves right by its room.
            let leadingWidth = self.leadingWidth
            if let leadingButton = self.leadingButton {
                let buttons = Tokens2k17.DialogBots.InputButtons.self
                self.leadingControl.frame = CGRect(x: 0.0, y: buttonTop, width: leadingWidth, height: bar.rowHeight)
                switch leadingButton {
                case .glyph:
                    self.leadingIconView.frame = CGRect(x: buttons.leadingGlyphLeft, y: bar.glyphTop, width: bar.glyphSize, height: bar.glyphSize)
                case let .title(title):
                    let pillWidth = self.leadingPillWidth(title)
                    self.leadingPillView.frame = CGRect(x: buttons.menuSideInset, y: floorToScreenPixels((bar.rowHeight - buttons.menuHeight) / 2.0), width: pillWidth, height: buttons.menuHeight)
                    self.leadingPillLabel.frame = CGRect(x: buttons.menuPadding / 2.0, y: 0.0, width: max(0.0, pillWidth - buttons.menuPadding), height: buttons.menuHeight)
                }
            }

            self.attachButton.frame = CGRect(x: leadingWidth, y: buttonTop, width: bar.attachWidth, height: bar.rowHeight)
            self.attachIconView.frame = CGRect(x: bar.attachGlyphLeft, y: bar.glyphTop, width: bar.glyphSize, height: bar.glyphSize)

            let fieldFrame = CGRect(x: leadingWidth + bar.attachWidth, y: rowTop + bar.fieldVerticalInset, width: max(0.0, size.width - leadingWidth - bar.attachWidth - bar.sendSize), height: fieldHeight)
            self.fieldView.frame = fieldFrame
            let fieldButtonWidth = self.fieldButtonWidth
            let textFrame = CGRect(x: bar.textLeft, y: 0.0, width: max(0.0, fieldFrame.width - bar.textLeft - bar.textRightInset - fieldButtonWidth), height: fieldHeight)
            if self.textView.frame != textFrame {
                self.textView.frame = textFrame
                // Grown to fit its text again: nothing to scroll.
                if self.textView.contentSize.height <= textFrame.height + 1.0 {
                    self.textView.contentOffset = CGPoint()
                }
            }
            self.placeholderLabel.frame = moreScreen2k17TextFrame(font: bar.textFont, x: bar.textLeft, baseline: bar.textFirstBaseline, maxX: max(bar.textLeft, fieldFrame.width - bar.textRightInset - fieldButtonWidth))

            self.emojiButton.frame = CGRect(x: fieldFrame.maxX - bar.emojiRightInset, y: buttonTop, width: bar.emojiWidth, height: bar.rowHeight)
            self.emojiIconView.frame = CGRect(x: 0.0, y: bar.glyphTop, width: bar.glyphSize, height: bar.glyphSize)
            // The dialog's bot glyph in the field, left of the smile, its glyph at the smile's height.
            if self.fieldButton != nil {
                self.fieldControl.frame = CGRect(x: fieldFrame.maxX - bar.emojiRightInset - fieldButtonWidth, y: buttonTop, width: fieldButtonWidth, height: bar.rowHeight)
                self.fieldIconView.frame = CGRect(x: floorToScreenPixels((fieldButtonWidth - bar.glyphSize) / 2.0), y: bar.glyphTop, width: bar.glyphSize, height: bar.glyphSize)
            }

            self.sendButton.frame = CGRect(x: size.width - bar.sendSize, y: buttonTop, width: bar.sendSize, height: bar.sendSize)
            self.sendIconView.frame = CGRect(x: 0.0, y: 0.0, width: bar.sendSize, height: bar.sendSize)
            // The countdown centred where the glyph's centre is, a little clear of the slot's sides.
            let countdownInset = Tokens2k17.DialogBar.SlowMode.countdownSideInset
            self.countdownLabel.frame = CGRect(x: countdownInset, y: 0.0, width: max(0.0, bar.sendSize - countdownInset * 2.0), height: bar.sendSize)
        }

        if self.reportedHeight == nil {
            self.reportedHeight = self.height(width: size.width)
        }
    }
}
