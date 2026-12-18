import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode

// OldGram: a contact's row of the 2к17 Friends list (FriendsList2k17View), in a UITableView that reuses it for other
// contacts as the list scrolls: the round avatar, then the name, "First Last", the first name regular and the last name
// heavier, as the reference's list showed them, with the hairline between it and the next row of its section. The row
// is grey while pressed, as the table cells of the time were. VoiceOver reads it as one button: the name, then "в сети"
// for a contact online; its action adds the contact to the important ones or takes it off. Metrics and colours are in
// Tokens2k17.Friends.
final class FriendsRow2k17Cell: UITableViewCell {
    static let reuseIdentifier = "FriendsRow2k17Cell"

    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let separatorView: UIView

    private var colors: Tokens2k17.Friends.Colors?
    /// The safe insets the row's content keeps from the list's sides.
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 16.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        // The row draws its own pressed grey (setHighlighted), and is never left selected.
        self.selectionStyle = .none

        self.contentView.addSubview(self.avatarNode.view)
        self.contentView.addSubview(self.nameLabel)
        // In the content view, so that it moves with the row under a swipe; it runs past the content view's right edge,
        // under the section index, to the row's.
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

    /// The row's colour, pressed or not, behind its content and under the section index.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.background
        if animated {
            UIView.animate(withDuration: Tokens2k17.Friends.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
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

    /// Shows `contact`. `hasSeparator` is false for the last row of its section; `isOnline` is what VoiceOver says after
    /// the name; `importantAction` is the action VoiceOver offers (adding the contact to the important ones, or taking it
    /// off). The content keeps `leftInset` and `rightInset` from the row's sides.
    func update(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Friends.Colors, strings: FriendsScreen2k17Strings, contact: FriendsContact2k17, isOnline: Bool, hasSeparator: Bool, leftInset: CGFloat, rightInset: CGFloat, importantAction: UIAccessibilityCustomAction) {
        self.colors = colors
        self.leftInset = leftInset
        self.rightInset = rightInset

        let avatarSize = Tokens2k17.Friends.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: contact.peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        self.nameLabel.attributedText = friendsRow2k17Name(contact, color: colors.name)

        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator

        self.updateBackground(animated: false)

        self.accessibilityLabel = contact.displayName
        self.accessibilityValue = isOnline ? strings.online : nil
        self.accessibilityCustomActions = [importantAction]

        self.setNeedsLayout()
    }

    /// What VoiceOver says after the name, the row staying as it is.
    func update(isOnline: Bool, strings: FriendsScreen2k17Strings) {
        self.accessibilityValue = isOnline ? strings.online : nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        // The content view is narrower than the row while the section index is shown.
        let contentWidth = self.contentView.bounds.width

        let avatarSize = Tokens2k17.Friends.avatarSize
        self.avatarNode.frame = CGRect(x: self.leftInset + Tokens2k17.Friends.avatarLeft, y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)

        let nameX = self.leftInset + Tokens2k17.Friends.nameLeft
        let nameMaxX = min(contentWidth, size.width - self.rightInset) - Tokens2k17.Friends.nameRightInset
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Friends.lastNameFont, x: nameX, baseline: Tokens2k17.Friends.nameBaseline, maxX: nameMaxX)

        let separatorX = self.leftInset + Tokens2k17.Friends.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}

/// The name as a row shows it: the first name regular, the last name heavier; a contact with one name shows it heavier.
private func friendsRow2k17Name(_ contact: FriendsContact2k17, color: UIColor) -> NSAttributedString {
    let paragraphStyle = NSMutableParagraphStyle()
    paragraphStyle.lineBreakMode = .byTruncatingTail
    let regular: [NSAttributedString.Key: Any] = [.font: Tokens2k17.Friends.firstNameFont, .foregroundColor: color, .paragraphStyle: paragraphStyle]
    let heavy: [NSAttributedString.Key: Any] = [.font: Tokens2k17.Friends.lastNameFont, .foregroundColor: color, .paragraphStyle: paragraphStyle]
    if contact.firstName.isEmpty || contact.lastName.isEmpty {
        return NSAttributedString(string: contact.displayName, attributes: heavy)
    }
    let result = NSMutableAttributedString(string: contact.firstName + " ", attributes: regular)
    result.append(NSAttributedString(string: contact.lastName, attributes: heavy))
    return result
}

/// A section's header in the Friends list: the list's colour, the title in capitals at its left, and a hairline along its
/// top edge. Every header but the first has Tokens2k17.Friends.sectionSpacing of the list's colour above it, which keeps
/// the previous section's last row apart from it. VoiceOver reads the title as a header.
final class FriendsSectionHeader2k17View: UIView {
    private let titleLabel: UILabel
    private let separatorView: UIView

    /// The space above the header proper: Tokens2k17.Friends.sectionSpacing, or none for the first section.
    private var spacing: CGFloat = 0.0
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    init() {
        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.titleLabel)
        self.addSubview(self.separatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `title` as given ("Важные", "А"): the header shows it in capitals, VoiceOver reads it as given.
    func update(title: String, spacing: CGFloat, leftInset: CGFloat, rightInset: CGFloat, colors: Tokens2k17.Friends.Colors) {
        self.spacing = spacing
        self.leftInset = leftInset
        self.rightInset = rightInset

        // Opaque, the list's colour: a header that floats over the rows hides them, and it gets touches (a drag on it
        // scrolls the list).
        self.backgroundColor = colors.background
        self.titleLabel.attributedText = NSAttributedString(string: title.uppercased(), attributes: [
            .font: Tokens2k17.Friends.sectionHeaderFont,
            .foregroundColor: colors.sectionHeaderText,
            .kern: Tokens2k17.Friends.sectionHeaderKern
        ])
        self.titleLabel.accessibilityLabel = title
        self.separatorView.backgroundColor = colors.separator

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size

        let titleX = self.leftInset + Tokens2k17.Friends.sectionHeaderLeft
        let titleMaxX = size.width - self.rightInset - Tokens2k17.Friends.sectionHeaderLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Friends.sectionHeaderFont, x: titleX, baseline: self.spacing + Tokens2k17.Friends.sectionHeaderBaseline, maxX: titleMaxX)

        let separatorX = self.leftInset + Tokens2k17.Friends.sectionHeaderSeparatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: self.spacing, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}
