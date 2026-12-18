import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode
import LocalizedPeerData

// OldGram: the stories row at the head of the News tab (NewsScreen2k17), as the reference drew it in 2017: the camera's
// blue circle ("История") first, then a column per peer with stories (NewsStories2k17, the news' or the archive's): its
// round avatar and under it its first name (a channel's title), or «Вы» for the account's own. An unseen story has a
// blue ring around its avatar, a gap in the block's white between them, and its name in the same blue; a seen one has
// neither, its name grey. The row scrolls sideways when it does not fit. Metrics and colours are in Tokens2k17.News.
final class NewsStoriesView2k17: UIView {
    private let scrollView: UIScrollView
    private let cameraItemView: NewsStoryItemView2k17
    private var storyItemViews: [NewsStoryItemView2k17] = []
    private var stories: [NewsStory2k17] = []

    /// The camera's circle.
    var cameraPressed: (() -> Void)?
    /// A peer's column.
    var storyPressed: ((NewsStory2k17) -> Void)?

    private var currentLayout: (size: CGSize, leftInset: CGFloat, rightInset: CGFloat)?

    override init(frame: CGRect) {
        self.scrollView = UIScrollView()
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.alwaysBounceHorizontal = true
        self.scrollView.alwaysBounceVertical = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.scrollsToTop = false
        // A drag that starts on a column scrolls the row too: the column's touch is cancelled.
        self.scrollView.canCancelContentTouches = true
        self.scrollView.delaysContentTouches = true

        self.cameraItemView = NewsStoryItemView2k17(isCamera: true)

        super.init(frame: frame)

        self.addSubview(self.scrollView)
        self.scrollView.addSubview(self.cameraItemView)
        self.cameraItemView.addTarget(self, action: #selector(self.cameraTouchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func cameraTouchUpInside() {
        self.cameraPressed?()
    }

    @objc private func storyTouchUpInside(_ sender: NewsStoryItemView2k17) {
        guard let index = self.storyItemViews.firstIndex(where: { $0 === sender }), index < self.stories.count else {
            return
        }
        self.storyPressed?(self.stories[index])
    }

    /// The columns, their colours and texts. A column's view is kept for the same place in the row.
    func update(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.News.Colors, strings: NewsScreen2k17Strings, stories: [NewsStory2k17]) {
        self.stories = stories
        // The row's own background, the block's: a drag that starts between the columns scrolls the row too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = colors.more.itemBackground
        self.scrollView.backgroundColor = colors.more.itemBackground

        self.cameraItemView.updateCamera(colors: colors, title: strings.story, accessibilityLabel: strings.camera)

        while self.storyItemViews.count > stories.count {
            self.storyItemViews.removeLast().removeFromSuperview()
        }
        while self.storyItemViews.count < stories.count {
            let itemView = NewsStoryItemView2k17(isCamera: false)
            itemView.addTarget(self, action: #selector(self.storyTouchUpInside(_:)), for: .touchUpInside)
            self.scrollView.addSubview(itemView)
            self.storyItemViews.append(itemView)
        }
        for (index, story) in stories.enumerated() {
            let title = story.isAccount ? strings.myStory : story.peer.compactDisplayTitle
            self.storyItemViews[index].updateStory(context: context, theme: theme, colors: colors, peer: story.peer, title: title, hasUnseen: story.hasUnseen, unseenText: strings.unseen)
        }

        if let currentLayout = self.currentLayout {
            self.updateLayout(size: currentLayout.size, leftInset: currentLayout.leftInset, rightInset: currentLayout.rightInset)
        }
    }

    /// The columns for a row `size` big, the first storiesLeftInset after the left safe edge.
    func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat) {
        self.currentLayout = (size, leftInset, rightInset)

        self.scrollView.frame = CGRect(origin: CGPoint(), size: size)
        let itemWidth = Tokens2k17.News.storyItemWidth
        var x = leftInset + Tokens2k17.News.storiesLeftInset
        self.cameraItemView.frame = CGRect(x: x, y: 0.0, width: itemWidth, height: size.height)
        self.cameraItemView.updateLayout()
        x += itemWidth
        for itemView in self.storyItemViews {
            itemView.frame = CGRect(x: x, y: 0.0, width: itemWidth, height: size.height)
            itemView.updateLayout()
            x += itemWidth
        }
        let contentSize = CGSize(width: max(size.width, x + Tokens2k17.News.storiesLeftInset + rightInset), height: size.height)
        if self.scrollView.contentSize != contentSize {
            self.scrollView.contentSize = contentSize
            let maxOffsetX = max(0.0, contentSize.width - size.width)
            if self.scrollView.contentOffset.x > maxOffsetX {
                self.scrollView.contentOffset = CGPoint(x: maxOffsetX, y: 0.0)
            }
        }
    }

    /// The row back at its start (another feed's row, the title menu's choice).
    func scrollToStart() {
        self.scrollView.setContentOffset(CGPoint(), animated: false)
    }

    /// The avatar of `peerId`'s column, where the story viewer opens from and closes to; nil when the peer has no
    /// column. With `scrollIntoView` the row first scrolls so that the column is on screen.
    func avatarView(peerId: EnginePeer.Id, scrollIntoView: Bool) -> UIView? {
        guard let index = self.stories.firstIndex(where: { $0.peer.id == peerId }), index < self.storyItemViews.count else {
            return nil
        }
        let itemView = self.storyItemViews[index]
        if scrollIntoView {
            self.scrollView.scrollRectToVisible(itemView.frame, animated: false)
        }
        return itemView.avatarView
    }

    /// The camera's circle, where the story camera opens from.
    var cameraView: UIView {
        return self.cameraItemView.avatarView
    }
}

/// A column of the stories row: the camera's circle or a peer's avatar (with the ring of an unseen story), the name
/// under it. It dims while pressed.
final class NewsStoryItemView2k17: UIControl {
    private let isCamera: Bool
    /// The camera's circle and glyph (the camera's column).
    private let cameraCircleView: UIView
    private let cameraGlyphView: UIImageView
    /// The peer's avatar (a peer's column).
    private let avatarNode: AvatarNode
    /// An unseen story's ring.
    private let ringLayer: CAShapeLayer
    private let nameLabel: UILabel

    init(isCamera: Bool) {
        self.isCamera = isCamera

        self.cameraCircleView = UIView()
        self.cameraCircleView.isUserInteractionEnabled = false
        self.cameraCircleView.clipsToBounds = true
        self.cameraCircleView.layer.cornerRadius = Tokens2k17.News.storyAvatarSize / 2.0
        self.cameraGlyphView = UIImageView()
        self.cameraGlyphView.isUserInteractionEnabled = false

        // The placeholder's initials, in the proportion Friends' 40 pt avatars have theirs (16 pt).
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 22.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.ringLayer = CAShapeLayer()
        self.ringLayer.fillColor = nil
        self.ringLayer.lineWidth = Tokens2k17.News.storyRingWidth
        self.ringLayer.isHidden = true

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.News.storyNameFont
        self.nameLabel.textAlignment = .center
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        if isCamera {
            self.addSubview(self.cameraCircleView)
            self.cameraCircleView.addSubview(self.cameraGlyphView)
        } else {
            self.addSubview(self.avatarNode.view)
            self.layer.addSublayer(self.ringLayer)
        }
        self.addSubview(self.nameLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // The column dims at once and comes back when the finger lifts.
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.News.storyHighlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }

    /// The avatar's view: the camera's circle, or the peer's avatar.
    var avatarView: UIView {
        return self.isCamera ? self.cameraCircleView : self.avatarNode.view
    }

    func updateCamera(colors: Tokens2k17.News.Colors, title: String, accessibilityLabel: String) {
        // The column's own background, the block's: all of it gets touches, not only the circle and the name.
        self.backgroundColor = colors.more.itemBackground
        self.cameraCircleView.backgroundColor = colors.accent
        self.cameraGlyphView.image = NewsIcon2k17.camera(size: Tokens2k17.News.storyCameraSize, color: colors.cameraGlyph)
        self.nameLabel.textColor = colors.seenName
        self.nameLabel.text = title
        self.accessibilityLabel = accessibilityLabel
        self.setNeedsLayout()
    }

    func updateStory(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.News.Colors, peer: EnginePeer, title: String, hasUnseen: Bool, unseenText: String) {
        self.backgroundColor = colors.more.itemBackground
        let avatarSize = Tokens2k17.News.storyAvatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
        self.ringLayer.strokeColor = colors.accent.cgColor
        self.ringLayer.isHidden = !hasUnseen
        self.nameLabel.textColor = hasUnseen ? colors.accent : colors.seenName
        self.nameLabel.text = title
        self.accessibilityLabel = hasUnseen ? title + ", " + unseenText : title
        self.setNeedsLayout()
    }

    func updateLayout() {
        let size = self.bounds.size
        let avatarSize = Tokens2k17.News.storyAvatarSize
        let avatarFrame = CGRect(x: floorToScreenPixels((size.width - avatarSize) / 2.0), y: Tokens2k17.News.storyAvatarTop, width: avatarSize, height: avatarSize)
        if self.isCamera {
            self.cameraCircleView.frame = avatarFrame
            let glyphSize = Tokens2k17.News.storyCameraSize
            self.cameraGlyphView.frame = CGRect(x: floorToScreenPixels((avatarSize - glyphSize) / 2.0), y: floorToScreenPixels((avatarSize - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
        } else {
            self.avatarNode.frame = avatarFrame
            // The ring's line runs storyRingGap + storyRingWidth / 2 outside the avatar.
            let ringRadius = avatarSize / 2.0 + Tokens2k17.News.storyRingGap + Tokens2k17.News.storyRingWidth / 2.0
            let ringFrame = CGRect(x: avatarFrame.midX - ringRadius, y: avatarFrame.midY - ringRadius, width: ringRadius * 2.0, height: ringRadius * 2.0)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.ringLayer.frame = ringFrame
            self.ringLayer.path = CGPath(ellipseIn: CGRect(origin: CGPoint(), size: ringFrame.size), transform: nil)
            CATransaction.commit()
        }
        let inset = Tokens2k17.News.storyNameHorizontalInset
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.News.storyNameFont, x: inset, baseline: Tokens2k17.News.storyNameBaseline, maxX: size.width - inset)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.updateLayout()
    }
}
