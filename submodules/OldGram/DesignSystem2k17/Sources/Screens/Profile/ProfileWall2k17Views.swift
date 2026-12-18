import Foundation
import UIKit
import CoreText
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AvatarNode
import DirectMediaImageCache
import UIKitRuntimeUtils

// OldGram: the wall of the 2к17 page of a person (ProfileScreen2k17), under its header block, as the reference app of
// 2018 drew it: the filter block (the blue archive row on the account's own page, the pills; the reference's compose
// pencil on another person's wall is left out, as there is no writing on another person's wall in Telegram), then
// each post as a white card (the author's avatar, name and date, "•••", the text, the picture across the card, the footer
// of likes, shares and views), then the number of posts on the grey under the last one. Telegram has no wall:
// a post is a story the person posted to their profile (ProfilePost2k17), the pills are the story albums. The
// reference's comment button is left out of the footer: a story has no comments (a reply to it is a private message).
// Metrics and colours are in Tokens2k17.Profile.Wall and Tokens2k17.Profile.Post, the glyphs in ProfileIcon2k17.

/// Transparent contents for a control that draws nothing itself, so that all of it gets touches: a layer that renders
/// nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
private let profileWall2k17TransparentContents: CGImage? = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
    context.clear(CGRect(origin: CGPoint(), size: size))
})?.cgImage

/// `text`'s width in `font`, rounded up to a whole point, as the reference sized its pills, labels and badges.
private func profileWall2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

// MARK: - Filter block

/// The wall's white filter block: the archive row (if any) and the pills (horizontal scroll if they do not fit).
/// Hairlines along its top and bottom edges inside it.
final class ProfileWallFilter2k17View: UIView {
    private let archiveRow: ProfileWallArchiveRow2k17
    private let pillsScrollView: ProfileWallPillsScrollView2k17
    private var pillButtons: [ProfileWallPill2k17Button] = []
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    /// The last update's; nil before it.
    private var model: ProfileWallFilter2k17Model?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    /// The selected pill changed: the next layout scrolls the pills to it, in case it is off the edge.
    private var scrollsToSelectedPill = false

    /// A tap on the archive row.
    var archivePressed: (() -> Void)?
    /// A tap on a pill that is not the selected one, with its album (nil for all the posts).
    var pillPressed: ((Int64?) -> Void)?

    init() {
        self.archiveRow = ProfileWallArchiveRow2k17()

        self.pillsScrollView = ProfileWallPillsScrollView2k17()
        self.pillsScrollView.showsHorizontalScrollIndicator = false
        self.pillsScrollView.showsVerticalScrollIndicator = false
        self.pillsScrollView.alwaysBounceVertical = false
        self.pillsScrollView.contentInsetAdjustmentBehavior = .never
        // The page's list is the one a tap on the status bar scrolls to the top: iOS does it only when a single scroll
        // view on screen allows it.
        self.pillsScrollView.scrollsToTop = false

        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.archiveRow)
        self.addSubview(self.pillsScrollView)
        // The hairlines over the rows, so that a pressed row's grey does not hide them.
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.archiveRow.pressed = { [weak self] in
            self?.archivePressed?()
        }    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The block's height: the archive row's (when there is one) and the pills' part's, the hairlines inside them.
    static func height(model: ProfileWallFilter2k17Model) -> CGFloat {
        let archiveHeight: CGFloat = model.archiveTitle != nil ? Tokens2k17.Profile.Wall.postponedHeight : 0.0
        return archiveHeight + Tokens2k17.Profile.Wall.filterHeight
    }

    func update(model: ProfileWallFilter2k17Model, colors: Tokens2k17.Profile.Colors, strings: ProfileScreen2k17Strings, leftInset: CGFloat, rightInset: CGFloat) {
        if let previousModel = self.model, previousModel.selectedAlbumId != model.selectedAlbumId {
            self.scrollsToSelectedPill = true
        }
        self.model = model
        self.leftInset = leftInset
        self.rightInset = rightInset

        self.backgroundColor = colors.blockBackground
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator

        if let archiveTitle = model.archiveTitle {
            self.archiveRow.isHidden = false
            self.archiveRow.update(title: archiveTitle, colors: colors)
        } else {
            self.archiveRow.isHidden = true
        }

        // The pills' gaps are the block's white too, so that a drag that starts between two pills scrolls them.
        self.pillsScrollView.backgroundColor = colors.blockBackground
        while self.pillButtons.count < model.pills.count {
            let pillButton = ProfileWallPill2k17Button()
            pillButton.pressed = { [weak self] albumId in
                guard let self, let model = self.model else {
                    return
                }
                if albumId == model.selectedAlbumId {
                    return
                }
                self.pillPressed?(albumId)
            }
            self.pillsScrollView.addSubview(pillButton)
            self.pillButtons.append(pillButton)
        }
        while self.pillButtons.count > model.pills.count {
            self.pillButtons.removeLast().removeFromSuperview()
        }
        for (pillButton, pill) in zip(self.pillButtons, model.pills) {
            pillButton.update(pill: pill, isSelected: pill.albumId == model.selectedAlbumId, colors: colors)
        }

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let model = self.model else {
            return
        }
        let size = self.bounds.size
        let leftInset = self.leftInset
        let rightInset = self.rightInset

        var pillsTop: CGFloat = 0.0
        if !self.archiveRow.isHidden {
            let rowHeight = Tokens2k17.Profile.Wall.postponedHeight
            self.archiveRow.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: rowHeight)
            self.archiveRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            pillsTop = rowHeight
        }

        // The pills scroll in the part's whole width, above its bottom hairline.
        let scrollFrame = CGRect(x: 0.0, y: pillsTop, width: size.width, height: max(0.0, Tokens2k17.Profile.Wall.filterHeight - UIScreenPixel))
        if self.pillsScrollView.frame != scrollFrame {
            self.pillsScrollView.frame = scrollFrame
        }

        var pillX = leftInset + Tokens2k17.Profile.Wall.pillsLeft
        var selectedPillFrame: CGRect?
        for (index, pillButton) in self.pillButtons.enumerated() {
            if index != 0 {
                pillX += Tokens2k17.Profile.Wall.pillSpacing
            }
            let pillFrame = CGRect(x: pillX, y: Tokens2k17.Profile.Wall.pillTop, width: pillButton.width, height: Tokens2k17.Profile.Wall.pillHeight)
            pillButton.frame = pillFrame
            if index < model.pills.count, model.pills[index].albumId == model.selectedAlbumId {
                selectedPillFrame = pillFrame
            }
            pillX = pillFrame.maxX
        }
        // The last pill keeps the first one's space from the end, and the safe inset.
        let contentWidth = pillX + Tokens2k17.Profile.Wall.pillsLeft + rightInset
        let contentSize = CGSize(width: contentWidth, height: scrollFrame.height)
        if self.pillsScrollView.contentSize != contentSize {
            self.pillsScrollView.contentSize = contentSize
            let maxOffsetX = max(0.0, contentSize.width - scrollFrame.width)
            if self.pillsScrollView.contentOffset.x > maxOffsetX {
                self.pillsScrollView.contentOffset = CGPoint(x: maxOffsetX, y: 0.0)
            }
        }
        if self.scrollsToSelectedPill {
            self.scrollsToSelectedPill = false
            if let selectedPillFrame {
                self.pillsScrollView.scrollRectToVisible(selectedPillFrame.insetBy(dx: -Tokens2k17.Profile.Wall.pillsLeft, dy: 0.0), animated: true)
            }
        }

        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

/// The pills' row: a drag that starts on a pill scrolls the row too (the pill's touch is cancelled), whereas a plain
/// UIScrollView leaves controls their touches.
private final class ProfileWallPillsScrollView2k17: UIScrollView {
    override init(frame: CGRect) {
        super.init(frame: frame)

        // A drag to the right scrolls the row back to its start before the navigation's swipe back can begin.
        self.disablesInteractiveTransitionGestureRecognizerNow = { [weak self] in
            guard let self else {
                return false
            }
            return self.contentOffset.x > 0.0
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// The archive row on top of the filter block of the account's own page (the reference's "3 отложенных записи"): the
/// blue title and More's chevron, the hairline along its bottom from the title's left edge. Grey while pressed, as the
/// table cells of the time were.
private final class ProfileWallArchiveRow2k17: UIControl {
    private let titleLabel: UILabel
    private let chevronView: UIImageView
    private let separatorView: UIView

    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.Profile.Colors?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Wall.postponedFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.chevronView)
        self.addSubview(self.separatorView)

        // It draws its own background (the block's colour), so that all of it gets touches.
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
            // Grey at once under the finger; the grey fades when it lifts.
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.blockBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, colors: Tokens2k17.Profile.Colors) {
        self.colors = colors
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.accent
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.separatorView.backgroundColor = colors.separator
        self.updateBackground(animated: false)
        self.accessibilityLabel = title
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the
    /// hairline under it runs to its right edge.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size

        let chevronFrame = moreScreen2k17ChevronFrame(rowWidth: size.width, rowHeight: size.height, rightInset: rightInset)
        self.chevronView.frame = chevronFrame

        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Wall.postponedFont, x: leftInset + Tokens2k17.Profile.Wall.postponedLeft, baseline: Tokens2k17.Profile.Wall.postponedBaseline, maxX: chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing)

        let separatorX = leftInset + Tokens2k17.Profile.Wall.postponedSeparatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}

/// A filter pill: a capsule as wide as its title plus the padding, filled when it is selected, the block's white
/// otherwise (which also lets all of it get touches). Its title dims while it is pressed, as the bar buttons do.
private final class ProfileWallPill2k17Button: UIControl {
    private let titleLabel: UILabel

    /// The pill's album, nil for all the posts.
    private(set) var albumId: Int64?
    /// The pill's width for its title: the parent places it.
    private(set) var width: CGFloat = 0.0

    var pressed: ((Int64?) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Wall.pillFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.cornerRadius = Tokens2k17.Profile.Wall.pillCornerRadius
        self.addSubview(self.titleLabel)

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
                self.titleLabel.layer.removeAllAnimations()
                self.titleLabel.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.titleLabel.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?(self.albumId)
    }

    func update(pill: ProfileWallPill2k17, isSelected: Bool, colors: Tokens2k17.Profile.Colors) {
        self.albumId = pill.albumId
        self.width = profileWall2k17TextWidth(pill.title, font: Tokens2k17.Profile.Wall.pillFont) + Tokens2k17.Profile.Wall.pillPadding * 2.0

        self.titleLabel.text = pill.title
        self.titleLabel.textColor = isSelected ? colors.pillSelectedTitle : colors.pillTitle
        self.backgroundColor = isSelected ? colors.pillSelectedBackground : colors.blockBackground

        self.accessibilityLabel = pill.title
        self.accessibilityTraits = isSelected ? [.button, .selected] : .button
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let padding = Tokens2k17.Profile.Wall.pillPadding
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Wall.pillFont, x: padding, baseline: Tokens2k17.Profile.Wall.pillTitleBaseline, maxX: self.bounds.width - padding)
    }
}

// MARK: - Post card

/// A post's white card: header (avatar, author, date, "•••"), the caption (Post.textFont, 20 pt lines), the picture
/// across the card at Post.imageAspectRatio (a video: play button and duration badge), the footer (like, share,
/// views). Without a picture the hairline over the footer as the tokens say.
final class ProfilePostCard2k17View: UIView {
    private let context: AccountContext
    private let imageCache: DirectMediaImageCache

    private let authorButton: ProfilePostAuthor2k17Button
    private let moreButton: MoreScreen2k17BarButton
    private let textView: ProfilePostText2k17View
    private let mediaContainerView: UIView
    private let imageView: UIImageView
    private let playView: ProfilePostPlay2k17View
    private let durationView: UIView
    private let durationLabel: UILabel
    private let separatorView: UIView
    private let likeButton: ProfilePostFooter2k17Button
    private let shareButton: ProfilePostFooter2k17Button
    private let viewsIconView: UIImageView
    private let viewsLabel: UILabel
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    /// The last update's; nil before it.
    private var model: ProfilePostCard2k17Model?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    /// The picture loaded or being loaded, and its load.
    private var imageKey: ProfilePostImage2k17Key?
    private let imageDisposable = MetaDisposable()

    var authorPressed: (() -> Void)?
    var morePressed: (() -> Void)?
    var mediaPressed: (() -> Void)?
    var likePressed: (() -> Void)?
    var sharePressed: (() -> Void)?

    init(context: AccountContext) {
        self.context = context
        self.imageCache = DirectMediaImageCache(account: context.account)

        self.authorButton = ProfilePostAuthor2k17Button()
        self.moreButton = MoreScreen2k17BarButton()
        self.textView = ProfilePostText2k17View()

        self.mediaContainerView = UIView()
        self.mediaContainerView.clipsToBounds = true
        self.mediaContainerView.isAccessibilityElement = true
        self.mediaContainerView.accessibilityTraits = [.button, .image]

        self.imageView = UIImageView()
        self.imageView.contentMode = .scaleAspectFill
        self.imageView.clipsToBounds = true
        self.imageView.isUserInteractionEnabled = false

        self.playView = ProfilePostPlay2k17View()

        self.durationView = UIView()
        self.durationView.isUserInteractionEnabled = false
        self.durationView.layer.cornerRadius = Tokens2k17.Profile.Post.durationCornerRadius
        self.durationLabel = UILabel()
        self.durationLabel.font = Tokens2k17.Profile.Post.durationFont
        self.durationLabel.textAlignment = .center
        self.durationLabel.numberOfLines = 1

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        self.likeButton = ProfilePostFooter2k17Button()
        self.shareButton = ProfilePostFooter2k17Button()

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

        // The author's part of the header under the text, whose first line's ink reaches into its bottom.
        self.addSubview(self.authorButton)
        self.addSubview(self.moreButton)
        self.addSubview(self.textView)
        self.mediaContainerView.addSubview(self.imageView)
        self.mediaContainerView.addSubview(self.playView)
        self.durationView.addSubview(self.durationLabel)
        self.mediaContainerView.addSubview(self.durationView)
        self.addSubview(self.mediaContainerView)
        self.addSubview(self.separatorView)
        self.addSubview(self.likeButton)
        self.addSubview(self.shareButton)
        self.addSubview(self.viewsIconView)
        self.addSubview(self.viewsLabel)
        // The card's hairlines over the footer's buttons, whose white would hide the bottom one.
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.authorButton.pressed = { [weak self] in
            self?.authorPressed?()
        }
        self.moreButton.pressed = { [weak self] in
            self?.morePressed?()
        }
        self.likeButton.pressed = { [weak self] in
            self?.likePressed?()
        }
        self.shareButton.pressed = { [weak self] in
            self?.sharePressed?()
        }
        self.mediaContainerView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.mediaTapped)))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.imageDisposable.dispose()
    }

    @objc private func mediaTapped() {
        self.mediaPressed?()
    }

    /// The picture's view (the story viewer's transition source and destination).
    var mediaView: UIView {
        return self.mediaContainerView
    }

    /// Hides the picture while the viewer shows the story.
    func setMediaHidden(_ hidden: Bool) {
        self.mediaContainerView.isHidden = hidden
    }

    /// Before a reused cell shows another post: drops the picture and cancels its load.
    func prepareForReuse() {
        self.imageDisposable.set(nil)
        self.imageKey = nil
        self.imageView.image = nil
        self.mediaContainerView.isHidden = false
    }

    /// The card's height for `model` in a list `width` wide whose content keeps `leftInset` and `rightInset` from its
    /// edges.
    static func height(model: ProfilePostCard2k17Model, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        return ProfilePostCard2k17Layout(model: model, width: width, leftInset: leftInset, rightInset: rightInset).height
    }

    func update(model: ProfilePostCard2k17Model, presentationData: PresentationData, strings: ProfileScreen2k17Strings, leftInset: CGFloat, rightInset: CGFloat) {
        self.model = model
        self.leftInset = leftInset
        self.rightInset = rightInset

        let colors = profileScreen2k17Colors(theme: presentationData.theme)

        self.backgroundColor = colors.blockBackground
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
        self.separatorView.backgroundColor = colors.separator

        self.authorButton.update(context: self.context, theme: presentationData.theme, peer: model.author, name: model.authorName, date: model.date, colors: colors)
        self.moreButton.update(image: ProfileIcon2k17.more.image(color: colors.postMore), accessibilityLabel: strings.more)

        self.textView.update(color: colors.postText)
        self.textView.accessibilityLabel = model.text

        // The picture: the placeholder's colour until the image is in, the video's badges over it.
        self.mediaContainerView.backgroundColor = colors.photoPlaceholder
        let isVideo: Bool
        if case .file = model.post.item.media {
            isVideo = true
        } else {
            isVideo = false
        }
        self.playView.isHidden = !isVideo
        self.playView.update(colors: colors)
        if let videoDuration = model.videoDuration {
            self.durationView.isHidden = false
            self.durationView.backgroundColor = colors.videoBadgeBackground
            self.durationLabel.textColor = colors.videoBadgeForeground
            self.durationLabel.text = videoDuration
        } else {
            self.durationView.isHidden = true
        }
        self.mediaContainerView.accessibilityLabel = model.text.isEmpty ? model.authorName : model.text
        self.mediaContainerView.accessibilityValue = model.videoDuration

        // The footer. The reference showed no count of nothing: a post nobody liked had the heart alone.
        let likeCount = model.likeCount.flatMap { $0 > 0 ? strings.counterNumber($0) : nil }
        self.likeButton.update(icon: model.isLiked ? ProfileIcon2k17.likeFilled.image(color: colors.likedGlyph) : ProfileIcon2k17.like.image(color: colors.footerGlyph), count: likeCount, countColor: model.isLiked ? colors.likedCount : colors.footerCount, colors: colors, accessibilityLabel: strings.like, isSelected: model.isLiked)
        let shareCount = model.shareCount.flatMap { $0 > 0 ? strings.counterNumber($0) : nil }
        self.shareButton.isHidden = !model.showsShare
        self.shareButton.update(icon: ProfileIcon2k17.share.image(color: colors.footerGlyph), count: shareCount, countColor: colors.footerCount, colors: colors, accessibilityLabel: strings.share, isSelected: false)

        if let viewCount = model.viewCount {
            self.viewsIconView.isHidden = false
            self.viewsLabel.isHidden = false
            self.viewsIconView.image = ProfileIcon2k17.views.image(color: colors.viewsGlyph)
            self.viewsLabel.text = strings.counterNumber(viewCount)
            self.viewsLabel.textColor = colors.viewsCount
            self.viewsLabel.accessibilityLabel = strings.views
            self.viewsLabel.accessibilityValue = "\(viewCount)"
        } else {
            self.viewsIconView.isHidden = true
            self.viewsLabel.isHidden = true
        }

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let model = self.model else {
            return
        }
        let size = self.bounds.size
        let leftInset = self.leftInset
        let rightInset = self.rightInset
        let layout = ProfilePostCard2k17Layout(model: model, width: size.width, leftInset: leftInset, rightInset: rightInset)

        // "•••": its square's right edge moreRightInset from the right edge, its top moreTop; the tap target centred on it.
        let moreSquare = ProfileIcon2k17.squareSize
        let moreTapSize = Tokens2k17.Profile.Post.moreTapSize
        let moreCenter = CGPoint(x: size.width - rightInset - Tokens2k17.Profile.Post.moreRightInset - moreSquare / 2.0, y: Tokens2k17.Profile.Post.moreTop + moreSquare / 2.0)
        let moreFrame = CGRect(x: moreCenter.x - moreTapSize / 2.0, y: moreCenter.y - moreTapSize / 2.0, width: moreTapSize, height: moreTapSize)
        self.moreButton.frame = moreFrame

        // The avatar, the name and the date: from the left safe inset to the "•••"'s tap target, as tall as the header.
        self.authorButton.frame = CGRect(x: leftInset, y: 0.0, width: max(0.0, moreFrame.minX - leftInset), height: Tokens2k17.Profile.Post.imageTopWithoutText)

        self.textView.isHidden = layout.lines.isEmpty
        self.textView.frame = layout.textFrame
        self.textView.update(lines: layout.lines, firstBaseline: layout.textFirstBaselineInView)

        if let pictureFrame = layout.pictureFrame {
            self.mediaContainerView.frame = pictureFrame
            self.imageView.frame = CGRect(origin: CGPoint(), size: pictureFrame.size)

            let playSize = Tokens2k17.Profile.Post.playButtonSize
            self.playView.frame = CGRect(x: floorToScreenPixels((pictureFrame.width - playSize) / 2.0), y: floorToScreenPixels((pictureFrame.height - playSize) / 2.0), width: playSize, height: playSize)

            if let videoDuration = model.videoDuration {
                let durationWidth = profileWall2k17TextWidth(videoDuration, font: Tokens2k17.Profile.Post.durationFont) + Tokens2k17.Profile.Post.durationPadding * 2.0
                let durationHeight = Tokens2k17.Profile.Post.durationHeight
                let inset = Tokens2k17.Profile.Post.durationInset
                self.durationView.frame = CGRect(x: pictureFrame.width - inset - durationWidth, y: pictureFrame.height - inset - durationHeight, width: durationWidth, height: durationHeight)
                self.durationLabel.frame = CGRect(origin: CGPoint(), size: CGSize(width: durationWidth, height: durationHeight))
            }

            self.loadPictureIfNeeded(model: model, width: pictureFrame.width)
        } else {
            self.mediaContainerView.frame = CGRect()
            self.imageDisposable.set(nil)
            self.imageKey = nil
            self.imageView.image = nil
        }
        // A card without a picture has nothing to tap there (the page shows no such post: a story's media is a picture).
        self.mediaContainerView.isUserInteractionEnabled = layout.pictureFrame != nil

        if let separatorFrame = layout.separatorFrame {
            self.separatorView.isHidden = false
            self.separatorView.frame = separatorFrame
        } else {
            self.separatorView.isHidden = true
        }

        // The footer: like and share side by side from the left safe inset (the reference's comment button between them
        // is left out), the views at the right.
        let footerHeight = Tokens2k17.Profile.Post.footerHeight
        let footerTop = size.height - footerHeight
        let buttonWidth = Tokens2k17.Profile.Post.footerButtonWidth
        self.likeButton.frame = CGRect(x: leftInset, y: footerTop, width: buttonWidth, height: footerHeight)
        self.shareButton.frame = CGRect(x: leftInset + buttonWidth, y: footerTop, width: buttonWidth, height: footerHeight)

        if !self.viewsLabel.isHidden {
            let labelWidth = profileWall2k17TextWidth(self.viewsLabel.text ?? "", font: Tokens2k17.Profile.Post.viewsCountFont)
            let labelMaxX = size.width - rightInset - Tokens2k17.Profile.Post.viewsRightInset
            let labelX = labelMaxX - labelWidth
            self.viewsLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.viewsCountFont, x: labelX, baseline: footerTop + Tokens2k17.Profile.Post.countBaseline, maxX: labelMaxX)
            let glyphSize = Tokens2k17.Profile.Post.footerGlyphSize
            self.viewsIconView.frame = CGRect(x: labelX - glyphSize, y: footerTop + floorToScreenPixels((footerHeight - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
        }

        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }

    /// Loads the picture for a picture `width` points wide, unless that is the one shown or being loaded: the blurred
    /// inline preview at once, then the image itself (DirectMediaImageCache: aspect-filled at Post.imageAspectRatio,
    /// from its cache or fetched through the story). A new width (a rotation) keeps the picture shown until the new one
    /// is in; another story drops it.
    private func loadPictureIfNeeded(model: ProfilePostCard2k17Model, width: CGFloat) {
        let item = model.post.item
        switch item.media {
        case .image, .file:
            break
        default:
            return
        }
        let pixelWidth = max(1, Int(ceil(width * UIScreenScale)))
        let key = ProfilePostImage2k17Key(storyId: item.id, mediaId: item.media.id, pixelWidth: pixelWidth)
        if self.imageKey == key {
            return
        }
        let isSamePicture = self.imageKey?.storyId == key.storyId && self.imageKey?.mediaId == key.mediaId
        self.imageKey = key

        let result = self.imageCache.getImage(peer: model.post.peerReference, story: item, media: item.media._asMedia(), width: pixelWidth, aspectRatio: Tokens2k17.Profile.Post.imageAspectRatio, possibleWidths: [pixelWidth], includeBlurred: true, synchronous: false)
        if !isSamePicture || self.imageView.image == nil {
            self.imageView.image = result?.blurredImage
        }
        if let loadSignal = result?.loadSignal {
            self.imageDisposable.set((loadSignal |> deliverOnMainQueue).start(next: { [weak self] image in
                guard let self, let image else {
                    return
                }
                self.imageView.image = image
            }))
        } else {
            self.imageDisposable.set(nil)
        }
    }
}

/// What a card's picture is: the story, its media and the image's width in pixels.
private struct ProfilePostImage2k17Key: Equatable {
    let storyId: Int32
    let mediaId: EngineMedia.Id?
    let pixelWidth: Int
}

/// A card's frames for a model and width: the static height and the layout share it, so that they always agree.
private struct ProfilePostCard2k17Layout {
    /// The caption's lines; empty for none.
    let lines: [CTLine]
    /// The caption's view, and its first baseline from the view's top.
    let textFrame: CGRect
    let textFirstBaselineInView: CGFloat
    /// The picture, across the card inside the safe insets; nil without one.
    let pictureFrame: CGRect?
    /// The hairline over the footer of a card without a picture; nil with one.
    let separatorFrame: CGRect?
    let height: CGFloat

    init(model: ProfilePostCard2k17Model, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        let hasPicture: Bool
        switch model.post.item.media {
        case .image, .file:
            hasPicture = true
        default:
            hasPicture = false
        }

        let textInset = Tokens2k17.Profile.Post.textInset
        let lineHeight = Tokens2k17.Profile.Post.textLineHeight
        let firstBaseline = Tokens2k17.Profile.Post.textFirstBaseline
        let textWidth = max(0.0, width - leftInset - rightInset - textInset * 2.0)
        let lines = profilePostCard2k17TextLines(text: model.text, width: textWidth)
        self.lines = lines

        // The text's view starts a line above the first baseline, so that tall glyphs (emoji) are not cut, and ends half a
        // line under the last one, for the descenders; it draws nothing else.
        let lastBaseline = firstBaseline + CGFloat(max(0, lines.count - 1)) * lineHeight
        let textTop = firstBaseline - lineHeight
        self.textFirstBaselineInView = lineHeight
        self.textFrame = CGRect(x: leftInset + textInset, y: textTop, width: textWidth, height: lines.isEmpty ? 0.0 : lastBaseline + lineHeight / 2.0 - textTop)

        let footerTop: CGFloat
        if hasPicture {
            let pictureWidth = max(0.0, width - leftInset - rightInset)
            let pictureHeight = floorToScreenPixels(pictureWidth / Tokens2k17.Profile.Post.imageAspectRatio)
            let pictureTop = lines.isEmpty ? Tokens2k17.Profile.Post.imageTopWithoutText : moreScreen2k17Round(lastBaseline + Tokens2k17.Profile.Post.imageBelowText)
            self.pictureFrame = CGRect(x: leftInset, y: pictureTop, width: pictureWidth, height: pictureHeight)
            self.separatorFrame = nil
            footerTop = pictureTop + pictureHeight
        } else {
            self.pictureFrame = nil
            if lines.isEmpty {
                // Never made (a post has text or a picture): the header and the footer.
                self.separatorFrame = nil
                footerTop = Tokens2k17.Profile.Post.imageTopWithoutText
            } else {
                let separatorTop = moreScreen2k17Round(lastBaseline + Tokens2k17.Profile.Post.separatorBelowText)
                self.separatorFrame = CGRect(x: leftInset + textInset, y: separatorTop, width: textWidth, height: UIScreenPixel)
                footerTop = moreScreen2k17Round(separatorTop + Tokens2k17.Profile.Post.separatorToFooter)
            }
        }
        self.height = footerTop + Tokens2k17.Profile.Post.footerHeight
    }
}

/// The caption's lines in a column `width` wide (CoreText's line breaks, a hard line break making a line of its own),
/// the colour left to the drawing context. Cached per text and width: the list asks for a card's height often, and the
/// card lays out the same lines. Main thread only.
private func profilePostCard2k17TextLines(text: String, width: CGFloat) -> [CTLine] {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || width <= 0.0 {
        return []
    }
    let key = ProfilePostText2k17Key(text: text, width: width)
    if let lines = profilePostText2k17Cache[key] {
        return lines
    }
    let attributedString = NSAttributedString(string: text, attributes: [
        .font: Tokens2k17.Profile.Post.textFont,
        NSAttributedString.Key(rawValue: kCTForegroundColorFromContextAttributeName as String): true as NSNumber
    ])
    let typesetter = CTTypesetterCreateWithAttributedString(attributedString as CFAttributedString)
    let length = attributedString.length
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
    if profilePostText2k17Cache.count >= 64 {
        profilePostText2k17Cache.removeAll()
    }
    profilePostText2k17Cache[key] = lines
    return lines
}

private struct ProfilePostText2k17Key: Hashable {
    let text: String
    let width: CGFloat
}

private var profilePostText2k17Cache: [ProfilePostText2k17Key: [CTLine]] = [:]

/// The caption: its lines drawn one under the other, textLineHeight apart, each baseline where the reference has it
/// (UILabel would set its own 17.9 pt lines).
private final class ProfilePostText2k17View: UIView {
    private var lines: [CTLine] = []
    private var firstBaseline: CGFloat = 0.0
    private var color: UIColor?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isOpaque = false
        self.backgroundColor = .clear
        self.contentMode = .redraw
        self.isUserInteractionEnabled = false
        self.isAccessibilityElement = true
        self.accessibilityTraits = .staticText
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(color: UIColor) {
        if self.color == color {
            return
        }
        self.color = color
        self.setNeedsDisplay()
    }

    func update(lines: [CTLine], firstBaseline: CGFloat) {
        // The lines come from the cache: the same text in the same width gives the same objects.
        if self.firstBaseline == firstBaseline && self.lines.count == lines.count && zip(self.lines, lines).allSatisfy({ $0 === $1 }) {
            return
        }
        self.lines = lines
        self.firstBaseline = firstBaseline
        self.setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let color = self.color else {
            return
        }
        context.saveGState()
        context.setFillColor(color.cgColor)
        // UIKit's y axis goes down: the text matrix flips the glyphs back, as Telegram's TextNode draws them.
        context.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
        let lineHeight = Tokens2k17.Profile.Post.textLineHeight
        for (index, line) in self.lines.enumerated() {
            context.textPosition = CGPoint(x: 0.0, y: self.firstBaseline + CGFloat(index) * lineHeight)
            CTLineDraw(line, context)
        }
        context.restoreGState()
    }
}

/// The header's author: the avatar, the name and the date under it, one button (the reference opened the author's page
/// from any of them). It dims while pressed, as the bar buttons do.
private final class ProfilePostAuthor2k17Button: UIControl {
    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let dateLabel: UILabel

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        // The placeholder's initials in the proportion the Groups' 46 pt avatars have theirs (18 pt).
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 18.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Profile.Post.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.Profile.Post.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.lineBreakMode = .byTruncatingTail
        self.dateLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.contents = profileWall2k17TransparentContents

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.nameLabel)
        self.addSubview(self.dateLabel)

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

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, name: String, date: String, colors: Tokens2k17.Profile.Colors) {
        let avatarSize = Tokens2k17.Profile.Post.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        self.nameLabel.text = name
        self.nameLabel.textColor = colors.postAuthor
        self.dateLabel.text = date
        self.dateLabel.textColor = colors.postDate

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
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.nameFont, x: textX, baseline: Tokens2k17.Profile.Post.nameBaseline, maxX: width)
        self.dateLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.dateFont, x: textX, baseline: Tokens2k17.Profile.Post.dateBaseline, maxX: width)
    }
}

/// A footer button (like, share): the glyph's square and the count after it, if any. The glyph and the count
/// dim while it is pressed.
private final class ProfilePostFooter2k17Button: UIControl {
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

    func update(icon: UIImage, count: String?, countColor: UIColor, colors: Tokens2k17.Profile.Colors, accessibilityLabel: String, isSelected: Bool) {
        // The card's white, so that all of the button gets touches.
        self.backgroundColor = colors.blockBackground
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
        let countWidth = profileWall2k17TextWidth(self.countLabel.text ?? "", font: Tokens2k17.Profile.Post.countFont)
        self.countLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.countFont, x: countX, baseline: Tokens2k17.Profile.Post.countBaseline, maxX: countX + countWidth)
    }
}

/// A video's play button in the middle of its picture: a dark circle with a white triangle.
private final class ProfilePostPlay2k17View: UIView {
    /// The triangle (not the reference's measures, as the circle's are not): its height and width across the
    /// playButtonSize circle, its centroid on the circle's centre, so that it looks centred.
    private static let triangleHeight: CGFloat = 20.0
    private static let triangleWidth: CGFloat = 17.0

    private let triangleLayer: CAShapeLayer

    override init(frame: CGRect) {
        self.triangleLayer = CAShapeLayer()

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.clipsToBounds = true
        self.layer.addSublayer(self.triangleLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(colors: Tokens2k17.Profile.Colors) {
        self.backgroundColor = colors.videoBadgeBackground
        self.triangleLayer.fillColor = colors.videoBadgeForeground.cgColor
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        self.layer.cornerRadius = size.width / 2.0
        self.triangleLayer.frame = CGRect(origin: CGPoint(), size: size)

        let height = ProfilePostPlay2k17View.triangleHeight
        let width = ProfilePostPlay2k17View.triangleWidth
        let left = size.width / 2.0 - width / 3.0
        let top = size.height / 2.0 - height / 2.0
        let path = CGMutablePath()
        path.move(to: CGPoint(x: left, y: top))
        path.addLine(to: CGPoint(x: left + width, y: top + height / 2.0))
        path.addLine(to: CGPoint(x: left, y: top + height))
        path.closeSubpath()
        self.triangleLayer.path = path
    }
}

// MARK: - End of the wall

/// The grey line under the last post ("3 записи"), centred, on the screen's grey.
final class ProfileWallEnd2k17View: UIView {
    private let label: UILabel

    init() {
        self.label = UILabel()
        self.label.font = Tokens2k17.Profile.Wall.endFont
        self.label.textAlignment = .center
        self.label.numberOfLines = 1
        self.label.lineBreakMode = .byTruncatingTail

        super.init(frame: CGRect())

        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, colors: Tokens2k17.Profile.Colors) {
        self.backgroundColor = colors.background
        self.label.text = text
        self.label.textColor = colors.endText
        self.setNeedsLayout()
    }

    static var height: CGFloat {
        return Tokens2k17.Profile.Wall.endHeight
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // Its top is the last post's bottom.
        self.label.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Wall.endFont, x: 0.0, baseline: Tokens2k17.Profile.Wall.endBaseline, maxX: self.bounds.width)
    }
}
