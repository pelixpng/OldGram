import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AnimatedStickerNode
import TelegramAnimatedStickerNode

// OldGram: the reactions popup of the 2к17 News feed: the heart under a post (NewsPostCard2k17View) opens it, as the
// reference's own reactions popover of its later apps came out of the like: a white capsule with a soft shadow over the
// heart (under it when there is no room above), the screen lightly dimmed under it. In one row, scrolling sideways when
// it does not fit: the reactions already on the post, each with its count, the account's own on the reference's light
// blue, then the other reactions the channel allows, the emoji alone. A built-in reaction is its emoji's text; a custom
// emoji is its animation, played once. A tap on a reaction makes it the account's (in place of its own), a tap on the
// account's own takes it back; a tap anywhere else closes the popup. NewsScreen2k17 hosts it over its feed and sets the
// reaction (NewsFeed2k17.setReaction). Metrics and colours are in Tokens2k17.NewsFeed.Reactions.

/// A reaction the popup offers.
struct NewsReactionPickerItem2k17: Equatable {
    let reaction: MessageReaction.Reaction
    /// How many put it on the post; nil for one the channel allows that is not on the post.
    let count: Int?
    /// The account's own.
    let isSelected: Bool
}

/// How many different reactions a post may carry when its channel's limit is not known: Telegram's chat's default
/// (peerMessageAllowedReactions).
private let newsReactionPicker2k17DefaultMaxReactionCount = 11

/// The popup's reactions for `post`: the ones on it (on the message whose reactions its card shows; paid stars left out),
/// in Telegram's order, then those its channel allows and it does not carry: Telegram's built-in reactions for a channel
/// that allows any (or whose settings are not known: `availableReactions`), else the channel's list. A post that carries
/// as many different reactions as the channel allows takes no other, as in Telegram's chat.
func newsReactionPicker2k17Items(post: NewsFeedPost2k17, availableReactions: AvailableReactions?) -> [NewsReactionPickerItem2k17] {
    var items: [NewsReactionPickerItem2k17] = []
    var seen = Set<MessageReaction.Reaction>()
    let reactions = post.reactionsMessage?.effectiveReactions(isTags: false) ?? []
    for reaction in reactions {
        if case .stars = reaction.value {
            continue
        }
        if reaction.count <= 0 || !seen.insert(reaction.value).inserted {
            continue
        }
        items.append(NewsReactionPickerItem2k17(reaction: reaction.value, count: Int(reaction.count), isSelected: reaction.isSelected))
    }
    if reactions.count >= (post.maxReactionCount ?? newsReactionPicker2k17DefaultMaxReactionCount) {
        return items
    }

    let builtin = availableReactions?.reactions ?? []
    let allowed: [MessageReaction.Reaction]
    switch post.allowedReactions {
    case .all, .none:
        allowed = builtin.filter { $0.isEnabled }.map { $0.value }
    case let .limited(list):
        // A built-in reaction Telegram has turned off is not offered (its chat leaves it out too).
        allowed = list.filter { reaction in
            if case .builtin = reaction, let item = builtin.first(where: { $0.value == reaction }) {
                return item.isEnabled
            }
            return true
        }
    case .empty:
        allowed = []
    }
    for reaction in allowed {
        if case .stars = reaction {
            continue
        }
        if !seen.insert(reaction).inserted {
            continue
        }
        items.append(NewsReactionPickerItem2k17(reaction: reaction, count: nil, isSelected: false))
    }
    if items.isEmpty && post.allowedReactions == nil {
        // Telegram's built-in reactions are not stored yet: the heart the 2к17 likes put everywhere.
        items.append(NewsReactionPickerItem2k17(reaction: .builtin("\u{2764}"), count: nil, isSelected: false))
    }
    return items
}

/// `value` drawn as an emoji: a character whose default look is text (❤, ☺, ♂) gets the emoji variation selector, as
/// Telegram's built-in reactions name them without it.
private func newsReactionPicker2k17Emoji(_ value: String) -> String {
    let variationSelector: Unicode.Scalar = "\u{FE0F}"
    var scalars = String.UnicodeScalarView()
    let source = Array(value.unicodeScalars)
    for (index, scalar) in source.enumerated() {
        scalars.append(scalar)
        if scalar.value >= 0x80 && scalar.properties.isEmoji && !scalar.properties.isEmojiPresentation {
            let next = index + 1 < source.count ? source[index + 1] : nil
            if next != variationSelector && next?.properties.isEmojiModifier != true {
                scalars.append(variationSelector)
            }
        }
    }
    return String(scalars)
}

/// The popup's colours for `theme`: night for a dark theme, day otherwise.
private func newsReactionPicker2k17Colors(theme: PresentationTheme) -> Tokens2k17.NewsFeed.Reactions.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.NewsFeed.Reactions.night : Tokens2k17.NewsFeed.Reactions.day
}

/// The popup over the dimmed screen. The host sets its frame (the feed's area) and the heart's frame in it; it lays the
/// popup out itself, comes in with `animateIn`, and goes (removing itself) after a choice, a tap outside the popup or
/// `dismiss`.
final class NewsReactionPicker2k17View: UIView {
    private let context: AccountContext
    private let items: [NewsReactionPickerItem2k17]
    private let colors: Tokens2k17.NewsFeed.Reactions.Colors

    private let popupView: UIView
    private let scrollView: NewsReactionPicker2k17ScrollView
    private var chips: [NewsReactionChip2k17View] = []
    private let filesDisposable = MetaDisposable()

    /// The heart's frame in the view, and the space the popup keeps clear of: the safe insets at the sides, the tab bar
    /// at the bottom.
    private var anchor = CGRect()
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    private var bottomInset: CGFloat = 0.0
    private var isDismissing = false

    /// A reaction was chosen: the account's reaction from now on, or nil for its own taken back. The popup goes by itself.
    var selected: ((MessageReaction.Reaction?) -> Void)?
    /// The popup went (after its animation).
    var dismissed: (() -> Void)?

    init(context: AccountContext, items: [NewsReactionPickerItem2k17], presentationData: PresentationData) {
        self.context = context
        self.items = items
        self.colors = newsReactionPicker2k17Colors(theme: presentationData.theme)
        let tokens = Tokens2k17.NewsFeed.Reactions.self
        let strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        let cardStrings = NewsPostCard2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        self.popupView = UIView()
        self.popupView.backgroundColor = self.colors.background
        self.popupView.layer.cornerRadius = tokens.popupCornerRadius
        self.popupView.layer.borderColor = self.colors.border.cgColor
        self.popupView.layer.borderWidth = self.colors.border.cgColor.alpha > 0.0 ? UIScreenPixel : 0.0
        self.popupView.layer.shadowColor = UIColor.black.cgColor
        self.popupView.layer.shadowOpacity = self.colors.shadowOpacity
        self.popupView.layer.shadowRadius = tokens.shadowRadius
        self.popupView.layer.shadowOffset = CGSize(width: 0.0, height: tokens.shadowOffset)
        self.popupView.accessibilityLabel = strings.reactions
        self.popupView.accessibilityContainerType = .semanticGroup

        self.scrollView = NewsReactionPicker2k17ScrollView()
        self.scrollView.layer.cornerRadius = tokens.popupCornerRadius
        self.scrollView.clipsToBounds = true
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.alwaysBounceHorizontal = false
        self.scrollView.alwaysBounceVertical = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.scrollsToTop = false
        // A chip highlights at once; a drag that starts on one scrolls the row (NewsReactionPicker2k17ScrollView).
        self.scrollView.delaysContentTouches = false
        self.scrollView.backgroundColor = self.colors.background

        super.init(frame: CGRect())

        // The dim is drawn: a layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and
        // touch delivery"), and a tap on it closes the popup.
        self.backgroundColor = self.colors.dim
        self.accessibilityViewIsModal = true

        self.addSubview(self.popupView)
        self.popupView.addSubview(self.scrollView)

        var customFileIds: [Int64] = []
        for item in items {
            let chip = NewsReactionChip2k17View(item: item, colors: self.colors, countText: item.count.map { cardStrings.counter($0) }, fallbackLabel: strings.reaction)
            chip.pressed = { [weak self] in
                self?.chipPressed(item)
            }
            self.scrollView.addSubview(chip)
            self.chips.append(chip)
            if case let .custom(fileId) = item.reaction {
                customFileIds.append(fileId)
            }
        }
        if !customFileIds.isEmpty {
            // The custom emoji's files: stored ones at once, the others from the server.
            self.filesDisposable.set((context.engine.stickers.resolveInlineStickers(fileIds: customFileIds)
            |> deliverOnMainQueue).start(next: { [weak self] files in
                guard let self else {
                    return
                }
                for chip in self.chips {
                    if case let .custom(fileId) = chip.item.reaction, let file = files[fileId] {
                        chip.update(context: self.context, file: file)
                    }
                }
            }))
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.filesDisposable.dispose()
    }

    /// The heart's frame in the view and the space to keep clear of, for the popup's place.
    func update(anchor: CGRect, leftInset: CGFloat, rightInset: CGFloat, bottomInset: CGFloat) {
        self.anchor = anchor
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.bottomInset = bottomInset
        self.setNeedsLayout()
    }

    /// The chips' widths, in the items' order.
    private func chipWidths() -> [CGFloat] {
        return self.chips.map { $0.width }
    }

    /// The popup's frame: over the heart (its first emoji over the heart's glyph), under it when there is no room above,
    /// within the screen's margins; as wide as its chips, at most the screen's width less the margins.
    private func popupFrame() -> CGRect {
        let tokens = Tokens2k17.NewsFeed.Reactions.self
        let size = self.bounds.size
        let widths = self.chipWidths()
        let contentWidth = widths.reduce(0.0, +) + tokens.chipSpacing * CGFloat(max(0, widths.count - 1)) + tokens.popupInset * 2.0
        let minX = self.leftInset + tokens.screenMargin
        let maxX = size.width - self.rightInset - tokens.screenMargin
        let width = max(0.0, min(contentWidth, maxX - minX))
        let height = tokens.popupHeight

        let heartCenterX = self.anchor.minX + Tokens2k17.Profile.Post.footerGlyphLeft + Tokens2k17.Profile.Post.footerGlyphSize / 2.0
        let firstEmojiCenter = tokens.popupInset + (self.chips.first?.emojiCenterX ?? tokens.emojiChipWidth / 2.0)
        let x = max(minX, min(maxX - width, heartCenterX - firstEmojiCenter))

        let above = self.anchor.minY - tokens.popupSpacing - height
        let below = self.anchor.maxY + tokens.popupSpacing
        let y: CGFloat
        if above >= tokens.screenMargin {
            y = above
        } else if below + height <= size.height - self.bottomInset - tokens.screenMargin {
            y = below
        } else {
            y = max(tokens.screenMargin, above)
        }
        return CGRect(x: floorToScreenPixels(x), y: floorToScreenPixels(y), width: width, height: height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.NewsFeed.Reactions.self
        let frame = self.popupFrame()
        // Bounds and centre: the popup may be scaled while it comes in.
        self.popupView.bounds = CGRect(origin: CGPoint(), size: frame.size)
        self.popupView.center = CGPoint(x: frame.midX, y: frame.midY)
        self.popupView.layer.shadowPath = UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: frame.size), cornerRadius: tokens.popupCornerRadius).cgPath
        self.scrollView.frame = CGRect(origin: CGPoint(), size: frame.size)

        var x = tokens.popupInset
        for chip in self.chips {
            chip.frame = CGRect(x: x, y: floorToScreenPixels((frame.height - tokens.chipHeight) / 2.0), width: chip.width, height: tokens.chipHeight)
            x += chip.width + tokens.chipSpacing
        }
        let contentWidth = self.chips.isEmpty ? tokens.popupInset * 2.0 : x - tokens.chipSpacing + tokens.popupInset
        self.scrollView.contentSize = CGSize(width: contentWidth, height: frame.height)
    }

    /// The popup comes out of the heart, the dim fades in.
    func animateIn() {
        self.layoutIfNeeded()
        let tokens = Tokens2k17.NewsFeed.Reactions.self
        let dim = self.colors.dim
        self.backgroundColor = UIColor.clear
        self.popupView.alpha = 0.0
        self.popupView.transform = self.collapsedTransform()
        UIView.animate(withDuration: tokens.animationDuration, delay: 0.0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.backgroundColor = dim
            self.popupView.alpha = 1.0
            self.popupView.transform = .identity
        })
        if let first = self.chips.first {
            UIAccessibility.post(notification: .screenChanged, argument: first)
        }
    }

    /// The popup goes back into the heart and the dim fades; the view removes itself then.
    func dismiss(animated: Bool) {
        if self.isDismissing {
            return
        }
        self.isDismissing = true
        self.isUserInteractionEnabled = false
        self.filesDisposable.set(nil)
        if !animated {
            self.didDismiss()
            return
        }
        UIView.animate(withDuration: Tokens2k17.NewsFeed.Reactions.dismissDuration, delay: 0.0, options: [.beginFromCurrentState, .curveEaseIn], animations: {
            self.backgroundColor = UIColor.clear
            self.popupView.alpha = 0.0
            self.popupView.transform = self.collapsedTransform()
        }, completion: { [weak self] _ in
            self?.didDismiss()
        })
    }

    private func didDismiss() {
        self.removeFromSuperview()
        self.dismissed?()
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    /// The popup scaled down about the heart's glyph.
    private func collapsedTransform() -> CGAffineTransform {
        let scale = Tokens2k17.NewsFeed.Reactions.appearScale
        let center = self.popupView.center
        let heart = CGPoint(x: self.anchor.minX + Tokens2k17.Profile.Post.footerGlyphLeft + Tokens2k17.Profile.Post.footerGlyphSize / 2.0, y: self.anchor.midY)
        return CGAffineTransform(translationX: (heart.x - center.x) * (1.0 - scale), y: (heart.y - center.y) * (1.0 - scale)).scaledBy(x: scale, y: scale)
    }

    private func chipPressed(_ item: NewsReactionPickerItem2k17) {
        if self.isDismissing {
            return
        }
        // The account's own taken back, or the one chosen in its place.
        self.selected?(item.isSelected ? nil : item.reaction)
        self.dismiss(animated: true)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // A touch on the dim (the popup's chips take their own): the popup goes.
        if let touch = touches.first, !self.popupView.frame.contains(touch.location(in: self)) {
            self.dismiss(animated: true)
            return
        }
        super.touchesBegan(touches, with: event)
    }

    override func accessibilityPerformEscape() -> Bool {
        self.dismiss(animated: true)
        return true
    }
}

/// The popup's row. A drag that starts on a chip scrolls the row: the chip's touch is cancelled, whereas a plain
/// UIScrollView leaves controls their touches.
private final class NewsReactionPicker2k17ScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// A reaction in the popup: its emoji, and the count after it for one on the post; the account's own on the reference's
/// light blue. It dims while pressed.
private final class NewsReactionChip2k17View: UIControl {
    let item: NewsReactionPickerItem2k17
    /// Its width, from its count's.
    let width: CGFloat
    /// The emoji's centre from the chip's left edge.
    let emojiCenterX: CGFloat

    private let colors: Tokens2k17.NewsFeed.Reactions.Colors
    private let emojiLabel: UILabel?
    private let customView: NewsReactionCustomEmoji2k17View?
    private let countLabel: UILabel?
    private let fallbackLabel: String

    var pressed: (() -> Void)?

    init(item: NewsReactionPickerItem2k17, colors: Tokens2k17.NewsFeed.Reactions.Colors, countText: String?, fallbackLabel: String) {
        let tokens = Tokens2k17.NewsFeed.Reactions.self
        self.item = item
        self.colors = colors
        self.fallbackLabel = fallbackLabel

        if let countText {
            let countWidth = ceil((countText as NSString).size(withAttributes: [.font: tokens.countFont]).width)
            self.width = tokens.countChipLeftInset + tokens.emojiSize + tokens.countSpacing + countWidth + tokens.countChipRightInset
            self.emojiCenterX = tokens.countChipLeftInset + tokens.emojiSize / 2.0
            let countLabel = UILabel()
            countLabel.font = tokens.countFont
            countLabel.text = countText
            countLabel.textColor = item.isSelected ? colors.selectedCount : colors.count
            countLabel.isUserInteractionEnabled = false
            self.countLabel = countLabel
        } else {
            self.width = tokens.emojiChipWidth
            self.emojiCenterX = tokens.emojiChipWidth / 2.0
            self.countLabel = nil
        }

        switch item.reaction {
        case let .builtin(value):
            let emojiLabel = UILabel()
            emojiLabel.font = tokens.emojiFont
            emojiLabel.textAlignment = .center
            emojiLabel.text = newsReactionPicker2k17Emoji(value)
            emojiLabel.isUserInteractionEnabled = false
            self.emojiLabel = emojiLabel
            self.customView = nil
        case .custom, .stars:
            self.emojiLabel = nil
            let customView = NewsReactionCustomEmoji2k17View(placeholderColor: colors.placeholder)
            customView.isUserInteractionEnabled = false
            self.customView = customView
        }

        super.init(frame: CGRect())

        // Drawn all over (the popup's colour, or the light blue): all of the chip takes touches.
        self.backgroundColor = item.isSelected ? colors.selectedBackground : colors.background
        self.layer.cornerRadius = tokens.chipHeight / 2.0
        if let emojiLabel = self.emojiLabel {
            self.addSubview(emojiLabel)
        }
        if let customView = self.customView {
            self.addSubview(customView)
        }
        if let countLabel = self.countLabel {
            self.addSubview(countLabel)
        }

        self.isAccessibilityElement = true
        self.accessibilityTraits = item.isSelected ? [.button, .selected] : .button
        self.accessibilityValue = countText
        self.updateAccessibilityLabel(alt: nil)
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
            let background = self.item.isSelected ? self.colors.selectedBackground : self.colors.background
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.backgroundColor = self.item.isSelected ? background : self.colors.highlightedBackground
                for view in self.subviews {
                    view.alpha = Tokens2k17.More.highlightedAlpha
                }
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.backgroundColor = background
                    for view in self.subviews {
                        view.alpha = 1.0
                    }
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    /// A custom emoji's file, once resolved.
    func update(context: AccountContext, file: TelegramMediaFile) {
        guard let customView = self.customView else {
            return
        }
        customView.update(context: context, file: file)
        self.updateAccessibilityLabel(alt: customView.alt)
    }

    private func updateAccessibilityLabel(alt: String?) {
        switch self.item.reaction {
        case let .builtin(value):
            self.accessibilityLabel = value
        case .custom, .stars:
            self.accessibilityLabel = alt ?? self.fallbackLabel
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.NewsFeed.Reactions.self
        let size = self.bounds.size
        let emojiFrame = CGRect(x: self.emojiCenterX - tokens.emojiSize / 2.0, y: floorToScreenPixels((size.height - tokens.emojiSize) / 2.0), width: tokens.emojiSize, height: tokens.emojiSize)
        self.emojiLabel?.frame = emojiFrame
        self.customView?.frame = emojiFrame
        if let countLabel = self.countLabel {
            let countX = emojiFrame.maxX + tokens.countSpacing
            countLabel.frame = CGRect(x: countX, y: 0.0, width: max(0.0, size.width - countX - tokens.countChipRightInset), height: size.height)
        }
    }
}

/// A custom emoji reaction: its animation (a Lottie or a video sticker), played once as it comes on screen and kept on
/// its last frame, as the 2к17 gifts' stickers (ProfileGiftsScreen2k17); a still emoji's text in its place; a round grey
/// placeholder until the file is in. Its file is fetched as Telegram's gift tiles fetch theirs.
private final class NewsReactionCustomEmoji2k17View: UIView {
    private let placeholderColor: UIColor
    private var animationNode: DefaultAnimatedStickerNodeImpl?
    private let altLabel: UILabel
    private var fileId: Int64?
    private let fetchDisposable = MetaDisposable()
    /// The emoji the file stands for, once it is in.
    private(set) var alt: String?

    init(placeholderColor: UIColor) {
        self.placeholderColor = placeholderColor
        self.altLabel = UILabel()
        self.altLabel.font = Tokens2k17.NewsFeed.Reactions.emojiFont
        self.altLabel.textAlignment = .center
        self.altLabel.isHidden = true

        super.init(frame: CGRect())

        self.backgroundColor = placeholderColor
        self.addSubview(self.altLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.fetchDisposable.dispose()
    }

    func update(context: AccountContext, file: TelegramMediaFile) {
        if self.fileId == file.fileId.id {
            return
        }
        self.fileId = file.fileId.id
        for attribute in file.attributes {
            if case let .CustomEmoji(_, _, alt, _) = attribute, !alt.isEmpty {
                self.alt = alt
            }
        }
        self.backgroundColor = nil
        self.animationNode?.view.removeFromSuperview()
        self.animationNode = nil

        let isVideo = file.isVideoSticker || file.isVideoEmoji
        if file.isAnimatedSticker || file.mimeType == "application/x-tgsticker" || isVideo {
            self.altLabel.isHidden = true
            let animationNode = DefaultAnimatedStickerNodeImpl()
            animationNode.isUserInteractionEnabled = false
            let side = Int(Tokens2k17.NewsFeed.Reactions.emojiSize * UIScreenScale)
            animationNode.setup(source: AnimatedStickerResourceSource(account: context.account, resource: file.resource, isVideo: isVideo), width: side, height: side, playbackMode: .once, mode: .direct(cachePathPrefix: nil))
            self.addSubview(animationNode.view)
            self.animationNode = animationNode
            animationNode.visibility = self.window != nil
            self.fetchDisposable.set(freeMediaFileResourceInteractiveFetched(account: context.account, userLocation: .other, fileReference: .standalone(media: file), resource: file.resource).start())
        } else {
            // A still custom emoji: the emoji it stands for.
            self.fetchDisposable.set(nil)
            self.altLabel.text = self.alt.map { newsReactionPicker2k17Emoji($0) }
            self.altLabel.isHidden = false
        }
        self.setNeedsLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        self.animationNode?.visibility = self.window != nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        self.layer.cornerRadius = bounds.height / 2.0
        self.altLabel.frame = bounds
        if let animationNode = self.animationNode {
            animationNode.frame = bounds
            animationNode.updateLayout(size: bounds.size)
        }
    }
}
