import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode

// OldGram: a community's row of the 2к17 Groups list (GroupsList2k17View), in a UITableView that reuses it for other
// communities as the list scrolls: the round avatar (round for every kind, forums too, as the reference's were), then the name
// over a grey second line saying what the community is («Открытый канал», «Закрытая группа»; in the global search, its
// subscriber or member count after it), as the reference's list of 2017 showed them, with the hairline between it and the next row
// of its section. The row is grey while pressed, as Friends' rows are. VoiceOver reads it as one button: the name, then
// the second line. Metrics and colours are in Tokens2k17.Groups.
final class GroupsRow2k17Cell: UITableViewCell {
    static let reuseIdentifier = "GroupsRow2k17Cell"

    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let subtitleLabel: UILabel
    private let separatorView: UIView

    private var colors: Tokens2k17.Groups.Colors?
    /// The safe insets the row's content keeps from the list's sides.
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.Groups.avatarFontSize))
        self.avatarNode.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Groups.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = Tokens2k17.Groups.subtitleFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail
        self.subtitleLabel.isUserInteractionEnabled = false

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        // The row draws its own pressed grey (setHighlighted), and is never left selected.
        self.selectionStyle = .none

        self.contentView.addSubview(self.avatarNode.view)
        self.contentView.addSubview(self.nameLabel)
        self.contentView.addSubview(self.subtitleLabel)
        self.contentView.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)

        // Grey at once under the finger; the grey fades when it lifts (or the list takes the touch to scroll).
        self.updateBackground(animated: !highlighted)
    }

    /// The row's colour, pressed or not. Always opaque: the row gets touches all over (root CLAUDE.md, "iOS 26/27
    /// windows and touch delivery").
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.background
        if animated {
            UIView.animate(withDuration: Tokens2k17.Groups.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
                self.contentView.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.contentView.layer.removeAllAnimations()
            self.backgroundColor = color
            self.contentView.backgroundColor = color
        }
    }

    /// Shows `community`, with `subtitle` as its second line. `hasSeparator` is false for the last row of its section.
    /// The content keeps `leftInset` and `rightInset` from the row's sides.
    func update(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Groups.Colors, community: GroupsCommunity2k17, subtitle: String, hasSeparator: Bool, leftInset: CGFloat, rightInset: CGFloat) {
        self.colors = colors
        self.leftInset = leftInset
        self.rightInset = rightInset

        let avatarSize = Tokens2k17.Groups.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: community.peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        self.nameLabel.text = community.title
        self.nameLabel.textColor = colors.name
        self.subtitleLabel.text = subtitle
        self.subtitleLabel.textColor = colors.subtitle

        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator

        self.updateBackground(animated: false)

        self.accessibilityLabel = community.title
        self.accessibilityValue = subtitle

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let contentWidth = self.contentView.bounds.width

        let avatarSize = Tokens2k17.Groups.avatarSize
        self.avatarNode.frame = CGRect(x: self.leftInset + Tokens2k17.Groups.avatarLeft, y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)

        let textX = self.leftInset + Tokens2k17.Groups.textLeft
        let textMaxX = min(contentWidth, size.width - self.rightInset) - Tokens2k17.Groups.textRightInset
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Groups.nameFont, x: textX, baseline: Tokens2k17.Groups.nameBaseline, maxX: textMaxX)
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Groups.subtitleFont, x: textX, baseline: Tokens2k17.Groups.subtitleBaseline, maxX: textMaxX)

        let separatorX = self.leftInset + Tokens2k17.Groups.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}
