import Foundation
import UIKit
import CoreText
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode

// OldGram: a row of the 2к17 Notifications tab's lists (NotificationsScreen2k17), as the reference drew one in 2017:
// the avatar with a badge at its corner (a heart for a reaction to a story, a gift for a birthday; a reply has none),
// the name in bold link blue followed by what happened in black (and, for a reply, the comment it answers in link blue
// in quotation marks), a reply's own words on the lines under it, the grey date line under the text, and the preview of
// the story or of the reply's photo or video on the right. One row per event: the reference grouped several people into
// one row, this does not.
//
// The text is laid out here with CoreText rather than by a label, because the reference put every line, the date's too,
// 18 pt below the one before, which no label does for 14 pt text: each line is drawn on its own baseline. A row's
// height comes from its lines (Tokens2k17.Notifications.minRowHeight at least). The row is grey while pressed, as the
// table cells of the time were; the hairline along its bottom edge is inset on both sides. A new reply's row (one seen
// unread with the Comments segment on screen) is tinted as the reference tinted new notifications, under the pressed
// grey.
//
// A birthday's row is the reference's birthday notification: "Сегодня день рождения" and the name in link blue after
// it, no date line, and a grey "ОТПРАВИТЬ ПОДАРОК" button under the text, which has its own action (Telegram's gift
// screen).

/// A row of the Notifications tab's lists, with its texts ready to lay out.
struct NotificationsRow2k17: Equatable {
    /// A row's identity in its list (for keeping the rows on screen in place as rows come in above them).
    enum Id: Hashable {
        case event(NotificationsEvent2k17.Id)
        case reply(EngineMessage.Id)
    }

    let id: Id
    /// The person, for the avatar.
    let peer: EnginePeer
    /// The badge at the avatar's corner; nil for none (a reply).
    let badge: NotificationsBadge2k17?
    /// The name, in bold link blue; then what happened.
    let name: String
    let action: String
    /// The name after what happened, in the text's weight (a birthday: "Сегодня день рождения отмечает <name>"), rather
    /// than before it in bold.
    let nameAfterAction: Bool
    /// The title of the button under the text (a birthday's "Отправить подарок", shown in capitals); nil for none.
    let button: String?
    /// The replied-to comment, in link blue in its quotation marks after what happened; the layout cuts it short.
    let quote: NotificationsQuote2k17?
    /// A reply's words, or the description of its media (`textIsMediaDescription`, then in link blue), on the lines
    /// under the name.
    let text: String?
    let textIsMediaDescription: Bool
    /// The grey line under the text; empty for none (a birthday).
    let date: String
    /// The preview on the right.
    let thumbnail: NotificationsThumbnail2k17?
    /// What a tap opens.
    let target: NotificationsTarget2k17

    /// What VoiceOver reads for the row: its text; the date is its value.
    var accessibilityLabel: String {
        var result: String
        if self.name.isEmpty {
            result = self.action
        } else if self.nameAfterAction {
            result = "\(self.action) \(self.name)"
        } else {
            result = "\(self.name) \(self.action)"
        }
        if let quote = self.quote {
            result += " " + quote.string(length: Tokens2k17.Notifications.quoteMaxLength)
        }
        if let text = self.text, !text.isEmpty {
            result += ". \(text)"
        }
        return result
    }
}

/// A row laid out for a width: its lines on their baselines, and its height.
struct NotificationsRowLayout2k17 {
    /// A line of text and its baseline, from the row's top; its x is the text's left edge.
    struct Line {
        let line: CTLine
        let baseline: CGFloat
    }

    /// The row's width and safe insets it was laid out for.
    let width: CGFloat
    let leftInset: CGFloat
    let rightInset: CGFloat
    /// The text's left edge and width (it ends before the preview if there is one).
    let textX: CGFloat
    let textWidth: CGFloat
    /// The text's lines, then the date's.
    let lines: [Line]
    /// The button under the text, in the row's coordinates; nil for none.
    let buttonFrame: CGRect?
    let height: CGFloat
}

/// Lays `row` out in a row `width` wide whose content keeps `leftInset` and `rightInset` from its edges, in `colors`.
func notificationsRow2k17Layout(row: NotificationsRow2k17, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat, colors: Tokens2k17.Notifications.Colors) -> NotificationsRowLayout2k17 {
    let textX = leftInset + Tokens2k17.Notifications.textLeft
    let textMaxX: CGFloat
    if row.thumbnail != nil {
        textMaxX = width - rightInset - Tokens2k17.Notifications.thumbnailRightInset - Tokens2k17.Notifications.thumbnailSize - Tokens2k17.Notifications.thumbnailSpacing
    } else {
        textMaxX = width - rightInset - Tokens2k17.Notifications.textRightInset
    }
    let textWidth = max(0.0, textMaxX - textX)

    let textAttributes: [NSAttributedString.Key: Any] = [.font: Tokens2k17.Notifications.textFont, .foregroundColor: colors.text]
    let linkAttributes: [NSAttributedString.Key: Any] = [.font: Tokens2k17.Notifications.textFont, .foregroundColor: colors.link]

    // The name and what happened, and the replied-to comment (at most quoteMaxLength characters of it). When that
    // needs more than headerMaxLines lines, the comment is cut shorter, inside its marks, so that the closing mark
    // shows rather than an ellipsis in the middle of the comment: the longest cut that fits, found by halving (a
    // longer cut never takes fewer lines). Laid out with a line more than allowed, the lines tell whether the text
    // fits, and when it does they are the ones it is shown in. Without a comment, or when not even its marks fit, the
    // last line ends in an ellipsis.
    let headerMaxLines = Tokens2k17.Notifications.headerMaxLines
    let fullQuoteLength = min(row.quote?.text.count ?? 0, Tokens2k17.Notifications.quoteMaxLength)
    var headerLines = notificationsText2k17Lines(notificationsRow2k17Header(row: row, quoteLength: fullQuoteLength, colors: colors), width: textWidth, maxLines: headerMaxLines + 1)
    if headerLines.count > headerMaxLines {
        var fittingLines: [CTLine]?
        if row.quote != nil {
            var low = 0
            var high = fullQuoteLength - 1
            while low <= high {
                let middle = (low + high) / 2
                let candidateLines = notificationsText2k17Lines(notificationsRow2k17Header(row: row, quoteLength: middle, colors: colors), width: textWidth, maxLines: headerMaxLines + 1)
                if candidateLines.count <= headerMaxLines {
                    fittingLines = candidateLines
                    low = middle + 1
                } else {
                    high = middle - 1
                }
            }
        }
        headerLines = fittingLines ?? notificationsText2k17Lines(notificationsRow2k17Header(row: row, quoteLength: fullQuoteLength, colors: colors), width: textWidth, maxLines: headerMaxLines)
    }

    // A reply's words.
    let bodyLines: [CTLine]
    if let text = row.text, !text.isEmpty {
        let body = NSAttributedString(string: text, attributes: row.textIsMediaDescription ? linkAttributes : textAttributes)
        bodyLines = notificationsText2k17Lines(body, width: textWidth, maxLines: Tokens2k17.Notifications.replyTextMaxLines)
    } else {
        bodyLines = []
    }

    let date = NSAttributedString(string: row.date, attributes: [.font: Tokens2k17.Notifications.dateFont, .foregroundColor: colors.date])
    // An empty date has no line (notificationsText2k17Lines gives none for an empty string).
    let dateLines = notificationsText2k17Lines(date, width: textWidth, maxLines: 1)

    // Every line lineHeight below the one before, the date's too.
    var lines: [NotificationsRowLayout2k17.Line] = []
    for (index, line) in (headerLines + bodyLines).enumerated() {
        lines.append(NotificationsRowLayout2k17.Line(line: line, baseline: Tokens2k17.Notifications.firstBaseline + Tokens2k17.Notifications.lineHeight * CGFloat(index)))
    }
    let textLineCount = max(1, headerLines.count + bodyLines.count)
    // The last baseline: the date's, or without a date the text's last line's.
    var lastBaseline = Tokens2k17.Notifications.firstBaseline + Tokens2k17.Notifications.lineHeight * CGFloat(textLineCount - 1)
    if !dateLines.isEmpty {
        lastBaseline += Tokens2k17.Notifications.lineHeight
        for line in dateLines {
            lines.append(NotificationsRowLayout2k17.Line(line: line, baseline: lastBaseline))
        }
    }
    var bottom = lastBaseline + Tokens2k17.Notifications.dateBaselineToBottom

    // The button under it all, from the text's left edge, as wide as its title and padding (the text's width at most).
    var buttonFrame: CGRect?
    if let button = row.button {
        let title = NSAttributedString(string: button.uppercased(), attributes: [.font: Tokens2k17.Notifications.buttonFont])
        let buttonWidth = min(textWidth, ceil(title.size().width) + Tokens2k17.Notifications.buttonHorizontalPadding * 2.0)
        let buttonTop = moreScreen2k17Round(lastBaseline + Tokens2k17.Notifications.buttonTopFromBaseline)
        buttonFrame = CGRect(x: textX, y: buttonTop, width: buttonWidth, height: Tokens2k17.Notifications.buttonHeight)
        bottom = buttonTop + Tokens2k17.Notifications.buttonHeight + Tokens2k17.Notifications.buttonBottom
    }
    let height = max(Tokens2k17.Notifications.minRowHeight, moreScreen2k17Round(bottom))

    return NotificationsRowLayout2k17(width: width, leftInset: leftInset, rightInset: rightInset, textX: textX, textWidth: textWidth, lines: lines, buttonFrame: buttonFrame, height: height)
}

/// The replied-to comment of a row and the quotation marks around it, which stay when the comment is cut short.
struct NotificationsQuote2k17: Equatable {
    /// The comment, its line breaks folded.
    let text: String
    let opening: String
    let closing: String

    /// The comment in its marks, cut to its first `length` characters and an ellipsis when it is longer.
    func string(length: Int) -> String {
        let quoted: String
        if self.text.count > length {
            quoted = String(self.text.prefix(max(0, length))).trimmingCharacters(in: .whitespaces) + "\u{2026}"
        } else {
            quoted = self.text
        }
        return self.opening + quoted + self.closing
    }
}

/// A row's first lines as one string: the name in bold link blue, what happened, and the replied-to comment cut to
/// `quoteLength` characters, in link blue; or, for a row with its name after what happened, what happened and the name
/// in link blue in the text's weight.
private func notificationsRow2k17Header(row: NotificationsRow2k17, quoteLength: Int, colors: Tokens2k17.Notifications.Colors) -> NSAttributedString {
    let textAttributes: [NSAttributedString.Key: Any] = [.font: Tokens2k17.Notifications.textFont, .foregroundColor: colors.text]
    let header = NSMutableAttributedString()
    if row.nameAfterAction {
        header.append(NSAttributedString(string: row.action, attributes: textAttributes))
        if !row.name.isEmpty {
            header.append(NSAttributedString(string: " ", attributes: textAttributes))
            header.append(NSAttributedString(string: row.name, attributes: [.font: Tokens2k17.Notifications.textFont, .foregroundColor: colors.link]))
        }
        return header
    }
    if !row.name.isEmpty {
        header.append(NSAttributedString(string: row.name, attributes: [.font: Tokens2k17.Notifications.nameFont, .foregroundColor: colors.link]))
        header.append(NSAttributedString(string: " ", attributes: textAttributes))
    }
    header.append(NSAttributedString(string: row.action, attributes: textAttributes))
    if let quote = row.quote {
        header.append(NSAttributedString(string: " ", attributes: textAttributes))
        header.append(NSAttributedString(string: quote.string(length: quoteLength), attributes: [.font: Tokens2k17.Notifications.textFont, .foregroundColor: colors.link]))
    }
    return header
}

/// The lines of `string` broken to `width`, at most `maxLines` of them; when text is left over, the last one ends in an
/// ellipsis. A line break in the string ends a line.
func notificationsText2k17Lines(_ string: NSAttributedString, width: CGFloat, maxLines: Int) -> [CTLine] {
    let length = string.length
    if length == 0 || maxLines <= 0 || width <= 0.0 {
        return []
    }
    let characters = string.string as NSString
    let typesetter = CTTypesetterCreateWithAttributedString(string as CFAttributedString)
    var lines: [CTLine] = []
    var start = 0
    while start < length && lines.count < maxLines {
        // At least one character, so that a width too narrow for any still moves on.
        let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(width)))
        let end = min(length, start + count)
        if lines.count == maxLines - 1 && end < length {
            lines.append(notificationsText2k17TruncatedLine(string, start: start, width: width))
            break
        }
        // The line without the line break that ends it. A range of length 0 would make CoreText take the whole rest.
        var lineLength = end - start
        if characters.character(at: end - 1) == 0x0a {
            lineLength -= 1
        }
        if lineLength > 0 {
            lines.append(CTTypesetterCreateLine(typesetter, CFRange(location: start, length: lineLength)))
        } else {
            lines.append(CTLineCreateWithAttributedString(NSAttributedString() as CFAttributedString))
        }
        start = end
    }
    return lines
}

/// The last line that fits, from `start` of `string`, when more text follows it: the rest of its paragraph, cut short
/// with an ellipsis to fit `width`; or the whole paragraph and an ellipsis, when the paragraph fits but others follow.
private func notificationsText2k17TruncatedLine(_ string: NSAttributedString, start: Int, width: CGFloat) -> CTLine {
    let characters = string.string as NSString
    let length = string.length
    let lineBreak = characters.range(of: "\n", options: [], range: NSRange(location: start, length: length - start))
    let paragraphEnd = lineBreak.location == NSNotFound ? length : lineBreak.location
    // The ellipsis in the style of the text it follows.
    let ellipsisAttributes = string.attributes(at: max(start, min(length - 1, paragraphEnd - 1)), effectiveRange: nil)
    let ellipsis = NSAttributedString(string: "\u{2026}", attributes: ellipsisAttributes)
    let token = CTLineCreateWithAttributedString(ellipsis as CFAttributedString)
    if paragraphEnd <= start {
        return token
    }
    let text = NSMutableAttributedString(attributedString: string.attributedSubstring(from: NSRange(location: start, length: paragraphEnd - start)))
    if paragraphEnd < length {
        text.append(ellipsis)
    }
    let line = CTLineCreateWithAttributedString(text as CFAttributedString)
    return CTLineCreateTruncatedLine(line, Double(width), .end, token) ?? line
}

/// A row's text: its lines, each drawn on its own baseline, from the view's left edge. Draws nothing else, and takes no
/// touches (the row does).
final class NotificationsText2k17View: UIView {
    private var lines: [NotificationsRowLayout2k17.Line] = []

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isOpaque = false
        self.backgroundColor = nil
        self.contentMode = .redraw
        self.isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(lines: [NotificationsRowLayout2k17.Line]) {
        self.lines = lines
        self.setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }
        // UIKit's context has y going down: the glyphs are flipped back up.
        context.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
        for line in self.lines {
            context.textPosition = CGPoint(x: 0.0, y: line.baseline)
            CTLineDraw(line.line, context)
        }
    }
}

/// A row of the lists, in a UITableView (NotificationsList2k17View), which reuses it for other rows as the list scrolls.
/// VoiceOver reads it as one button: its text, then its date.
final class NotificationsRow2k17Cell: UITableViewCell {
    static let reuseIdentifier = "NotificationsRow2k17Cell"

    private let avatarNode: AvatarNode
    /// Over the avatar while the row's opening waits for the server: a dimming and a spinner.
    private let pendingDimView: UIView
    private let pendingIndicator: UIActivityIndicatorView
    /// The ring in the row's colour that cuts the badge out of the avatar, and the badge.
    private let ringView: UIView
    private let badgeView: UIImageView
    private let textView: NotificationsText2k17View
    /// The preview: its image is the layer's contents, aspect-filled.
    private let thumbnailView: UIView
    /// The button under the text (a birthday's "Отправить подарок"); hidden for a row without one.
    private let button: NotificationsRowButton2k17
    private let separatorView: UIView
    private let thumbnailDisposable = MetaDisposable()

    /// A tap on the row's button; the list sets it with each row it shows.
    var buttonPressed: (() -> Void)?

    private var colors: Tokens2k17.Notifications.Colors?
    private var rowLayout: NotificationsRowLayout2k17?
    /// Whether the row is new (Tokens2k17.Notifications.Colors.newBackground while it is not pressed).
    private var isNew = false
    /// What the preview shown (or being loaded) is of; nil for none.
    private var thumbnailId: NotificationsThumbnail2k17.Id?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 20.0))
        self.avatarNode.isUserInteractionEnabled = false

        let avatarSize = Tokens2k17.Notifications.avatarSize
        self.pendingDimView = UIView()
        self.pendingDimView.isUserInteractionEnabled = false
        self.pendingDimView.backgroundColor = UIColor(white: 0.0, alpha: Tokens2k17.Notifications.pendingDimAlpha)
        self.pendingDimView.layer.cornerRadius = avatarSize / 2.0
        self.pendingDimView.isHidden = true

        self.pendingIndicator = UIActivityIndicatorView(style: .medium)
        self.pendingIndicator.color = UIColor.white
        self.pendingIndicator.hidesWhenStopped = true
        self.pendingIndicator.isUserInteractionEnabled = false

        let badgeSize = Tokens2k17.Notifications.badgeSize
        let ringWidth = Tokens2k17.Notifications.badgeRingWidth
        self.ringView = UIView()
        self.ringView.isUserInteractionEnabled = false
        self.ringView.layer.cornerRadius = (badgeSize + ringWidth * 2.0) / 2.0

        self.badgeView = UIImageView()
        self.badgeView.isUserInteractionEnabled = false

        self.textView = NotificationsText2k17View(frame: CGRect())

        self.thumbnailView = UIView()
        self.thumbnailView.isUserInteractionEnabled = false
        self.thumbnailView.layer.contentsGravity = .resizeAspectFill
        self.thumbnailView.layer.masksToBounds = true
        self.thumbnailView.layer.cornerRadius = Tokens2k17.Notifications.thumbnailCornerRadius

        self.button = NotificationsRowButton2k17(frame: CGRect())
        self.button.isHidden = true

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.button.addTarget(self, action: #selector(self.buttonTouchUpInside), for: .touchUpInside)

        // The row draws its own pressed grey (setHighlighted), and is never left selected.
        self.selectionStyle = .none

        self.contentView.addSubview(self.avatarNode.view)
        self.contentView.addSubview(self.pendingDimView)
        self.contentView.addSubview(self.pendingIndicator)
        self.contentView.addSubview(self.ringView)
        self.contentView.addSubview(self.badgeView)
        self.contentView.addSubview(self.textView)
        self.contentView.addSubview(self.thumbnailView)
        self.contentView.addSubview(self.button)
        self.contentView.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.thumbnailDisposable.dispose()
    }

    @objc private func buttonTouchUpInside() {
        self.buttonPressed?()
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)

        // Grey at once under the finger; the grey fades when it lifts (or the list takes the touch to scroll).
        self.updateBackground(animated: !highlighted)
    }

    /// The row's colour, pressed, new or neither, behind its content and in the badge's ring.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color: UIColor
        if self.isHighlighted {
            color = colors.itemHighlightedBackground
        } else if self.isNew {
            color = colors.newBackground
        } else {
            color = colors.background
        }
        if animated {
            UIView.animate(withDuration: Tokens2k17.Notifications.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.contentView.backgroundColor = color
                self.ringView.backgroundColor = color
            })
        } else {
            self.contentView.layer.removeAllAnimations()
            self.ringView.layer.removeAllAnimations()
            self.contentView.backgroundColor = color
            self.ringView.backgroundColor = color
        }
    }

    /// Shows `row` laid out as `layout` (for the cell's width). `hasSeparator` is false for the list's last row;
    /// `isPending` while the row's opening waits for the server; `isNew` for a new reply's row. The preview comes from
    /// `thumbnails`.
    func update(context: AccountContext, theme: PresentationTheme, colors: Tokens2k17.Notifications.Colors, row: NotificationsRow2k17, layout: NotificationsRowLayout2k17, hasSeparator: Bool, isPending: Bool, isNew: Bool, thumbnails: NotificationsThumbnails2k17) {
        self.colors = colors
        self.rowLayout = layout
        self.isNew = isNew

        let avatarSize = Tokens2k17.Notifications.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: row.peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        if let badge = row.badge {
            let badgeColor: UIColor
            switch badge {
            case .like:
                badgeColor = colors.likeBadge
            case .birthday:
                badgeColor = colors.birthdayBadge
            }
            self.badgeView.image = NotificationsIcon2k17.badge(badge, color: badgeColor, glyphColor: colors.badgeGlyph)
            self.badgeView.isHidden = false
            self.ringView.isHidden = false
        } else {
            self.badgeView.image = nil
            self.badgeView.isHidden = true
            self.ringView.isHidden = true
        }

        self.textView.update(lines: layout.lines)

        self.thumbnailView.backgroundColor = colors.thumbnailPlaceholder
        self.thumbnailView.isHidden = row.thumbnail == nil
        // A new picture only: the same story or message changed otherwise (newer view counts, a comment come in) keeps
        // the image shown, which loading it again would blink out.
        let thumbnailId = row.thumbnail?.id
        if self.thumbnailId != thumbnailId {
            self.thumbnailId = thumbnailId
            self.thumbnailView.layer.contents = nil
            if let thumbnail = row.thumbnail {
                self.thumbnailDisposable.set(thumbnails.image(for: thumbnail, size: Tokens2k17.Notifications.thumbnailSize).start(next: { [weak self] image in
                    guard let self, let image else {
                        return
                    }
                    self.thumbnailView.layer.contents = image.cgImage
                }))
            } else {
                self.thumbnailDisposable.set(nil)
            }
        }

        // The button, and for VoiceOver (which reads the row as one element) the same as the row's custom action.
        if let buttonTitle = row.button {
            self.button.update(title: buttonTitle.uppercased(), colors: colors)
            self.button.isHidden = false
            self.accessibilityCustomActions = [UIAccessibilityCustomAction(name: buttonTitle, actionHandler: { [weak self] _ in
                self?.buttonPressed?()
                return true
            })]
        } else {
            self.button.isHidden = true
            self.accessibilityCustomActions = nil
        }

        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator

        self.update(isPending: isPending)

        self.backgroundColor = colors.background
        self.updateBackground(animated: false)

        self.accessibilityLabel = row.accessibilityLabel
        self.accessibilityValue = row.date.isEmpty ? nil : row.date

        self.setNeedsLayout()
    }

    /// Tints the row as new or takes the tint away, the row staying as it is.
    func update(isNew: Bool) {
        if self.isNew != isNew {
            self.isNew = isNew
            self.updateBackground(animated: false)
        }
    }

    /// Shows or hides the spinner over the avatar, the row staying as it is.
    func update(isPending: Bool) {
        self.pendingDimView.isHidden = !isPending
        if isPending {
            self.pendingIndicator.startAnimating()
        } else {
            self.pendingIndicator.stopAnimating()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let layout = self.rowLayout else {
            return
        }
        let size = self.contentView.bounds.size

        let avatarSize = Tokens2k17.Notifications.avatarSize
        let avatarFrame = CGRect(x: layout.leftInset + Tokens2k17.Notifications.avatarLeft, y: Tokens2k17.Notifications.avatarTop, width: avatarSize, height: avatarSize)
        self.avatarNode.frame = avatarFrame
        self.pendingDimView.frame = avatarFrame
        self.pendingIndicator.center = CGPoint(x: avatarFrame.midX, y: avatarFrame.midY)

        // The badge's square shares the avatar square's bottom-right corner; the ring is around it.
        let badgeSize = Tokens2k17.Notifications.badgeSize
        let badgeFrame = CGRect(x: avatarFrame.maxX - badgeSize, y: avatarFrame.maxY - badgeSize, width: badgeSize, height: badgeSize)
        self.badgeView.frame = badgeFrame
        let ringWidth = Tokens2k17.Notifications.badgeRingWidth
        self.ringView.frame = badgeFrame.insetBy(dx: -ringWidth, dy: -ringWidth)

        self.textView.frame = CGRect(x: layout.textX, y: 0.0, width: layout.textWidth, height: size.height)

        // The preview, top-aligned with the avatar, as far from the right safe edge as the avatar is from the left one.
        let thumbnailSize = Tokens2k17.Notifications.thumbnailSize
        self.thumbnailView.frame = CGRect(x: size.width - layout.rightInset - Tokens2k17.Notifications.thumbnailRightInset - thumbnailSize, y: Tokens2k17.Notifications.avatarTop, width: thumbnailSize, height: thumbnailSize)

        if let buttonFrame = layout.buttonFrame {
            self.button.frame = buttonFrame
        }

        let separatorInset = Tokens2k17.Notifications.separatorInset
        let separatorX = layout.leftInset + separatorInset
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - layout.rightInset - separatorInset - separatorX), height: UIScreenPixel)
    }
}

/// A row's button (a birthday's "Отправить подарок"), as the reference drew it: the title in capitals on a rounded
/// grey, dimmed while pressed. It draws its background, so all of it gets touches (root CLAUDE.md, "iOS 26/27 windows
/// and touch delivery"). VoiceOver does not see it: the row is one element, with the button as its custom action.
final class NotificationsRowButton2k17: UIControl {
    private let titleLabel: UILabel

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Notifications.buttonFont
        self.titleLabel.textAlignment = .center
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.cornerRadius = Tokens2k17.Notifications.buttonCornerRadius
        self.isExclusiveTouch = true
        self.isAccessibilityElement = false
        self.addSubview(self.titleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                self.alpha = self.isHighlighted ? Tokens2k17.Notifications.buttonHighlightedAlpha : 1.0
            }
        }
    }

    func update(title: String, colors: Tokens2k17.Notifications.Colors) {
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.buttonTitle
        self.backgroundColor = colors.buttonBackground
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let padding = Tokens2k17.Notifications.buttonHorizontalPadding
        self.titleLabel.frame = CGRect(x: padding, y: 0.0, width: max(0.0, self.bounds.width - padding * 2.0), height: self.bounds.height)
    }
}
