import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import AccountContext
import PhotoResources

// OldGram: a video's row of a channel's 2к17 «Видео» (VideoList2k17Screen), in a UITableView that reuses it for other
// videos as the list scrolls, as the reference's video list drew it: the thumbnail on the left (Telegram's video
// thumbnail, aspect-filled, in a TransformImageNode that Telegram's media viewer flies out of and back into) with the
// duration in a black box in its bottom right corner; right of it the title (up to two lines), the channel's name and
// «41 545 просмотров» in grey; the hairline under it from the thumbnail's left edge. Grey while pressed. VoiceOver reads it
// as one button. Metrics and colours are in Tokens2k17.MediaLists.Video.
final class VideoList2k17Cell: MediaLists2k17Cell {
    static let reuseIdentifier = "VideoList2k17Cell"

    private let thumbnailView: UIView
    private let imageNode: TransformImageNode
    private let badgeView: UIView
    private let badgeLabel: UILabel
    private let titleLabel: UILabel
    private let channelLabel: UILabel
    private let viewsLabel: UILabel
    private let separatorView: UIView

    /// The message shown; nil before the first update.
    private(set) var messageId: EngineMessage.Id?
    /// The picture shown: another one is loaded again, the same one is kept.
    private var pictureKey: VideoList2k17PictureKey?
    private var dimensions: CGSize?
    /// The size and placeholder the image node was last laid out with.
    private var imageLayout: (size: CGSize, placeholder: UIColor)?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    /// Telegram's media viewer shows this video: its thumbnail is hidden, the placeholder shows.
    var isMediaHidden = false {
        didSet {
            if self.isMediaHidden != oldValue {
                self.imageNode.isHidden = self.isMediaHidden
                self.badgeView.isHidden = self.isMediaHidden || self.badgeLabel.text == nil
            }
        }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.thumbnailView = UIView()
        self.thumbnailView.isUserInteractionEnabled = false
        self.thumbnailView.clipsToBounds = true

        self.imageNode = TransformImageNode()
        self.imageNode.isUserInteractionEnabled = false

        self.badgeView = UIView()
        self.badgeView.isUserInteractionEnabled = false

        self.badgeLabel = UILabel()
        self.badgeLabel.font = Tokens2k17.MediaLists.Video.badgeFont
        self.badgeLabel.textAlignment = .center
        self.badgeLabel.numberOfLines = 1
        self.badgeLabel.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.MediaLists.Video.titleFont
        self.titleLabel.numberOfLines = Tokens2k17.MediaLists.Video.titleMaxLines
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.channelLabel = UILabel()
        self.channelLabel.font = Tokens2k17.MediaLists.Video.subtitleFont
        self.channelLabel.numberOfLines = 1
        self.channelLabel.lineBreakMode = .byTruncatingTail
        self.channelLabel.isUserInteractionEnabled = false

        self.viewsLabel = UILabel()
        self.viewsLabel.font = Tokens2k17.MediaLists.Video.subtitleFont
        self.viewsLabel.numberOfLines = 1
        self.viewsLabel.lineBreakMode = .byTruncatingTail
        self.viewsLabel.isUserInteractionEnabled = false

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.thumbnailView.addSubview(self.imageNode.view)
        self.badgeView.addSubview(self.badgeLabel)
        self.thumbnailView.addSubview(self.badgeView)
        self.contentView.addSubview(self.thumbnailView)
        self.contentView.addSubview(self.titleLabel)
        self.contentView.addSubview(self.channelLabel)
        self.contentView.addSubview(self.viewsLabel)
        self.contentView.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        self.isMediaHidden = false
    }

    /// Shows `item`: its texts, and its thumbnail, loaded again only if it is another picture. `views` and `duration`
    /// are the texts of its count and its box, nil for none; `hasSeparator` is false for the list's last row. The content
    /// keeps `leftInset` and `rightInset` from the row's sides.
    func update(context: AccountContext, item: VideoList2k17Item, channelTitle: String, views: String?, duration: String?, colors: Tokens2k17.MediaLists.Colors, hasSeparator: Bool, leftInset: CGFloat, rightInset: CGFloat) {
        self.colors = colors
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.messageId = item.message.id
        self.dimensions = item.dimensions

        self.thumbnailView.backgroundColor = colors.thumbnailPlaceholder
        self.badgeView.backgroundColor = colors.badgeBackground
        self.badgeLabel.textColor = colors.badgeText
        self.badgeLabel.text = duration
        self.badgeView.isHidden = duration == nil || self.isMediaHidden

        self.titleLabel.text = item.title
        self.titleLabel.textColor = colors.title
        self.channelLabel.text = channelTitle
        self.channelLabel.textColor = colors.videoSubtitle
        self.viewsLabel.text = views
        self.viewsLabel.textColor = colors.videoSubtitle
        self.viewsLabel.isHidden = views == nil

        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator

        let pictureKey = VideoList2k17PictureKey(messageId: item.message.id, fileId: item.file.fileId, hasSpoiler: item.hasSpoiler)
        if self.pictureKey != pictureKey {
            self.pictureKey = pictureKey
            self.imageLayout = nil
            let reference = MessageReference(item.message._asMessage())
            self.imageNode.setSignal(chatMessageVideoThumbnail(account: context.account, userLocation: .peer(item.message.id.peerId), fileReference: .message(message: reference, media: item.file), blurred: item.hasSpoiler), attemptSynchronously: false)
        }

        self.updateBackground(animated: false)

        self.accessibilityLabel = item.title
        self.accessibilityValue = [duration, channelTitle, views].compactMap { $0 }.joined(separator: ", ")

        self.setNeedsLayout()
    }

    /// The thumbnail, for Telegram's media viewer to fly out of and back into.
    func mediaTransition() -> NewsPostMediaTransition2k17? {
        if self.messageId == nil {
            return nil
        }
        let imageNode = self.imageNode
        return (node: imageNode, rect: imageNode.bounds, snapshot: { [weak imageNode] in
            return (imageNode?.view.snapshotContentTree(unhide: true), nil)
        })
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let video = Tokens2k17.MediaLists.Video.self
        let size = self.bounds.size
        let contentWidth = self.contentView.bounds.width

        // The thumbnail, centred in the row vertically; the picture aspect-filled in it.
        let thumbnailSize = video.thumbnailSize
        let thumbnailFrame = CGRect(x: self.leftInset + video.thumbnailLeft, y: floorToScreenPixels((size.height - thumbnailSize.height) / 2.0), width: thumbnailSize.width, height: thumbnailSize.height)
        self.thumbnailView.frame = thumbnailFrame
        let thumbnailBounds = CGRect(origin: CGPoint(), size: thumbnailSize)
        self.imageNode.frame = thumbnailBounds
        let placeholder = self.colors?.thumbnailPlaceholder ?? UIColor.clear
        if self.imageLayout?.size != thumbnailSize || self.imageLayout?.placeholder != placeholder {
            self.imageLayout = (thumbnailSize, placeholder)
            let imageSize = (self.dimensions ?? thumbnailSize).aspectFilled(thumbnailSize)
            let apply = self.imageNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: imageSize, boundingSize: thumbnailSize, intrinsicInsets: UIEdgeInsets(), emptyColor: placeholder))
            apply()
        }

        // The duration's box in the thumbnail's bottom right corner, as wide as its text and its padding.
        if self.badgeLabel.text != nil {
            let textWidth = ceil(self.badgeLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
            let badgeWidth = textWidth + video.badgePadding * 2.0
            self.badgeView.frame = CGRect(x: thumbnailSize.width - video.badgeInset - badgeWidth, y: thumbnailSize.height - video.badgeInset - video.badgeHeight, width: badgeWidth, height: video.badgeHeight)
            self.badgeLabel.frame = moreScreen2k17TextFrame(font: video.badgeFont, x: 0.0, baseline: video.badgeBaseline, maxX: badgeWidth)
        }

        // The texts: the title's lines from its first baseline, the channel's name under its last one, the count under
        // the name.
        let textX = self.leftInset + video.textLeft
        let textMaxX = min(contentWidth, size.width - self.rightInset) - video.textRightInset
        let textWidth = max(0.0, textMaxX - textX)
        let titleFont = video.titleFont
        let fittingHeight = self.titleLabel.sizeThatFits(CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)).height
        let lineCount = max(1, min(video.titleMaxLines, Int((fittingHeight / titleFont.lineHeight).rounded())))
        let titleTop = moreScreen2k17Round(video.titleBaseline - titleFont.ascender)
        self.titleLabel.frame = CGRect(x: textX, y: titleTop, width: textWidth, height: ceil(titleFont.lineHeight * CGFloat(lineCount)))
        let lastTitleBaseline = video.titleBaseline + titleFont.lineHeight * CGFloat(lineCount - 1)
        let channelBaseline = lastTitleBaseline + video.channelBaselineGap
        self.channelLabel.frame = moreScreen2k17TextFrame(font: video.subtitleFont, x: textX, baseline: channelBaseline, maxX: textMaxX)
        self.viewsLabel.frame = moreScreen2k17TextFrame(font: video.subtitleFont, x: textX, baseline: channelBaseline + video.viewsBaselineGap, maxX: textMaxX)

        let separatorX = self.leftInset + video.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}

/// What a row's thumbnail is of.
private struct VideoList2k17PictureKey: Equatable {
    let messageId: EngineMessage.Id
    let fileId: EngineMedia.Id
    let hasSpoiler: Bool
}
