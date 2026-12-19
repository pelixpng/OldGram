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
import StickerResources
import AnimatedStickerNode
import TelegramAnimatedStickerNode
import AudioWaveform
import FileMediaResourceStatus
import UniversalMediaPlayer
import LocationResources
import TextFormat
import TelegramStringFormatting
import PersistentStringHash

// OldGram: the rows of the 2к17 dialog's list (DialogList2k17View), as the reference app drew a one-to-one dialog in 2018:
// a day's title (Dialog2k17DateRowView), a service message's grey line (Dialog2k17ServiceRowView), and a message
// (Dialog2k17MessageRowView): a bubble with the reference's tail on every bubble (incoming white on the left, outgoing
// blue on the right), the time outside it, the unread band behind an outgoing message the other side has not read, a
// clock while it is sent, a red mark when it could not be. In the bubble: a reply's quote and a forward's header (the
// reference's bar, avatar, name and date), the text with Telegram's entities and its links, photos and videos one per
// row, a sticker without a bubble, a GIF, a voice message, documents, music, a location's map, a link's row, and one
// grey line for what the dialog does not draw. In a group chat (the reference's «беседа») every incoming bubble moves
// right to leave a column for its author's round avatar, which sits beside the bubble's bottom; a service row sets the
// people's names in Medium and shows a new chat photo under its text. In a channel (ours: the reference showed none in a
// dialog) every post is an incoming bubble with no avatars' column, its view count right over its time, its signature
// as a grey line under it and, when it has comments, the reference's row template «12 комментариев» at its bottom,
// which opens them; service rows are a group's. Metrics and colours are in Tokens2k17.Dialog, the
// texts in DialogBubbles2k17Strings. In a bot's chat a message's inline keyboard is drawn under its bubble
// (Dialog2k17InlineKeyboardView, DialogBots2k17Views). Frames are computed once per message and width
// (Dialog2k17MessageLayout) and shared by the list's heights and the rows. The rows report what was pressed
// (Dialog2k17MessageAction); the screen does it.

/// The dialog's colours for `theme`: night for a dark theme, day otherwise.
func dialog2k17Colors(theme: PresentationTheme) -> Tokens2k17.Dialog.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Dialog.night : Tokens2k17.Dialog.day
}

/// Transparent contents for a control that draws nothing itself, so that all of it gets touches: a layer that renders
/// nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
let dialog2k17TransparentContents: CGImage? = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
    context.clear(CGRect(origin: CGPoint(), size: size))
})?.cgImage

/// `text`'s width in `font`, rounded up to a whole point.
private func dialog2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

/// What the list's rows depend on besides their content: their width, the safe insets their content keeps within, the
/// theme's day or night, the language, and whether the chat is a group (the avatars' column, the group's service rows)
/// or a channel (posts: every one incoming, views, signatures, comments; the group's service rows, no avatars).
struct Dialog2k17LayoutParams: Equatable {
    let width: CGFloat
    let leftInset: CGFloat
    let rightInset: CGFloat
    let isDark: Bool
    let languageCode: String
    var isGroup: Bool = false
    var isChannel: Bool = false
    /// A bot's chat: a message's inline keyboard (Telegram's inline markup) is drawn under its bubble.
    var showsInlineKeyboards: Bool = false

    /// Incoming bubbles leave the avatars' column on their left: a group's, not a channel's.
    var hasAvatarColumn: Bool {
        return self.isGroup && !self.isChannel
    }

    /// Service rows are the reference's group ones (names in Medium, a new photo under its row): a group's or a
    /// channel's.
    var hasGroupServiceRows: Bool {
        return self.isGroup || self.isChannel
    }
}

// MARK: - Glyphs

/// The dialog's own glyphs, drawn in code in the reference's style (it had none of these but the play buttons): a
/// message's clock, a voice message's pause, a video's play ring, an article's lightning on a disc, the map's pin.
/// Points, y going down, each in its own square (`size`).
enum Dialog2k17Icon: Hashable {
    /// A ring with two hands (a message being sent), 11 pt.
    case clock
    /// A 1 pt ring with two bars (a voice message or music playing: pause), 40 pt.
    case pause
    /// A 1.5 pt ring with a triangle, no disc (a video's play button), 40 pt.
    case videoPlay
    /// A lightning on a disc (an article's row), 40 pt.
    case article
    /// A pin standing on its point (a location's map), Tokens2k17.Dialog.Location.pinSize.
    case pin
    /// An eye (a channel post's views), the wall's eye (ProfileIcon2k17.views) made smaller for the time's font,
    /// Tokens2k17.Dialog.Channel.viewsGlyphSize.
    case views

    var size: CGSize {
        switch self {
        case .clock:
            return CGSize(width: 11.0, height: 11.0)
        case .pause, .videoPlay, .article:
            return CGSize(width: 40.0, height: 40.0)
        case .pin:
            return Tokens2k17.Dialog.Location.pinSize
        case .views:
            return Tokens2k17.Dialog.Channel.viewsGlyphSize
        }
    }

    /// The glyph in `color` (an article's disc in `backgroundColor`), at the screen's scale, cached; main thread only.
    func image(color: UIColor, backgroundColor: UIColor? = nil) -> UIImage {
        let key = Dialog2k17IconCacheKey(icon: self, color: color.argb, backgroundColor: backgroundColor?.argb)
        if let image = dialog2k17IconCache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: self.size, format: format).image { rendererContext in
            self.draw(in: rendererContext.cgContext, color: color.cgColor, backgroundColor: backgroundColor?.cgColor)
        }
        dialog2k17IconCache[key] = image
        return image
    }

    private func draw(in context: CGContext, color: CGColor, backgroundColor: CGColor?) {
        switch self {
        case .clock:
            // A 1 pt ring round the square; the hands from the centre up and to the right, 1 pt, round caps.
            context.setStrokeColor(color)
            context.setLineWidth(1.0)
            context.addEllipse(in: CGRect(x: 0.5, y: 0.5, width: 10.0, height: 10.0))
            context.strokePath()
            context.setLineCap(.round)
            context.move(to: CGPoint(x: 5.5, y: 2.75))
            context.addLine(to: CGPoint(x: 5.5, y: 5.5))
            context.addLine(to: CGPoint(x: 7.75, y: 5.5))
            context.strokePath()
        case .pause:
            context.setStrokeColor(color)
            context.setLineWidth(1.0)
            context.addEllipse(in: CGRect(x: 0.5, y: 0.5, width: 39.0, height: 39.0))
            context.strokePath()
            context.setFillColor(color)
            context.addPath(CGPath(roundedRect: CGRect(x: 14.0, y: 13.0, width: 4.0, height: 14.0), cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
            context.addPath(CGPath(roundedRect: CGRect(x: 22.0, y: 13.0, width: 4.0, height: 14.0), cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
            context.fillPath()
        case .videoPlay:
            // The reference's video ring: 40 pt across its outer edge, 1.5 pt wide; a triangle about 11.5 x 12.5,
            // optically right of the centre.
            context.setStrokeColor(color)
            context.setLineWidth(Tokens2k17.Dialog.Media.playStroke)
            context.addEllipse(in: CGRect(x: 0.75, y: 0.75, width: 38.5, height: 38.5))
            context.strokePath()
            context.setFillColor(color)
            Dialog2k17Icon.addPlayTriangle(context, left: 15.5, top: 13.75, bottom: 26.25, tipX: 27.0, cornerRadius: 0.7)
            context.fillPath()
        case .article:
            let bolt = CGMutablePath()
            bolt.move(to: CGPoint(x: 22.5, y: 10.5))
            bolt.addLine(to: CGPoint(x: 14.0, y: 22.0))
            bolt.addLine(to: CGPoint(x: 19.5, y: 22.0))
            bolt.addLine(to: CGPoint(x: 17.5, y: 29.5))
            bolt.addLine(to: CGPoint(x: 26.0, y: 18.0))
            bolt.addLine(to: CGPoint(x: 20.5, y: 18.0))
            bolt.closeSubpath()
            let glyph = bolt.copy(strokingWithWidth: 1.0, lineCap: .round, lineJoin: .round, miterLimit: 10.0)
            let combined = CGMutablePath()
            combined.addPath(bolt)
            combined.addPath(glyph)
            if let backgroundColor {
                context.setFillColor(backgroundColor)
                context.addEllipse(in: CGRect(x: 0.0, y: 0.0, width: 40.0, height: 40.0))
                context.fillPath()
                context.setBlendMode(.clear)
                context.addPath(combined)
                context.fillPath(using: .winding)
                context.setBlendMode(.normal)
            }
            context.setFillColor(color)
            context.addPath(combined)
            context.fillPath(using: .winding)
        case .pin:
            // A round head with a white dot, narrowing to a point at the bottom centre.
            let size = Tokens2k17.Dialog.Location.pinSize
            let radius = size.width / 2.0
            let center = CGPoint(x: radius, y: radius)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: size.width / 2.0, y: size.height))
            path.addCurve(to: CGPoint(x: 0.0, y: radius), control1: CGPoint(x: size.width / 2.0 - 1.5, y: size.height - 5.0), control2: CGPoint(x: 0.0, y: radius + 6.0))
            path.addArc(center: center, radius: radius, startAngle: CGFloat.pi, endAngle: 0.0, clockwise: false)
            path.addCurve(to: CGPoint(x: size.width / 2.0, y: size.height), control1: CGPoint(x: size.width, y: radius + 6.0), control2: CGPoint(x: size.width / 2.0 + 1.5, y: size.height - 5.0))
            path.closeSubpath()
            context.setFillColor(color)
            context.addPath(path)
            context.fillPath()
            context.setFillColor(UIColor.white.cgColor)
            context.addEllipse(in: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5.0, height: 5.0))
            context.fillPath()
        case .views:
            // The wall's eye at 0.8 of its size: two arcs through its corners and its top and bottom, grown by a
            // rounding stroke; a round hole with the pupil in it.
            let size = Tokens2k17.Dialog.Channel.viewsGlyphSize
            let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
            let halfWidth: CGFloat = 5.2
            let halfHeight: CGFloat = 3.5
            let rounding: CGFloat = 0.4
            let holeRadius: CGFloat = 2.8
            let pupilRadius: CGFloat = 1.2
            let arcRadius = (halfWidth * halfWidth + halfHeight * halfHeight) / (halfHeight * 2.0)
            let arcHalfAngle = asin(halfWidth / arcRadius)
            context.setFillColor(color)
            context.setStrokeColor(color)
            context.move(to: CGPoint(x: center.x - halfWidth, y: center.y))
            context.addArc(center: CGPoint(x: center.x, y: center.y - halfHeight + arcRadius), radius: arcRadius, startAngle: -CGFloat.pi / 2.0 - arcHalfAngle, endAngle: -CGFloat.pi / 2.0 + arcHalfAngle, clockwise: false)
            context.addArc(center: CGPoint(x: center.x, y: center.y + halfHeight - arcRadius), radius: arcRadius, startAngle: CGFloat.pi / 2.0 - arcHalfAngle, endAngle: CGFloat.pi / 2.0 + arcHalfAngle, clockwise: false)
            context.closePath()
            context.setLineWidth(rounding * 2.0)
            context.setLineJoin(.round)
            context.drawPath(using: .fillStroke)
            context.setBlendMode(.clear)
            context.addEllipse(in: CGRect(x: center.x - holeRadius, y: center.y - holeRadius, width: holeRadius * 2.0, height: holeRadius * 2.0))
            context.fillPath()
            context.setBlendMode(.normal)
            context.addEllipse(in: CGRect(x: center.x - pupilRadius, y: center.y - pupilRadius, width: pupilRadius * 2.0, height: pupilRadius * 2.0))
            context.fillPath()
        }
    }

    private static func addPlayTriangle(_ context: CGContext, left: CGFloat, top: CGFloat, bottom: CGFloat, tipX: CGFloat, cornerRadius: CGFloat) {
        let topLeft = CGPoint(x: left, y: top)
        let tip = CGPoint(x: tipX, y: (top + bottom) / 2.0)
        let bottomLeft = CGPoint(x: left, y: bottom)
        context.move(to: CGPoint(x: left, y: (top + bottom) / 2.0))
        context.addArc(tangent1End: topLeft, tangent2End: tip, radius: cornerRadius)
        context.addArc(tangent1End: tip, tangent2End: bottomLeft, radius: cornerRadius)
        context.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: cornerRadius)
        context.closePath()
    }
}

private struct Dialog2k17IconCacheKey: Hashable {
    let icon: Dialog2k17Icon
    let color: UInt32
    let backgroundColor: UInt32?
}

/// Drawn glyphs, per glyph and colours. Main thread only.
private var dialog2k17IconCache: [Dialog2k17IconCacheKey: UIImage] = [:]

// MARK: - The bubble's outline

/// The bubble's outline in its own bounds (`size`, the outer bounds with the stroke): a rounded rect with the reference's
/// tail at the bottom corner on the sender's side, the tip outside the bounds. The path runs half the stroke inside the
/// bounds, so that the stroke's outer edge is on them.
func dialog2k17BubblePath(size: CGSize, isOutgoing: Bool) -> CGPath {
    let bubble = Tokens2k17.Dialog.Bubble.self
    let inset = bubble.strokeWidth / 2.0
    let rect = CGRect(x: inset, y: inset, width: max(0.0, size.width - inset * 2.0), height: max(0.0, size.height - inset * 2.0))
    let radius = min(bubble.cornerRadius - inset, rect.width / 2.0, rect.height / 2.0)
    let minX = rect.minX
    let maxX = rect.maxX
    let minY = rect.minY
    let maxY = rect.maxY

    // Drawn for an incoming bubble (the tail on the bottom left), mirrored for an outgoing one.
    let path = CGMutablePath()
    path.move(to: CGPoint(x: minX + radius, y: minY))
    path.addArc(tangent1End: CGPoint(x: maxX, y: minY), tangent2End: CGPoint(x: maxX, y: maxY), radius: radius)
    path.addArc(tangent1End: CGPoint(x: maxX, y: maxY), tangent2End: CGPoint(x: minX, y: maxY), radius: radius)

    // The bottom-left corner's arc runs from the bottom edge up to the notch, tailNotchHeight above the bottom, where the
    // tip's underside meets it.
    let corner = CGPoint(x: minX + radius, y: maxY - radius)
    let notchRise = min(bubble.tailNotchHeight, radius)
    let notchAngle = CGFloat.pi - asin(max(-1.0, min(1.0, (radius - notchRise) / radius)))
    path.addLine(to: CGPoint(x: corner.x, y: maxY))
    path.addArc(center: corner, radius: radius, startAngle: CGFloat.pi / 2.0, endAngle: notchAngle, clockwise: false)

    // The tip, tailTipOutset beyond the side on the bottom line; its underside curves along the bottom from the notch.
    let tip = CGPoint(x: minX - bubble.tailTipOutset, y: maxY)
    path.addQuadCurve(to: tip, control: CGPoint(x: minX + 0.5, y: maxY))
    // The tip's outer side bows back into the side edge tailBowHeight above the bottom.
    let bowTop = CGPoint(x: minX, y: max(minY + radius, maxY - bubble.tailBowHeight))
    path.addQuadCurve(to: bowTop, control: CGPoint(x: minX, y: maxY - 3.0))
    path.addArc(tangent1End: CGPoint(x: minX, y: minY), tangent2End: CGPoint(x: maxX, y: minY), radius: radius)
    path.closeSubpath()

    if isOutgoing {
        var transform = CGAffineTransform(a: -1.0, b: 0.0, c: 0.0, d: 1.0, tx: size.width, ty: 0.0)
        return path.copy(using: &transform) ?? path
    }
    return path
}

/// The outline of a row's part of a bubble shared with its neighbours (`Dialog2k17BubblePart`), in its own bounds:
/// `fill` closed, `stroke` open where the part meets the next one (no seam is drawn there). The whole bubble's are
/// `dialog2k17BubblePath`'s.
func dialog2k17BubblePaths(size: CGSize, isOutgoing: Bool, part: Dialog2k17BubblePart) -> (fill: CGPath, stroke: CGPath) {
    if part == .whole {
        let path = dialog2k17BubblePath(size: size, isOutgoing: isOutgoing)
        return (path, path)
    }
    let bubble = Tokens2k17.Dialog.Bubble.self
    let inset = bubble.strokeWidth / 2.0
    let minX = inset
    let maxX = max(minX, size.width - inset)
    let radius = max(0.0, min(bubble.cornerRadius - inset, (maxX - minX) / 2.0))

    // Drawn for an incoming part (the tail on the bottom left), mirrored for an outgoing one.
    let fill = CGMutablePath()
    let stroke = CGMutablePath()
    switch part {
    case .whole:
        break
    case .top:
        // The rounded top; the sides go on to the bottom of the bounds.
        let minY = inset
        let maxY = size.height
        for path in [fill, stroke] {
            path.move(to: CGPoint(x: minX, y: maxY))
            path.addLine(to: CGPoint(x: minX, y: minY + radius))
            path.addArc(tangent1End: CGPoint(x: minX, y: minY), tangent2End: CGPoint(x: maxX, y: minY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: maxX, y: minY), tangent2End: CGPoint(x: maxX, y: maxY), radius: radius)
            path.addLine(to: CGPoint(x: maxX, y: maxY))
        }
        fill.closeSubpath()
    case .middle:
        fill.addRect(CGRect(x: minX, y: 0.0, width: maxX - minX, height: size.height))
        stroke.move(to: CGPoint(x: minX, y: 0.0))
        stroke.addLine(to: CGPoint(x: minX, y: size.height))
        stroke.move(to: CGPoint(x: maxX, y: 0.0))
        stroke.addLine(to: CGPoint(x: maxX, y: size.height))
    case .bottom:
        // The sides from the top of the bounds; the rounded bottom with the tail, as dialog2k17BubblePath's.
        let maxY = max(inset, size.height - inset)
        let corner = CGPoint(x: minX + radius, y: maxY - radius)
        let notchRise = min(bubble.tailNotchHeight, radius)
        let notchAngle = CGFloat.pi - asin(max(-1.0, min(1.0, radius > 0.0 ? (radius - notchRise) / radius : 1.0)))
        let tip = CGPoint(x: minX - bubble.tailTipOutset, y: maxY)
        let bowTop = CGPoint(x: minX, y: max(radius, maxY - bubble.tailBowHeight))
        for path in [fill, stroke] {
            path.move(to: CGPoint(x: maxX, y: 0.0))
            path.addArc(tangent1End: CGPoint(x: maxX, y: maxY), tangent2End: CGPoint(x: minX, y: maxY), radius: radius)
            path.addLine(to: CGPoint(x: corner.x, y: maxY))
            path.addArc(center: corner, radius: radius, startAngle: CGFloat.pi / 2.0, endAngle: notchAngle, clockwise: false)
            path.addQuadCurve(to: tip, control: CGPoint(x: minX + 0.5, y: maxY))
            path.addQuadCurve(to: bowTop, control: CGPoint(x: minX, y: maxY - 3.0))
            path.addLine(to: CGPoint(x: minX, y: 0.0))
        }
        fill.closeSubpath()
    }
    if isOutgoing {
        var transform = CGAffineTransform(a: -1.0, b: 0.0, c: 0.0, d: 1.0, tx: size.width, ty: 0.0)
        return (fill.copy(using: &transform) ?? fill, stroke.copy(using: &transform) ?? stroke)
    }
    return (fill, stroke)
}

// MARK: - Content

/// A photo, a video, a GIF or a round video of a message (an album's item).
struct Dialog2k17Visual {
    enum Kind: Equatable {
        case photo
        case video(duration: Int?)
        case gif(size: Int64?)
        case round(duration: Int?)
    }

    let message: EngineMessage
    let media: EngineMedia
    let dimensions: CGSize
    let kind: Kind
    /// Telegram's spoiler over the media: drawn blurred (the viewer shows it clear).
    let hasSpoiler: Bool
}

/// A row of the reference's row template: a document, a music file, a link.
enum Dialog2k17RowItem {
    case document(message: EngineMessage, file: TelegramMediaFile)
    case audio(message: EngineMessage, file: TelegramMediaFile)
    case link(message: EngineMessage, content: TelegramMediaWebpageLoadedContent)

    var message: EngineMessage {
        switch self {
        case let .document(message, _), let .audio(message, _), let .link(message, _):
            return message
        }
    }
}

/// A forwarded message's original author (a person or a channel; nil when the author hides their account and is known
/// only by name) and date.
struct Dialog2k17Forward {
    let peer: EnginePeer?
    let name: String
    let date: Int32
}

/// The message a reply answers: its author and one line of it.
struct Dialog2k17Quote {
    let peer: EnginePeer?
    let name: String
    let text: String
}

/// A channel post's own parts, read from its messages (an album's: the first that has each): its view count, its
/// comments (a channel with a discussion group: their count, and the message they hang on), its author's signature.
struct Dialog2k17PostInfo {
    var views: Int?
    var comments: (message: EngineMessage, count: Int)?
    var signature: String?

    init(message: Dialog2k17Message) {
        for item in message.album {
            for attribute in item.attributes {
                if let attribute = attribute as? ViewCountMessageAttribute {
                    if self.views == nil {
                        self.views = attribute.count
                    }
                } else if let attribute = attribute as? ReplyThreadMessageAttribute {
                    if self.comments == nil && attribute.commentsPeerId != nil {
                        self.comments = (item, Int(attribute.count))
                    }
                } else if let attribute = attribute as? AuthorSignatureMessageAttribute {
                    let signature = foldLineBreaks(attribute.signature).trimmingCharacters(in: .whitespacesAndNewlines)
                    if self.signature == nil && !signature.isEmpty {
                        self.signature = signature
                    }
                }
            }
        }
    }

    /// What the bubble's layout reads of it (the counts are read again by the row each time it shows them).
    var layoutFingerprint: String {
        return "\(self.comments != nil)|\(self.signature ?? "")"
    }
}

/// What a message's bubble shows, read from its messages (an album's, oldest first).
struct Dialog2k17Content {
    var text: String = ""
    var entities: [MessageTextEntity] = []
    var forward: Dialog2k17Forward?
    var quote: Dialog2k17Quote?
    var visuals: [Dialog2k17Visual] = []
    var sticker: (message: EngineMessage, file: TelegramMediaFile)?
    var voice: (message: EngineMessage, file: TelegramMediaFile)?
    var rows: [Dialog2k17RowItem] = []
    var location: (message: EngineMessage, map: TelegramMediaMap)?
    /// A message whose content the dialog does not draw (a poll, a contact, a game, an invoice…): one grey line saying
    /// what it is (`infoText`), which opens it in Telegram's chat.
    var infoMessage: EngineMessage?
    var infoText: String = ""
    /// A channel's post: its signature line under it and its comments row at its bottom (nil elsewhere).
    var signature: String?
    var hasComments: Bool = false
    /// A bot's message: its inline keyboard, drawn under the bubble (set by the layout for a bot's chat only).
    var inlineKeyboard: Dialog2k17InlineKeyboard?

    init(message: Dialog2k17Message, isChannel: Bool, presentationData: PresentationData, contentSettings: ContentSettings, accountPeerId: EnginePeer.Id, strings: DialogBubbles2k17Strings) {
        let first = message.message
        if isChannel {
            let post = Dialog2k17PostInfo(message: message)
            self.signature = post.signature
            self.hasComments = post.comments != nil
        }
        for item in message.album {
            if self.text.isEmpty && !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.text = item.text
                if let entities = item.textEntitiesAttribute?.entities {
                    self.entities = entities
                } else {
                    // A message stored without entities (an old one): its links found as Telegram's chat finds them.
                    self.entities = generateTextEntities(item.text, enabledTypes: .all)
                }
            }
            let hasSpoiler = item.attributes.contains(where: { $0 is MediaSpoilerMessageAttribute })
            var hasDrawnMedia = false
            var hasOtherMedia = false
            for media in item.engineMedia {
                switch media {
                case let .image(image):
                    if let dimensions = largestImageRepresentation(image.representations)?.dimensions.cgSize, dimensions.width > 0.0, dimensions.height > 0.0 {
                        self.visuals.append(Dialog2k17Visual(message: item, media: media, dimensions: dimensions, kind: .photo, hasSpoiler: hasSpoiler))
                        hasDrawnMedia = true
                    } else {
                        hasOtherMedia = true
                    }
                case let .file(file):
                    if file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
                        if self.sticker == nil {
                            self.sticker = (item, file)
                        }
                        hasDrawnMedia = true
                        continue
                    }
                    var dimensions = file.dimensions?.cgSize ?? CGSize()
                    if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
                        dimensions = file.isInstantVideo ? CGSize(width: 1.0, height: 1.0) : CGSize(width: 16.0, height: 9.0)
                    }
                    if file.isInstantVideo {
                        self.visuals.append(Dialog2k17Visual(message: item, media: media, dimensions: dimensions, kind: .round(duration: file.duration.map { Int($0) }), hasSpoiler: hasSpoiler))
                    } else if file.isAnimated {
                        self.visuals.append(Dialog2k17Visual(message: item, media: media, dimensions: dimensions, kind: .gif(size: file.size), hasSpoiler: hasSpoiler))
                    } else if file.isVideo {
                        self.visuals.append(Dialog2k17Visual(message: item, media: media, dimensions: dimensions, kind: .video(duration: file.duration.map { Int($0) }), hasSpoiler: hasSpoiler))
                    } else if file.isVoice {
                        if self.voice == nil {
                            self.voice = (item, file)
                        }
                    } else if file.isMusic {
                        self.rows.append(.audio(message: item, file: file))
                    } else {
                        self.rows.append(.document(message: item, file: file))
                    }
                    hasDrawnMedia = true
                case let .geo(map):
                    if self.location == nil {
                        self.location = (item, map)
                    }
                    hasDrawnMedia = true
                case let .webpage(webpage):
                    // A pending preview shows nothing until it loads (the message changes then).
                    if case let .Loaded(content) = webpage.content, !self.rows.contains(where: { if case .link = $0 { return true } else { return false } }) {
                        self.rows.append(.link(message: item, content: content))
                    }
                    hasDrawnMedia = true
                case .action:
                    hasDrawnMedia = true
                default:
                    hasOtherMedia = true
                }
            }
            if hasOtherMedia && !hasDrawnMedia && self.infoMessage == nil {
                self.infoMessage = item
            } else if self.infoMessage == nil && item.richText != nil && item.text.isEmpty && !hasDrawnMedia {
                // A rich-text message without a plain text: Telegram's chat shows it.
                self.infoMessage = item
            }
        }

        // A message with nothing the bubble can draw still says what it is.
        if self.text.isEmpty && self.visuals.isEmpty && self.sticker == nil && self.voice == nil && self.rows.isEmpty && self.location == nil && self.infoMessage == nil {
            self.infoMessage = first
        }
        if let infoMessage = self.infoMessage {
            let description = descriptionStringForMessage(contentSettings: contentSettings, message: infoMessage, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: accountPeerId).0.string
            let folded = foldLineBreaks(description).trimmingCharacters(in: .whitespacesAndNewlines)
            self.infoText = folded.isEmpty ? "…" : folded
        }

        if let forwardInfo = first.forwardInfo {
            let peer = (forwardInfo.source ?? forwardInfo.author).map { EnginePeer($0) }
            let name: String
            if let peer {
                name = peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
            } else if let signature = forwardInfo.authorSignature, !signature.isEmpty {
                name = signature
            } else {
                name = strings.unknownAuthor
            }
            self.forward = Dialog2k17Forward(peer: peer, name: name, date: forwardInfo.date)
        }

        for attribute in first.attributes {
            if let reply = attribute as? ReplyMessageAttribute {
                guard let replied = first.associatedMessages[reply.messageId].map({ EngineMessage($0) }) else {
                    continue
                }
                let author = replied.author
                let name = author?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? strings.unknownAuthor
                var line = ""
                if let quote = reply.quote, !quote.text.isEmpty {
                    line = quote.text
                } else if !replied.text.isEmpty {
                    line = replied.text
                } else {
                    line = descriptionStringForMessage(contentSettings: contentSettings, message: replied, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, accountPeerId: accountPeerId).0.string
                }
                self.quote = Dialog2k17Quote(peer: author, name: name, text: foldLineBreaks(line))
                break
            } else if let quoted = attribute as? QuotedReplyMessageAttribute {
                let peer = quoted.peerId.flatMap { first.peers[$0] }.map { EnginePeer($0) }
                let name = peer?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? quoted.authorName ?? strings.unknownAuthor
                self.quote = Dialog2k17Quote(peer: peer, name: name, text: foldLineBreaks(quoted.quote?.text ?? ""))
                break
            }
        }
    }

    /// Shown without a bubble: a sticker alone (not forwarded, not answering, no post's signature or comments).
    var isBubbleless: Bool {
        return self.sticker != nil && self.forward == nil && self.quote == nil && self.text.isEmpty && self.visuals.isEmpty && self.voice == nil && self.rows.isEmpty && self.location == nil && self.infoMessage == nil && self.signature == nil && !self.hasComments
    }
}

// MARK: - Text

/// A text laid out in lines `lineHeight` apart: CoreText's line breaks over Telegram's attributed string (its entities'
/// links, fonts and spoilers), each line drawn at its own x (0, or centred in `width` for a service message). With
/// `emojiLineSpacing` (a group's service row), a line with an emoji in it moves `above` further down and leaves `below`
/// more under it, as the reference's lines did.
final class Dialog2k17TextLayout {
    let string: NSAttributedString
    let lines: [CTLine]
    /// Each line's x in the text's frame.
    let lineOffsets: [CGFloat]
    /// Each line's baseline under the first baseline the text is drawn at (`index * lineHeight`, plus the emoji lines'
    /// room): the first one is 0 unless it has an emoji.
    let lineBaselines: [CGFloat]
    /// The room an emoji line leaves under the last line (0 without one).
    let bottomExtra: CGFloat
    /// The widest line without its trailing white space, rounded up.
    let width: CGFloat
    let lineHeight: CGFloat
    /// The spoilers still concealed: drawn as filled rects; a tap on one reveals the message's.
    let concealedSpoilers: [NSRange]

    /// The last line's baseline under the first baseline the text is drawn at.
    var lastBaseline: CGFloat {
        return self.lineBaselines.last ?? 0.0
    }

    init(string: NSAttributedString, concealedSpoilers: [NSRange], maxWidth: CGFloat, lineHeight: CGFloat, centered: Bool, emojiLineSpacing: (above: CGFloat, below: CGFloat)? = nil) {
        self.string = string
        self.concealedSpoilers = concealedSpoilers
        self.lineHeight = lineHeight
        let typesetter = CTTypesetterCreateWithAttributedString(string as CFAttributedString)
        let length = string.length
        var lines: [CTLine] = []
        var widths: [CGFloat] = []
        var location = 0
        while location < length {
            let count = CTTypesetterSuggestLineBreak(typesetter, location, Double(max(1.0, maxWidth)))
            if count <= 0 {
                break
            }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: location, length: count))
            lines.append(line)
            let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line))
            widths.append(max(0.0, lineWidth))
            location += count
        }
        self.lines = lines
        let width = min(maxWidth, ceil(widths.max() ?? 0.0))
        self.width = width
        if centered {
            self.lineOffsets = widths.map { floorToScreenPixels((width - min(width, $0)) / 2.0) }
        } else {
            self.lineOffsets = widths.map { _ in 0.0 }
        }

        var lineBaselines: [CGFloat] = []
        lineBaselines.reserveCapacity(lines.count)
        var baseline: CGFloat = 0.0
        var below: CGFloat = 0.0
        for (index, line) in lines.enumerated() {
            if index > 0 {
                baseline += lineHeight + below
            }
            below = 0.0
            if let emojiLineSpacing, dialog2k17LineHasEmoji(line) {
                baseline += emojiLineSpacing.above
                below = emojiLineSpacing.below
            }
            lineBaselines.append(baseline)
        }
        self.lineBaselines = lineBaselines
        self.bottomExtra = below
    }
}

/// Whether `line` draws an emoji (CoreText falls back to the colour emoji font for it).
private func dialog2k17LineHasEmoji(_ line: CTLine) -> Bool {
    guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else {
        return false
    }
    for run in runs {
        // A run's CTFont is a UIFont (toll-free bridged).
        guard let attributes = CTRunGetAttributes(run) as? [NSAttributedString.Key: Any], let font = attributes[.font] as? UIFont else {
            continue
        }
        if font.fontName.hasPrefix("AppleColorEmoji") {
            return true
        }
    }
    return false
}

/// What a tap on a text hit.
enum Dialog2k17TextItem {
    case url(String)
    case peer(EnginePeer.Id)
    case mention(String)
    case hashtag(String)
    case spoiler
}

/// A text: its lines drawn one under the other. It takes touches only over a link or a concealed spoiler, so that the
/// rest of it is the bubble's (its long press).
final class Dialog2k17TextView: UIView {
    private var layout: Dialog2k17TextLayout?
    private var firstBaseline: CGFloat = 0.0
    private var spoilerColor: UIColor?

    var itemPressed: ((Dialog2k17TextItem) -> Void)?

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

    func update(layout: Dialog2k17TextLayout?, firstBaseline: CGFloat, spoilerColor: UIColor) {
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
    private func item(at point: CGPoint) -> Dialog2k17TextItem? {
        guard let layout = self.layout else {
            return nil
        }
        let lineHeight = layout.lineHeight
        let baselineInLine = Tokens2k17.Dialog.Text.baselineInLine
        // The line whose band holds the point: from its top (baselineInLine above its baseline) to the next line's top,
        // the last one lineHeight tall.
        guard let firstLineBaseline = layout.lineBaselines.first, point.y >= self.firstBaseline + firstLineBaseline - baselineInLine else {
            return nil
        }
        var lineIndex = -1
        for index in 0 ..< layout.lines.count {
            let bottom: CGFloat
            if index + 1 < layout.lineBaselines.count {
                bottom = self.firstBaseline + layout.lineBaselines[index + 1] - baselineInLine
            } else {
                bottom = self.firstBaseline + layout.lineBaselines[index] - baselineInLine + lineHeight
            }
            if point.y < bottom {
                lineIndex = index
                break
            }
        }
        if lineIndex < 0 || lineIndex >= layout.lines.count {
            return nil
        }
        let line = layout.lines[lineIndex]
        let x = point.x - layout.lineOffsets[lineIndex]
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        if x < 0.0 || x > lineWidth {
            return nil
        }
        var index = CTLineGetStringIndexForPosition(line, CGPoint(x: x, y: 0.0))
        if index == kCFNotFound {
            return nil
        }
        // The caret's index nearest to x: the character under x is the one before it when the caret is right of x.
        if CTLineGetOffsetForStringIndex(line, index, nil) > x {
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
        if let url = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.URL), at: index, effectiveRange: nil) as? String {
            return .url(url)
        }
        if let mention = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerMention), at: index, effectiveRange: nil) as? TelegramPeerMention {
            return .peer(mention.peerId)
        }
        if let mention = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerTextMention), at: index, effectiveRange: nil) as? String {
            return .mention(mention)
        }
        if let hashtag = string.attribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.Hashtag), at: index, effectiveRange: nil) as? TelegramHashtag {
            return .hashtag(hashtag.hashtag)
        }
        return nil
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let layout = self.layout else {
            return
        }
        let lineHeight = layout.lineHeight
        context.saveGState()
        // UIKit's y axis goes down: the text matrix flips the glyphs back, as Telegram's TextNode draws them.
        context.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
        for (index, line) in layout.lines.enumerated() {
            let baseline = self.firstBaseline + layout.lineBaselines[index]
            if baseline - lineHeight * 1.5 > rect.maxY || baseline + lineHeight < rect.minY {
                continue
            }
            let x = layout.lineOffsets[index]
            if let spoilerColor = self.spoilerColor {
                self.drawSpoilers(context: context, layout: layout, line: line, x: x, baseline: baseline, color: spoilerColor)
            }
            context.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(line, context)
            self.drawDecorations(context: context, line: line, x: x, baseline: baseline)
        }
        context.restoreGState()
    }

    /// The concealed spoilers' rects on `line`: their glyphs are drawn clear over them.
    private func drawSpoilers(context: CGContext, layout: Dialog2k17TextLayout, line: CTLine, x: CGFloat, baseline: CGFloat, color: UIColor) {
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
            let spoilerRect = CGRect(x: x + min(x0, x1), y: baseline - 14.0, width: abs(x1 - x0), height: 18.0)
            let radius = Tokens2k17.Dialog.Text.spoilerCornerRadius
            context.addPath(CGPath(roundedRect: spoilerRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
    }

    /// Underlines and strikethroughs (CoreText draws neither), in their runs' colours.
    private func drawDecorations(context: CGContext, line: CTLine, x: CGFloat, baseline: CGFloat) {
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
                context.fill(CGRect(x: x + min(x0, x1), y: baseline + 1.5, width: abs(x1 - x0), height: 1.0))
            }
            if strikethrough != 0 {
                context.fill(CGRect(x: x + min(x0, x1), y: baseline - 5.5, width: abs(x1 - x0), height: 1.0))
            }
        }
    }
}

/// The bold italic of the text's size.
private let dialog2k17BoldItalicFont: UIFont = {
    let base = Tokens2k17.Dialog.Text.font
    if let descriptor = base.fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) {
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }
    return Tokens2k17.Dialog.Text.boldFont
}()

/// The messages whose spoilers were revealed by a tap, for as long as the app runs. Main thread only.
private var dialog2k17RevealedSpoilers = Set<UInt32>()

/// A message's text laid out `maxWidth` wide in the dialog's text style, its spoilers concealed unless revealed.
private func dialog2k17MessageTextLayout(text: String, entities: [MessageTextEntity], revealed: Bool, maxWidth: CGFloat, colors: Tokens2k17.Dialog.Colors, presentationData: PresentationData) -> Dialog2k17TextLayout? {
    if text.isEmpty || maxWidth <= 0.0 {
        return nil
    }
    let textTokens = Tokens2k17.Dialog.Text.self
    let font = textTokens.font
    let string = NSMutableAttributedString(attributedString: stringWithAppliedEntities(text, entities: entities, strings: presentationData.strings, dateTimeFormat: presentationData.dateTimeFormat, baseColor: colors.text, linkColor: colors.link, baseFont: font, linkFont: font, boldFont: textTokens.boldFont, italicFont: textTokens.italicFont, boldItalicFont: dialog2k17BoldItalicFont, fixedFont: textTokens.fixedFont, blockQuoteFont: font, underlineLinks: false, message: nil))
    // The text without its trailing white space.
    let trimmedEnd = (string.string as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards)
    if trimmedEnd.location == NSNotFound {
        return nil
    }
    if trimmedEnd.location + trimmedEnd.length < string.length {
        string.deleteCharacters(in: NSRange(location: trimmedEnd.location + trimmedEnd.length, length: string.length - trimmedEnd.location - trimmedEnd.length))
    }
    var concealedSpoilers: [NSRange] = []
    if !revealed {
        string.enumerateAttribute(NSAttributedString.Key(rawValue: TelegramTextAttributes.Spoiler), in: NSRange(location: 0, length: string.length), options: []) { value, range, _ in
            if value != nil {
                concealedSpoilers.append(range)
            }
        }
        for range in concealedSpoilers {
            string.addAttribute(.foregroundColor, value: UIColor.clear, range: range)
        }
    }
    if string.length == 0 {
        return nil
    }
    return Dialog2k17TextLayout(string: string, concealedSpoilers: concealedSpoilers, maxWidth: maxWidth, lineHeight: textTokens.lineHeight, centered: false)
}

// MARK: - A message's layout

/// A message row's frames for a width: the list's height for the row and the row's layout share it, so that they always
/// agree. The bubble's frame is in the row; the frames of its content are in the bubble.
final class Dialog2k17MessageLayout {
    let content: Dialog2k17Content
    let isOutgoing: Bool
    let height: CGFloat
    /// The bubble's outer bounds in the row; for a sticker without a bubble, the sticker's frame (no outline drawn).
    let bubbleFrame: CGRect
    let hasBubble: Bool
    /// The row's part of a bubble shared with its neighbours (messages forwarded together); `.whole` alone.
    let bubblePart: Dialog2k17BubblePart
    /// The time (or the clock) beside the bubble: only beside a shared bubble's last row. A failed mark shows anyway.
    let showsTime: Bool

    let text: Dialog2k17TextLayout?
    let textFrame: CGRect
    let textFirstBaselineInView: CGFloat
    /// A reply's quote: its bar and its header (avatar, name, the line).
    let quoteBarFrame: CGRect?
    let quoteHeaderFrame: CGRect?
    /// A forward: its bar and its header (avatar, name, date).
    let forwardBarFrame: CGRect?
    let forwardHeaderFrame: CGRect?
    /// Photos and videos: their stack, each one's frame in it, the stack's corner radius.
    let mediaFrame: CGRect?
    let tileFrames: [CGRect]
    let mediaCornerRadius: CGFloat
    let stickerFrame: CGRect?
    let voiceFrame: CGRect?
    let rowFrames: [CGRect]
    let locationFrame: CGRect?
    /// The grey line: a text line's frame (its baseline Text.baselineInLine under its top).
    let infoFrame: CGRect?
    /// A channel's post: every message drawn incoming, its views over the time.
    let isChannel: Bool
    /// A channel post's signature: a line's frame as the grey line's; its comments row (the row template's frame).
    let signatureFrame: CGRect?
    let commentsFrame: CGRect?
    /// The time's baseline in the row, and its left edge (incoming) or right edge (outgoing).
    let timeBaseline: CGFloat
    let timeAnchorX: CGFloat
    /// A group's incoming message: its author's avatar in the row, beside the bubble's bottom (only on the row with the
    /// bubble's bottom edge).
    let authorAvatarFrame: CGRect?
    /// A bot's message: its inline keyboard under the bubble (or the sticker), in the row (on the row with the bubble's
    /// bottom edge only).
    let inlineKeyboard: Dialog2k17InlineKeyboardLayout?

    private enum Last {
        case top
        case text(CGFloat)
        case header(CGFloat)
        case quote(CGFloat)
        case media(CGFloat)
        case rows(CGFloat)
        case forward(CGFloat)
    }

    init(message: Dialog2k17Message, content: Dialog2k17Content, params: Dialog2k17LayoutParams, revealed: Bool, colors: Tokens2k17.Dialog.Colors, presentationData: PresentationData) {
        let dialog = Tokens2k17.Dialog.self
        let bubble = dialog.Bubble.self
        let list = dialog.List.self
        // A channel's posts are all the channel's, the account's own too: incoming.
        let isOutgoing = message.isOutgoing && !params.isChannel
        self.content = content
        self.isOutgoing = isOutgoing
        self.isChannel = params.isChannel

        let available = max(0.0, params.width - params.leftInset - params.rightInset)
        let reserve = isOutgoing ? bubble.outgoingWidthReserve : bubble.incomingWidthReserve
        // In a group an incoming bubble starts the avatars' column further right and ends where it would alone.
        let group = dialog.Group.self
        let avatarColumn = params.hasAvatarColumn && !isOutgoing ? group.avatarColumn : 0.0
        let maxOuter = max(bubble.minWidth * 2.0, min(bubble.maxWidth, available - reserve - avatarColumn))
        let showsAuthorAvatar = params.hasAvatarColumn && !isOutgoing && message.showsAuthorAvatar
        // The author's avatar with its bottom at `bottom` in the row.
        func avatarFrame(bottom: CGFloat) -> CGRect {
            return CGRect(x: params.leftInset + group.avatarLeft, y: bottom - group.avatarSize, width: group.avatarSize, height: group.avatarSize)
        }

        // A sticker alone: no bubble; an invisible bubble's padding round it.
        if content.isBubbleless, let sticker = content.sticker {
            let stickerTokens = dialog.Sticker.self
            let size = Dialog2k17MessageLayout.stickerSize(file: sticker.file, side: stickerTokens.side)
            let x: CGFloat
            if isOutgoing {
                x = params.width - params.rightInset - bubble.sideInset - stickerTokens.sideInset - size.width
            } else {
                x = params.leftInset + bubble.sideInset + avatarColumn + stickerTokens.sideInset
            }
            let frame = CGRect(x: x, y: list.rowTopPadding + stickerTokens.topPadding, width: size.width, height: size.height)
            self.bubbleFrame = frame
            self.hasBubble = false
            self.bubblePart = .whole
            self.showsTime = true
            self.stickerFrame = CGRect(origin: CGPoint(), size: size)
            if let keyboard = content.inlineKeyboard {
                // The keyboard under the sticker; the time beside the sticker's bottom, clear of it.
                let keyboardLayout = Dialog2k17InlineKeyboardLayout(keyboard: keyboard, anchor: frame, isOutgoing: isOutgoing, maxWidth: maxOuter)
                self.inlineKeyboard = keyboardLayout
                self.height = ceil(keyboardLayout.frame.maxY + list.rowBottomPadding)
                self.timeBaseline = frame.maxY - dialog.Time.baselineAboveBottom
            } else {
                self.inlineKeyboard = nil
                self.height = ceil(frame.maxY + stickerTokens.bottomPadding + list.rowBottomPadding)
                self.timeBaseline = frame.maxY + stickerTokens.timeBelow
            }
            self.timeAnchorX = isOutgoing ? frame.minX - stickerTokens.timeGap : frame.maxX + stickerTokens.timeGap
            self.authorAvatarFrame = showsAuthorAvatar ? avatarFrame(bottom: frame.maxY + group.avatarBelowSticker) : nil
            self.text = nil
            self.textFrame = CGRect()
            self.textFirstBaselineInView = 0.0
            self.quoteBarFrame = nil
            self.quoteHeaderFrame = nil
            self.forwardBarFrame = nil
            self.forwardHeaderFrame = nil
            self.mediaFrame = nil
            self.tileFrames = []
            self.mediaCornerRadius = 0.0
            self.voiceFrame = nil
            self.rowFrames = []
            self.locationFrame = nil
            self.infoFrame = nil
            self.signatureFrame = nil
            self.commentsFrame = nil
            return
        }

        let contentInset = bubble.contentInset
        let forwardTokens = dialog.Forward.self
        let isForward = content.forward != nil
        let part = message.bubblePart
        let hasTopEdge = part == .whole || part == .top
        let hasBottomEdge = part == .whole || part == .bottom
        // A forward under another row of a shared bubble, by the same author as the forward above: no header of its own.
        let continuesAuthor = isForward && !hasTopEdge && message.forwardJoin == .sameAuthor && content.quote == nil
        let bodyIndent = isForward ? forwardTokens.bodyLeft : 0.0
        let maxContentWidth = maxOuter - contentInset * 2.0
        let textLayout = dialog2k17MessageTextLayout(text: content.text, entities: content.entities, revealed: revealed, maxWidth: maxContentWidth - bodyIndent, colors: colors, presentationData: presentationData)
        self.text = textLayout

        // The bubble's width: what its content needs, at most the widest.
        var width = bubble.minWidth
        if let textLayout {
            width = max(width, textLayout.width + bodyIndent + contentInset * 2.0)
        }
        if isForward || part != .whole {
            // A forward takes the widest bubble, and so does every part of a shared one (their sides line up).
            width = maxOuter
        }
        if let quote = content.quote {
            let nameWidth = dialog2k17TextWidth(quote.name, font: forwardTokens.nameFont)
            let lineWidth = dialog2k17TextWidth(quote.text, font: forwardTokens.dateFont)
            let natural = forwardTokens.bodyLeft + forwardTokens.avatarSize + forwardTokens.nameLeft + max(nameWidth, lineWidth) + contentInset * 2.0
            width = max(width, natural)
        }
        let media = dialog.Media.self
        var singleVisualSize: CGSize?
        if !content.visuals.isEmpty {
            let hasVideo = content.visuals.contains(where: { if case .video = $0.kind { return true } else { return false } })
            if content.visuals.count == 1, let visual = content.visuals.first, case .gif = visual.kind {
                let w = min(media.gifMaxWidth, maxOuter - bubble.mediaInset * 2.0)
                let h = Dialog2k17MessageLayout.photoHeight(width: w, dimensions: visual.dimensions)
                singleVisualSize = CGSize(width: w, height: h)
                width = max(width, isForward ? maxOuter : w + bubble.mediaInset * 2.0)
            } else if content.visuals.count == 1, let visual = content.visuals.first, case .round = visual.kind {
                let side = min(media.roundMaxSide, maxOuter - bubble.mediaInset * 2.0)
                singleVisualSize = CGSize(width: side, height: side)
                width = max(width, isForward ? maxOuter : side + bubble.mediaInset * 2.0)
            } else if hasVideo || isForward {
                width = maxOuter
            } else {
                let shrink: CGFloat
                if isOutgoing {
                    shrink = media.outgoingPhotoWidthShrink
                } else {
                    shrink = params.hasAvatarColumn ? group.incomingPhotoWidthShrink : media.incomingPhotoWidthShrink
                }
                width = max(width, maxOuter - shrink)
            }
        }
        if content.voice != nil || !content.rows.isEmpty || content.location != nil {
            width = maxOuter
        }
        if content.sticker != nil {
            width = max(width, dialog.Sticker.forwardedSide + bodyIndent + contentInset * 2.0)
        }
        if content.infoMessage != nil {
            width = max(width, dialog2k17TextWidth(content.infoText, font: dialog.Text.infoFont) + contentInset * 2.0)
        }
        if let signature = content.signature {
            width = max(width, dialog2k17TextWidth(signature, font: dialog.Channel.signatureFont) + contentInset * 2.0)
        }
        if content.hasComments {
            // A row of the template, as documents' and links' are: the widest.
            width = maxOuter
        }
        width = ceil(min(maxOuter, width))

        // Top to bottom, in the bubble.
        let attachment = dialog.Attachment.self
        let textTokens = dialog.Text.self
        var last: Last = .top

        func textBaseline(after last: Last) -> CGFloat {
            switch last {
            case .top:
                return textTokens.firstBaseline
            case let .text(baseline):
                return baseline + textTokens.lineHeight
            case let .header(avatarBottom):
                return avatarBottom + forwardTokens.bodyAfterAvatar
            case let .quote(barBottom):
                return barBottom + forwardTokens.textAfterQuote
            case let .media(maxY), let .rows(maxY), let .forward(maxY):
                return maxY + forwardTokens.bodyAfterAvatar
            }
        }
        func mediaTop(after last: Last) -> CGFloat {
            switch last {
            case .top:
                return bubble.mediaInset
            case let .text(baseline):
                return baseline + attachment.mediaAfterText
            case let .header(bottom), let .quote(bottom), let .rows(bottom), let .forward(bottom):
                return bottom + attachment.blockSpacing
            case let .media(maxY):
                return maxY + media.tileSpacing
            }
        }
        func rowsTop(after last: Last) -> CGFloat {
            switch last {
            case .top:
                return attachment.rowsTop
            case let .text(baseline):
                return baseline + attachment.rowsAfterText
            case let .header(bottom), let .quote(bottom), let .media(bottom), let .forward(bottom):
                return bottom + attachment.blockSpacing
            case let .rows(maxY):
                return maxY + dialog.Row.rowPitch - dialog.Row.iconSize
            }
        }

        let contentLeft = contentInset
        let contentWidth = width - contentInset * 2.0

        var quoteBarFrame: CGRect?
        var quoteHeaderFrame: CGRect?
        if content.quote != nil {
            let barTop = forwardTokens.barTop
            quoteBarFrame = CGRect(x: contentLeft, y: barTop, width: forwardTokens.barWidth, height: forwardTokens.quoteHeight)
            quoteHeaderFrame = CGRect(x: contentLeft + forwardTokens.bodyLeft, y: barTop + forwardTokens.avatarTop, width: max(0.0, contentWidth - forwardTokens.bodyLeft), height: forwardTokens.avatarSize)
            last = .quote(barTop + forwardTokens.quoteHeight)
        }
        self.quoteBarFrame = quoteBarFrame
        self.quoteHeaderFrame = quoteHeaderFrame

        var forwardBarTop: CGFloat = 0.0
        var forwardHeaderFrame: CGRect?
        if isForward {
            switch last {
            case .top:
                if hasTopEdge {
                    forwardBarTop = forwardTokens.barTop
                } else {
                    // Under another row of a shared bubble: the comment above ends where this bar starts, the same
                    // author's bar goes on into it, another forward's ends segmentGap above it.
                    switch message.forwardJoin {
                    case .none, .sameAuthor:
                        forwardBarTop = 0.0
                    case .separate:
                        forwardBarTop = forwardTokens.segmentGap
                    }
                }
            case let .text(baseline):
                forwardBarTop = baseline + forwardTokens.barAfterText
            case let .header(bottom), let .quote(bottom), let .media(bottom), let .rows(bottom), let .forward(bottom):
                forwardBarTop = bottom + attachment.blockSpacing
            }
            if continuesAuthor {
                // The body goes on under the one above: its first baseline continuationBaseline under the bar's top
                // (textBaseline(after: .forward) adds bodyAfterAvatar).
                last = .forward(forwardBarTop + forwardTokens.continuationBaseline - forwardTokens.bodyAfterAvatar)
            } else {
                let avatarTop = forwardBarTop + forwardTokens.avatarTop
                forwardHeaderFrame = CGRect(x: contentLeft + forwardTokens.bodyLeft, y: avatarTop, width: max(0.0, contentWidth - forwardTokens.bodyLeft), height: forwardTokens.avatarSize)
                last = .header(avatarTop + forwardTokens.avatarSize)
            }
        }
        self.forwardHeaderFrame = forwardHeaderFrame

        // The body: the bubble's content, or the forward's under its header (its width, no media inset).
        let bodyLeft = contentLeft + bodyIndent
        let bodyWidth = max(0.0, contentWidth - bodyIndent)
        let mediaLeft = isForward ? bodyLeft : bubble.mediaInset
        let mediaWidth = isForward ? bodyWidth : max(0.0, width - bubble.mediaInset * 2.0)

        if let textLayout, !textLayout.lines.isEmpty {
            let firstBaseline = textBaseline(after: last)
            let lastBaseline = firstBaseline + CGFloat(textLayout.lines.count - 1) * textTokens.lineHeight
            // The view starts a line above the first baseline, so that tall glyphs (emoji) are not cut, and ends half a
            // line under the last one, for the descenders.
            self.textFrame = CGRect(x: bodyLeft, y: firstBaseline - textTokens.lineHeight, width: bodyWidth, height: lastBaseline - firstBaseline + textTokens.lineHeight * 1.5)
            self.textFirstBaselineInView = textTokens.lineHeight
            last = .text(lastBaseline)
        } else {
            self.textFrame = CGRect()
            self.textFirstBaselineInView = 0.0
        }

        if content.infoMessage != nil {
            let baseline = textBaseline(after: last)
            self.infoFrame = CGRect(x: bodyLeft, y: baseline - textTokens.baselineInLine, width: bodyWidth, height: textTokens.lineHeight)
            last = .text(baseline)
        } else {
            self.infoFrame = nil
        }

        // Photos and videos, one per row.
        if !content.visuals.isEmpty {
            let top = mediaTop(after: last)
            var tileFrames: [CGRect] = []
            var cornerRadius = media.cornerRadius
            if var singleVisualSize, let visual = content.visuals.first {
                // A GIF or a round video in a forward's narrower body: scaled down to it.
                if singleVisualSize.width > mediaWidth && singleVisualSize.width > 0.0 {
                    let scale = mediaWidth / singleVisualSize.width
                    singleVisualSize = CGSize(width: mediaWidth, height: floorToScreenPixels(singleVisualSize.height * scale))
                }
                tileFrames = [CGRect(origin: CGPoint(), size: singleVisualSize)]
                if case .round = visual.kind {
                    cornerRadius = singleVisualSize.width / 2.0
                }
            } else {
                var y: CGFloat = 0.0
                for visual in content.visuals {
                    let h: CGFloat
                    switch visual.kind {
                    case .video:
                        h = floorToScreenPixels(mediaWidth * media.videoAspect)
                    case .round:
                        h = mediaWidth
                    case .photo, .gif:
                        h = Dialog2k17MessageLayout.photoHeight(width: mediaWidth, dimensions: visual.dimensions)
                    }
                    if !tileFrames.isEmpty {
                        y += media.tileSpacing
                    }
                    tileFrames.append(CGRect(x: 0.0, y: y, width: mediaWidth, height: h))
                    y += h
                }
            }
            let stackSize = CGSize(width: tileFrames.map { $0.maxX }.max() ?? 0.0, height: tileFrames.map { $0.maxY }.max() ?? 0.0)
            self.mediaFrame = CGRect(x: mediaLeft, y: top, width: stackSize.width, height: stackSize.height)
            self.tileFrames = tileFrames
            self.mediaCornerRadius = cornerRadius
            last = .media(top + stackSize.height)
        } else {
            self.mediaFrame = nil
            self.tileFrames = []
            self.mediaCornerRadius = media.cornerRadius
        }

        // A sticker in a bubble (forwarded or answering).
        if let sticker = content.sticker {
            let size = Dialog2k17MessageLayout.stickerSize(file: sticker.file, side: dialog.Sticker.forwardedSide)
            let top = mediaTop(after: last)
            self.stickerFrame = CGRect(x: bodyLeft, y: top, width: size.width, height: size.height)
            last = .media(top + size.height)
        } else {
            self.stickerFrame = nil
        }

        // A location's map.
        if content.location != nil {
            let top = mediaTop(after: last)
            // A group's map is as tall at any width (the reference's 260 and 270 wide maps are both 87 tall).
            let h = params.hasAvatarColumn ? group.mapHeight : floorToScreenPixels(mediaWidth * dialog.Location.aspect)
            self.locationFrame = CGRect(x: mediaLeft, y: top, width: mediaWidth, height: h)
            last = .media(top + h)
        } else {
            self.locationFrame = nil
        }

        // A voice message: the button and the waveform up to Voice.waveformRightInset short of the bubble's right edge.
        if content.voice != nil {
            let top = rowsTop(after: last)
            let voice = dialog.Voice.self
            let rightEdge = width - voice.waveformRightInset
            self.voiceFrame = CGRect(x: bodyLeft, y: top, width: max(voice.buttonSize, rightEdge - bodyLeft), height: voice.buttonSize + 4.0)
            last = .rows(top + voice.buttonSize)
        } else {
            self.voiceFrame = nil
        }

        // Rows: documents, music, a link.
        var rowFrames: [CGRect] = []
        for _ in content.rows {
            let top = rowsTop(after: last)
            rowFrames.append(CGRect(x: bodyLeft, y: top, width: bodyWidth, height: dialog.Row.iconSize))
            last = .rows(top + dialog.Row.iconSize)
        }
        self.rowFrames = rowFrames

        // The forward's bar to the end of its body.
        if isForward {
            let barBottom: CGFloat
            switch last {
            case let .text(baseline):
                barBottom = baseline + forwardTokens.barBelowBodyText
            case let .media(maxY):
                barBottom = maxY
            case let .rows(maxY):
                barBottom = maxY + 2.0
            case let .header(bottom), let .quote(bottom), let .forward(bottom):
                barBottom = bottom + 2.0
            case .top:
                barBottom = forwardBarTop + forwardTokens.quoteHeight
            }
            self.forwardBarFrame = CGRect(x: contentLeft, y: forwardBarTop, width: forwardTokens.barWidth, height: max(0.0, barBottom - forwardBarTop))
            last = .forward(barBottom)
        } else {
            self.forwardBarFrame = nil
        }

        // A channel post's signature, a grey line in the text's rhythm, under everything the post shows (a forward's
        // bar included: the post's own, not the forwarded message's).
        if content.signature != nil {
            let baseline = textBaseline(after: last)
            self.signatureFrame = CGRect(x: contentLeft, y: baseline - textTokens.baselineInLine, width: contentWidth, height: textTokens.lineHeight)
            last = .text(baseline)
        } else {
            self.signatureFrame = nil
        }

        // Its comments: the row template at the bubble's bottom.
        if content.hasComments {
            let top = rowsTop(after: last)
            self.commentsFrame = CGRect(x: contentLeft, y: top, width: contentWidth, height: dialog.Row.iconSize)
            last = .rows(top + dialog.Row.iconSize)
        } else {
            self.commentsFrame = nil
        }

        var bubbleHeight: CGFloat
        switch last {
        case .top:
            bubbleHeight = bubble.cornerRadius * 2.0
        case let .text(baseline):
            bubbleHeight = baseline + textTokens.lastBaselineToBottom
        case let .media(maxY):
            bubbleHeight = maxY + bubble.mediaInset
        case let .rows(maxY):
            bubbleHeight = maxY + attachment.rowsBottomInset
        case let .header(bottom), let .quote(bottom), let .forward(bottom):
            bubbleHeight = bottom + forwardTokens.bubbleBelowBar
        }
        if !hasBottomEdge {
            // The shared bubble goes on below: the comment's part ends where the next row's bar starts, a forward's
            // part at its bar's end.
            switch last {
            case let .text(baseline):
                bubbleHeight = baseline + forwardTokens.barAfterText
            case let .forward(bottom):
                bubbleHeight = bottom
            default:
                break
            }
        }
        let height = part == .whole ? ceil(max(bubble.cornerRadius * 2.0, bubbleHeight)) : ceil(max(1.0, bubbleHeight))

        let x: CGFloat
        if isOutgoing {
            x = params.width - params.rightInset - bubble.sideInset - width
        } else {
            x = params.leftInset + bubble.sideInset + avatarColumn
        }
        // The parts of a shared bubble touch: no row padding where they meet.
        let top = hasTopEdge ? list.rowTopPadding : 0.0
        let bubbleFrame = CGRect(x: x, y: top, width: width, height: height)
        self.bubbleFrame = bubbleFrame
        self.hasBubble = true
        self.bubblePart = part
        self.showsTime = hasBottomEdge
        // A bot's inline keyboard under the bubble (a shared bubble's: under its last row).
        var keyboardLayout: Dialog2k17InlineKeyboardLayout?
        if hasBottomEdge, let keyboard = content.inlineKeyboard {
            keyboardLayout = Dialog2k17InlineKeyboardLayout(keyboard: keyboard, anchor: bubbleFrame, isOutgoing: isOutgoing, maxWidth: maxOuter)
        }
        self.inlineKeyboard = keyboardLayout
        self.height = top + height + (keyboardLayout?.heightBelowAnchor ?? 0.0) + (hasBottomEdge ? list.rowBottomPadding : 0.0)
        self.timeBaseline = bubbleFrame.maxY - dialog.Time.baselineAboveBottom
        self.timeAnchorX = isOutgoing ? bubbleFrame.minX - dialog.Time.outgoingGap : bubbleFrame.maxX + dialog.Time.incomingGap
        // The avatar is bottom-aligned with the bubble: beside a shared bubble's last row only.
        self.authorAvatarFrame = showsAuthorAvatar && hasBottomEdge ? avatarFrame(bottom: bubbleFrame.maxY - group.avatarAboveBubbleBottom) : nil
    }

    /// A photo's height at `width`: its aspect's, at most its width (a portrait is cut to a square), at least
    /// Media.minAspectHeight of it.
    static func photoHeight(width: CGFloat, dimensions: CGSize) -> CGFloat {
        let media = Tokens2k17.Dialog.Media.self
        if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
            return floorToScreenPixels(width * media.videoAspect)
        }
        let height = width * dimensions.height / dimensions.width
        return floorToScreenPixels(min(width, max(width * media.minAspectHeight, height)))
    }

    /// A sticker's size fitted in a `side` square.
    static func stickerSize(file: TelegramMediaFile, side: CGFloat) -> CGSize {
        var dimensions = file.dimensions?.cgSize ?? CGSize(width: 512.0, height: 512.0)
        if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
            dimensions = CGSize(width: 512.0, height: 512.0)
        }
        let fitted = dimensions.aspectFitted(CGSize(width: side, height: side))
        return CGSize(width: floorToScreenPixels(fitted.width), height: floorToScreenPixels(fitted.height))
    }
}

/// What a message's layout depends on: a cached layout is used again while it is the same.
private struct Dialog2k17MessageLayoutKey: Equatable {
    let params: Dialog2k17LayoutParams
    let message: Dialog2k17Message
    let revealed: Bool
    /// The answered message as the quote shows it (EngineMessage's equality does not look at it, and it may come later).
    let replyFingerprint: String?
    /// A channel post's signature and whether it has comments (EngineMessage's equality does not look at attributes).
    let postFingerprint: String?
    /// A bot's message: its inline keyboard's titles (likewise).
    let keyboardFingerprint: String?
}

/// The layouts made, per row. Main thread only.
private var dialog2k17MessageLayoutCache: [UInt32: (key: Dialog2k17MessageLayoutKey, layout: Dialog2k17MessageLayout)] = [:]

/// What a reply's quote reads of the answered message, cheaply: its version and text, or the quoted text.
private func dialog2k17ReplyFingerprint(_ message: EngineMessage) -> String? {
    for attribute in message.attributes {
        if let reply = attribute as? ReplyMessageAttribute {
            guard let replied = message.associatedMessages[reply.messageId].map({ EngineMessage($0) }) else {
                return "-"
            }
            return "\(replied.stableVersion)|\(replied.text)|\(reply.quote?.text ?? "")|\(replied.author?.id.toInt64() ?? 0)"
        } else if let quoted = attribute as? QuotedReplyMessageAttribute {
            return "q|\(quoted.authorName ?? "")|\(quoted.quote?.text ?? "")"
        }
    }
    return nil
}

/// `message`'s layout for `params`: the cached one while nothing it depends on changed.
func dialog2k17MessageLayout(message: Dialog2k17Message, params: Dialog2k17LayoutParams, context: AccountContext, presentationData: PresentationData) -> Dialog2k17MessageLayout {
    let revealed = dialog2k17RevealedSpoilers.contains(message.stableId)
    let postFingerprint = params.isChannel ? Dialog2k17PostInfo(message: message).layoutFingerprint : nil
    let keyboardFingerprint = params.showsInlineKeyboards ? Dialog2k17InlineKeyboard.fingerprint(message) : nil
    let key = Dialog2k17MessageLayoutKey(params: params, message: message, revealed: revealed, replyFingerprint: dialog2k17ReplyFingerprint(message.message), postFingerprint: postFingerprint, keyboardFingerprint: keyboardFingerprint)
    if let cached = dialog2k17MessageLayoutCache[message.stableId], cached.key == key {
        return cached.layout
    }
    let strings = DialogBubbles2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
    let contentSettings = context.currentContentSettings.with { $0 }
    var content = Dialog2k17Content(message: message, isChannel: params.isChannel, presentationData: presentationData, contentSettings: contentSettings, accountPeerId: context.account.peerId, strings: strings)
    if params.showsInlineKeyboards {
        content.inlineKeyboard = Dialog2k17InlineKeyboard(message: message)
    }
    let layout = Dialog2k17MessageLayout(message: message, content: content, params: params, revealed: revealed, colors: dialog2k17Colors(theme: presentationData.theme), presentationData: presentationData)
    if dialog2k17MessageLayoutCache.count >= 3000 {
        dialog2k17MessageLayoutCache.removeAll()
    }
    dialog2k17MessageLayoutCache[message.stableId] = (key, layout)
    return layout
}

// MARK: - Date and service rows

/// A day's title row: the date row's height.
final class Dialog2k17DateRowView: UIView {
    static let height: CGFloat = Tokens2k17.Dialog.DateRow.height

    private let label: UILabel
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(frame: CGRect) {
        self.label = UILabel()
        self.label.font = Tokens2k17.Dialog.DateRow.font
        self.label.textAlignment = .center
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail
        self.label.accessibilityTraits = .header

        super.init(frame: frame)

        self.layer.contents = dialog2k17TransparentContents
        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(dayStart: Int32, params: Dialog2k17LayoutParams, colors: Tokens2k17.Dialog.Colors, strings: DialogBubbles2k17Strings) {
        self.label.text = strings.dayTitle(dayStart: dayStart)
        self.label.textColor = colors.date
        self.leftInset = params.leftInset
        self.rightInset = params.rightInset
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let row = Tokens2k17.Dialog.DateRow.self
        let size = self.bounds.size
        self.label.frame = moreScreen2k17TextFrame(font: row.font, x: self.leftInset + row.sideInset, baseline: row.baseline, maxX: size.width - self.rightInset - row.sideInset)
    }
}

/// A group's new chat photo under its service row's text («… обновил фотографию беседы»).
struct Dialog2k17ServicePhoto {
    let message: EngineMessage
    let image: TelegramMediaImage
}

/// A service message's layout for a width: its lines, centred, a group's new chat photo under them, and the row's
/// height. A one-to-one dialog's rows keep the date row's metrics (Dialog.ServiceRow), a group's and a channel's are
/// the reference's group ones (Dialog.Group.ServiceRow).
final class Dialog2k17ServiceLayout {
    let text: Dialog2k17TextLayout?
    let textFrame: CGRect
    /// The first baseline in the text's view.
    let textFirstBaselineInView: CGFloat
    let photo: Dialog2k17ServicePhoto?
    let photoFrame: CGRect?
    let height: CGFloat

    init(string: NSAttributedString, photo: Dialog2k17ServicePhoto?, params: Dialog2k17LayoutParams) {
        let lineHeight: CGFloat
        let firstBaseline: CGFloat
        let lastBaselineToBottom: CGFloat
        let sideInset: CGFloat
        let emojiLineSpacing: (above: CGFloat, below: CGFloat)?
        if params.hasGroupServiceRows {
            let service = Tokens2k17.Dialog.Group.ServiceRow.self
            lineHeight = service.lineHeight
            firstBaseline = service.firstBaseline
            lastBaselineToBottom = service.lastBaselineToBottom
            sideInset = service.sideInset
            emojiLineSpacing = (service.emojiLineAbove, service.emojiLineBelow)
        } else {
            let service = Tokens2k17.Dialog.ServiceRow.self
            lineHeight = service.lineHeight
            firstBaseline = service.firstBaseline
            lastBaselineToBottom = service.lastBaselineToBottom
            sideInset = service.sideInset
            emojiLineSpacing = nil
        }
        let left = params.leftInset + sideInset
        let width = max(0.0, params.width - params.rightInset - sideInset - left)
        let layout = string.length == 0 || width <= 0.0 ? nil : Dialog2k17TextLayout(string: string, concealedSpoilers: [], maxWidth: width, lineHeight: lineHeight, centered: true, emojiLineSpacing: emojiLineSpacing)
        self.text = layout
        // An empty text still takes a line.
        let lastBaseline = firstBaseline + (layout?.lastBaseline ?? 0.0)
        let bottomExtra = layout?.bottomExtra ?? 0.0
        // The lines centred on the row: the layout's width centred in the column. The view starts a line above the
        // first baseline and ends half a line under the last one.
        let textWidth = layout?.width ?? 0.0
        self.textFrame = CGRect(x: left + floorToScreenPixels((width - textWidth) / 2.0), y: firstBaseline - lineHeight, width: textWidth, height: lastBaseline - firstBaseline + lineHeight * 1.5 + bottomExtra)
        self.textFirstBaselineInView = lineHeight

        if let photo, params.hasGroupServiceRows {
            let service = Tokens2k17.Dialog.Group.ServiceRow.self
            let side = service.photoSide
            let available = max(0.0, params.width - params.leftInset - params.rightInset)
            let photoFrame = CGRect(x: params.leftInset + floorToScreenPixels((available - side) / 2.0), y: lastBaseline + bottomExtra + service.photoBelowBaseline, width: side, height: side)
            self.photo = photo
            self.photoFrame = photoFrame
            self.height = ceil(photoFrame.maxY + service.photoToBottom)
        } else {
            self.photo = nil
            self.photoFrame = nil
            self.height = ceil(lastBaseline + bottomExtra + lastBaselineToBottom)
        }
    }
}

private struct Dialog2k17ServiceLayoutKey: Equatable {
    let params: Dialog2k17LayoutParams
    let message: Dialog2k17Message
}

private var dialog2k17ServiceLayoutCache: [UInt32: (key: Dialog2k17ServiceLayoutKey, layout: Dialog2k17ServiceLayout)] = [:]

/// A service message's text, as Telegram words it in a chat.
func dialog2k17ServiceText(message: Dialog2k17Message, context: AccountContext, presentationData: PresentationData) -> String {
    let text = plainServiceMessageString(strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, message: message.message, accountPeerId: context.account.peerId, forChatList: false, forForumOverview: false)?.text ?? ""
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// A service message's text as its row draws it: in a one-to-one dialog Telegram's words in the service grey; in a
/// group the reference's, the people Telegram's string names (its peer mentions) in Medium and tappable, the rest
/// Regular, all in the one grey.
private func dialog2k17ServiceString(message: Dialog2k17Message, isGroup: Bool, colors: Tokens2k17.Dialog.Colors, context: AccountContext, presentationData: PresentationData) -> NSAttributedString {
    if !isGroup {
        let service = Tokens2k17.Dialog.ServiceRow.self
        let text = dialog2k17ServiceText(message: message, context: context, presentationData: presentationData)
        return NSAttributedString(string: text, attributes: [.font: service.font, .foregroundColor: colors.service])
    }
    let service = Tokens2k17.Dialog.Group.ServiceRow.self
    guard let source = universalServiceMessageString(presentationData: nil, strings: presentationData.strings, nameDisplayOrder: presentationData.nameDisplayOrder, dateTimeFormat: presentationData.dateTimeFormat, message: message.message, accountPeerId: context.account.peerId, forChatList: false, forForumOverview: false) else {
        return NSAttributedString()
    }
    let string = NSMutableAttributedString(string: source.string, attributes: [.font: service.font, .foregroundColor: colors.service])
    let mentionKey = NSAttributedString.Key(rawValue: TelegramTextAttributes.PeerMention)
    source.enumerateAttribute(mentionKey, in: NSRange(location: 0, length: source.length), options: []) { value, range, _ in
        if let value {
            string.addAttribute(.font, value: service.nameFont, range: range)
            string.addAttribute(mentionKey, value: value, range: range)
        }
    }
    // Without the white space at either end.
    let trimmedEnd = (string.string as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards)
    if trimmedEnd.location == NSNotFound {
        return NSAttributedString()
    }
    let end = trimmedEnd.location + trimmedEnd.length
    if end < string.length {
        string.deleteCharacters(in: NSRange(location: end, length: string.length - end))
    }
    let trimmedStart = (string.string as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
    if trimmedStart.location != NSNotFound && trimmedStart.location > 0 {
        string.deleteCharacters(in: NSRange(location: 0, length: trimmedStart.location))
    }
    return string
}

/// A group's new chat photo in `message`, if it is one («… обновил фотографию беседы»; a removed photo has none).
private func dialog2k17ServicePhoto(message: Dialog2k17Message) -> Dialog2k17ServicePhoto? {
    for media in message.message.engineMedia {
        if case let .action(action) = media, case let .photoUpdated(image) = action.action, let image, !image.representations.isEmpty {
            return Dialog2k17ServicePhoto(message: message.message, image: image)
        }
    }
    return nil
}

/// `message`'s service row layout for `params`, cached per row.
func dialog2k17ServiceLayout(message: Dialog2k17Message, params: Dialog2k17LayoutParams, context: AccountContext, presentationData: PresentationData) -> Dialog2k17ServiceLayout {
    let key = Dialog2k17ServiceLayoutKey(params: params, message: message)
    if let cached = dialog2k17ServiceLayoutCache[message.stableId], cached.key == key {
        return cached.layout
    }
    let colors = dialog2k17Colors(theme: presentationData.theme)
    let string = dialog2k17ServiceString(message: message, isGroup: params.hasGroupServiceRows, colors: colors, context: context, presentationData: presentationData)
    let photo = params.hasGroupServiceRows ? dialog2k17ServicePhoto(message: message) : nil
    let layout = Dialog2k17ServiceLayout(string: string, photo: photo, params: params)
    if dialog2k17ServiceLayoutCache.count >= 1000 {
        dialog2k17ServiceLayoutCache.removeAll()
    }
    dialog2k17ServiceLayoutCache[message.stableId] = (key, layout)
    return layout
}

/// A service message's row: its grey lines, centred (a group's names open their profiles), and a group's new chat photo
/// under them (a tap opens it).
final class Dialog2k17ServiceRowView: UIView {
    private let textView: Dialog2k17TextView
    private var photoView: Dialog2k17ServicePhotoView?
    /// The tint across the row when the dialog goes to this message (setHighlight); made the first time.
    private var highlightView: Dialog2k17HighlightView?
    private var highlightColor: UIColor = .clear
    private var message: Dialog2k17Message?

    var action: ((Dialog2k17MessageAction) -> Void)?

    override init(frame: CGRect) {
        self.textView = Dialog2k17TextView()

        super.init(frame: frame)

        self.layer.contents = dialog2k17TransparentContents
        self.addSubview(self.textView)

        self.textView.itemPressed = { [weak self] item in
            guard let self else {
                return
            }
            switch item {
            case let .peer(peerId):
                self.action?(.openPeer(peerId))
            case let .url(url):
                self.action?(.openUrl(url))
            case let .mention(mention):
                let name = mention.hasPrefix("@") ? String(mention.dropFirst()) : mention
                if !name.isEmpty {
                    self.action?(.openUrl("https://t.me/\(name)"))
                }
            case let .hashtag(hashtag):
                self.action?(.openHashtag(hashtag))
            case .spoiler:
                break
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Before a reused cell shows another message: drops the photo and cancels its load.
    func prepareForReuse() {
        self.photoView?.reset()
        self.highlightView?.run(from: nil)
        self.message = nil
    }

    /// Tints the row across for a moment from `start` (a `CACurrentMediaTime()`; the list's highlight of the message the
    /// dialog went to: a service message has no bubble), going on mid-way when that was a while ago; nil takes it away.
    func setHighlight(start: Double?) {
        if start == nil && self.highlightView == nil {
            return
        }
        let highlightView: Dialog2k17HighlightView
        if let current = self.highlightView {
            highlightView = current
        } else {
            highlightView = Dialog2k17HighlightView()
            // Behind the text and the photo.
            self.insertSubview(highlightView, at: 0)
            self.highlightView = highlightView
        }
        self.updateHighlightShape()
        highlightView.run(from: start)
    }

    private func updateHighlightShape() {
        guard let highlightView = self.highlightView else {
            return
        }
        highlightView.frame = self.bounds
        highlightView.update(path: CGPath(rect: CGRect(origin: CGPoint(), size: self.bounds.size), transform: nil), color: self.highlightColor)
    }

    func update(message: Dialog2k17Message, layout: Dialog2k17ServiceLayout, context: AccountContext, colors: Tokens2k17.Dialog.Colors, strings: DialogBubbles2k17Strings) {
        self.message = message
        self.highlightColor = colors.highlight
        if self.highlightView != nil {
            self.updateHighlightShape()
        }
        self.textView.frame = layout.textFrame
        self.textView.update(layout: layout.text, firstBaseline: layout.textFirstBaselineInView, spoilerColor: colors.spoiler)

        if let photo = layout.photo, let photoFrame = layout.photoFrame {
            let photoView: Dialog2k17ServicePhotoView
            if let current = self.photoView {
                photoView = current
            } else {
                photoView = Dialog2k17ServicePhotoView()
                photoView.pressed = { [weak self] in
                    guard let self, let message = self.message else {
                        return
                    }
                    self.action?(.openMedia(message, media: message.message))
                }
                self.addSubview(photoView)
                self.photoView = photoView
            }
            photoView.isHidden = false
            photoView.frame = photoFrame
            photoView.update(context: context, photo: photo, colors: colors, size: photoFrame.size)
            photoView.accessibilityLabel = strings.chatPhoto
        } else if let photoView = self.photoView {
            photoView.isHidden = true
            photoView.reset()
        }
    }
}

/// A group's new chat photo in its service row: a rounded square of the picture; a tap opens it.
final class Dialog2k17ServicePhotoView: Dialog2k17DimmingControl {
    private let imageNode: TransformImageNode
    private var imageId: EngineMedia.Id?
    private var layoutKey: (size: CGSize, placeholder: UInt32)?

    override init(frame: CGRect) {
        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.clipsToBounds = true
        self.layer.cornerRadius = Tokens2k17.Dialog.Group.ServiceRow.photoCornerRadius
        self.accessibilityTraits = [.button, .image]
        self.addSubview(self.imageNode.view)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Drops the picture and cancels its load.
    func reset() {
        self.imageNode.reset()
        self.imageId = nil
        self.layoutKey = nil
    }

    func update(context: AccountContext, photo: Dialog2k17ServicePhoto, colors: Tokens2k17.Dialog.Colors, size: CGSize) {
        let placeholder = colors.placeholder
        self.backgroundColor = placeholder
        if self.imageId != photo.image.imageId {
            self.imageId = photo.image.imageId
            self.layoutKey = nil
            let side = Tokens2k17.Dialog.Group.ServiceRow.photoRepresentationSide
            let reference = MessageReference(photo.message._asMessage())
            self.imageNode.setSignal(mediaGridMessagePhoto(account: context.account, userLocation: .peer(photo.message.id.peerId), photoReference: .message(message: reference, media: photo.image), fullRepresentationSize: CGSize(width: side, height: side)), attemptSynchronously: false)
        }
        // The picture centre-cropped to the square.
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.imageNode.frame = bounds
        let placeholderKey = placeholder.argb
        if self.layoutKey?.size != size || self.layoutKey?.placeholder != placeholderKey {
            self.layoutKey = (size, placeholderKey)
            var dimensions = largestImageRepresentation(photo.image.representations)?.dimensions.cgSize ?? size
            if dimensions.width <= 0.0 || dimensions.height <= 0.0 {
                dimensions = size
            }
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: dimensions.aspectFilled(size), boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: placeholder))
            apply()
        }
    }
}

// MARK: - A message row

/// A message's row: the unread band, the bubble (or a sticker) with its content, the time beside it, the clock or the
/// failed mark; a channel post's views over the time; a moment's tint over the bubble when the dialog goes to it.
final class Dialog2k17MessageRowView: UIView {
    private let context: AccountContext

    private let bandView: UIView
    private let bubbleView: Dialog2k17BubbleView
    private let timeLabel: UILabel
    /// A channel post's view count over its time: the eye and the count.
    private var viewsIconView: UIImageView?
    private var viewsLabel: UILabel?
    private let clockView: UIImageView
    private let failedButton: Dialog2k17DimmingControl
    private let failedIconView: UIImageView

    private let textView: Dialog2k17TextView
    private var quoteBarView: UIView?
    private var quoteHeaderView: Dialog2k17PeerHeaderView?
    private var forwardBarView: UIView?
    private var forwardHeaderView: Dialog2k17PeerHeaderView?
    private var mediaView: UIView?
    private var tiles: [Dialog2k17MediaTileView] = []
    private var stickerView: Dialog2k17StickerView?
    private var voiceView: Dialog2k17VoiceView?
    private var rowViews: [Dialog2k17FileRowView] = []
    private var locationView: Dialog2k17LocationView?
    private var infoButton: Dialog2k17DimmingControl?
    private var infoLabel: UILabel?
    /// A channel post's signature and its comments row.
    private var signatureLabel: UILabel?
    private var commentsView: Dialog2k17CommentsRowView?
    /// A group's incoming message: its author's avatar beside the bubble.
    private var authorAvatarView: Dialog2k17AuthorAvatarView?
    /// A bot's message: its inline keyboard under the bubble, and the keyboard it shows.
    private var inlineKeyboardView: Dialog2k17InlineKeyboardView?
    private var inlineKeyboard: Dialog2k17InlineKeyboard?
    /// The tint over the bubble when the dialog goes to this message (setHighlight); made the first time.
    private var highlightView: Dialog2k17HighlightView?
    private var highlightColor: UIColor = .clear

    private var message: Dialog2k17Message?
    private var layout: Dialog2k17MessageLayout?
    private var hiddenMediaIds = Set<EngineMessage.Id>()

    var action: ((Dialog2k17MessageAction) -> Void)?
    /// A concealed spoiler was tapped: the message's spoilers are revealed, and its row needs laying out again.
    var spoilersRevealed: (() -> Void)?

    init(context: AccountContext) {
        self.context = context

        self.bandView = UIView()
        self.bandView.isUserInteractionEnabled = false
        self.bubbleView = Dialog2k17BubbleView()
        self.timeLabel = UILabel()
        self.timeLabel.font = Tokens2k17.Dialog.Time.font
        self.timeLabel.numberOfLines = 1
        self.timeLabel.isUserInteractionEnabled = false
        self.clockView = UIImageView()
        self.clockView.isUserInteractionEnabled = false
        self.clockView.isAccessibilityElement = true
        self.failedButton = Dialog2k17DimmingControl()
        self.failedIconView = UIImageView()
        self.failedIconView.isUserInteractionEnabled = false
        self.textView = Dialog2k17TextView()

        super.init(frame: CGRect())

        self.layer.contents = dialog2k17TransparentContents
        self.addSubview(self.bandView)
        self.addSubview(self.timeLabel)
        self.addSubview(self.clockView)
        self.failedButton.addSubview(self.failedIconView)
        self.addSubview(self.failedButton)
        self.addSubview(self.bubbleView)

        self.bubbleView.longPressed = { [weak self] in
            guard let self, let message = self.message else {
                return
            }
            self.action?(.menu(message, sourceView: self.bubbleView))
        }
        self.failedButton.pressed = { [weak self] in
            guard let self, let message = self.message else {
                return
            }
            self.action?(.resend(message))
        }
        self.textView.itemPressed = { [weak self] item in
            self?.textItemPressed(item)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func textItemPressed(_ item: Dialog2k17TextItem) {
        switch item {
        case let .url(url):
            self.action?(.openUrl(url))
        case let .peer(peerId):
            self.action?(.openPeer(peerId))
        case let .mention(mention):
            // "@username": Telegram's resolver opens the peer of its t.me link.
            let name = mention.hasPrefix("@") ? String(mention.dropFirst()) : mention
            if !name.isEmpty {
                self.action?(.openUrl("https://t.me/\(name)"))
            }
        case let .hashtag(hashtag):
            self.action?(.openHashtag(hashtag))
        case .spoiler:
            if let message = self.message {
                dialog2k17RevealedSpoilers.insert(message.stableId)
                self.spoilersRevealed?()
            }
        }
    }

    /// Before a reused cell shows another message: drops the pictures and cancels their loads.
    func prepareForReuse() {
        for tile in self.tiles {
            tile.reset()
        }
        self.stickerView?.reset()
        self.voiceView?.reset()
        for rowView in self.rowViews {
            rowView.reset()
        }
        self.locationView?.reset()
        self.highlightView?.run(from: nil)
        self.hiddenMediaIds = []
        self.message = nil
        self.layout = nil
    }

    /// Tints the bubble (a sticker's frame) for a moment from `start` (a `CACurrentMediaTime()`; the list's highlight of
    /// the message the dialog went to), going on mid-way when that was a while ago; nil takes the tint away. Call it after
    /// `update`.
    func setHighlight(start: Double?) {
        guard let layout = self.layout else {
            self.highlightView?.run(from: nil)
            return
        }
        if start == nil && self.highlightView == nil {
            return
        }
        let highlightView: Dialog2k17HighlightView
        if let current = self.highlightView {
            highlightView = current
        } else {
            highlightView = Dialog2k17HighlightView()
            // Over the bubble and everything in it (photos too).
            self.addSubview(highlightView)
            self.highlightView = highlightView
        }
        if start != nil {
            self.updateHighlightShape(layout: layout)
        }
        highlightView.run(from: start)
    }

    /// The tint's frame and shape: the bubble's (its part of a shared bubble, with the tail), or a sticker's rounded frame.
    private func updateHighlightShape(layout: Dialog2k17MessageLayout) {
        guard let highlightView = self.highlightView else {
            return
        }
        let frame = layout.bubbleFrame
        highlightView.frame = frame
        let path: CGPath
        if layout.hasBubble {
            path = dialog2k17BubblePaths(size: frame.size, isOutgoing: layout.isOutgoing, part: layout.bubblePart).fill
        } else {
            path = UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: frame.size), cornerRadius: Tokens2k17.Dialog.Highlight.stickerCornerRadius).cgPath
        }
        highlightView.update(path: path, color: self.highlightColor)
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

    func update(message: Dialog2k17Message, layout: Dialog2k17MessageLayout, presentationData: PresentationData, strings: DialogBubbles2k17Strings) {
        self.message = message
        self.layout = layout
        let colors = dialog2k17Colors(theme: presentationData.theme)
        let content = layout.content
        let dialog = Tokens2k17.Dialog.self
        let size = self.bounds.size
        let bubbleFrame = layout.bubbleFrame

        // The unread band behind the whole row (an outgoing message's: a channel's posts are all drawn incoming).
        self.bandView.isHidden = !(message.isUnreadByPeer && layout.isOutgoing)
        self.bandView.backgroundColor = colors.unreadBand
        self.bandView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: layout.height)

        // The bubble.
        self.bubbleView.frame = bubbleFrame
        self.bubbleView.update(isOutgoing: layout.isOutgoing, hasShape: layout.hasBubble, part: layout.bubblePart, fill: layout.isOutgoing ? colors.outgoingFill : colors.incomingFill, stroke: layout.isOutgoing ? colors.outgoingStroke : colors.incomingStroke)
        // A tint over it follows its new frame (setHighlight runs it).
        self.highlightColor = colors.highlight
        if self.highlightView != nil {
            self.updateHighlightShape(layout: layout)
        }

        // The time, or the clock, or the failed mark.
        let time = dialog.Time.self
        let markCenterY = layout.timeBaseline - time.markAboveBaseline
        if message.isFailed {
            self.timeLabel.isHidden = true
            self.clockView.isHidden = true
            self.failedButton.isHidden = false
            self.failedIconView.image = PostCommentsIcon2k17.failed.image(color: colors.failed)
            let centerX = layout.isOutgoing ? layout.timeAnchorX - time.failedSize / 2.0 : layout.timeAnchorX + time.failedSize / 2.0
            self.failedButton.frame = CGRect(x: centerX - time.failedTapSize / 2.0, y: markCenterY - time.failedTapSize / 2.0, width: time.failedTapSize, height: time.failedTapSize)
            self.failedIconView.frame = CGRect(x: (time.failedTapSize - time.failedSize) / 2.0, y: (time.failedTapSize - time.failedSize) / 2.0, width: time.failedSize, height: time.failedSize)
            self.failedButton.accessibilityLabel = strings.resend
            self.failedButton.accessibilityValue = strings.notSent
        } else if !layout.showsTime {
            // A shared bubble's row above its last: the time is the last row's.
            self.timeLabel.isHidden = true
            self.clockView.isHidden = true
            self.failedButton.isHidden = true
        } else if message.isSending {
            self.timeLabel.isHidden = true
            self.failedButton.isHidden = true
            self.clockView.isHidden = false
            self.clockView.image = Dialog2k17Icon.clock.image(color: colors.clock)
            let side = time.clockSize
            let x = layout.isOutgoing ? layout.timeAnchorX - side : layout.timeAnchorX
            self.clockView.frame = CGRect(x: x, y: moreScreen2k17Round(markCenterY - side / 2.0), width: side, height: side)
            self.clockView.accessibilityLabel = strings.sending
        } else {
            self.clockView.isHidden = true
            self.failedButton.isHidden = true
            self.timeLabel.isHidden = false
            let text = strings.time(message.timestamp, timeFormat: presentationData.dateTimeFormat.timeFormat)
            self.timeLabel.text = text
            self.timeLabel.textColor = colors.time
            let width = dialog2k17TextWidth(text, font: time.font)
            let x = layout.isOutgoing ? layout.timeAnchorX - width : layout.timeAnchorX
            self.timeLabel.frame = moreScreen2k17TextFrame(font: time.font, x: x, baseline: layout.timeBaseline, maxX: x + width)
            self.timeLabel.accessibilityLabel = message.isUnreadByPeer && layout.isOutgoing ? "\(text), \(strings.unread)" : text
        }

        // A channel post's views, right over its time.
        let post: Dialog2k17PostInfo? = layout.isChannel ? Dialog2k17PostInfo(message: message) : nil
        if let views = post?.views, layout.showsTime, !message.isFailed, !message.isSending {
            let channel = dialog.Channel.self
            let iconView: UIImageView
            let label: UILabel
            if let currentIcon = self.viewsIconView, let currentLabel = self.viewsLabel {
                iconView = currentIcon
                label = currentLabel
            } else {
                iconView = UIImageView()
                iconView.isUserInteractionEnabled = false
                label = UILabel()
                label.font = time.font
                label.numberOfLines = 1
                label.isUserInteractionEnabled = false
                label.isAccessibilityElement = true
                self.addSubview(iconView)
                self.addSubview(label)
                self.viewsIconView = iconView
                self.viewsLabel = label
            }
            iconView.isHidden = false
            label.isHidden = false
            let baseline = layout.timeBaseline - channel.viewsAboveTime
            let glyphSize = channel.viewsGlyphSize
            let text = strings.counter(views)
            let textWidth = dialog2k17TextWidth(text, font: time.font)
            let totalWidth = glyphSize.width + channel.viewsGlyphGap + textWidth
            let x = layout.isOutgoing ? layout.timeAnchorX - totalWidth : layout.timeAnchorX
            iconView.image = Dialog2k17Icon.views.image(color: colors.time)
            iconView.frame = CGRect(x: x, y: moreScreen2k17Round(baseline - channel.viewsGlyphAboveBaseline - glyphSize.height / 2.0), width: glyphSize.width, height: glyphSize.height)
            let labelX = x + glyphSize.width + channel.viewsGlyphGap
            label.text = text
            label.textColor = colors.time
            label.frame = moreScreen2k17TextFrame(font: time.font, x: labelX, baseline: baseline, maxX: labelX + textWidth)
            label.accessibilityLabel = strings.views
            label.accessibilityValue = "\(views)"
        } else {
            self.viewsIconView?.isHidden = true
            self.viewsLabel?.isHidden = true
        }

        // A group's incoming message: its author's avatar; a tap opens them.
        if let avatarFrame = layout.authorAvatarFrame, let author = message.message.author {
            let avatarView: Dialog2k17AuthorAvatarView
            if let current = self.authorAvatarView {
                avatarView = current
            } else {
                avatarView = Dialog2k17AuthorAvatarView()
                avatarView.pressed = { [weak self] in
                    guard let self, let author = self.message?.message.author else {
                        return
                    }
                    self.action?(.openPeer(author.id))
                }
                self.addSubview(avatarView)
                self.authorAvatarView = avatarView
            }
            avatarView.isHidden = false
            avatarView.frame = avatarFrame
            avatarView.update(context: self.context, message: message.message, author: author, presentationData: presentationData)
        } else {
            self.authorAvatarView?.isHidden = true
        }

        self.updateContent(message: message, layout: layout, content: content, colors: colors, presentationData: presentationData, strings: strings)
        self.updatePost(message: message, layout: layout, post: post, colors: colors, strings: strings)
        self.updateInlineKeyboard(message: message, layout: layout, presentationData: presentationData)
    }

    /// A bot's inline keyboard under the bubble; a tap on a button goes to the screen with the message carrying it. The
    /// buttons are read from the message itself (a cached layout keeps only their titles' frames: a bot may change what
    /// a button does and keep its title).
    private func updateInlineKeyboard(message: Dialog2k17Message, layout: Dialog2k17MessageLayout, presentationData: PresentationData) {
        guard let keyboardLayout = layout.inlineKeyboard, let keyboard = Dialog2k17InlineKeyboard(message: message) else {
            self.inlineKeyboard = nil
            self.inlineKeyboardView?.isHidden = true
            return
        }
        self.inlineKeyboard = keyboard
        let keyboardView: Dialog2k17InlineKeyboardView
        if let current = self.inlineKeyboardView {
            keyboardView = current
        } else {
            keyboardView = Dialog2k17InlineKeyboardView()
            keyboardView.buttonPressed = { [weak self] button in
                guard let self, let message = self.message, let keyboard = self.inlineKeyboard else {
                    return
                }
                self.action?(.inlineButton(message, message: keyboard.message, button: button))
            }
            self.addSubview(keyboardView)
            self.inlineKeyboardView = keyboardView
        }
        keyboardView.isHidden = false
        keyboardView.frame = keyboardLayout.frame
        keyboardView.update(keyboard: keyboard, layout: keyboardLayout, colors: dialogBots2k17Colors(theme: presentationData.theme))
    }

    /// A channel post's signature and comments row.
    private func updatePost(message: Dialog2k17Message, layout: Dialog2k17MessageLayout, post: Dialog2k17PostInfo?, colors: Tokens2k17.Dialog.Colors, strings: DialogBubbles2k17Strings) {
        if let signature = layout.content.signature, let signatureFrame = layout.signatureFrame {
            let label: UILabel
            if let current = self.signatureLabel {
                label = current
            } else {
                label = UILabel()
                label.font = Tokens2k17.Dialog.Channel.signatureFont
                label.numberOfLines = 1
                label.lineBreakMode = .byTruncatingTail
                label.isUserInteractionEnabled = false
                self.bubbleView.addSubview(label)
                self.signatureLabel = label
            }
            label.isHidden = false
            label.text = signature
            label.textColor = colors.secondaryText
            label.frame = moreScreen2k17TextFrame(font: Tokens2k17.Dialog.Channel.signatureFont, x: signatureFrame.minX, baseline: signatureFrame.minY + Tokens2k17.Dialog.Text.baselineInLine, maxX: signatureFrame.maxX)
            label.accessibilityLabel = "\(strings.signature): \(signature)"
        } else {
            self.signatureLabel?.isHidden = true
        }

        if layout.content.hasComments, let commentsFrame = layout.commentsFrame {
            let commentsView: Dialog2k17CommentsRowView
            if let current = self.commentsView {
                commentsView = current
            } else {
                commentsView = Dialog2k17CommentsRowView()
                commentsView.pressed = { [weak self] in
                    guard let self, let message = self.message else {
                        return
                    }
                    self.action?(.openComments(message))
                }
                self.bubbleView.addSubview(commentsView)
                self.commentsView = commentsView
            }
            commentsView.isHidden = false
            commentsView.frame = commentsFrame
            commentsView.update(title: strings.comments(post?.comments?.count ?? 0), colors: colors)
        } else {
            self.commentsView?.isHidden = true
        }
    }

    private func updateContent(message: Dialog2k17Message, layout: Dialog2k17MessageLayout, content: Dialog2k17Content, colors: Tokens2k17.Dialog.Colors, presentationData: PresentationData, strings: DialogBubbles2k17Strings) {
        let bubbleView = self.bubbleView

        // The text.
        if let text = layout.text {
            if self.textView.superview == nil {
                bubbleView.addSubview(self.textView)
            }
            self.textView.isHidden = false
            self.textView.frame = layout.textFrame
            self.textView.update(layout: text, firstBaseline: layout.textFirstBaselineInView, spoilerColor: colors.spoiler)
        } else {
            self.textView.isHidden = true
        }

        // A reply's quote.
        if let quote = content.quote, let barFrame = layout.quoteBarFrame, let headerFrame = layout.quoteHeaderFrame {
            let barView: UIView
            if let current = self.quoteBarView {
                barView = current
            } else {
                barView = UIView()
                barView.isUserInteractionEnabled = false
                bubbleView.addSubview(barView)
                self.quoteBarView = barView
            }
            barView.isHidden = false
            barView.frame = barFrame
            barView.backgroundColor = colors.forwardBar
            let headerView: Dialog2k17PeerHeaderView
            if let current = self.quoteHeaderView {
                headerView = current
            } else {
                headerView = Dialog2k17PeerHeaderView()
                headerView.pressed = { [weak self] in
                    guard let self, let peer = self.layout?.content.quote?.peer else {
                        return
                    }
                    self.action?(.openPeer(peer.id))
                }
                bubbleView.addSubview(headerView)
                self.quoteHeaderView = headerView
            }
            headerView.isHidden = false
            headerView.frame = headerFrame
            headerView.update(context: self.context, peer: quote.peer, name: quote.name, subtitle: quote.text, colors: colors, theme: presentationData.theme)
            headerView.isEnabled = quote.peer != nil
            headerView.accessibilityLabel = "\(strings.replyTo): \(quote.name)"
            headerView.accessibilityValue = quote.text
        } else {
            self.quoteBarView?.isHidden = true
            self.quoteHeaderView?.isHidden = true
        }

        // A forward's bar and header.
        if let forward = content.forward, let barFrame = layout.forwardBarFrame {
            let barView: UIView
            if let current = self.forwardBarView {
                barView = current
            } else {
                barView = UIView()
                barView.isUserInteractionEnabled = false
                bubbleView.addSubview(barView)
                self.forwardBarView = barView
            }
            barView.isHidden = false
            barView.frame = barFrame
            barView.backgroundColor = colors.forwardBar
            let headerView: Dialog2k17PeerHeaderView
            if let current = self.forwardHeaderView {
                headerView = current
            } else {
                headerView = Dialog2k17PeerHeaderView()
                headerView.pressed = { [weak self] in
                    guard let self, let peer = self.layout?.content.forward?.peer else {
                        return
                    }
                    self.action?(.openPeer(peer.id))
                }
                bubbleView.addSubview(headerView)
                self.forwardHeaderView = headerView
            }
            if let headerFrame = layout.forwardHeaderFrame {
                headerView.isHidden = false
                headerView.frame = headerFrame
                let date = strings.forwardDate(forward.date, presentationData: presentationData)
                headerView.update(context: self.context, peer: forward.peer, name: forward.name, subtitle: date, colors: colors, theme: presentationData.theme)
                headerView.isEnabled = forward.peer != nil
                headerView.accessibilityLabel = "\(strings.forwarded): \(forward.name)"
                headerView.accessibilityValue = date
            } else {
                // The same author's message going on under the header above.
                headerView.isHidden = true
            }
        } else {
            self.forwardBarView?.isHidden = true
            self.forwardHeaderView?.isHidden = true
        }

        // Photos and videos, a tile each, made as needed.
        if let mediaFrame = layout.mediaFrame {
            let mediaView: UIView
            if let current = self.mediaView {
                mediaView = current
            } else {
                mediaView = UIView()
                mediaView.clipsToBounds = true
                bubbleView.addSubview(mediaView)
                self.mediaView = mediaView
            }
            mediaView.isHidden = false
            mediaView.frame = mediaFrame
            mediaView.layer.cornerRadius = layout.mediaCornerRadius
            while self.tiles.count < content.visuals.count {
                let tile = Dialog2k17MediaTileView()
                tile.pressed = { [weak self] media in
                    guard let self, let message = self.message else {
                        return
                    }
                    self.action?(.openMedia(message, media: media))
                }
                mediaView.addSubview(tile)
                self.tiles.append(tile)
            }
            for (index, tile) in self.tiles.enumerated() {
                if index < content.visuals.count && index < layout.tileFrames.count {
                    let visual = content.visuals[index]
                    tile.isHidden = false
                    tile.frame = layout.tileFrames[index]
                    tile.update(context: self.context, visual: visual, colors: colors, strings: strings, size: layout.tileFrames[index].size)
                    tile.isMediaHidden = self.hiddenMediaIds.contains(visual.message.id)
                } else {
                    tile.isHidden = true
                    tile.reset()
                }
            }
        } else {
            self.mediaView?.isHidden = true
            for tile in self.tiles {
                tile.reset()
            }
        }

        // A sticker.
        if let sticker = content.sticker, let stickerFrame = layout.stickerFrame {
            let stickerView: Dialog2k17StickerView
            if let current = self.stickerView {
                stickerView = current
            } else {
                stickerView = Dialog2k17StickerView()
                stickerView.pressed = { [weak self] in
                    guard let self, let message = self.message, let sticker = self.layout?.content.sticker else {
                        return
                    }
                    self.action?(.openMedia(message, media: sticker.message))
                }
                bubbleView.addSubview(stickerView)
                self.stickerView = stickerView
            }
            stickerView.isHidden = false
            stickerView.frame = stickerFrame
            stickerView.update(context: self.context, message: sticker.message, file: sticker.file, size: stickerFrame.size)
            stickerView.accessibilityLabel = strings.sticker
        } else if let stickerView = self.stickerView {
            stickerView.isHidden = true
            stickerView.reset()
        }

        // A location.
        if let location = content.location, let locationFrame = layout.locationFrame {
            let locationView: Dialog2k17LocationView
            if let current = self.locationView {
                locationView = current
            } else {
                locationView = Dialog2k17LocationView()
                locationView.pressed = { [weak self] in
                    guard let self, let message = self.message, let location = self.layout?.content.location else {
                        return
                    }
                    self.action?(.openMedia(message, media: location.message))
                }
                bubbleView.addSubview(locationView)
                self.locationView = locationView
            }
            locationView.isHidden = false
            locationView.frame = locationFrame
            locationView.update(context: self.context, map: location.map, size: locationFrame.size, colors: colors)
            locationView.accessibilityLabel = location.map.liveBroadcastingTimeout != nil ? strings.liveLocation : strings.location
        } else if let locationView = self.locationView {
            locationView.isHidden = true
            locationView.reset()
        }

        // A voice message.
        if let voice = content.voice, let voiceFrame = layout.voiceFrame {
            let voiceView: Dialog2k17VoiceView
            if let current = self.voiceView {
                voiceView = current
            } else {
                voiceView = Dialog2k17VoiceView()
                voiceView.pressed = { [weak self] in
                    guard let self, let message = self.message, let voice = self.layout?.content.voice else {
                        return
                    }
                    self.action?(.openMedia(message, media: voice.message))
                }
                bubbleView.addSubview(voiceView)
                self.voiceView = voiceView
            }
            voiceView.isHidden = false
            voiceView.frame = voiceFrame
            voiceView.update(context: self.context, message: voice.message, file: voice.file, colors: colors, strings: strings)
        } else if let voiceView = self.voiceView {
            voiceView.isHidden = true
            voiceView.reset()
        }

        // Rows: documents, music, a link.
        while self.rowViews.count < content.rows.count {
            let rowView = Dialog2k17FileRowView()
            bubbleView.addSubview(rowView)
            self.rowViews.append(rowView)
        }
        for (index, rowView) in self.rowViews.enumerated() {
            if index < content.rows.count && index < layout.rowFrames.count {
                let item = content.rows[index]
                rowView.isHidden = false
                rowView.frame = layout.rowFrames[index]
                rowView.update(context: self.context, item: item, colors: colors, strings: strings)
                rowView.pressed = { [weak self, weak rowView] in
                    guard let self, let message = self.message else {
                        return
                    }
                    // A music file the player has: play or pause it there.
                    if let rowView, rowView.togglePlaybackIfCurrent() {
                        return
                    }
                    self.action?(.openMedia(message, media: item.message))
                }
            } else {
                rowView.isHidden = true
                rowView.reset()
            }
        }

        // The grey line of what the dialog does not draw: Telegram's chat at the message.
        if let infoFrame = layout.infoFrame {
            let button: Dialog2k17DimmingControl
            let label: UILabel
            if let currentButton = self.infoButton, let currentLabel = self.infoLabel {
                button = currentButton
                label = currentLabel
            } else {
                button = Dialog2k17DimmingControl()
                label = UILabel()
                label.font = Tokens2k17.Dialog.Text.infoFont
                label.numberOfLines = 1
                label.lineBreakMode = .byTruncatingTail
                label.isUserInteractionEnabled = false
                button.addSubview(label)
                button.pressed = { [weak self] in
                    guard let self, let message = self.message else {
                        return
                    }
                    self.action?(.openInTelegram(message))
                }
                bubbleView.addSubview(button)
                self.infoButton = button
                self.infoLabel = label
            }
            button.isHidden = false
            button.frame = infoFrame
            label.text = content.infoText
            label.textColor = colors.secondaryText
            label.frame = moreScreen2k17TextFrame(font: Tokens2k17.Dialog.Text.infoFont, x: 0.0, baseline: Tokens2k17.Dialog.Text.baselineInLine, maxX: infoFrame.width)
            button.accessibilityLabel = content.infoText
        } else {
            self.infoButton?.isHidden = true
        }
    }
}

// MARK: - Parts

/// A control that dims while pressed, as the bar buttons of the time did; transparent contents, so that all of it gets
/// touches.
class Dialog2k17DimmingControl: UIControl {
    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.layer.contents = dialog2k17TransparentContents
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

/// The bubble: its outline (a shape layer, the tail outside its bounds) under its content; a long press on it asks for
/// the message's sheet.
final class Dialog2k17BubbleView: UIView {
    private let shapeLayer: CAShapeLayer
    /// The outline, apart from the fill: a shared bubble's part has no outline where it meets the next part.
    private let strokeLayer: CAShapeLayer
    private var shapeSize: CGSize?
    private var shapeIsOutgoing: Bool?
    private var shapePart: Dialog2k17BubblePart?

    var longPressed: (() -> Void)?

    override init(frame: CGRect) {
        self.shapeLayer = CAShapeLayer()
        self.shapeLayer.contentsScale = UIScreenScale
        self.strokeLayer = CAShapeLayer()
        self.strokeLayer.lineWidth = Tokens2k17.Dialog.Bubble.strokeWidth
        self.strokeLayer.fillColor = nil
        self.strokeLayer.contentsScale = UIScreenScale

        super.init(frame: frame)

        self.layer.addSublayer(self.shapeLayer)
        self.layer.addSublayer(self.strokeLayer)
        // A sticker's frame shows nothing where its picture is transparent: the contents still take touches there.
        self.layer.contents = dialog2k17TransparentContents

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(self.longPressed(_:)))
        self.addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began {
            self.longPressed?()
        }
    }

    func update(isOutgoing: Bool, hasShape: Bool, part: Dialog2k17BubblePart = .whole, fill: UIColor, stroke: UIColor) {
        self.shapeLayer.isHidden = !hasShape
        self.strokeLayer.isHidden = !hasShape
        let size = self.bounds.size
        if hasShape && (self.shapeSize != size || self.shapeIsOutgoing != isOutgoing || self.shapePart != part) {
            self.shapeSize = size
            self.shapeIsOutgoing = isOutgoing
            self.shapePart = part
            let paths = dialog2k17BubblePaths(size: size, isOutgoing: isOutgoing, part: part)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.shapeLayer.frame = CGRect(origin: CGPoint(), size: size)
            self.shapeLayer.path = paths.fill
            self.strokeLayer.frame = CGRect(origin: CGPoint(), size: size)
            self.strokeLayer.path = paths.stroke
            CATransaction.commit()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.shapeLayer.fillColor = fill.cgColor
        self.strokeLayer.strokeColor = stroke.cgColor
        CATransaction.commit()
    }
}

/// The tint over the message the dialog goes to (Tokens2k17.Dialog.Highlight): a shape in the highlight colour that comes
/// in, stays and fades, timed from its start (a `CACurrentMediaTime()`), so that a row drawn again on the way (a reused
/// cell, a new layout) goes on where the tint is. Takes no touches.
final class Dialog2k17HighlightView: UIView {
    private static let animationKey = "highlight"

    private let shapeLayer: CAShapeLayer
    /// When the tint running now started; nil while none runs.
    private var start: Double?

    override init(frame: CGRect) {
        self.shapeLayer = CAShapeLayer()
        self.shapeLayer.contentsScale = UIScreenScale
        // Seen only while its animation runs.
        self.shapeLayer.opacity = 0.0

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.layer.addSublayer(self.shapeLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The tinted shape, in the view's bounds (it may reach outside them, as a bubble's tail does), and its colour.
    func update(path: CGPath, color: UIColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.shapeLayer.frame = CGRect(origin: CGPoint(), size: self.bounds.size)
        self.shapeLayer.path = path
        self.shapeLayer.fillColor = color.cgColor
        CATransaction.commit()
    }

    /// Runs the tint from `start`, mid-way if that was a while ago, or takes it away (nil). The same start again changes
    /// nothing.
    func run(from start: Double?) {
        if self.start == start {
            return
        }
        self.start = start
        self.shapeLayer.removeAnimation(forKey: Dialog2k17HighlightView.animationKey)
        guard let start else {
            return
        }
        let highlight = Tokens2k17.Dialog.Highlight.self
        let duration = highlight.duration
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = [0.0, 1.0, 1.0, 0.0].map { NSNumber(value: $0) }
        animation.keyTimes = [0.0, highlight.fadeIn / duration, (highlight.fadeIn + highlight.hold) / duration, 1.0].map { NSNumber(value: $0) }
        animation.duration = duration
        animation.beginTime = self.shapeLayer.convertTime(start, from: nil)
        animation.isRemovedOnCompletion = true
        self.shapeLayer.add(animation, forKey: Dialog2k17HighlightView.animationKey)
    }
}

/// A forward's or a reply's header: the avatar (a stand-in with the initials for a name alone), the name, the grey
/// line under it (a date, a quote); a tap opens the peer when there is one.
final class Dialog2k17PeerHeaderView: Dialog2k17DimmingControl {
    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let subtitleLabel: UILabel

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.Dialog.Forward.avatarFontSize))
        self.avatarNode.isUserInteractionEnabled = false
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Dialog.Forward.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false
        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = Tokens2k17.Dialog.Forward.dateFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail
        self.subtitleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.nameLabel)
        self.addSubview(self.subtitleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(context: AccountContext, peer: EnginePeer?, name: String, subtitle: String, colors: Tokens2k17.Dialog.Colors, theme: PresentationTheme) {
        let side = Tokens2k17.Dialog.Forward.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer ?? dialog2k17NamedPeer(name: name), displayDimensions: CGSize(width: side, height: side))
        self.nameLabel.text = name
        self.nameLabel.textColor = colors.text
        self.subtitleLabel.text = subtitle
        self.subtitleLabel.textColor = colors.secondaryText
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let forward = Tokens2k17.Dialog.Forward.self
        let width = self.bounds.width
        self.avatarNode.frame = CGRect(x: 0.0, y: 0.0, width: forward.avatarSize, height: forward.avatarSize)
        let textX = forward.avatarSize + forward.nameLeft
        self.nameLabel.frame = moreScreen2k17TextFrame(font: forward.nameFont, x: textX, baseline: forward.nameBaseline, maxX: width)
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: forward.dateFont, x: textX, baseline: forward.dateBaseline, maxX: width)
    }
}

/// A group message's author: their round avatar (the photo, or the initials on Telegram's colour) beside the bubble's
/// bottom; a tap opens them.
final class Dialog2k17AuthorAvatarView: Dialog2k17DimmingControl {
    private let avatarNode: AvatarNode

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.Dialog.Group.avatarFontSize))
        self.avatarNode.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.accessibilityTraits = [.button, .image]
        self.addSubview(self.avatarNode.view)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(context: AccountContext, message: EngineMessage, author: EnginePeer, presentationData: PresentationData) {
        let side = Tokens2k17.Dialog.Group.avatarSize
        // The message as the photo's source, as Telegram's chat gives it for its authors' avatars.
        self.avatarNode.setPeer(context: context, theme: presentationData.theme, peer: author, authorOfMessage: MessageReference(message._asMessage()), displayDimensions: CGSize(width: side, height: side))
        self.accessibilityLabel = author.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.avatarNode.frame = self.bounds
    }
}

/// A stand-in user named `name`, for a forward whose author hides their account and is known only by name: the id
/// Telegram's chat gives one (ChatMessageBubbleItemNode), so that the avatar's colour and letters are the same as there.
private func dialog2k17NamedPeer(name: String) -> EnginePeer {
    let id = EnginePeer.Id(namespace: Namespaces.Peer.Empty, id: EnginePeer.Id.Id._internalFromInt64Value(Int64(name.persistentHashValue % 32)))
    return .user(TelegramUser(id: id, accessHash: nil, firstName: name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil))
}

/// A photo, a video, a GIF or a round video: Telegram's picture of it (a node, so that the gallery can fly out of it and
/// back), a video's play ring and duration badge, a GIF's badge.
final class Dialog2k17MediaTileView: UIView {
    let imageNode: TransformImageNode
    private let playView: UIImageView
    private let badgeView: UIView
    private let badgeLabel: UILabel

    private(set) var messageId: EngineMessage.Id?
    private var message: EngineMessage?
    private var mediaId: EngineMedia.Id?
    private var isBlurred = false
    private var layoutKey: (size: CGSize, imageSize: CGSize, placeholder: UInt32)?
    private var isGif = false

    var pressed: ((EngineMessage) -> Void)?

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
        self.badgeLabel = UILabel()
        self.badgeLabel.font = Tokens2k17.Dialog.Media.badgeFont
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
        if let message = self.message {
            self.pressed?(message)
        }
    }

    /// Drops the picture and cancels its load.
    func reset() {
        self.imageNode.reset()
        self.messageId = nil
        self.message = nil
        self.mediaId = nil
        self.layoutKey = nil
        self.isMediaHidden = false
    }

    func update(context: AccountContext, visual: Dialog2k17Visual, colors: Tokens2k17.Dialog.Colors, strings: DialogBubbles2k17Strings, size: CGSize) {
        self.messageId = visual.message.id
        self.message = visual.message
        let media = Tokens2k17.Dialog.Media.self

        // What it is: the placeholder under the picture, the ring, the badge.
        var placeholder = colors.placeholder
        var badgeText: String?
        var showsPlay = false
        var isFitted = false
        self.isGif = false
        switch visual.kind {
        case .photo:
            self.accessibilityLabel = strings.photo
            self.accessibilityValue = nil
        case let .video(duration):
            placeholder = colors.videoBackground
            showsPlay = true
            badgeText = duration.map { strings.duration($0) }
            // A portrait video is fitted in the reference's 16:9 box, on black.
            isFitted = visual.dimensions.width < visual.dimensions.height
            self.accessibilityLabel = strings.video
            self.accessibilityValue = badgeText
        case let .gif(fileSize):
            placeholder = colors.videoBackground
            badgeText = strings.gifBadge(size: fileSize)
            self.isGif = true
            self.accessibilityLabel = strings.gif
            self.accessibilityValue = nil
        case let .round(duration):
            placeholder = colors.videoBackground
            showsPlay = true
            badgeText = nil
            self.accessibilityLabel = strings.video
            self.accessibilityValue = duration.map { strings.duration($0) }
        }
        self.backgroundColor = placeholder
        self.playView.isHidden = !showsPlay
        if showsPlay {
            self.playView.image = Dialog2k17Icon.videoPlay.image(color: colors.playRing)
        }
        self.badgeView.isHidden = badgeText == nil
        self.badgeLabel.text = badgeText
        self.badgeLabel.textColor = colors.badgeForeground
        self.badgeView.backgroundColor = colors.badgeBackground

        let mediaId: EngineMedia.Id?
        switch visual.media {
        case let .image(image):
            mediaId = image.imageId
        case let .file(file):
            mediaId = file.fileId
        default:
            mediaId = nil
        }
        if self.mediaId != mediaId || self.isBlurred != visual.hasSpoiler || mediaId == nil {
            self.mediaId = mediaId
            self.isBlurred = visual.hasSpoiler
            self.layoutKey = nil
            let reference = MessageReference(visual.message._asMessage())
            switch visual.media {
            case let .image(image):
                if visual.hasSpoiler {
                    let side = media.representationSide
                    self.imageNode.setSignal(mediaGridMessagePhoto(account: context.account, userLocation: .peer(visual.message.id.peerId), photoReference: .message(message: reference, media: image), fullRepresentationSize: CGSize(width: side, height: side), blurred: true), attemptSynchronously: false)
                } else {
                    // Sharp at the tile's size, as the News cards' photos: Telegram's grid picture alone is decoded at
                    // 400 px at most, soft in a bubble 276 pt wide.
                    self.imageNode.setSignal(newsPostCard2k17Photo(context: context, userLocation: .peer(visual.message.id.peerId), photoReference: .message(message: reference, media: image), pixelSize: newsPostCard2k17PhotoPixelSize(dimensions: visual.dimensions, size: size)), attemptSynchronously: false)
                }
            case let .file(file):
                self.imageNode.setSignal(chatMessageVideoThumbnail(account: context.account, userLocation: .peer(visual.message.id.peerId), fileReference: .message(message: reference, media: file), blurred: visual.hasSpoiler), attemptSynchronously: false)
            default:
                self.imageNode.reset()
            }
        }

        // The picture centre-cropped to the tile (a portrait video fitted in it).
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.imageNode.frame = bounds
        let imageSize = isFitted ? visual.dimensions.aspectFitted(size) : visual.dimensions.aspectFilled(size)
        let placeholderKey = placeholder.argb
        if self.layoutKey?.size != size || self.layoutKey?.imageSize != imageSize || self.layoutKey?.placeholder != placeholderKey {
            self.layoutKey = (size, imageSize, placeholderKey)
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: imageSize, boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: placeholder))
            apply()
        }

        let playSize = media.playSize
        self.playView.frame = CGRect(x: floorToScreenPixels((size.width - playSize) / 2.0), y: floorToScreenPixels((size.height - playSize) / 2.0), width: playSize, height: playSize)

        if let badgeText {
            let font = media.badgeFont
            let textWidth = dialog2k17TextWidth(badgeText, font: font)
            if self.isGif {
                let badgeWidth = min(size.width - media.gifBadgeInset * 2.0, textWidth + media.gifBadgePadding * 2.0)
                self.badgeView.frame = CGRect(x: media.gifBadgeInset, y: size.height - media.gifBadgeInset - media.gifBadgeHeight, width: max(0.0, badgeWidth), height: media.gifBadgeHeight)
                self.badgeLabel.frame = moreScreen2k17TextFrame(font: font, x: media.gifBadgePadding, baseline: media.gifBadgeBaseline, maxX: max(media.gifBadgePadding, badgeWidth - media.gifBadgePadding))
            } else {
                let badgeWidth = min(size.width - media.badgeInset * 2.0, textWidth + media.badgePadding * 2.0)
                self.badgeView.frame = CGRect(x: size.width - media.badgeInset - badgeWidth, y: size.height - media.badgeInset - media.badgeHeight, width: max(0.0, badgeWidth), height: media.badgeHeight)
                self.badgeLabel.frame = moreScreen2k17TextFrame(font: font, x: media.badgePadding, baseline: media.badgeBaseline, maxX: max(media.badgePadding, badgeWidth - media.badgePadding))
            }
        }
    }
}

/// A sticker: a still one through Telegram's sticker picture, an animated or video one through its animation node; a
/// tap opens it (its pack).
final class Dialog2k17StickerView: UIView {
    private let imageNode: TransformImageNode
    private var animationNode: DefaultAnimatedStickerNodeImpl?
    private let fetchDisposable = MetaDisposable()
    private var fileId: EngineMedia.Id?
    private var layoutSize: CGSize?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]
        self.addSubview(self.imageNode.view)
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.fetchDisposable.dispose()
    }

    @objc private func tapped() {
        self.pressed?()
    }

    func reset() {
        self.imageNode.reset()
        self.imageNode.isHidden = false
        self.animationNode?.view.removeFromSuperview()
        self.animationNode = nil
        self.fetchDisposable.set(nil)
        self.fileId = nil
        self.layoutSize = nil
    }

    func update(context: AccountContext, message: EngineMessage, file: TelegramMediaFile, size: CGSize) {
        let bounds = CGRect(origin: CGPoint(), size: size)
        if self.fileId != file.fileId {
            self.reset()
            self.fileId = file.fileId
            let reference = MessageReference(message._asMessage())
            let isVideo = file.isVideoSticker
            if file.isAnimatedSticker || isVideo {
                let animationNode = DefaultAnimatedStickerNodeImpl()
                animationNode.isUserInteractionEnabled = false
                animationNode.automaticallyLoadFirstFrame = true
                // The still picture under it goes once it plays (it would show through the frames' transparent parts).
                animationNode.started = { [weak self] in
                    Queue.mainQueue().async {
                        self?.imageNode.isHidden = true
                    }
                }
                let pixelSide = Int(max(size.width, size.height) * UIScreenScale)
                animationNode.setup(source: AnimatedStickerResourceSource(account: context.account, resource: file.resource, isVideo: isVideo), width: pixelSide, height: pixelSide, playbackMode: .loop, mode: .direct(cachePathPrefix: nil))
                self.addSubview(animationNode.view)
                self.animationNode = animationNode
                animationNode.visibility = self.window != nil
                self.fetchDisposable.set(freeMediaFileResourceInteractiveFetched(account: context.account, userLocation: .peer(message.id.peerId), fileReference: .message(message: reference, media: file), resource: file.resource).start())
                // Its still picture until the animation plays.
                self.imageNode.setSignal(chatMessageSticker(account: context.account, userLocation: .peer(message.id.peerId), file: file, small: false, thumbnail: true), attemptSynchronously: false)
            } else {
                self.imageNode.setSignal(chatMessageSticker(account: context.account, userLocation: .peer(message.id.peerId), file: file, small: false, fetched: true), attemptSynchronously: false)
            }
        }
        self.imageNode.frame = bounds
        if self.layoutSize != size {
            self.layoutSize = size
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: size, boundingSize: size, intrinsicInsets: UIEdgeInsets()))
            apply()
        }
        if let animationNode = self.animationNode {
            animationNode.frame = bounds
            animationNode.updateLayout(size: size)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        self.animationNode?.visibility = self.window != nil
    }
}

/// Telegram's playback of a voice message or a music file, as its button shows it.
private struct Dialog2k17Playback: Equatable {
    /// The file is the player's current item.
    var isCurrent = false
    var isPlaying = false
    /// The position at `generationTimestamp` (CACurrentMediaTime), moving at `baseRate` while it plays.
    var timestamp: Double = 0.0
    var generationTimestamp: Double = 0.0
    var baseRate: Double = 1.0
    var duration: Double = 0.0

    init() {
    }

    init(status: MediaPlayerStatus) {
        self.isCurrent = status.generationTimestamp > 0.0
        switch status.status {
        case .playing:
            self.isPlaying = true
        case let .buffering(_, whilePlaying, _, _):
            self.isPlaying = whilePlaying
        case .paused:
            self.isPlaying = false
        }
        self.timestamp = status.timestamp
        self.generationTimestamp = status.generationTimestamp
        self.baseRate = status.baseRate
        self.duration = status.duration
    }

    /// The position now.
    func position(at now: Double) -> Double {
        if self.isPlaying && self.generationTimestamp > 0.0 {
            return max(0.0, self.timestamp + (now - self.generationTimestamp) * self.baseRate)
        }
        return self.timestamp
    }
}

/// A tap on the play button of `file`: the current item plays or pauses; another starts through Telegram (`start`).
private func dialog2k17TogglePlayback(context: AccountContext, playback: Dialog2k17Playback, type: MediaManagerPlayerType, start: () -> Void) {
    if playback.isCurrent {
        context.sharedContext.mediaManager.playlistControl(.playback(.togglePlayPause), type: type)
    } else {
        start()
    }
}

/// A voice message: the play button, the waveform, the duration (the time played while it plays).
final class Dialog2k17VoiceView: UIView {
    private let button: Dialog2k17DimmingControl
    private let buttonIconView: UIImageView
    private let waveformView: Dialog2k17WaveformView
    private let durationLabel: UILabel

    private var context: AccountContext?
    private var message: EngineMessage?
    private var file: TelegramMediaFile?
    private var colors: Tokens2k17.Dialog.Colors?
    private var strings: DialogBubbles2k17Strings?
    private var playback = Dialog2k17Playback()
    private let statusDisposable = MetaDisposable()
    /// Moves the time and the played bars on while it plays.
    private var progressTimer: SwiftSignalKit.Timer?

    /// The button of a voice message that is not playing: Telegram starts it (and the ones after it).
    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.button = Dialog2k17DimmingControl()
        self.buttonIconView = UIImageView()
        self.buttonIconView.isUserInteractionEnabled = false
        self.waveformView = Dialog2k17WaveformView()
        self.waveformView.isUserInteractionEnabled = false
        self.durationLabel = UILabel()
        self.durationLabel.font = Tokens2k17.Dialog.Voice.durationFont
        self.durationLabel.numberOfLines = 1
        self.durationLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.button.addSubview(self.buttonIconView)
        self.addSubview(self.button)
        self.addSubview(self.waveformView)
        self.addSubview(self.durationLabel)

        self.button.pressed = { [weak self] in
            guard let self, let context = self.context else {
                return
            }
            dialog2k17TogglePlayback(context: context, playback: self.playback, type: .voice, start: {
                self.pressed?()
            })
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.statusDisposable.dispose()
        self.progressTimer?.invalidate()
    }

    func reset() {
        self.statusDisposable.set(nil)
        self.message = nil
        self.file = nil
        self.playback = Dialog2k17Playback()
        self.progressTimer?.invalidate()
        self.progressTimer = nil
    }

    func update(context: AccountContext, message: EngineMessage, file: TelegramMediaFile, colors: Tokens2k17.Dialog.Colors, strings: DialogBubbles2k17Strings) {
        let isSame = self.message?.id == message.id && self.file?.fileId == file.fileId
        self.context = context
        self.message = message
        self.file = file
        self.colors = colors
        self.strings = strings

        var waveform: AudioWaveform?
        for attribute in file.attributes {
            if case let .Audio(_, _, _, _, data) = attribute, let data {
                waveform = AudioWaveform(bitstream: data, bitsPerSample: 5)
            }
        }
        self.waveformView.update(waveform: waveform, color: colors.audioAccent)
        self.durationLabel.textColor = colors.voiceDuration
        self.button.accessibilityLabel = strings.voiceMessage

        if !isSame {
            self.playback = Dialog2k17Playback()
            self.statusDisposable.set((messageFileMediaPlaybackStatus(context: context, file: file, message: message, isRecentActions: false, isGlobalSearch: false, isDownloadList: false, isSavedMusic: false)
            |> map { Dialog2k17Playback(status: $0) }
            |> distinctUntilChanged
            |> deliverOnMainQueue).start(next: { [weak self] playback in
                guard let self else {
                    return
                }
                self.playback = playback
                self.updatePlayback()
            }))
        }
        self.updatePlayback()
    }

    private func updatePlayback() {
        guard let colors = self.colors else {
            return
        }
        let playback = self.playback
        if playback.isPlaying {
            self.buttonIconView.image = Dialog2k17Icon.pause.image(color: colors.audioAccent)
            if self.progressTimer == nil {
                let timer = SwiftSignalKit.Timer(timeout: 0.2, repeat: true, completion: { [weak self] in
                    self?.updateProgress()
                }, queue: Queue.mainQueue())
                self.progressTimer = timer
                timer.start()
            }
        } else {
            self.buttonIconView.image = NewsFeedIcon2k17.audioPlay.image(color: colors.audioAccent)
            self.progressTimer?.invalidate()
            self.progressTimer = nil
        }
        self.updateProgress()
    }

    /// The time (played so far while it is the player's, else the whole) and the played bars.
    private func updateProgress() {
        guard let strings = self.strings, let file = self.file else {
            return
        }
        let playback = self.playback
        let duration = Int(file.duration ?? 0)
        let position = playback.position(at: CACurrentMediaTime())
        if playback.isCurrent && (playback.isPlaying || position > 0.0) {
            let total = playback.duration > 0.0 ? playback.duration : Double(duration)
            self.durationLabel.text = strings.duration(Int(min(position, total > 0.0 ? total : position)))
            self.waveformView.progress = total > 0.0 ? CGFloat(min(1.0, max(0.0, position / total))) : nil
        } else {
            self.durationLabel.text = strings.duration(duration)
            self.waveformView.progress = nil
        }
        self.button.accessibilityValue = self.durationLabel.text
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let voice = Tokens2k17.Dialog.Voice.self
        let width = self.bounds.width
        self.button.frame = CGRect(x: 0.0, y: 0.0, width: voice.buttonSize, height: voice.buttonSize)
        self.buttonIconView.frame = self.button.bounds
        let waveformLeft = voice.buttonSize + voice.waveformGap
        let waveformCenterY = voice.buttonSize / 2.0 - voice.waveformAboveCenter
        self.waveformView.frame = CGRect(x: waveformLeft, y: waveformCenterY - voice.barMaxHeight / 2.0, width: max(0.0, width - waveformLeft), height: voice.barMaxHeight)
        // The duration's baseline: Voice.durationAboveBottom above the bubble's bottom, which is Attachment.rowsBottomInset
        // under the button.
        let baseline = voice.buttonSize + Tokens2k17.Dialog.Attachment.rowsBottomInset - voice.durationAboveBottom
        self.durationLabel.frame = moreScreen2k17TextFrame(font: voice.durationFont, x: waveformLeft, baseline: baseline, maxX: width)
    }
}

/// A voice message's waveform: bars on the reference's pitch, the part not played yet fainter while it plays.
private final class Dialog2k17WaveformView: UIView {
    private var samples: [CGFloat] = []
    private var color: UIColor = .black
    private var samplesWidth: CGFloat = 0.0
    private var waveform: AudioWaveform?

    var progress: CGFloat? {
        didSet {
            if self.progress != oldValue {
                self.setNeedsDisplay()
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isOpaque = false
        self.backgroundColor = .clear
        self.contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(waveform: AudioWaveform?, color: UIColor) {
        if self.waveform != waveform || self.color != color {
            self.waveform = waveform
            self.color = color
            self.samplesWidth = 0.0
            self.setNeedsDisplay()
        }
    }

    /// The bars' heights (0 to 1) for the view's width: each bar the loudest sample of its share of the waveform.
    private func barValues(width: CGFloat) -> [CGFloat] {
        if self.samplesWidth == width {
            return self.samples
        }
        let voice = Tokens2k17.Dialog.Voice.self
        let count = max(0, Int(floor((width + voice.barPitch - voice.barWidth) / voice.barPitch)))
        var values = [CGFloat](repeating: 0.0, count: count)
        if let waveform = self.waveform, count > 0 {
            let sampleCount = waveform.samples.count / 2
            let peak = CGFloat(max(1, waveform.peak))
            if sampleCount > 0 {
                waveform.samples.withUnsafeBytes { bytes in
                    let samples = bytes.bindMemory(to: Int16.self)
                    for index in 0 ..< count {
                        let start = index * sampleCount / count
                        let end = max(start + 1, (index + 1) * sampleCount / count)
                        var maxValue: Int16 = 0
                        for sampleIndex in start ..< min(end, sampleCount) {
                            maxValue = max(maxValue, samples[sampleIndex])
                        }
                        values[index] = min(1.0, max(0.0, CGFloat(maxValue) / peak))
                    }
                }
            }
        }
        self.samples = values
        self.samplesWidth = width
        return values
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        let voice = Tokens2k17.Dialog.Voice.self
        let size = self.bounds.size
        let values = self.barValues(width: size.width)
        let playedX = self.progress.map { $0 * size.width }
        for (index, value) in values.enumerated() {
            let x = CGFloat(index) * voice.barPitch
            let height = voice.barMinHeight + (voice.barMaxHeight - voice.barMinHeight) * value
            let barRect = CGRect(x: x, y: (size.height - height) / 2.0, width: voice.barWidth, height: height)
            let color: UIColor
            if let playedX, x >= playedX {
                color = self.color.withAlphaComponent(voice.unplayedAlpha)
            } else {
                color = self.color
            }
            context.setFillColor(color.cgColor)
            context.addPath(CGPath(roundedRect: barRect, cornerWidth: voice.barWidth / 2.0, cornerHeight: min(voice.barWidth / 2.0, height / 2.0), transform: nil))
            context.fillPath()
        }
    }
}

/// A row of the reference's template: a document (the page on a disc, its name, «PDF · 1,8 МБ»), a music file (the play
/// button, the performer, the title), a link (an arrow or a lightning on a disc or the page's picture, its title, its
/// domain). A tap opens it; a music file's button plays and pauses it.
final class Dialog2k17FileRowView: Dialog2k17DimmingControl {
    private let iconView: UIImageView
    private let thumbnailNode: TransformImageNode
    private let titleLabel: UILabel
    private let subtitleLabel: UILabel

    private var context: AccountContext?
    private var itemMessageId: EngineMessage.Id?
    private var thumbnailId: EngineMedia.Id?
    private var thumbnailDimensions = CGSize()
    private var isAudio = false
    private var colors: Tokens2k17.Dialog.Colors?
    private var playback = Dialog2k17Playback()
    private let statusDisposable = MetaDisposable()

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false
        self.thumbnailNode = TransformImageNode()
        self.thumbnailNode.isUserInteractionEnabled = false
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Dialog.Row.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false
        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = Tokens2k17.Dialog.Row.subtitleFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail
        self.subtitleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.iconView)
        self.addSubview(self.thumbnailNode.view)
        self.addSubview(self.titleLabel)
        self.addSubview(self.subtitleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.statusDisposable.dispose()
    }

    func reset() {
        self.thumbnailNode.reset()
        self.thumbnailId = nil
        self.itemMessageId = nil
        self.statusDisposable.set(nil)
        self.playback = Dialog2k17Playback()
    }

    func update(context: AccountContext, item: Dialog2k17RowItem, colors: Tokens2k17.Dialog.Colors, strings: DialogBubbles2k17Strings) {
        self.context = context
        self.colors = colors
        self.titleLabel.textColor = colors.text
        self.subtitleLabel.textColor = colors.secondaryText
        let row = Tokens2k17.Dialog.Row.self
        var thumbnail: (message: EngineMessage, image: TelegramMediaImage)?
        let wasAudio = self.isAudio
        self.isAudio = false

        switch item {
        case let .document(_, file):
            self.iconView.image = NewsFeedIcon2k17.document.image(color: colors.iconGlyph, backgroundColor: colors.iconBackground)
            self.titleLabel.text = file.fileName ?? strings.document
            self.subtitleLabel.text = strings.documentSubtitle(fileName: file.fileName, size: file.size)
        case let .audio(message, file):
            self.isAudio = true
            var title: String?
            var performer: String?
            for attribute in file.attributes {
                if case let .Audio(_, _, audioTitle, audioPerformer, _) = attribute {
                    title = audioTitle
                    performer = audioPerformer
                }
            }
            // The reference: the artist over the song.
            self.titleLabel.text = (performer?.isEmpty == false ? performer : nil) ?? strings.unknownArtist
            self.subtitleLabel.text = (title?.isEmpty == false ? title : nil) ?? file.fileName ?? strings.audio
            if self.itemMessageId != message.id || !wasAudio {
                self.playback = Dialog2k17Playback()
                self.statusDisposable.set((messageFileMediaPlaybackStatus(context: context, file: file, message: message, isRecentActions: false, isGlobalSearch: false, isDownloadList: false, isSavedMusic: false)
                |> map { Dialog2k17Playback(status: $0) }
                |> distinctUntilChanged
                |> deliverOnMainQueue).start(next: { [weak self] playback in
                    guard let self else {
                        return
                    }
                    self.playback = playback
                    self.updateAudioIcon()
                }))
            }
        case let .link(message, content):
            let title = dialog2k17LinkTitle(content)
            self.titleLabel.text = title.isEmpty ? strings.link : title
            if content.instantPage != nil {
                self.iconView.image = Dialog2k17Icon.article.image(color: colors.iconGlyph, backgroundColor: colors.iconBackground)
                let site = content.websiteName ?? ""
                self.subtitleLabel.text = site.isEmpty ? strings.article : site
            } else {
                self.iconView.image = NewsFeedIcon2k17.link.image(color: colors.iconGlyph, backgroundColor: colors.iconBackground)
                self.subtitleLabel.text = strings.domain(url: content.url, displayUrl: content.displayUrl)
            }
            if let image = content.image, largestImageRepresentation(image.representations) != nil {
                thumbnail = (message, image)
            }
        }
        if !self.isAudio {
            self.statusDisposable.set(nil)
            self.playback = Dialog2k17Playback()
        }
        self.itemMessageId = item.message.id
        self.updateAudioIcon()

        if let thumbnail {
            self.thumbnailNode.isHidden = false
            self.iconView.isHidden = true
            if self.thumbnailId != thumbnail.image.imageId {
                self.thumbnailId = thumbnail.image.imageId
                self.thumbnailDimensions = largestImageRepresentation(thumbnail.image.representations)?.dimensions.cgSize ?? CGSize(width: 1.0, height: 1.0)
                self.thumbnailNode.setSignal(chatWebpageSnippetPhoto(account: context.account, userLocation: .peer(thumbnail.message.id.peerId), photoReference: .message(message: MessageReference(thumbnail.message._asMessage()), media: thumbnail.image), placeholderColor: colors.placeholder), attemptSynchronously: false)
            }
            let side = row.iconSize
            let size = CGSize(width: side, height: side)
            let apply = self.thumbnailNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(radius: row.thumbnailCornerRadius), imageSize: self.thumbnailDimensions.aspectFilled(size), boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: colors.placeholder))
            apply()
        } else {
            self.thumbnailNode.isHidden = true
            self.thumbnailNode.reset()
            self.thumbnailId = nil
            self.iconView.isHidden = false
        }

        self.accessibilityLabel = self.titleLabel.text
        self.accessibilityValue = self.subtitleLabel.text
        self.setNeedsLayout()
    }

    private func updateAudioIcon() {
        guard self.isAudio, let colors = self.colors else {
            return
        }
        if self.playback.isPlaying {
            self.iconView.image = Dialog2k17Icon.pause.image(color: colors.audioAccent)
        } else {
            self.iconView.image = NewsFeedIcon2k17.audioPlay.image(color: colors.audioAccent)
        }
    }

    /// A music file's tap while it is the player's: play or pause it there. True if it did.
    func togglePlaybackIfCurrent() -> Bool {
        guard self.isAudio, self.playback.isCurrent, let context = self.context else {
            return false
        }
        dialog2k17TogglePlayback(context: context, playback: self.playback, type: .music, start: {})
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let row = Tokens2k17.Dialog.Row.self
        let width = self.bounds.width
        let iconFrame = CGRect(x: 0.0, y: 0.0, width: row.iconSize, height: row.iconSize)
        self.iconView.frame = iconFrame
        self.thumbnailNode.frame = iconFrame
        let textX = row.iconSize + row.textLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: row.titleFont, x: textX, baseline: row.titleBaseline, maxX: width)
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: row.subtitleFont, x: textX, baseline: row.subtitleBaseline, maxX: width)
    }
}

/// A channel post's comments row, the reference's row template: the comment bubble on the rows' disc and «12
/// комментариев» beside it, both in the accent; a tap opens the comments.
final class Dialog2k17CommentsRowView: Dialog2k17DimmingControl {
    private let discView: UIView
    private let glyphView: UIImageView
    private let titleLabel: UILabel

    override init(frame: CGRect) {
        self.discView = UIView()
        self.discView.isUserInteractionEnabled = false
        self.discView.layer.cornerRadius = Tokens2k17.Dialog.Row.iconSize / 2.0
        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Dialog.Row.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.discView)
        self.addSubview(self.glyphView)
        self.addSubview(self.titleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(title: String, colors: Tokens2k17.Dialog.Colors) {
        self.discView.backgroundColor = colors.iconBackground
        self.glyphView.image = NewsFeedIcon2k17.comment.image(color: colors.commentsAccent)
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.commentsAccent
        self.accessibilityLabel = title
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let row = Tokens2k17.Dialog.Row.self
        let channel = Tokens2k17.Dialog.Channel.self
        let side = row.iconSize
        self.discView.frame = CGRect(x: 0.0, y: 0.0, width: side, height: side)
        let glyph = channel.commentsGlyphSize
        self.glyphView.frame = CGRect(x: floorToScreenPixels((side - glyph) / 2.0), y: floorToScreenPixels((side - glyph) / 2.0) - channel.commentsGlyphLift, width: glyph, height: glyph)
        let textX = side + row.textLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: row.titleFont, x: textX, baseline: channel.commentsTitleBaseline, maxX: self.bounds.width)
    }
}

/// A link's title: the page's title, else its site's name, else its address.
private func dialog2k17LinkTitle(_ content: TelegramMediaWebpageLoadedContent) -> String {
    if let title = content.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
        return foldLineBreaks(title)
    }
    if let site = content.websiteName?.trimmingCharacters(in: .whitespacesAndNewlines), !site.isEmpty {
        return foldLineBreaks(site)
    }
    return content.displayUrl
}

/// A location: Telegram's map picture of it, the pin on its centre; a tap opens it.
final class Dialog2k17LocationView: UIView {
    private let imageNode: TransformImageNode
    private let pinView: UIImageView
    private var resourceId: String?
    private var layoutSize: CGSize?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false
        self.pinView = UIImageView()
        self.pinView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.clipsToBounds = true
        self.layer.cornerRadius = Tokens2k17.Dialog.Media.cornerRadius
        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]
        self.addSubview(self.imageNode.view)
        self.addSubview(self.pinView)
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tapped() {
        self.pressed?()
    }

    func reset() {
        self.imageNode.reset()
        self.resourceId = nil
        self.layoutSize = nil
    }

    func update(context: AccountContext, map: TelegramMediaMap, size: CGSize, colors: Tokens2k17.Dialog.Colors) {
        self.backgroundColor = colors.placeholder
        let pixelWidth = Int32(max(1.0, size.width.rounded()))
        let pixelHeight = Int32(max(1.0, size.height.rounded()))
        let resource = MapSnapshotMediaResource(latitude: map.latitude, longitude: map.longitude, width: pixelWidth, height: pixelHeight)
        let resourceId = "\(map.latitude),\(map.longitude),\(pixelWidth)x\(pixelHeight)"
        if self.resourceId != resourceId {
            self.resourceId = resourceId
            self.layoutSize = nil
            self.imageNode.setSignal(chatMapSnapshotImage(engine: context.engine, resource: resource), attemptSynchronously: false)
        }
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.imageNode.frame = bounds
        if self.layoutSize != size {
            self.layoutSize = size
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: size, boundingSize: size, intrinsicInsets: UIEdgeInsets(), emptyColor: colors.placeholder))
            apply()
        }
        let pinSize = Tokens2k17.Dialog.Location.pinSize
        self.pinView.image = Dialog2k17Icon.pin.image(color: colors.pin)
        self.pinView.frame = CGRect(x: floorToScreenPixels((size.width - pinSize.width) / 2.0), y: floorToScreenPixels(size.height / 2.0 - pinSize.height), width: pinSize.width, height: pinSize.height)
    }
}
