import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode

// OldGram: a contact's birthday row (Tokens2k17.More.Birthdays), in the More tab's birthdays block (MoreScreen2k17) and in
// the list of all of them (BirthdaysScreen2k17): the avatar, the name, the date under it and the gift glyph, with the
// hairline between it and the next row. A tap opens the chat with the contact; the row is grey while pressed, as the
// table cells of the time were. The gift is only drawn: the whole row opens the chat.
final class BirthdayRow2k17View: UIControl {
    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let dateLabel: UILabel
    private let giftView: UIImageView
    private let separatorView: UIView

    /// The contact; nil before the first update.
    private var peer: EnginePeer?
    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.More.Colors?

    /// A tap on the row, with its contact.
    var pressed: ((EnginePeer) -> Void)?

    init() {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 20.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.More.Birthdays.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail

        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.More.Birthdays.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.lineBreakMode = .byTruncatingTail

        self.giftView = UIImageView()

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.nameLabel)
        self.addSubview(self.dateLabel)
        self.addSubview(self.giftView)
        self.addSubview(self.separatorView)

        // VoiceOver reads the row as one button: the name, then the date.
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
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.itemBackground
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
        if let peer = self.peer {
            self.pressed?(peer)
        }
    }

    /// `name` is the contact's name as the app shows it, `date` the line under it (contactBirthday2k17DateText).
    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, name: String, date: String, colors: Tokens2k17.More.Colors) {
        self.peer = peer
        self.colors = colors

        let avatarSize = Tokens2k17.More.Birthdays.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        self.nameLabel.text = name
        self.nameLabel.textColor = colors.primaryText
        self.dateLabel.text = date
        self.dateLabel.textColor = colors.secondaryText
        self.giftView.image = MoreIcon2k17.gift.image(color: colors.gift)
        self.separatorView.backgroundColor = colors.separator
        self.updateBackground(animated: false)

        self.accessibilityLabel = name
        self.accessibilityValue = date
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the
    /// hairline under it runs to its right edge.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat, hasSeparator: Bool) {
        let size = self.bounds.size

        let avatarSize = Tokens2k17.More.Birthdays.avatarSize
        self.avatarNode.frame = CGRect(x: leftInset + Tokens2k17.More.Birthdays.avatarLeft, y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)

        let giftSize = Tokens2k17.More.Birthdays.giftSize
        let giftFrame = CGRect(x: size.width - rightInset - Tokens2k17.More.Birthdays.giftRightInset - giftSize, y: floorToScreenPixels((size.height - giftSize) / 2.0), width: giftSize, height: giftSize)
        self.giftView.frame = giftFrame

        let textX = leftInset + Tokens2k17.More.Birthdays.textLeft
        let textMaxX = giftFrame.minX - Tokens2k17.More.titleTrailingSpacing
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.Birthdays.nameFont, x: textX, baseline: Tokens2k17.More.Birthdays.nameBaseline, maxX: textMaxX)
        self.dateLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.Birthdays.dateFont, x: textX, baseline: Tokens2k17.More.Birthdays.dateBaseline, maxX: textMaxX)

        let separatorX = leftInset + Tokens2k17.More.Birthdays.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        self.separatorView.isHidden = !hasSeparator
    }
}
