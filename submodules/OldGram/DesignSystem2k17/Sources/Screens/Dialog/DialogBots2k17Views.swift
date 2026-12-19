import Foundation
import UIKit
import Display
import TelegramCore
import TelegramPresentationData

// OldGram: what the 2к17 dialog (DialogScreen2k17) draws for bots and long histories, none of which the reference app of
// 2018 had, in its style: a bot's inline keyboard under a bubble (Dialog2k17InlineKeyboardView, laid out with the bubble
// by Dialog2k17MessageLayout), its reply keyboard and its commands in the system keyboard's place
// (Dialog2k17ReplyKeyboardView, Dialog2k17BotCommandsView), the input bar's bot glyphs (DialogBots2k17Icon) and the round
// button that goes down to the newest messages with its unread badge (Dialog2k17GoDownButton). Metrics and colours are
// Tokens2k17.DialogBots; the texts DialogBots2k17Strings. The views report what was pressed; the screen does it.

/// The colours of the dialog's bot parts for `theme`: night for a dark theme, day otherwise.
func dialogBots2k17Colors(theme: PresentationTheme) -> Tokens2k17.DialogBots.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.DialogBots.night : Tokens2k17.DialogBots.day
}

/// `text`'s width in `font`, rounded up to a whole point.
private func dialogBots2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

// MARK: - Glyphs

/// The glyphs of the dialog's bot parts, drawn in code in the 2к17 line style: the go-down chevron (in the button's
/// square), and the input bar's bot glyphs (Tokens2k17.PostComments.InputBar.glyphSize squares, 1.5 pt strokes as the
/// paperclip's): the reply keyboard's four keys, the text keyboard, the commands' «/» in a rounded square.
enum DialogBots2k17Icon: Hashable {
    case goDown
    /// Shows the bot's reply keyboard.
    case botKeyboard
    /// Hides it (back to the text keyboard).
    case textKeyboard
    case commands

    var size: CGSize {
        switch self {
        case .goDown:
            let side = Tokens2k17.DialogBots.GoDown.size
            return CGSize(width: side, height: side)
        case .botKeyboard, .textKeyboard, .commands:
            let side = Tokens2k17.PostComments.InputBar.glyphSize
            return CGSize(width: side, height: side)
        }
    }

    /// The glyph in `color`, at the screen's scale, cached; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = DialogBots2k17IconCacheKey(icon: self, color: color.argb)
        if let image = dialogBots2k17IconCache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: self.size, format: format).image { rendererContext in
            self.draw(in: rendererContext.cgContext, color: color.cgColor)
        }
        dialogBots2k17IconCache[key] = image
        return image
    }

    private func draw(in context: CGContext, color: CGColor) {
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        switch self {
        case .goDown:
            let goDown = Tokens2k17.DialogBots.GoDown.self
            let size = self.size
            let chevron = goDown.chevronSize
            let centerY = size.height / 2.0 + goDown.chevronOffsetY
            context.setLineWidth(goDown.chevronLineWidth)
            context.move(to: CGPoint(x: size.width / 2.0 - chevron.width / 2.0, y: centerY - chevron.height / 2.0))
            context.addLine(to: CGPoint(x: size.width / 2.0, y: centerY + chevron.height / 2.0))
            context.addLine(to: CGPoint(x: size.width / 2.0 + chevron.width / 2.0, y: centerY - chevron.height / 2.0))
            context.strokePath()
        case .botKeyboard:
            // Four rounded keys, two by two.
            context.setLineWidth(1.5)
            for rect in [CGRect(x: 5.75, y: 5.75, width: 7.0, height: 7.0), CGRect(x: 15.25, y: 5.75, width: 7.0, height: 7.0), CGRect(x: 5.75, y: 15.25, width: 7.0, height: 7.0), CGRect(x: 15.25, y: 15.25, width: 7.0, height: 7.0)] {
                context.addPath(CGPath(roundedRect: rect, cornerWidth: 2.0, cornerHeight: 2.0, transform: nil))
            }
            context.strokePath()
        case .textKeyboard:
            // A keyboard: its outline, two rows of keys, the space bar.
            context.setLineWidth(1.5)
            context.addPath(CGPath(roundedRect: CGRect(x: 3.75, y: 7.75, width: 20.5, height: 13.5), cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            context.strokePath()
            for y in [10.75, 14.0] as [CGFloat] {
                for x in [7.0, 10.75, 14.5, 18.25] as [CGFloat] {
                    context.fill(CGRect(x: x, y: y, width: 2.0, height: 2.0))
                }
            }
            context.fill(CGRect(x: 10.0, y: 17.5, width: 8.0, height: 1.5))
        case .commands:
            // «/» in a rounded square.
            context.setLineWidth(1.5)
            context.addPath(CGPath(roundedRect: CGRect(x: 5.0, y: 5.0, width: 18.0, height: 18.0), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
            context.strokePath()
            context.move(to: CGPoint(x: 16.5, y: 9.0))
            context.addLine(to: CGPoint(x: 11.5, y: 19.0))
            context.strokePath()
        }
    }
}

private struct DialogBots2k17IconCacheKey: Hashable {
    let icon: DialogBots2k17Icon
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour. Main thread only.
private var dialogBots2k17IconCache: [DialogBots2k17IconCacheKey: UIImage] = [:]

// MARK: - A button of a keyboard

/// A keyboard's button: a rounded box with an outline, its title in the middle on one line (cut short with «…»); it dims
/// while pressed. A button forwarding stripped of its action (`.disabled`) is drawn faded and does nothing.
final class Dialog2k17KeyboardButtonView: Dialog2k17DimmingControl {
    private let boxView: UIView
    private let titleLabel: UILabel
    private var titleInset: CGFloat = 0.0

    override init(frame: CGRect) {
        self.boxView = UIView()
        self.boxView.isUserInteractionEnabled = false
        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.textAlignment = .center
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.boxView)
        self.addSubview(self.titleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(title: String, isEnabled: Bool, font: UIFont, cornerRadius: CGFloat, strokeWidth: CGFloat, titleInset: CGFloat, colors: Tokens2k17.DialogBots.Colors) {
        self.boxView.backgroundColor = colors.buttonBackground
        self.boxView.layer.cornerRadius = cornerRadius
        self.boxView.layer.borderWidth = strokeWidth
        self.boxView.layer.borderColor = colors.buttonStroke.cgColor
        self.titleLabel.font = font
        self.titleLabel.textColor = colors.buttonTitle
        self.titleLabel.text = title
        self.titleInset = titleInset
        self.isEnabled = isEnabled
        self.titleLabel.alpha = isEnabled ? 1.0 : 0.5
        self.accessibilityLabel = title
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        self.boxView.frame = CGRect(origin: CGPoint(), size: size)
        self.titleLabel.frame = CGRect(x: self.titleInset, y: 0.0, width: max(0.0, size.width - self.titleInset * 2.0), height: size.height)
    }
}

// MARK: - The inline keyboard under a bubble

/// A bot's inline keyboard (Telegram's inline reply markup) of a message (an album's message that has one): its rows of
/// buttons, the empty ones left out.
struct Dialog2k17InlineKeyboard {
    let message: EngineMessage
    let rows: [[ReplyMarkupButton]]

    init?(message: Dialog2k17Message) {
        for item in message.album {
            for attribute in item.attributes {
                guard let markup = attribute as? ReplyMarkupMessageAttribute, markup.flags.contains(.inline) else {
                    continue
                }
                let rows = markup.rows.map { $0.buttons }.filter { !$0.isEmpty }
                if rows.isEmpty {
                    continue
                }
                self.message = item
                self.rows = rows
                return
            }
        }
        return nil
    }

    /// What the bubble's layout reads of a message's inline keyboard (EngineMessage's equality does not look at its
    /// attributes): the titles of its rows; nil without one.
    static func fingerprint(_ message: Dialog2k17Message) -> String? {
        guard let keyboard = Dialog2k17InlineKeyboard(message: message) else {
            return nil
        }
        return keyboard.rows.map { row in row.map { $0.title }.joined(separator: "\u{1}") }.joined(separator: "\u{2}")
    }
}

/// An inline keyboard's frames: the keyboard's in the row (under `anchor`, the bubble or a sticker's frame, on the
/// bubble's side), each button's in the keyboard.
struct Dialog2k17InlineKeyboardLayout {
    let frame: CGRect
    let buttonFrames: [[CGRect]]

    /// As wide as `anchor`, or as the widest row's titles need, at most `maxWidth`.
    init(keyboard: Dialog2k17InlineKeyboard, anchor: CGRect, isOutgoing: Bool, maxWidth: CGFloat) {
        let tokens = Tokens2k17.DialogBots.InlineKeyboard.self
        var natural: CGFloat = 0.0
        for row in keyboard.rows {
            var rowWidth = tokens.spacing * CGFloat(max(0, row.count - 1))
            for button in row {
                rowWidth += dialogBots2k17TextWidth(button.title, font: tokens.titleFont) + tokens.titleInset * 2.0
            }
            natural = max(natural, rowWidth)
        }
        let width = floorToScreenPixels(max(anchor.width, min(maxWidth, natural)))
        let x = isOutgoing ? anchor.maxX - width : anchor.minX
        var buttonFrames: [[CGRect]] = []
        var y: CGFloat = 0.0
        for row in keyboard.rows {
            if !buttonFrames.isEmpty {
                y += tokens.spacing
            }
            let count = CGFloat(row.count)
            let buttonWidth = (width - tokens.spacing * (count - 1.0)) / count
            var frames: [CGRect] = []
            for index in 0 ..< row.count {
                let minX = floorToScreenPixels(CGFloat(index) * (buttonWidth + tokens.spacing))
                let maxX = index == row.count - 1 ? width : floorToScreenPixels(CGFloat(index) * (buttonWidth + tokens.spacing) + buttonWidth)
                frames.append(CGRect(x: minX, y: y, width: maxX - minX, height: tokens.buttonHeight))
            }
            buttonFrames.append(frames)
            y += tokens.buttonHeight
        }
        self.frame = CGRect(x: x, y: anchor.maxY + tokens.topSpacing, width: width, height: y)
        self.buttonFrames = buttonFrames
    }

    /// The room the keyboard takes under its anchor.
    var heightBelowAnchor: CGFloat {
        return Tokens2k17.DialogBots.InlineKeyboard.topSpacing + self.frame.height
    }
}

/// A bot's inline keyboard under a bubble: its buttons where the layout puts them; a tap reports the button.
final class Dialog2k17InlineKeyboardView: UIView {
    private var buttonViews: [Dialog2k17KeyboardButtonView] = []
    private var buttons: [ReplyMarkupButton] = []

    var buttonPressed: ((ReplyMarkupButton) -> Void)?

    func update(keyboard: Dialog2k17InlineKeyboard, layout: Dialog2k17InlineKeyboardLayout, colors: Tokens2k17.DialogBots.Colors) {
        let tokens = Tokens2k17.DialogBots.InlineKeyboard.self
        var buttons: [ReplyMarkupButton] = []
        var frames: [CGRect] = []
        for (rowIndex, row) in keyboard.rows.enumerated() {
            for (index, button) in row.enumerated() where rowIndex < layout.buttonFrames.count && index < layout.buttonFrames[rowIndex].count {
                buttons.append(button)
                frames.append(layout.buttonFrames[rowIndex][index])
            }
        }
        self.buttons = buttons
        while self.buttonViews.count < buttons.count {
            let buttonView = Dialog2k17KeyboardButtonView()
            let index = self.buttonViews.count
            buttonView.pressed = { [weak self] in
                guard let self, index < self.buttons.count else {
                    return
                }
                self.buttonPressed?(self.buttons[index])
            }
            self.addSubview(buttonView)
            self.buttonViews.append(buttonView)
        }
        for (index, buttonView) in self.buttonViews.enumerated() {
            if index < buttons.count {
                buttonView.isHidden = false
                buttonView.frame = frames[index]
                var isEnabled = true
                if case .disabled = buttons[index].action {
                    isEnabled = false
                }
                buttonView.update(title: buttons[index].title, isEnabled: isEnabled, font: tokens.titleFont, cornerRadius: tokens.cornerRadius, strokeWidth: tokens.strokeWidth, titleInset: tokens.titleInset, colors: colors)
            } else {
                buttonView.isHidden = true
            }
        }
    }
}

// MARK: - The reply keyboard in the keyboard's place

/// A bot's reply keyboard in the system keyboard's place: its rows of buttons (a row's buttons share its width) on the
/// panel's background, scrolling when they do not fit; a tap reports the button. The host sets its frame (down to the
/// screen's bottom), the room at its bottom (`bottomInset`: the home indicator's) and its sides (`sideInsets`).
final class Dialog2k17ReplyKeyboardView: UIView {
    private let scrollView: UIScrollView
    private var buttonViews: [Dialog2k17KeyboardButtonView] = []
    private var rows: [ReplyMarkupRow] = []
    private var buttons: [ReplyMarkupButton] = []

    var bottomInset: CGFloat = 0.0 {
        didSet {
            if self.bottomInset != oldValue {
                self.setNeedsLayout()
            }
        }
    }
    var sideInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0) {
        didSet {
            if self.sideInsets != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    var buttonPressed: ((ReplyMarkupButton) -> Void)?

    override init(frame: CGRect) {
        self.scrollView = UIScrollView()
        self.scrollView.alwaysBounceVertical = false
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.scrollsToTop = false

        super.init(frame: frame)

        self.addSubview(self.scrollView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The panel's height for `rowCount` rows, the bottom inset not included, at most `maxHeight`.
    static func height(rowCount: Int, maxHeight: CGFloat) -> CGFloat {
        return min(maxHeight, Dialog2k17ReplyKeyboardView.contentHeight(rowCount: rowCount))
    }

    private static func contentHeight(rowCount: Int) -> CGFloat {
        let tokens = Tokens2k17.DialogBots.ReplyKeyboard.self
        let count = CGFloat(max(1, rowCount))
        return tokens.inset * 2.0 + count * tokens.buttonHeight + (count - 1.0) * tokens.spacing
    }

    func update(keyboard: Dialog2k17ReplyKeyboard, colors: Tokens2k17.DialogBots.Colors, isDark: Bool) {
        let tokens = Tokens2k17.DialogBots.ReplyKeyboard.self
        self.backgroundColor = colors.panelBackground
        self.scrollView.indicatorStyle = isDark ? .white : .black
        self.rows = keyboard.rows.filter { !$0.buttons.isEmpty }
        self.buttons = self.rows.flatMap { $0.buttons }
        while self.buttonViews.count < self.buttons.count {
            let buttonView = Dialog2k17KeyboardButtonView()
            let index = self.buttonViews.count
            buttonView.pressed = { [weak self] in
                guard let self, index < self.buttons.count else {
                    return
                }
                self.buttonPressed?(self.buttons[index])
            }
            self.scrollView.addSubview(buttonView)
            self.buttonViews.append(buttonView)
        }
        for (index, buttonView) in self.buttonViews.enumerated() {
            if index < self.buttons.count {
                buttonView.isHidden = false
                var isEnabled = true
                if case .disabled = self.buttons[index].action {
                    isEnabled = false
                }
                buttonView.update(title: self.buttons[index].title, isEnabled: isEnabled, font: tokens.titleFont, cornerRadius: tokens.cornerRadius, strokeWidth: Tokens2k17.DialogBots.InlineKeyboard.strokeWidth, titleInset: tokens.titleInset, colors: colors)
            } else {
                buttonView.isHidden = true
            }
        }
        self.scrollView.contentOffset = CGPoint()
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBots.ReplyKeyboard.self
        let size = self.bounds.size
        self.scrollView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: max(0.0, size.height - self.bottomInset))
        let left = self.sideInsets.left + tokens.inset
        let width = max(0.0, size.width - self.sideInsets.left - self.sideInsets.right - tokens.inset * 2.0)
        var y = tokens.inset
        var index = 0
        for row in self.rows {
            let count = CGFloat(row.buttons.count)
            let buttonWidth = (width - tokens.spacing * (count - 1.0)) / count
            for column in 0 ..< row.buttons.count {
                guard index < self.buttonViews.count else {
                    break
                }
                let minX = left + floorToScreenPixels(CGFloat(column) * (buttonWidth + tokens.spacing))
                let maxX = column == row.buttons.count - 1 ? left + width : left + floorToScreenPixels(CGFloat(column) * (buttonWidth + tokens.spacing) + buttonWidth)
                self.buttonViews[index].frame = CGRect(x: minX, y: y, width: maxX - minX, height: tokens.buttonHeight)
                index += 1
            }
            y += tokens.buttonHeight + tokens.spacing
        }
        self.scrollView.contentSize = CGSize(width: size.width, height: Dialog2k17ReplyKeyboardView.contentHeight(rowCount: self.rows.count))
    }
}

// MARK: - The commands in the keyboard's place

/// A bot's commands in the system keyboard's place: a row each, «/command» and its description under it, hairlines
/// between them, scrolling when they do not fit; a tap reports the command. The host sets its frame, its bottom room and
/// its sides as the reply keyboard's.
final class Dialog2k17BotCommandsView: UIView {
    private let scrollView: UIScrollView
    private var rowViews: [Dialog2k17BotCommandRowView] = []
    private var commands: [BotCommand] = []

    var bottomInset: CGFloat = 0.0 {
        didSet {
            if self.bottomInset != oldValue {
                self.setNeedsLayout()
            }
        }
    }
    var sideInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0) {
        didSet {
            if self.sideInsets != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    var commandPressed: ((BotCommand) -> Void)?

    override init(frame: CGRect) {
        self.scrollView = UIScrollView()
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.scrollsToTop = false

        super.init(frame: frame)

        self.addSubview(self.scrollView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The panel's height for `count` commands, the bottom inset not included: at most maxVisibleRows rows, and at most
    /// `maxHeight`.
    static func height(count: Int, maxHeight: CGFloat) -> CGFloat {
        let tokens = Tokens2k17.DialogBots.Commands.self
        let rows = min(CGFloat(max(1, count)), tokens.maxVisibleRows)
        return min(maxHeight, ceil(rows * tokens.rowHeight))
    }

    func update(commands: [BotCommand], colors: Tokens2k17.DialogBots.Colors, isDark: Bool) {
        self.commands = commands
        self.backgroundColor = colors.rowBackground
        self.scrollView.indicatorStyle = isDark ? .white : .black
        while self.rowViews.count < commands.count {
            let rowView = Dialog2k17BotCommandRowView()
            let index = self.rowViews.count
            rowView.pressed = { [weak self] in
                guard let self, index < self.commands.count else {
                    return
                }
                self.commandPressed?(self.commands[index])
            }
            self.scrollView.addSubview(rowView)
            self.rowViews.append(rowView)
        }
        for (index, rowView) in self.rowViews.enumerated() {
            if index < commands.count {
                rowView.isHidden = false
                rowView.update(command: commands[index], hasSeparator: index < commands.count - 1, colors: colors)
            } else {
                rowView.isHidden = true
            }
        }
        self.scrollView.contentOffset = CGPoint()
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBots.Commands.self
        let size = self.bounds.size
        self.scrollView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: max(0.0, size.height - self.bottomInset))
        for (index, rowView) in self.rowViews.enumerated() where index < self.commands.count {
            rowView.sideInsets = self.sideInsets
            rowView.frame = CGRect(x: 0.0, y: CGFloat(index) * tokens.rowHeight, width: size.width, height: tokens.rowHeight)
        }
        self.scrollView.contentSize = CGSize(width: size.width, height: CGFloat(self.commands.count) * tokens.rowHeight)
    }
}

/// A command's row: «/command» and its description, a hairline under it; it dims while pressed.
private final class Dialog2k17BotCommandRowView: Dialog2k17DimmingControl {
    private let commandLabel: UILabel
    private let descriptionLabel: UILabel
    private let separatorView: UIView

    var sideInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0) {
        didSet {
            if self.sideInsets != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    override init(frame: CGRect) {
        let tokens = Tokens2k17.DialogBots.Commands.self
        self.commandLabel = UILabel()
        self.commandLabel.font = tokens.commandFont
        self.commandLabel.numberOfLines = 1
        self.commandLabel.lineBreakMode = .byTruncatingTail
        self.commandLabel.isUserInteractionEnabled = false
        self.descriptionLabel = UILabel()
        self.descriptionLabel.font = tokens.descriptionFont
        self.descriptionLabel.numberOfLines = 1
        self.descriptionLabel.lineBreakMode = .byTruncatingTail
        self.descriptionLabel.isUserInteractionEnabled = false
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.commandLabel)
        self.addSubview(self.descriptionLabel)
        self.addSubview(self.separatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(command: BotCommand, hasSeparator: Bool, colors: Tokens2k17.DialogBots.Colors) {
        self.commandLabel.text = "/" + command.text
        self.commandLabel.textColor = colors.commandText
        self.descriptionLabel.text = command.description
        self.descriptionLabel.textColor = colors.descriptionText
        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator
        self.accessibilityLabel = command.description.isEmpty ? "/" + command.text : "/\(command.text), \(command.description)"
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBots.Commands.self
        let size = self.bounds.size
        let left = self.sideInsets.left + tokens.textLeft
        let maxX = max(left, size.width - self.sideInsets.right - tokens.textLeft)
        if (self.descriptionLabel.text ?? "").isEmpty {
            // A command alone: in the middle of its row.
            self.descriptionLabel.isHidden = true
            self.commandLabel.frame = moreScreen2k17TextFrame(font: tokens.commandFont, x: left, baseline: floorToScreenPixels(size.height / 2.0 + tokens.commandFont.capHeight / 2.0), maxX: maxX)
        } else {
            self.descriptionLabel.isHidden = false
            self.commandLabel.frame = moreScreen2k17TextFrame(font: tokens.commandFont, x: left, baseline: tokens.commandBaseline, maxX: maxX)
            self.descriptionLabel.frame = moreScreen2k17TextFrame(font: tokens.descriptionFont, x: left, baseline: tokens.descriptionBaseline, maxX: maxX)
        }
        self.separatorView.frame = CGRect(x: left, y: size.height - UIScreenPixel, width: max(0.0, size.width - left), height: UIScreenPixel)
    }
}

// MARK: - The go-down button

/// The round button over the list's bottom right that goes down to the newest messages: a disc with a hairline ring and a
/// light shadow, a thin chevron down, and the unread count's badge on its top edge while there is one. It dims while
/// pressed. The list shows and hides it (setShown).
final class Dialog2k17GoDownButton: UIControl {
    private let discView: UIView
    private let chevronView: UIImageView
    private let badgeView: UIView
    private let badgeLabel: UILabel
    private var badgeText: String?
    private(set) var isShown = false

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        let tokens = Tokens2k17.DialogBots.GoDown.self
        self.discView = UIView()
        self.discView.isUserInteractionEnabled = false
        self.discView.layer.cornerRadius = tokens.size / 2.0
        self.discView.layer.borderWidth = tokens.ringWidth
        self.discView.layer.shadowOpacity = 1.0
        self.discView.layer.shadowRadius = tokens.shadowRadius
        self.discView.layer.shadowOffset = CGSize(width: 0.0, height: tokens.shadowOffsetY)
        self.discView.layer.shadowPath = UIBezierPath(ovalIn: CGRect(x: 0.0, y: 0.0, width: tokens.size, height: tokens.size)).cgPath
        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false
        self.badgeView = UIView()
        self.badgeView.isUserInteractionEnabled = false
        self.badgeView.layer.cornerRadius = tokens.badgeHeight / 2.0
        self.badgeView.isHidden = true
        self.badgeLabel = UILabel()
        self.badgeLabel.font = tokens.badgeFont
        self.badgeLabel.textAlignment = .center
        self.badgeLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect(x: 0.0, y: 0.0, width: tokens.size, height: tokens.size))

        self.addSubview(self.discView)
        self.addSubview(self.chevronView)
        self.badgeView.addSubview(self.badgeLabel)
        self.addSubview(self.badgeView)

        self.alpha = 0.0
        self.isHidden = true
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
            let alpha: CGFloat = self.isHighlighted ? Tokens2k17.More.highlightedAlpha : 1.0
            if self.isHighlighted {
                self.discView.alpha = alpha
                self.chevronView.alpha = alpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.discView.alpha = alpha
                    self.chevronView.alpha = alpha
                })
            }
        }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // A little more than the disc, as the bar's buttons are.
        return self.bounds.insetBy(dx: -6.0, dy: -6.0).contains(point)
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(colors: Tokens2k17.DialogBots.Colors, unreadCount: Int, countText: String, accessibilityLabel: String, unreadAccessibility: String?) {
        let tokens = Tokens2k17.DialogBots.GoDown.self
        self.discView.backgroundColor = colors.goDownBackground
        self.discView.layer.borderColor = colors.goDownRing.cgColor
        self.discView.layer.shadowColor = colors.goDownShadow.cgColor
        self.chevronView.image = DialogBots2k17Icon.goDown.image(color: colors.goDownChevron)
        self.badgeView.backgroundColor = colors.badgeBackground
        self.badgeLabel.textColor = colors.badgeText
        self.badgeText = unreadCount > 0 ? countText : nil
        self.badgeView.isHidden = self.badgeText == nil
        self.badgeLabel.text = self.badgeText
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityValue = unreadAccessibility
        if let badgeText = self.badgeText {
            let width = max(tokens.badgeHeight, dialogBots2k17TextWidth(badgeText, font: tokens.badgeFont) + tokens.badgePadding * 2.0)
            self.badgeView.bounds = CGRect(x: 0.0, y: 0.0, width: width, height: tokens.badgeHeight)
            self.badgeLabel.frame = CGRect(x: 0.0, y: 0.0, width: width, height: tokens.badgeHeight)
        }
        self.setNeedsLayout()
    }

    /// Shows or hides the button, with a short fade and scale.
    func setShown(_ isShown: Bool, animated: Bool) {
        if self.isShown == isShown {
            return
        }
        self.isShown = isShown
        let tokens = Tokens2k17.DialogBots.GoDown.self
        let hiddenTransform = CGAffineTransform(scaleX: tokens.hiddenScale, y: tokens.hiddenScale)
        if isShown {
            self.isHidden = false
            if !animated {
                self.layer.removeAllAnimations()
                self.alpha = 1.0
                self.transform = .identity
                return
            }
            if self.alpha == 0.0 {
                self.transform = hiddenTransform
            }
            UIView.animate(withDuration: tokens.appearDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut], animations: {
                self.alpha = 1.0
                self.transform = .identity
            })
        } else {
            if !animated {
                self.layer.removeAllAnimations()
                self.alpha = 0.0
                self.transform = .identity
                self.isHidden = true
                return
            }
            UIView.animate(withDuration: tokens.appearDuration, delay: 0.0, options: [.beginFromCurrentState, .curveEaseIn], animations: {
                self.alpha = 0.0
                self.transform = hiddenTransform
            }, completion: { [weak self] _ in
                guard let self, !self.isShown else {
                    return
                }
                self.isHidden = true
                self.transform = .identity
            })
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBots.GoDown.self
        let size = self.bounds.size
        self.discView.frame = CGRect(origin: CGPoint(), size: size)
        self.chevronView.frame = CGRect(origin: CGPoint(), size: size)
        self.badgeView.center = CGPoint(x: size.width / 2.0, y: tokens.badgeCenterY)
    }
}
