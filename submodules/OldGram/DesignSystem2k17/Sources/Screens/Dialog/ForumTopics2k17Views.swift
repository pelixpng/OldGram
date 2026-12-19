import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode
import AnimatedStickerNode
import TelegramAnimatedStickerNode

// OldGram: the views of the 2к17 list of a forum's topics (ForumTopics2k17Screen): the list (ForumTopics2k17ListView) of
// topic rows in the Messages tab's look (ForumTopics2k17Cell: MessagesRow2k17Cell's layout and Tokens2k17.Messages, the
// topic's icon in the avatar's place, a closed topic's padlock before its title), the topic's icon
// (ForumTopics2k17IconView), the bar's title and avatar (as the dialog's bar, Tokens2k17.DialogBar) and the join bar at
// the bottom. The title's menu is the shared TitleMenu2k17View.

/// The list's colours for `theme`: night for a dark theme, day otherwise.
func forumTopics2k17Colors(theme: PresentationTheme) -> Tokens2k17.Forum.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Forum.night : Tokens2k17.Forum.day
}

// MARK: - The topic's icon

private var forumTopics2k17LetterIcons: [String: UIImage] = [:]
private var forumTopics2k17ChevronImages: [UInt32: UIImage] = [:]

/// Telegram's six topic colours (EmojiStatusComponent's topicIconColors): the bubble's gradient top to bottom and its
/// outline's, by the topic's colour; Telegram's blue for any other.
private func forumTopics2k17IconColors(_ color: Int32) -> (fill: [UInt32], stroke: [UInt32]) {
    switch color {
    case 0x6FB9F0:
        return ([0x6FB9F0, 0x0261E4], [0x026CB5, 0x064BB7])
    case 0xFFD67E:
        return ([0xFFD67E, 0xFC8601], [0xDA9400, 0xFA5F00])
    case 0xCB86DB:
        return ([0xCB86DB, 0x9338AF], [0x812E98, 0x6F2B87])
    case 0x8EEE98:
        return ([0x8EEE98, 0x02B504], [0x02A01B, 0x009716])
    case 0xFF93B2:
        return ([0xFF93B2, 0xE23264], [0xFC447A, 0xC80C46])
    case 0xFB6F5F:
        return ([0xFB6F5F, 0xD72615], [0xDC1908, 0xB61506])
    default:
        return ([0x6FB9F0, 0x0261E4], [0x026CB5, 0x064BB7])
    }
}

/// Telegram's topic icon (EmojiTextAttachmentView's generateTopicIcon): a speech bubble filled with the colour's gradient
/// and outlined with a darker one, the letter white in its middle, Tokens2k17.Forum.iconSize square. Cached per letter
/// and colour; main thread only.
private func forumTopics2k17LetterIcon(letter: String, color: Int32) -> UIImage? {
    let key = "\(color):\(letter)"
    if let image = forumTopics2k17LetterIcons[key] {
        return image
    }
    let realSize = CGSize(width: Tokens2k17.Forum.iconSize, height: Tokens2k17.Forum.iconSize)
    let colors = forumTopics2k17IconColors(color)
    let image = generateImage(realSize, rotatedContext: { realSize, context in
        context.clear(CGRect(origin: CGPoint(), size: realSize))
        context.saveGState()
        // The bubble is drawn on Telegram's 32 pt grid, scaled.
        let size = CGSize(width: 32.0, height: 32.0)
        let scale = realSize.width / size.width
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: size.width / 2.0, y: size.height / 2.0)
        context.translateBy(x: -14.0 - UIScreenPixel, y: -14.0 - UIScreenPixel)

        let _ = try? drawSvgPath(context, path: "M24.1835,4.71703 C21.7304,2.42169 18.2984,0.995605 14.5,0.995605 C7.04416,0.995605 1.0,6.49029 1.0,13.2683 C1.0,17.1341 2.80572,20.3028 5.87839,22.5523 C6.27132,22.84 6.63324,24.4385 5.75738,25.7811 C5.39922,26.3301 5.00492,26.7573 4.70138,27.0861 C4.26262,27.5614 4.01347,27.8313 4.33716,27.967 C4.67478,28.1086 6.66968,28.1787 8.10952,27.3712 C9.23649,26.7392 9.91903,26.1087 10.3787,25.6842 C10.7588,25.3331 10.9864,25.1228 11.187,25.1688 C11.9059,25.3337 12.6478,25.4461 13.4075,25.5015 C13.4178,25.5022 13.4282,25.503 13.4386,25.5037 C13.7888,25.5284 14.1428,25.5411 14.5,25.5411 C21.9558,25.5411 28.0,20.0464 28.0,13.2683 C28.0,9.94336 26.5455,6.92722 24.1835,4.71703 ")
        context.closePath()
        let bubblePath = context.path
        context.clip()
        var locations: [CGFloat] = [0.0, 1.0]
        let fillColors = colors.fill.map { UIColor(rgb: $0).cgColor } as NSArray
        if let gradient = CGGradient(colorsSpace: deviceColorSpace, colors: fillColors, locations: &locations) {
            context.drawLinearGradient(gradient, start: CGPoint(), end: CGPoint(x: 0.0, y: size.height), options: CGGradientDrawingOptions())
        }
        context.resetClip()

        if let bubblePath {
            let strokePath = bubblePath.copy(strokingWithWidth: 1.0 + UIScreenPixel, lineCap: .round, lineJoin: .round, miterLimit: 0.0)
            context.beginPath()
            context.addPath(strokePath)
            context.clip()
            let strokeColors = colors.stroke.map { UIColor(rgb: $0).cgColor } as NSArray
            if let gradient = CGGradient(colorsSpace: deviceColorSpace, colors: strokeColors, locations: &locations) {
                context.drawLinearGradient(gradient, start: CGPoint(), end: CGPoint(x: 0.0, y: size.height), options: CGGradientDrawingOptions())
            }
        }
        context.restoreGState()

        // The letter, centred a little below the middle (the bubble's tail takes its bottom).
        let font = Font.with(size: round(Tokens2k17.Forum.letterFontSize), design: .round, weight: .bold)
        let string = NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: UIColor.white])
        let line = CTLineCreateWithAttributedString(string)
        let lineBounds = CTLineGetBoundsWithOptions(line, [.useOpticalBounds])
        let lineOffset = CGPoint(x: 1.0 - UIScreenPixel, y: floorToScreenPixels(realSize.height * 0.05))
        let lineOrigin = CGPoint(x: floorToScreenPixels(-lineBounds.origin.x + (realSize.width - lineBounds.size.width) / 2.0) + lineOffset.x, y: floorToScreenPixels(-lineBounds.origin.y + (realSize.height - lineBounds.size.height) / 2.0) + lineOffset.y)
        context.translateBy(x: realSize.width / 2.0, y: realSize.height / 2.0)
        context.scaleBy(x: 1.0, y: -1.0)
        context.translateBy(x: -realSize.width / 2.0, y: -realSize.height / 2.0)
        context.translateBy(x: lineOrigin.x, y: lineOrigin.y)
        CTLineDraw(line, context)
    })
    if let image {
        forumTopics2k17LetterIcons[key] = image
    }
    return image
}

/// A topic's icon in the avatar's square: Telegram's «#» for General, the coloured bubble with the title's letter, or
/// the topic's custom emoji (its animation's first frame; a still emoji's character), the bubble until the emoji's file
/// is known. The emoji's file is fetched as the 2к17 reactions' are.
final class ForumTopics2k17IconView: UIView {
    private let imageView: UIImageView
    private let altLabel: UILabel
    private var animationNode: DefaultAnimatedStickerNodeImpl?
    private var currentFileId: Int64?
    private var isGeneral = false
    private let fetchDisposable = MetaDisposable()

    override init(frame: CGRect) {
        self.imageView = UIImageView()
        self.imageView.isUserInteractionEnabled = false
        self.imageView.contentMode = .scaleAspectFit
        self.altLabel = UILabel()
        self.altLabel.isUserInteractionEnabled = false
        self.altLabel.textAlignment = .center
        self.altLabel.font = UIFont.systemFont(ofSize: floor(Tokens2k17.Forum.iconSize * 0.8))
        self.altLabel.isHidden = true

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.addSubview(self.imageView)
        self.addSubview(self.altLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.fetchDisposable.dispose()
    }

    /// Shows `icon`; `file` is the custom emoji's file once it is known.
    func update(context: AccountContext, theme: PresentationTheme, icon: ForumTopics2k17Icon, file: TelegramMediaFile?, colors: Tokens2k17.Forum.Colors) {
        switch icon {
        case .general:
            self.setEmoji(context: context, file: nil)
            self.isGeneral = true
            self.imageView.image = PresentationResourcesChatList.generalTopicTemplateIcon(theme)
            self.imageView.tintColor = colors.generalIcon
            self.imageView.isHidden = false
        case let .letter(letter, color):
            self.setEmoji(context: context, file: nil)
            self.isGeneral = false
            self.imageView.image = forumTopics2k17LetterIcon(letter: letter, color: color)
            self.imageView.isHidden = false
        case let .emoji(fileId, letter, color):
            self.isGeneral = false
            if let file, file.fileId.id == fileId {
                self.setEmoji(context: context, file: file)
                self.imageView.isHidden = true
            } else {
                self.setEmoji(context: context, file: nil)
                self.imageView.image = forumTopics2k17LetterIcon(letter: letter, color: color)
                self.imageView.isHidden = false
            }
        }
        self.setNeedsLayout()
    }

    /// The custom emoji `file` (its animation, or a still emoji's character), or none.
    private func setEmoji(context: AccountContext, file: TelegramMediaFile?) {
        if self.currentFileId == file?.fileId.id {
            return
        }
        self.currentFileId = file?.fileId.id
        self.animationNode?.view.removeFromSuperview()
        self.animationNode = nil
        self.altLabel.isHidden = true
        self.fetchDisposable.set(nil)
        guard let file else {
            return
        }
        let isVideo = file.isVideoSticker || file.isVideoEmoji
        if file.isAnimatedSticker || file.mimeType == "application/x-tgsticker" || isVideo {
            let animationNode = DefaultAnimatedStickerNodeImpl()
            animationNode.isUserInteractionEnabled = false
            let side = Int(Tokens2k17.Forum.iconSize * UIScreenScale)
            // Its first frame, as Telegram's list shows a topic's emoji at rest.
            animationNode.setup(source: AnimatedStickerResourceSource(account: context.account, resource: file.resource, isVideo: isVideo), width: side, height: side, playbackMode: .still(.start), mode: .direct(cachePathPrefix: nil))
            self.addSubview(animationNode.view)
            self.animationNode = animationNode
            animationNode.visibility = self.window != nil
            self.fetchDisposable.set(freeMediaFileResourceInteractiveFetched(account: context.account, userLocation: .other, fileReference: .standalone(media: file), resource: file.resource).start())
        } else {
            var alt = ""
            for attribute in file.attributes {
                if case let .CustomEmoji(_, _, value, _) = attribute {
                    alt = value
                }
            }
            self.altLabel.text = alt
            self.altLabel.isHidden = alt.isEmpty
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        self.animationNode?.visibility = self.window != nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        let side = self.isGeneral ? Tokens2k17.Forum.generalIconSize : Tokens2k17.Forum.iconSize
        let iconFrame = CGRect(x: floorToScreenPixels((bounds.width - side) / 2.0), y: floorToScreenPixels((bounds.height - side) / 2.0), width: side, height: side)
        self.imageView.frame = iconFrame
        self.altLabel.frame = iconFrame
        if let animationNode = self.animationNode {
            animationNode.frame = iconFrame
            animationNode.updateLayout(size: iconFrame.size)
        }
    }
}

// MARK: - The topic's row

/// A topic's row, laid out as a chat's row of the Messages tab (MessagesRow2k17Cell, Tokens2k17.Messages): the topic's
/// icon in the avatar's square, the title (a closed topic's padlock before it, a muted topic's struck-through speaker
/// after it) with the time at its right end, the last message on one line (its author's small avatar before it, a
/// draft's red label, or who is typing with the three dots) and the counter, the red "!" or the blue dot at its right
/// end; a hairline under it. Grey while pressed.
final class ForumTopics2k17Cell: UITableViewCell {
    static let reuseIdentifier: String = "ForumTopics2k17Cell"

    private let iconView: ForumTopics2k17IconView
    private let closedGlyphView: UIImageView
    private let nameLabel: UILabel
    private let muteGlyphView: UIImageView
    private let timeLabel: UILabel
    private let smallAvatarNode: AvatarNode
    private let previewLabel: UILabel
    private let typingDotsView: MessagesTypingDots2k17View
    private let counterView: UIView
    private let counterLabel: UILabel
    private let unreadDotView: UIView
    private let separatorView: UIView

    private var colors: Tokens2k17.Messages.Colors?
    private(set) var row: ForumTopics2k17Row?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.iconView = ForumTopics2k17IconView(frame: CGRect())
        self.closedGlyphView = UIImageView()
        self.closedGlyphView.isUserInteractionEnabled = false
        self.closedGlyphView.isHidden = true
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Messages.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false
        self.muteGlyphView = UIImageView()
        self.muteGlyphView.isUserInteractionEnabled = false
        self.muteGlyphView.isHidden = true
        self.timeLabel = UILabel()
        self.timeLabel.font = Tokens2k17.Messages.timeFont
        self.timeLabel.numberOfLines = 1
        self.timeLabel.isUserInteractionEnabled = false
        self.smallAvatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.Messages.smallAvatarFontSize))
        self.smallAvatarNode.isUserInteractionEnabled = false
        self.smallAvatarNode.isHidden = true
        self.previewLabel = UILabel()
        self.previewLabel.numberOfLines = 1
        self.previewLabel.lineBreakMode = .byTruncatingTail
        self.previewLabel.isUserInteractionEnabled = false
        self.typingDotsView = MessagesTypingDots2k17View(frame: CGRect())
        self.typingDotsView.isHidden = true
        self.counterView = UIView()
        self.counterView.isUserInteractionEnabled = false
        self.counterView.layer.cornerRadius = Tokens2k17.Messages.counterHeight / 2.0
        self.counterView.isHidden = true
        self.counterLabel = UILabel()
        self.counterLabel.font = Tokens2k17.Messages.counterFont
        self.counterLabel.textAlignment = .center
        self.counterLabel.numberOfLines = 1
        self.counterLabel.isUserInteractionEnabled = false
        self.unreadDotView = UIView()
        self.unreadDotView.isUserInteractionEnabled = false
        self.unreadDotView.layer.cornerRadius = Tokens2k17.Messages.unreadDotSize / 2.0
        self.unreadDotView.isHidden = true
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        // The row draws its own pressed grey (setHighlighted), and is never left selected.
        self.selectionStyle = .none

        self.contentView.addSubview(self.iconView)
        self.contentView.addSubview(self.closedGlyphView)
        self.contentView.addSubview(self.nameLabel)
        self.contentView.addSubview(self.muteGlyphView)
        self.contentView.addSubview(self.timeLabel)
        self.contentView.addSubview(self.smallAvatarNode.view)
        self.contentView.addSubview(self.previewLabel)
        self.contentView.addSubview(self.typingDotsView)
        self.counterView.addSubview(self.counterLabel)
        self.contentView.addSubview(self.counterView)
        self.contentView.addSubview(self.unreadDotView)
        self.contentView.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.typingDotsView.setAnimating(false)
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)

        self.updateBackground(animated: !highlighted)
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.background
        if animated {
            UIView.animate(withDuration: Tokens2k17.Messages.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
                self.contentView.backgroundColor = color
            })
        } else {
            for layer in [self.layer, self.contentView.layer] {
                layer.removeAnimation(forKey: "backgroundColor")
            }
            self.backgroundColor = color
            self.contentView.backgroundColor = color
        }
    }

    /// Shows `row`; `iconFile` is its custom emoji's file, if it has one and it is known.
    func update(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Messages.Colors, forumColors: Tokens2k17.Forum.Colors, strings: MessagesScreen2k17Strings, row: ForumTopics2k17Row, iconFile: TelegramMediaFile?, leftInset: CGFloat, rightInset: CGFloat) {
        self.colors = colors
        self.row = row
        self.leftInset = leftInset
        self.rightInset = rightInset

        self.iconView.update(context: context, theme: theme, icon: row.icon, file: iconFile, colors: forumColors)

        if let smallAvatarPeer = row.smallAvatarPeer {
            let smallAvatarSize = Tokens2k17.Messages.smallAvatarSize
            self.smallAvatarNode.setPeer(context: context, theme: theme, peer: smallAvatarPeer, displayDimensions: CGSize(width: smallAvatarSize, height: smallAvatarSize))
            self.smallAvatarNode.isHidden = false
        } else {
            self.smallAvatarNode.isHidden = true
        }

        if row.isClosed {
            self.closedGlyphView.image = MessagesIcon2k17.secret.image(color: forumColors.closedGlyph)
            self.closedGlyphView.isHidden = false
        } else {
            self.closedGlyphView.image = nil
            self.closedGlyphView.isHidden = true
        }

        self.nameLabel.text = row.title
        self.nameLabel.textColor = colors.name

        if row.isMuted {
            self.muteGlyphView.image = MessagesIcon2k17.mute.image(color: colors.muteGlyph)
            self.muteGlyphView.isHidden = false
        } else {
            self.muteGlyphView.image = nil
            self.muteGlyphView.isHidden = true
        }

        self.timeLabel.text = row.time
        self.timeLabel.textColor = colors.time
        self.timeLabel.isHidden = row.time == nil

        self.previewLabel.attributedText = forumTopics2k17PreviewText(row.preview, colors: colors, strings: strings)
        let isTyping = forumTopics2k17IsTyping(row.preview)
        self.typingDotsView.update(color: colors.typing)
        self.typingDotsView.isHidden = !isTyping
        self.typingDotsView.setAnimating(isTyping)

        switch row.badge {
        case .none:
            self.counterView.isHidden = true
            self.unreadDotView.isHidden = true
        case let .counter(text, isMuted):
            self.counterView.backgroundColor = isMuted ? colors.mutedCounter : colors.counter
            self.counterLabel.text = text
            self.counterLabel.textColor = colors.counterText
            self.counterView.isHidden = false
            self.unreadDotView.isHidden = true
        case .failed:
            self.counterView.backgroundColor = colors.failedCounter
            self.counterLabel.text = "!"
            self.counterLabel.textColor = colors.counterText
            self.counterView.isHidden = false
            self.unreadDotView.isHidden = true
        case .outgoingUnread:
            self.unreadDotView.backgroundColor = colors.unreadDot
            self.counterView.isHidden = true
            self.unreadDotView.isHidden = false
        }

        self.separatorView.backgroundColor = colors.separator
        self.updateBackground(animated: false)

        self.accessibilityLabel = row.title
        self.accessibilityValue = row.accessibilityValue.isEmpty ? nil : row.accessibilityValue

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let row = self.row else {
            return
        }
        let tokens = Tokens2k17.Messages.self
        let width = self.bounds.width
        let height = self.bounds.height
        let leftInset = self.leftInset
        let rightInset = self.rightInset
        let unboundedSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        // The icon in the avatar's square.
        self.iconView.frame = CGRect(x: leftInset + tokens.avatarLeft, y: tokens.avatarTop, width: tokens.avatarSize, height: tokens.avatarSize)

        let contentMaxX = width - rightInset - tokens.rightInset
        let timeMinX: CGFloat
        if row.time != nil {
            let timeWidth = ceil(self.timeLabel.sizeThatFits(unboundedSize).width)
            let timeFrame = moreScreen2k17TextFrame(font: tokens.timeFont, x: contentMaxX - timeWidth, baseline: tokens.timeBaseline, maxX: contentMaxX)
            self.timeLabel.frame = timeFrame
            timeMinX = timeFrame.minX
        } else {
            timeMinX = contentMaxX + tokens.nameTimeSpacing
        }

        // The title after a closed topic's padlock, as wide as its text, so that the mute glyph follows it.
        let textX = leftInset + tokens.textLeft
        let nameX = textX + (row.isClosed ? tokens.secretNameOffset : 0.0)
        let muteRoom = row.isMuted ? tokens.nameGlyphSpacing + tokens.muteGlyphSize.width : 0.0
        let nameMaxX = max(nameX, timeMinX - tokens.nameTimeSpacing - muteRoom)
        var nameFrame = moreScreen2k17TextFrame(font: tokens.nameFont, x: nameX, baseline: tokens.nameBaseline, maxX: nameMaxX)
        nameFrame.size.width = min(nameFrame.width, ceil(self.nameLabel.sizeThatFits(unboundedSize).width))
        self.nameLabel.frame = nameFrame

        if row.isClosed {
            let glyphSize = MessagesIcon2k17.secret.size
            self.closedGlyphView.frame = CGRect(x: textX, y: tokens.nameBaseline - glyphSize.height, width: glyphSize.width, height: glyphSize.height)
        }

        let muteGlyphInkInset: CGFloat = 0.5
        let muteGlyphSize = tokens.muteGlyphSize
        self.muteGlyphView.frame = CGRect(x: nameFrame.maxX + tokens.nameGlyphSpacing - muteGlyphInkInset, y: tokens.nameBaseline - tokens.muteGlyphTopAboveBaseline, width: muteGlyphSize.width, height: muteGlyphSize.height)

        // The second line, after the small avatar if there is one.
        let previewX: CGFloat
        let baseline: CGFloat
        if row.smallAvatarPeer != nil {
            let smallAvatarSize = tokens.smallAvatarSize
            self.smallAvatarNode.frame = CGRect(x: textX, y: tokens.smallAvatarTop, width: smallAvatarSize, height: smallAvatarSize)
            previewX = textX + smallAvatarSize + tokens.smallAvatarSpacing
            baseline = tokens.previewWithAvatarBaseline
        } else {
            previewX = textX
            baseline = tokens.previewBaseline
        }

        let badgeCenterY = baseline - tokens.counterCenterAboveBaseline
        let counterHeight = tokens.counterHeight
        let previewMaxX: CGFloat
        switch row.badge {
        case .none:
            previewMaxX = width - rightInset - tokens.previewRightInset
        case .counter, .failed:
            let textWidth = ceil(self.counterLabel.sizeThatFits(unboundedSize).width)
            let counterWidth = max(counterHeight, textWidth + tokens.counterHorizontalPadding * 2.0)
            let counterFrame = CGRect(x: contentMaxX - counterWidth, y: moreScreen2k17Round(badgeCenterY - counterHeight / 2.0), width: counterWidth, height: counterHeight)
            self.counterView.frame = counterFrame
            self.counterLabel.frame = CGRect(origin: CGPoint(), size: counterFrame.size)
            previewMaxX = counterFrame.minX - tokens.counterSpacing
        case .outgoingUnread:
            let dotSize = tokens.unreadDotSize
            let dotCenterX = contentMaxX - counterHeight / 2.0
            self.unreadDotView.frame = CGRect(x: moreScreen2k17Round(dotCenterX - dotSize / 2.0), y: moreScreen2k17Round(badgeCenterY - dotSize / 2.0), width: dotSize, height: dotSize)
            previewMaxX = contentMaxX - counterHeight - tokens.counterSpacing
        }

        let isTyping = forumTopics2k17IsTyping(row.preview)
        let dotSize = tokens.typingDotSize
        let dotPitch = tokens.typingDotPitch
        let textMaxX = isTyping ? previewMaxX - (tokens.typingDotsOffset + dotPitch * 2.0 + dotSize / 2.0) : previewMaxX
        var previewFrame = moreScreen2k17TextFrame(font: tokens.previewFont, x: previewX, baseline: baseline, maxX: max(previewX, textMaxX))
        previewFrame.size.width = min(previewFrame.width, ceil(self.previewLabel.sizeThatFits(unboundedSize).width))
        self.previewLabel.frame = previewFrame

        if isTyping {
            let firstDotCenterX = previewFrame.maxX + tokens.typingDotsOffset
            let dotsCenterY = baseline - tokens.typingDotCenterAboveBaseline
            self.typingDotsView.frame = CGRect(x: firstDotCenterX - dotSize / 2.0, y: dotsCenterY - dotSize / 2.0, width: dotPitch * 2.0 + dotSize, height: dotSize)
        }

        let separatorX = tokens.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: height - UIScreenPixel, width: max(0.0, width - separatorX), height: UIScreenPixel)
    }
}

private func forumTopics2k17IsTyping(_ preview: MessagesPreview2k17) -> Bool {
    if case .typing = preview {
        return true
    }
    return false
}

/// The second line's text in its colours, as the Messages tab's rows colour it.
private func forumTopics2k17PreviewText(_ preview: MessagesPreview2k17, colors: Tokens2k17.Messages.Colors, strings: MessagesScreen2k17Strings) -> NSAttributedString? {
    let paragraphStyle = NSMutableParagraphStyle()
    paragraphStyle.lineBreakMode = .byTruncatingTail
    let font = Tokens2k17.Messages.previewFont
    func attributes(_ color: UIColor) -> [NSAttributedString.Key: Any] {
        return [.font: font, .foregroundColor: color, .paragraphStyle: paragraphStyle]
    }
    switch preview {
    case .none:
        return nil
    case let .text(text):
        return NSAttributedString(string: text, attributes: attributes(colors.preview))
    case let .media(text):
        return NSAttributedString(string: text, attributes: attributes(colors.previewLink))
    case let .draft(text):
        let result = NSMutableAttributedString(string: strings.draft, attributes: attributes(colors.draftLabel))
        result.append(NSAttributedString(string: text, attributes: attributes(colors.preview)))
        return result
    case let .typing(text):
        return NSAttributedString(string: text, attributes: attributes(colors.typing))
    }
}

// MARK: - The list

/// The topics in a plain UITableView of 71 pt rows that reuses its cells. A row changed in place (a new counter, someone
/// typing) is shown again in its cell; when rows come, go or move (a topic with a new message goes to the top under the
/// pinned ones), the list is shown again with the first row on screen kept where it was, unless the list is at its top.
/// While nothing is known a spinner in its middle, once it is known to be empty a grey text there.
final class ForumTopics2k17ListView: UIView, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private let tableView: UITableView
    private let emptyLabel: UILabel
    private let loadingIndicator: UIActivityIndicatorView

    private var theme: PresentationTheme
    private var colors: Tokens2k17.Messages.Colors
    private var forumColors: Tokens2k17.Forum.Colors
    private var strings: MessagesScreen2k17Strings
    private var rows: [ForumTopics2k17Row] = []
    private var isLoading = true
    private var iconFiles: [Int64: TelegramMediaFile] = [:]
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    private var bottomInset: CGFloat = 0.0

    /// A tap on a row.
    var rowSelected: ((ForumTopics2k17Row) -> Void)?

    init(context: AccountContext, theme: PresentationTheme, strings: MessagesScreen2k17Strings) {
        self.context = context
        self.theme = theme
        self.colors = theme.overallDarkAppearance ? Tokens2k17.Messages.night : Tokens2k17.Messages.day
        self.forumColors = forumTopics2k17Colors(theme: theme)
        self.strings = strings

        self.tableView = UITableView(frame: CGRect(), style: .plain)
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        self.tableView.insetsContentViewsToSafeArea = false
        self.tableView.cellLayoutMarginsFollowReadableWidth = false
        self.tableView.rowHeight = Tokens2k17.Messages.rowHeight
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.sectionHeaderHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.sectionFooterHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        if #available(iOS 15.0, *) {
            self.tableView.sectionHeaderTopPadding = 0.0
        }
        self.tableView.alwaysBounceVertical = true
        self.tableView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(ForumTopics2k17Cell.self, forCellReuseIdentifier: ForumTopics2k17Cell.reuseIdentifier)

        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Forum.emptyFont
        self.emptyLabel.textAlignment = .center
        self.emptyLabel.numberOfLines = 0
        self.emptyLabel.isUserInteractionEnabled = false
        self.emptyLabel.isHidden = true

        self.loadingIndicator = UIActivityIndicatorView(style: .medium)
        self.loadingIndicator.hidesWhenStopped = true
        self.loadingIndicator.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.addSubview(self.emptyLabel)
        self.addSubview(self.loadingIndicator)

        self.updateColors()
        self.updateStatus()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(theme: PresentationTheme, strings: MessagesScreen2k17Strings, emptyText: String) {
        self.theme = theme
        self.colors = theme.overallDarkAppearance ? Tokens2k17.Messages.night : Tokens2k17.Messages.day
        self.forumColors = forumTopics2k17Colors(theme: theme)
        self.strings = strings
        self.emptyLabel.text = emptyText
        self.updateColors()
        self.tableView.reloadData()
        self.setNeedsLayout()
    }

    /// The rows, and whether nothing is known yet. If the rows' ids are the same, the visible cells are updated in place;
    /// otherwise the table reloads, keeping the first row on screen in place unless the list is at its top.
    func update(rows: [ForumTopics2k17Row], isLoading: Bool) {
        self.isLoading = isLoading
        if rows != self.rows {
            if rows.map({ $0.id }) == self.rows.map({ $0.id }) {
                self.rows = rows
                self.updateVisibleCells()
            } else {
                self.setRows(rows)
            }
        }
        self.updateStatus()
    }

    /// The custom emoji icons' files: the rows on screen show them.
    func update(iconFiles: [Int64: TelegramMediaFile]) {
        self.iconFiles = iconFiles
        self.updateVisibleCells()
    }

    /// Lays the list out in `size`; row content keeps `leftInset`/`rightInset` from the sides, the end scrolls clear of
    /// `bottomInset`.
    func update(size: CGSize, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        let insetsChanged = self.leftInset != leftInset || self.rightInset != rightInset
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.bottomInset = bottomInset
        self.tableView.frame = CGRect(origin: CGPoint(), size: size)
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)
        if insetsChanged {
            self.tableView.reloadData()
        }
        self.setNeedsLayout()
    }

    func scrollToTop(animated: Bool) {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.adjustedContentInset.top), animated: animated)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let visibleHeight = max(0.0, size.height - self.bottomInset)
        let textInset = Tokens2k17.Forum.emptyTextInset
        let textWidth = max(0.0, size.width - self.leftInset - self.rightInset - textInset * 2.0)
        let textHeight = ceil(self.emptyLabel.sizeThatFits(CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)).height)
        self.emptyLabel.frame = CGRect(x: self.leftInset + textInset, y: floorToScreenPixels((visibleHeight - textHeight) / 2.0), width: textWidth, height: textHeight)
        self.loadingIndicator.center = CGPoint(x: floorToScreenPixels(self.leftInset + (size.width - self.leftInset - self.rightInset) / 2.0), y: floorToScreenPixels(visibleHeight / 2.0))
    }

    private func updateColors() {
        // The list's own colour, its rows': a drag below the last row scrolls the list too (a layer that renders nothing
        // gets no real touches).
        self.backgroundColor = self.colors.background
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.theme.overallDarkAppearance ? .white : .black
        self.emptyLabel.textColor = self.colors.emptyText
        self.loadingIndicator.color = self.colors.emptyText
    }

    private func updateStatus() {
        if self.rows.isEmpty && self.isLoading {
            self.loadingIndicator.startAnimating()
        } else {
            self.loadingIndicator.stopAnimating()
        }
        self.emptyLabel.isHidden = !self.rows.isEmpty || self.isLoading
    }

    /// Shows `rows`, which differ from the ones shown in their ids or order: the first row on screen that is still there
    /// stays where it was, unless the list is at its top (new rows above then show).
    private func setRows(_ rows: [ForumTopics2k17Row]) {
        let minOffsetY = -self.tableView.adjustedContentInset.top
        var anchor: (id: Int64, offset: CGFloat)?
        if self.tableView.contentOffset.y > minOffsetY {
            for indexPath in (self.tableView.indexPathsForVisibleRows ?? []).sorted() {
                guard indexPath.row < self.rows.count else {
                    continue
                }
                let id = self.rows[indexPath.row].id
                if rows.contains(where: { $0.id == id }) {
                    anchor = (id, self.tableView.rectForRow(at: indexPath).minY - self.tableView.contentOffset.y)
                    break
                }
            }
        }
        self.rows = rows
        self.tableView.reloadData()
        self.tableView.layoutIfNeeded()
        let maxOffsetY = max(minOffsetY, self.tableView.contentSize.height + self.tableView.adjustedContentInset.bottom - self.tableView.bounds.height)
        var offsetY = min(maxOffsetY, self.tableView.contentOffset.y)
        if let anchor, let index = rows.firstIndex(where: { $0.id == anchor.id }) {
            let rowMinY = self.tableView.rectForRow(at: IndexPath(row: index, section: 0)).minY
            offsetY = min(maxOffsetY, max(minOffsetY, rowMinY - anchor.offset))
        }
        if !self.tableView.isTracking && !self.tableView.isDecelerating && self.tableView.contentOffset.y != offsetY {
            self.tableView.contentOffset = CGPoint(x: self.tableView.contentOffset.x, y: offsetY)
        }
    }

    private func updateVisibleCells() {
        for indexPath in self.tableView.indexPathsForVisibleRows ?? [] {
            guard let cell = self.tableView.cellForRow(at: indexPath) as? ForumTopics2k17Cell else {
                continue
            }
            self.configure(cell, at: indexPath)
        }
    }

    private func iconFile(for row: ForumTopics2k17Row) -> TelegramMediaFile? {
        if case let .emoji(fileId, _, _) = row.icon {
            return self.iconFiles[fileId]
        }
        return nil
    }

    private func configure(_ cell: ForumTopics2k17Cell, at indexPath: IndexPath) {
        guard indexPath.row >= 0, indexPath.row < self.rows.count else {
            return
        }
        let row = self.rows[indexPath.row]
        cell.update(context: self.context, theme: self.theme, colors: self.colors, forumColors: self.forumColors, strings: self.strings, row: row, iconFile: self.iconFile(for: row), leftInset: self.leftInset, rightInset: self.rightInset)
    }

    // MARK: UITableViewDataSource

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.rows.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ForumTopics2k17Cell.reuseIdentifier, for: indexPath)
        if let cell = cell as? ForumTopics2k17Cell {
            self.configure(cell, at: indexPath)
        }
        return cell
    }

    // MARK: UITableViewDelegate

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        // A cell the table made ahead of its row coming on screen is brought up to date.
        guard let cell = cell as? ForumTopics2k17Cell, indexPath.row < self.rows.count, cell.row != self.rows[indexPath.row] else {
            return
        }
        self.configure(cell, at: indexPath)
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: false)
        guard indexPath.row >= 0, indexPath.row < self.rows.count else {
            return
        }
        self.rowSelected?(self.rows[indexPath.row])
    }
}

// MARK: - The bar's parts

/// The chevron after the title, pointing down, in `color` (the dialog's: Tokens2k17.DialogBar.titleChevronSize). Cached
/// per colour; main thread only.
private func forumTopics2k17TitleChevron(color: UIColor) -> UIImage {
    let key = color.argb
    if let image = forumTopics2k17ChevronImages[key] {
        return image
    }
    let size = Tokens2k17.DialogBar.titleChevronSize
    let lineWidth = Tokens2k17.DialogBar.titleChevronLineWidth
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let inset = lineWidth / 2.0
        context.move(to: CGPoint(x: inset, y: inset))
        context.addLine(to: CGPoint(x: size.width / 2.0, y: size.height - inset))
        context.addLine(to: CGPoint(x: size.width - inset, y: inset))
        context.strokePath()
    }
    forumTopics2k17ChevronImages[key] = image
    return image
}

/// The forum's title with the chevron after it, the status under it, each line centred in the button, as the dialog's
/// group bar has them (the title cut short with «…» to keep the chevron). A tap opens or closes the menu; it dims while
/// pressed.
final class ForumTopics2k17TitleButton: UIControl {
    private let nameLabel: UILabel
    private let chevronView: UIImageView
    private let statusLabel: UILabel
    private var chevronColor: UIColor?
    private var nameWidth: CGFloat = 0.0
    private var statusWidth: CGFloat = 0.0

    /// The widest the title's line may be (the title stops short of the avatar).
    var nameLineMaxWidth: CGFloat = .greatestFiniteMagnitude {
        didSet {
            if self.nameLineMaxWidth != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    var pressed: (() -> Void)?

    /// The menu is open: the chevron points up.
    var isOpen: Bool = false {
        didSet {
            if self.isOpen != oldValue {
                UIView.animate(withDuration: Tokens2k17.TitleMenu.animationDuration, animations: {
                    self.chevronView.transform = self.isOpen ? CGAffineTransform(rotationAngle: CGFloat.pi) : CGAffineTransform.identity
                })
                self.accessibilityTraits = self.isOpen ? [.button, .selected] : .button
            }
        }
    }

    override init(frame: CGRect) {
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.DialogBar.titleFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false
        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false
        self.statusLabel = UILabel()
        self.statusLabel.font = Tokens2k17.DialogBar.statusFont
        self.statusLabel.numberOfLines = 1
        self.statusLabel.lineBreakMode = .byTruncatingTail
        self.statusLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the title's area gets touches, not only the letters.
        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.nameLabel)
        self.addSubview(self.chevronView)
        self.addSubview(self.statusLabel)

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

    func update(name: String, status: String, nameColor: UIColor, statusColor: UIColor, hint: String) {
        self.nameLabel.text = name
        self.nameLabel.textColor = nameColor
        self.statusLabel.text = status
        self.statusLabel.textColor = statusColor
        if self.chevronColor != nameColor {
            self.chevronColor = nameColor
            self.chevronView.image = forumTopics2k17TitleChevron(color: nameColor)
        }
        self.nameWidth = ceil((name as NSString).size(withAttributes: [.font: Tokens2k17.DialogBar.titleFont]).width)
        self.statusWidth = ceil((status as NSString).size(withAttributes: [.font: Tokens2k17.DialogBar.statusFont]).width)
        self.accessibilityLabel = name
        self.accessibilityValue = status
        self.accessibilityHint = hint
        self.setNeedsLayout()
    }

    private var chevronSpace: CGFloat {
        return Tokens2k17.DialogBar.titleChevronSpacing + Tokens2k17.DialogBar.titleChevronSize.width
    }

    /// The wider of the two lines.
    var contentWidth: CGFloat {
        return max(min(self.nameWidth + self.chevronSpace, self.nameLineMaxWidth), self.statusWidth)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBar.self
        let width = self.bounds.width

        let nameWidth = min(self.nameWidth, max(0.0, min(width, self.nameLineMaxWidth) - self.chevronSpace))
        let nameX = floorToScreenPixels((width - nameWidth - self.chevronSpace) / 2.0)
        self.nameLabel.frame = moreScreen2k17TextFrame(font: tokens.titleFont, x: nameX, baseline: tokens.titleBaseline, maxX: nameX + nameWidth)
        let chevronSize = tokens.titleChevronSize
        self.chevronView.bounds = CGRect(origin: CGPoint(), size: chevronSize)
        self.chevronView.center = CGPoint(x: nameX + nameWidth + tokens.titleChevronSpacing + chevronSize.width / 2.0, y: tokens.titleChevronTop + chevronSize.height / 2.0)

        let statusWidth = min(self.statusWidth, width)
        let statusX = floorToScreenPixels((width - statusWidth) / 2.0)
        self.statusLabel.frame = moreScreen2k17TextFrame(font: tokens.statusFont, x: statusX, baseline: tokens.statusBaseline, maxX: statusX + statusWidth)
    }
}

/// The forum's avatar on the bar: Telegram's AvatarNode in a circle centred in the button; it dims while pressed.
final class ForumTopics2k17AvatarButton: UIControl {
    private let avatarNode: AvatarNode
    private var currentPeer: EnginePeer?
    private var currentTheme: PresentationTheme?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.DialogBar.avatarFontSize))
        self.avatarNode.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.avatarNode.view)

        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]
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

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, accessibilityLabel: String) {
        self.accessibilityLabel = accessibilityLabel
        if self.currentPeer == peer && self.currentTheme === theme {
            return
        }
        self.currentPeer = peer
        self.currentTheme = theme
        let avatarSize = Tokens2k17.DialogBar.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let avatarSize = Tokens2k17.DialogBar.avatarSize
        let size = self.bounds.size
        self.avatarNode.frame = CGRect(x: floorToScreenPixels((size.width - avatarSize) / 2.0), y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)
    }
}

// MARK: - The join bar

/// The bar at the bottom while the account is not in the forum: the input bar's colours and row height, a hairline along
/// its top, a centred blue «Вступить в беседу» that dims while pressed and while the join is on its way.
final class ForumTopics2k17JoinBar: UIView {
    private let separatorView: UIView
    private let button: UIControl
    private let titleLabel: UILabel

    var pressed: (() -> Void)?

    /// A join is on its way: the button does nothing and stays dim.
    var isBusy: Bool = false {
        didSet {
            self.button.isEnabled = !self.isBusy
            self.titleLabel.alpha = self.isBusy ? Tokens2k17.More.highlightedAlpha : 1.0
        }
    }

    override init(frame: CGRect) {
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false
        self.button = UIControl()
        // Transparent contents, so that all of the bar gets touches, not only the letters.
        self.button.layer.contents = messagesMenu2k17ClearImage
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Forum.joinFont
        self.titleLabel.textAlignment = .center
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.button)
        self.button.addSubview(self.titleLabel)
        self.addSubview(self.separatorView)

        self.button.isAccessibilityElement = true
        self.button.accessibilityTraits = .button
        self.button.isExclusiveTouch = true
        self.button.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
        self.button.addTarget(self, action: #selector(self.highlightChanged), for: [.touchDown, .touchDragEnter, .touchDragExit, .touchCancel, .touchUpInside, .touchUpOutside])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    @objc private func highlightChanged() {
        if self.isBusy {
            return
        }
        self.titleLabel.alpha = self.button.isHighlighted ? Tokens2k17.More.highlightedAlpha : 1.0
    }

    func update(title: String, colors: Tokens2k17.PostComments.Colors) {
        self.backgroundColor = colors.barBackground
        self.separatorView.backgroundColor = colors.barSeparator
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.barAccent
        self.button.accessibilityLabel = title
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        self.separatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        let height = Tokens2k17.Forum.joinBarHeight
        self.button.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: height)
        self.titleLabel.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: height)
    }
}
