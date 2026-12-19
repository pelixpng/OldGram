import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode

// OldGram: a chat's row of the 2к17 Messages tab (MessagesList2k17View), as the reference's 2017 dialogs showed it, in
// a UITableView that reuses it for other chats as the list scrolls: the round avatar (the green online dot on its lower
// right), the title in its first line (two people before a group's, a padlock before a secret chat's, a struck-through
// speaker after a muted chat's) with the time at its right end, then the last message on one line (the sender's small
// avatar before it in a group or for one's own message, a media description in link blue, a draft after its red label,
// or who is typing with three pulsing dots) and at its right end the unread counter, the red "!" of a message not sent or
// the blue dot of one's own message not read yet; a hairline across the whole width under it. The row is grey while
// pressed, as the table cells of the time were. Everything it shows is resolved in its row (MessagesRow2k17): it only lays
// it out. VoiceOver reads it as one button, the title, then the row's own summary; the list gives it the swipe actions
// as custom actions. Metrics and colours are in Tokens2k17.Messages.
// OldGram: a pinned chat has a small grey push pin before its time. The avatars are set again only when the row's peer
// (or its photo) changes, so a row shown again with new values keeps its picture; a cell given another chat outside a
// scroll (the list changed) reads the new picture from the cache at once instead of fading it in.
final class MessagesRow2k17Cell: UITableViewCell {
    static let reuseIdentifier: String = "MessagesRow2k17Cell"

    private let avatarNode: AvatarNode
    /// The ring in the row's colour that cuts the online dot out of the avatar, and the dot.
    private let onlineRingView: UIView
    private let onlineDotView: UIView
    /// The group's or the secret chat's glyph before the title.
    private let titleGlyphView: UIImageView
    private let nameLabel: UILabel
    /// The mute glyph after the title.
    private let muteGlyphView: UIImageView
    /// The pin glyph before the time.
    private let pinGlyphView: UIImageView
    private let timeLabel: UILabel
    private let smallAvatarNode: AvatarNode
    private let previewLabel: UILabel
    private let typingDotsView: MessagesTypingDots2k17View
    /// The counter (or the failed mark): a capsule with its text centred in it.
    private let counterView: UIView
    private let counterLabel: UILabel
    private let unreadDotView: UIView
    private let separatorView: UIView

    private var colors: Tokens2k17.Messages.Colors?
    /// The row shown: what the layout places (the glyphs, the small avatar, the badge, the typing dots), and what the list
    /// compares with its own to bring a cell made ahead up to date.
    private(set) var row: MessagesRow2k17?
    /// The safe insets the row's content keeps from the list's sides.
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.Messages.avatarFontSize))
        self.avatarNode.isUserInteractionEnabled = false

        let onlineDotSize = Tokens2k17.Messages.onlineDotSize
        self.onlineRingView = UIView()
        self.onlineRingView.isUserInteractionEnabled = false
        self.onlineRingView.layer.cornerRadius = (onlineDotSize + Tokens2k17.Messages.onlineRingWidth * 2.0) / 2.0
        self.onlineRingView.isHidden = true
        self.onlineDotView = UIView()
        self.onlineDotView.isUserInteractionEnabled = false
        self.onlineDotView.layer.cornerRadius = onlineDotSize / 2.0
        self.onlineDotView.isHidden = true

        self.titleGlyphView = UIImageView()
        self.titleGlyphView.isUserInteractionEnabled = false
        self.titleGlyphView.isHidden = true

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Messages.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.muteGlyphView = UIImageView()
        self.muteGlyphView.isUserInteractionEnabled = false
        self.muteGlyphView.isHidden = true

        self.pinGlyphView = UIImageView()
        self.pinGlyphView.isUserInteractionEnabled = false
        self.pinGlyphView.isHidden = true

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

        // All of it in the content view, so that it moves with the row under a swipe, the hairline too.
        self.contentView.addSubview(self.avatarNode.view)
        self.contentView.addSubview(self.onlineRingView)
        self.contentView.addSubview(self.onlineDotView)
        self.contentView.addSubview(self.titleGlyphView)
        self.contentView.addSubview(self.nameLabel)
        self.contentView.addSubview(self.muteGlyphView)
        self.contentView.addSubview(self.pinGlyphView)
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

        // A row shown again for another chat starts its dots afresh, if that chat is typing too.
        self.typingDotsView.setAnimating(false)
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)

        // Grey at once under the finger; the grey fades when it lifts (or the list takes the touch to scroll).
        self.updateBackground(animated: !highlighted)
    }

    /// The row's colour, pressed or not, behind its content and in the online dot's ring, which would otherwise show as a
    /// white ring on a grey row.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.background
        if animated {
            UIView.animate(withDuration: Tokens2k17.Messages.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
                self.contentView.backgroundColor = color
                self.onlineRingView.backgroundColor = color
            })
        } else {
            // Only a fade in flight is stopped: the row is updated in place while a swipe may be sliding it, and that
            // slide must go on.
            for layer in [self.layer, self.contentView.layer, self.onlineRingView.layer] {
                layer.removeAnimation(forKey: "backgroundColor")
            }
            self.backgroundColor = color
            self.contentView.backgroundColor = color
            self.onlineRingView.backgroundColor = color
        }
    }

    /// Shows `row`. `strings` gives a draft its «Черновик: » label. `hasSeparator` is false only for a section's last row
    /// that a header follows. The content keeps `leftInset` and `rightInset` (the safe insets) from the row's sides;
    /// backgrounds and the hairline span the width. `synchronousLoad`: a new avatar is read from the cache at once (the
    /// list changed under a row on screen) rather than in the background with a fade (a row scrolled in). AvatarNode
    /// keeps an unchanged peer's picture as it is, whatever is asked.
    func update(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Messages.Colors, strings: MessagesScreen2k17Strings, row: MessagesRow2k17, hasSeparator: Bool, leftInset: CGFloat, rightInset: CGFloat, synchronousLoad: Bool) {
        self.colors = colors
        self.row = row
        self.leftInset = leftInset
        self.rightInset = rightInset

        let avatarSize = Tokens2k17.Messages.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: row.avatarPeer, overrideImage: messagesRow2k17AvatarOverride(row.avatarIcon), synchronousLoad: synchronousLoad, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        if let smallAvatarPeer = row.smallAvatarPeer {
            let smallAvatarSize = Tokens2k17.Messages.smallAvatarSize
            self.smallAvatarNode.setPeer(context: context, theme: theme, peer: smallAvatarPeer, synchronousLoad: synchronousLoad, displayDimensions: CGSize(width: smallAvatarSize, height: smallAvatarSize))
            self.smallAvatarNode.isHidden = false
        } else {
            self.smallAvatarNode.isHidden = true
        }

        self.onlineDotView.backgroundColor = colors.online
        self.onlineRingView.isHidden = !row.isOnline
        self.onlineDotView.isHidden = !row.isOnline

        if let glyph = messagesRow2k17TitleGlyphIcon(row.titleGlyph) {
            self.titleGlyphView.image = glyph.image(color: colors.name)
            self.titleGlyphView.isHidden = false
        } else {
            self.titleGlyphView.image = nil
            self.titleGlyphView.isHidden = true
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

        if row.isPinned {
            self.pinGlyphView.image = MessagesIcon2k17.pin.image(color: colors.pinGlyph)
            self.pinGlyphView.isHidden = false
        } else {
            self.pinGlyphView.image = nil
            self.pinGlyphView.isHidden = true
        }

        self.timeLabel.text = row.time
        self.timeLabel.textColor = colors.time
        self.timeLabel.isHidden = row.time == nil

        self.previewLabel.attributedText = messagesRow2k17PreviewText(row.preview, colors: colors, strings: strings)
        let isTyping = messagesRow2k17IsTyping(row.preview)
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
        self.separatorView.isHidden = !hasSeparator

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
        // Under a swipe the content view moves, but keeps the row's width: everything is placed against it.
        let width = self.bounds.width
        let height = self.bounds.height
        let leftInset = self.leftInset
        let rightInset = self.rightInset
        let unboundedSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        let avatarSize = Tokens2k17.Messages.avatarSize
        let avatarFrame = CGRect(x: leftInset + Tokens2k17.Messages.avatarLeft, y: Tokens2k17.Messages.avatarTop, width: avatarSize, height: avatarSize)
        self.avatarNode.frame = avatarFrame

        // The online dot on the avatar's lower right, the ring around it on the same centre.
        let onlineCenter = CGPoint(x: avatarFrame.midX + Tokens2k17.Messages.onlineCenterOffset.x, y: avatarFrame.midY + Tokens2k17.Messages.onlineCenterOffset.y)
        let onlineDotSize = Tokens2k17.Messages.onlineDotSize
        let onlineRingSize = onlineDotSize + Tokens2k17.Messages.onlineRingWidth * 2.0
        self.onlineRingView.frame = CGRect(x: onlineCenter.x - onlineRingSize / 2.0, y: onlineCenter.y - onlineRingSize / 2.0, width: onlineRingSize, height: onlineRingSize)
        self.onlineDotView.frame = CGRect(x: onlineCenter.x - onlineDotSize / 2.0, y: onlineCenter.y - onlineDotSize / 2.0, width: onlineDotSize, height: onlineDotSize)

        // The column the time, the counter and the dot end in.
        let contentMaxX = width - rightInset - Tokens2k17.Messages.rightInset

        var timeMinX: CGFloat
        if row.time != nil {
            let timeWidth = ceil(self.timeLabel.sizeThatFits(unboundedSize).width)
            let timeFrame = moreScreen2k17TextFrame(font: Tokens2k17.Messages.timeFont, x: contentMaxX - timeWidth, baseline: Tokens2k17.Messages.timeBaseline, maxX: contentMaxX)
            self.timeLabel.frame = timeFrame
            timeMinX = timeFrame.minX
        } else {
            // No time: the name may reach the column's end.
            timeMinX = contentMaxX + Tokens2k17.Messages.nameTimeSpacing
        }
        // A pinned chat's pin before the time (at the column's end without one); the name stops before the pin.
        if row.isPinned {
            let pinSize = Tokens2k17.Messages.pinGlyphSize
            let pinMaxX = row.time != nil ? timeMinX - Tokens2k17.Messages.pinGlyphTimeSpacing : contentMaxX
            self.pinGlyphView.frame = CGRect(x: pinMaxX - pinSize.width, y: Tokens2k17.Messages.timeBaseline - Tokens2k17.Messages.pinGlyphTopAboveBaseline, width: pinSize.width, height: pinSize.height)
            timeMinX = pinMaxX - pinSize.width
        }

        // The name after the glyph before it, as wide as its text, so that the mute glyph follows the text; it stops
        // short of the time, the mute glyph's room kept.
        let textX = leftInset + Tokens2k17.Messages.textLeft
        let nameOffset: CGFloat
        switch row.titleGlyph {
        case .none:
            nameOffset = 0.0
        case .group:
            nameOffset = Tokens2k17.Messages.groupNameOffset
        case .secret:
            nameOffset = Tokens2k17.Messages.secretNameOffset
        }
        let nameX = textX + nameOffset
        let muteRoom = row.isMuted ? Tokens2k17.Messages.nameGlyphSpacing + Tokens2k17.Messages.muteGlyphSize.width : 0.0
        let nameMaxX = max(nameX, timeMinX - Tokens2k17.Messages.nameTimeSpacing - muteRoom)
        var nameFrame = moreScreen2k17TextFrame(font: Tokens2k17.Messages.nameFont, x: nameX, baseline: Tokens2k17.Messages.nameBaseline, maxX: nameMaxX)
        nameFrame.size.width = min(nameFrame.width, ceil(self.nameLabel.sizeThatFits(unboundedSize).width))
        self.nameLabel.frame = nameFrame

        // The glyph's box at the text's left edge, its bottom on the name's baseline.
        if let glyph = messagesRow2k17TitleGlyphIcon(row.titleGlyph) {
            let glyphSize = glyph.size
            self.titleGlyphView.frame = CGRect(x: textX, y: Tokens2k17.Messages.nameBaseline - glyphSize.height, width: glyphSize.width, height: glyphSize.height)
        }

        // The mute glyph's ink starts half a point into its box (MessagesIcon2k17.mute): the box starts that much before
        // the spacing's end.
        let muteGlyphInkInset: CGFloat = 0.5
        let muteGlyphSize = Tokens2k17.Messages.muteGlyphSize
        self.muteGlyphView.frame = CGRect(x: nameFrame.maxX + Tokens2k17.Messages.nameGlyphSpacing - muteGlyphInkInset, y: Tokens2k17.Messages.nameBaseline - Tokens2k17.Messages.muteGlyphTopAboveBaseline, width: muteGlyphSize.width, height: muteGlyphSize.height)

        // The second line, after the small avatar if there is one (then lower, its middle on the small avatar's centre).
        let previewX: CGFloat
        let baseline: CGFloat
        if row.smallAvatarPeer != nil {
            let smallAvatarSize = Tokens2k17.Messages.smallAvatarSize
            self.smallAvatarNode.frame = CGRect(x: textX, y: Tokens2k17.Messages.smallAvatarTop, width: smallAvatarSize, height: smallAvatarSize)
            previewX = textX + smallAvatarSize + Tokens2k17.Messages.smallAvatarSpacing
            baseline = Tokens2k17.Messages.previewWithAvatarBaseline
        } else {
            previewX = textX
            baseline = Tokens2k17.Messages.previewBaseline
        }

        // The counter or the dot on the second line's middle, at the column's end; the preview stops before it.
        let badgeCenterY = baseline - Tokens2k17.Messages.counterCenterAboveBaseline
        let counterHeight = Tokens2k17.Messages.counterHeight
        let previewMaxX: CGFloat
        switch row.badge {
        case .none:
            previewMaxX = width - rightInset - Tokens2k17.Messages.previewRightInset
        case .counter, .failed:
            let textWidth = ceil(self.counterLabel.sizeThatFits(unboundedSize).width)
            let counterWidth = max(counterHeight, textWidth + Tokens2k17.Messages.counterHorizontalPadding * 2.0)
            let counterFrame = CGRect(x: contentMaxX - counterWidth, y: moreScreen2k17Round(badgeCenterY - counterHeight / 2.0), width: counterWidth, height: counterHeight)
            self.counterView.frame = counterFrame
            self.counterLabel.frame = CGRect(origin: CGPoint(), size: counterFrame.size)
            previewMaxX = counterFrame.minX - Tokens2k17.Messages.counterSpacing
        case .outgoingUnread:
            // Where a one-digit counter's centre would be.
            let dotSize = Tokens2k17.Messages.unreadDotSize
            let dotCenterX = contentMaxX - counterHeight / 2.0
            self.unreadDotView.frame = CGRect(x: moreScreen2k17Round(dotCenterX - dotSize / 2.0), y: moreScreen2k17Round(badgeCenterY - dotSize / 2.0), width: dotSize, height: dotSize)
            previewMaxX = contentMaxX - counterHeight - Tokens2k17.Messages.counterSpacing
        }

        // The preview as wide as its text; a typing line keeps room for its three dots after it.
        let isTyping = messagesRow2k17IsTyping(row.preview)
        let dotSize = Tokens2k17.Messages.typingDotSize
        let dotPitch = Tokens2k17.Messages.typingDotPitch
        let textMaxX = isTyping ? previewMaxX - (Tokens2k17.Messages.typingDotsOffset + dotPitch * 2.0 + dotSize / 2.0) : previewMaxX
        var previewFrame = moreScreen2k17TextFrame(font: Tokens2k17.Messages.previewFont, x: previewX, baseline: baseline, maxX: max(previewX, textMaxX))
        previewFrame.size.width = min(previewFrame.width, ceil(self.previewLabel.sizeThatFits(unboundedSize).width))
        self.previewLabel.frame = previewFrame

        if isTyping {
            let firstDotCenterX = previewFrame.maxX + Tokens2k17.Messages.typingDotsOffset
            let dotsCenterY = baseline - Tokens2k17.Messages.typingDotCenterAboveBaseline
            self.typingDotsView.frame = CGRect(x: firstDotCenterX - dotSize / 2.0, y: dotsCenterY - dotSize / 2.0, width: dotPitch * 2.0 + dotSize, height: dotSize)
        }

        let separatorX = Tokens2k17.Messages.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: height - UIScreenPixel, width: max(0.0, width - separatorX), height: UIScreenPixel)
    }
}

/// The three dots after a typing line, in the preview's grey: each pulses in scale and alpha, one after another from the
/// left, as the reference's did. The dots run only while they are shown in a window; a row hides them for any other
/// preview.
final class MessagesTypingDots2k17View: UIView {
    private static let animationKey = "typing"

    private let dotLayers: [CALayer]
    private var isAnimating = false

    override init(frame: CGRect) {
        let dotSize = Tokens2k17.Messages.typingDotSize
        self.dotLayers = (0 ..< 3).map { _ -> CALayer in
            let layer = CALayer()
            layer.cornerRadius = dotSize / 2.0
            return layer
        }

        super.init(frame: frame)

        // It renders three small dots and takes no touches: a tap on it is the row's.
        self.isUserInteractionEnabled = false
        for (index, dotLayer) in self.dotLayers.enumerated() {
            dotLayer.frame = CGRect(x: CGFloat(index) * Tokens2k17.Messages.typingDotPitch, y: 0.0, width: dotSize, height: dotSize)
            self.layer.addSublayer(dotLayer)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The dots' colour, at once (a layer's colour would otherwise fade in).
    func update(color: UIColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for dotLayer in self.dotLayers {
            dotLayer.backgroundColor = color.cgColor
        }
        CATransaction.commit()
    }

    /// Starts the pulse (once the view is in a window) or stops it.
    func setAnimating(_ animating: Bool) {
        self.isAnimating = animating
        self.updateAnimations()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        self.updateAnimations()
    }

    /// Each dot's pulse while animating in a window, started afresh when the view comes back: off screen it is taken away.
    private func updateAnimations() {
        guard self.isAnimating, self.window != nil else {
            for dotLayer in self.dotLayers {
                dotLayer.removeAnimation(forKey: MessagesTypingDots2k17View.animationKey)
            }
            return
        }
        let now = CACurrentMediaTime()
        let minScale = NSNumber(value: Double(Tokens2k17.Messages.typingDotMinScale))
        let minAlpha = NSNumber(value: Double(Tokens2k17.Messages.typingDotMinAlpha))
        let full = NSNumber(value: 1.0)
        let period = Tokens2k17.Messages.typingDotPeriod
        for (index, dotLayer) in self.dotLayers.enumerated() {
            if dotLayer.animation(forKey: MessagesTypingDots2k17View.animationKey) != nil {
                continue
            }
            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [minScale, full, minScale]
            scale.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .easeInEaseOut)]
            scale.duration = period

            let opacity = CAKeyframeAnimation(keyPath: "opacity")
            opacity.values = [minAlpha, full, minAlpha]
            opacity.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .easeInEaseOut)]
            opacity.duration = period

            let group = CAAnimationGroup()
            group.animations = [scale, opacity]
            group.duration = period
            group.repeatCount = Float.infinity
            group.beginTime = now + Double(index) * Tokens2k17.Messages.typingDotDelay
            // Before its turn a dot rests small and faint, as it is at the start of its pulse.
            group.fillMode = .backwards
            group.isRemovedOnCompletion = false
            dotLayer.add(group, forKey: MessagesTypingDots2k17View.animationKey)
        }
    }
}

/// Telegram's icon in the avatar's place for `icon`, if any.
private func messagesRow2k17AvatarOverride(_ icon: MessagesAvatarIcon2k17) -> AvatarNodeImageOverride? {
    switch icon {
    case .none:
        return nil
    case .savedMessages:
        return .savedMessagesIcon
    case .archive:
        return .archivedChatsIcon(hiddenByDefault: false)
    case .deleted:
        return .deletedIcon
    }
}

/// The glyph drawn before the title for `glyph`, if any.
private func messagesRow2k17TitleGlyphIcon(_ glyph: MessagesTitleGlyph2k17) -> MessagesIcon2k17? {
    switch glyph {
    case .none:
        return nil
    case .group:
        return .group
    case .secret:
        return .secret
    }
}

/// Whether `preview` is a typing line, which three dots follow.
private func messagesRow2k17IsTyping(_ preview: MessagesPreview2k17) -> Bool {
    if case .typing = preview {
        return true
    }
    return false
}

/// The second line's text in its colours: a message's text in grey, a media or service description in link blue, a
/// draft's red label before its grey text, a typing line in the typing grey. One line, cut at its end.
private func messagesRow2k17PreviewText(_ preview: MessagesPreview2k17, colors: Tokens2k17.Messages.Colors, strings: MessagesScreen2k17Strings) -> NSAttributedString? {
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
