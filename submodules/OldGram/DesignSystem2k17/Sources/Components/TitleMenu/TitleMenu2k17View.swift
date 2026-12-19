import Foundation
import UIKit
import Display
import TelegramPresentationData

// OldGram: the 2к17 title menu, the dropdown the reference app of 2018 opened from a screen's title (a dialog's
// «Показать вложения» / «Отключить уведомления» / «Настройки беседы» / «Очистить историю», «Вложения»' kinds,
// «Группы» / «Управление»), shared by the 2к17 screens whose title has a chevron. Under the bar: a light blurred panel
// the full width, a 44 pt row per item (a grey glyph, TitleMenu2k17Icon, the title, a blue checkmark on the checked
// row), a hairline under every row but the last; everything else under the bar dimmed. It drops down from under the bar
// while the dimming fades in, and goes back the same way. A row or the dimming tells the host, which closes it (the
// menu never closes itself). Metrics and colours are in Tokens2k17.TitleMenu.

/// A row of the title menu: `id` comes back through `TitleMenu2k17View.itemSelected`; the checked row has the
/// checkmark at its right.
struct TitleMenu2k17Item: Equatable {
    let id: String
    let title: String
    let icon: TitleMenu2k17Icon
    let isChecked: Bool
}

/// The menu over its host's whole bounds (the host sets its frame): put it under the bar and the bar's hairline, over
/// everything else, and keep it there; it is hidden while closed. Give it the items, then open it. Above `top` it takes
/// no touches, so that the bar keeps them (the title closes the menu again).
final class TitleMenu2k17View: UIView {
    private let dimView: UIControl
    /// The panel's clip, from `top` down to the panel's bottom: the panel slides out from under the bar's bottom edge.
    private let panelClipView: UIView
    private let panelView: UIVisualEffectView
    /// Over the blur: the reference's panel is lighter than the blur alone.
    private let panelTintView: UIView
    private var rowViews: [TitleMenu2k17RowView] = []
    private var separatorViews: [UIView] = []
    private var colors: Tokens2k17.TitleMenu.Colors = Tokens2k17.TitleMenu.day
    private var blurStyle: UIBlurEffect.Style = Tokens2k17.TitleMenu.day.blurStyle
    private var isDark = false
    private var currentLayout: (size: CGSize, top: CGFloat, leftInset: CGFloat, rightInset: CGFloat)?
    /// Counts the changes setOpen makes: an animation's end acts only if no later change came.
    private var transitionCount = 0

    /// Open, or opening; false once a close has begun.
    private(set) var isOpen = false

    /// A row was pressed: its item's id. The menu stays open: the host closes it.
    var itemSelected: ((String) -> Void)?
    /// The dimmed screen was tapped (or VoiceOver's escape gesture made): the host closes the menu.
    var dimTapped: (() -> Void)?

    override init(frame: CGRect) {
        self.dimView = UIControl()
        self.dimView.backgroundColor = UIColor.black
        self.dimView.alpha = 0.0
        self.dimView.isAccessibilityElement = false
        self.panelClipView = UIView()
        self.panelClipView.clipsToBounds = true
        self.panelView = UIVisualEffectView(effect: UIBlurEffect(style: Tokens2k17.TitleMenu.day.blurStyle))
        self.panelView.clipsToBounds = true
        self.panelTintView = UIView()
        self.panelTintView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // The dimming under the panel too: the panel blurs the dimmed screen, as the reference's did.
        self.addSubview(self.dimView)
        self.addSubview(self.panelClipView)
        self.panelClipView.addSubview(self.panelView)
        self.panelView.contentView.addSubview(self.panelTintView)

        self.dimView.addTarget(self, action: #selector(self.dimPressed), for: .touchUpInside)
        self.isHidden = true
        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func dimPressed() {
        self.dimTapped?()
    }

    /// VoiceOver's escape gesture closes the menu, as a tap on the dimmed screen does.
    override func accessibilityPerformEscape() -> Bool {
        self.dimTapped?()
        return true
    }

    /// The rows (in order) and the theme's colours; while the menu is open, it changes in place (a mute item's title).
    func update(items: [TitleMenu2k17Item], presentationData: PresentationData) {
        let isDark = presentationData.theme.overallDarkAppearance
        if isDark != self.isDark {
            self.isDark = isDark
            self.colors = isDark ? Tokens2k17.TitleMenu.night : Tokens2k17.TitleMenu.day
            self.updateColors()
        }

        while self.rowViews.count < items.count {
            let rowView = TitleMenu2k17RowView()
            rowView.pressed = { [weak self, weak rowView] in
                guard let self, let id = rowView?.itemId else {
                    return
                }
                self.itemSelected?(id)
            }
            self.panelView.contentView.addSubview(rowView)
            self.rowViews.append(rowView)
            let separatorView = UIView()
            separatorView.isUserInteractionEnabled = false
            separatorView.backgroundColor = self.colors.separator
            self.panelView.contentView.addSubview(separatorView)
            self.separatorViews.append(separatorView)
        }
        while self.rowViews.count > items.count {
            self.rowViews.removeLast().removeFromSuperview()
            self.separatorViews.removeLast().removeFromSuperview()
        }
        for (rowView, item) in zip(self.rowViews, items) {
            rowView.update(item: item, colors: self.colors)
        }
        self.layoutContent()
    }

    /// In the host's bounds (`size`): the panel from `top` (the bar's bottom) down, the dim over the rest; the rows'
    /// content inside the safe insets.
    func updateLayout(size: CGSize, top: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        self.currentLayout = (size, top, leftInset, rightInset)
        self.layoutContent()
    }

    /// Opens or closes the menu, sliding the panel down from under the bar (or back up) and fading the dimming in (or
    /// out), or at once. `completion` runs once the menu is open or closed, unless another setOpen changed it first; at
    /// once if it already is.
    func setOpen(_ isOpen: Bool, animated: Bool, completion: (() -> Void)?) {
        if self.isOpen == isOpen {
            completion?()
            return
        }
        if !self.isAnimating {
            // The panel and the dimming where the present state has them (a first open: up out of sight), for the
            // animation to start from.
            self.layoutContent()
        }
        self.isOpen = isOpen
        self.transitionCount += 1
        let transitionCount = self.transitionCount

        if isOpen {
            self.isHidden = false
            self.isUserInteractionEnabled = true
            self.accessibilityViewIsModal = true
        } else {
            // The screen under it takes touches again as soon as the menu starts to close.
            self.isUserInteractionEnabled = false
            self.accessibilityViewIsModal = false
        }
        let panelTransform = isOpen ? CGAffineTransform.identity : self.closedPanelTransform
        let dimAlpha = isOpen ? self.dimAlpha : 0.0
        let finish: () -> Void = { [weak self] in
            guard let self, self.transitionCount == transitionCount else {
                return
            }
            if !self.isOpen {
                self.isHidden = true
            }
            // A layout or a change of the items during the animation.
            self.layoutContent()
            completion?()
        }
        if animated {
            let curve: UIView.AnimationOptions = isOpen ? .curveEaseOut : .curveEaseIn
            UIView.animate(withDuration: Tokens2k17.TitleMenu.animationDuration, delay: 0.0, options: [.beginFromCurrentState, curve], animations: {
                self.panelView.transform = panelTransform
                self.dimView.alpha = dimAlpha
            }, completion: { _ in
                finish()
            })
        } else {
            self.panelView.layer.removeAllAnimations()
            self.dimView.layer.removeAllAnimations()
            self.panelView.transform = panelTransform
            self.dimView.alpha = dimAlpha
            finish()
        }
        if isOpen {
            UIAccessibility.post(notification: .screenChanged, argument: self.rowViews.first)
        }
    }

    // MARK: Layout

    private var panelHeight: CGFloat {
        return Tokens2k17.TitleMenu.rowHeight * CGFloat(self.rowViews.count)
    }

    /// The closed panel: moved up out of its clip, under the bar.
    private var closedPanelTransform: CGAffineTransform {
        return CGAffineTransform(translationX: 0.0, y: -self.panelHeight)
    }

    private var dimAlpha: CGFloat {
        return self.isDark ? Tokens2k17.TitleMenu.nightDimAlpha : Tokens2k17.TitleMenu.dimAlpha
    }

    /// Whether the panel or the dimming is on its way (setOpen's animation).
    private var isAnimating: Bool {
        return self.panelView.layer.animationKeys() != nil || self.dimView.layer.animationKeys() != nil
    }

    private func layoutContent() {
        guard let layout = self.currentLayout else {
            return
        }
        let size = layout.size
        let top = layout.top
        let panelHeight = self.panelHeight
        let rowHeight = Tokens2k17.TitleMenu.rowHeight

        self.dimView.frame = CGRect(x: 0.0, y: top, width: size.width, height: max(0.0, size.height - top))
        self.panelClipView.frame = CGRect(x: 0.0, y: top, width: size.width, height: min(panelHeight, max(0.0, size.height - top)))
        // The panel's place through its bounds and centre: its transform slides it.
        self.panelView.bounds = CGRect(x: 0.0, y: 0.0, width: size.width, height: panelHeight)
        self.panelView.center = CGPoint(x: size.width / 2.0, y: panelHeight / 2.0)
        if !self.isAnimating {
            self.panelView.transform = self.isOpen ? CGAffineTransform.identity : self.closedPanelTransform
            self.dimView.alpha = self.isOpen ? self.dimAlpha : 0.0
        }
        self.panelTintView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: panelHeight)

        let separatorX = layout.leftInset + Tokens2k17.TitleMenu.separatorLeft
        for (index, rowView) in self.rowViews.enumerated() {
            rowView.frame = CGRect(x: 0.0, y: rowHeight * CGFloat(index), width: size.width, height: rowHeight)
            rowView.contentInsets = (layout.leftInset, layout.rightInset)
            // The hairline in the row's last pixel, under every row but the last, as in the reference.
            let separatorView = self.separatorViews[index]
            separatorView.isHidden = index == self.rowViews.count - 1
            separatorView.frame = CGRect(x: separatorX, y: rowHeight * CGFloat(index + 1) - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        }
    }

    private func updateColors() {
        if self.blurStyle != self.colors.blurStyle {
            self.blurStyle = self.colors.blurStyle
            self.panelView.effect = UIBlurEffect(style: self.colors.blurStyle)
        }
        self.panelTintView.backgroundColor = self.colors.panelTint
        for separatorView in self.separatorViews {
            separatorView.backgroundColor = self.colors.separator
        }
        if self.isOpen && !self.isAnimating {
            self.dimView.alpha = self.dimAlpha
        }
    }

    /// Nothing above the bar's bottom edge: the bar under the menu keeps its touches there.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if let currentLayout = self.currentLayout, point.y < currentLayout.top {
            return false
        }
        return super.point(inside: point, with: event)
    }
}

/// The margin around the checkmark's ink in its image, so that the image's size is whole points.
private let titleMenu2k17CheckmarkMargin = CGSize(width: 0.5, height: 0.75)

private var titleMenu2k17CheckmarkImages: [UInt32: UIImage] = [:]

/// The reference's checkmark (UIKit's cell checkmark of the time) in `color`: a short arm down to the corner and a long
/// one up to the right, round ends, its ink Tokens2k17.TitleMenu.checkmarkSize with titleMenu2k17CheckmarkMargin around
/// it. In the ink's box: the short arm from (0.9, 7.25) to the corner at (5.25, 11.6), the long one up to (16.1, 0.9)
/// (the News menu's, traced from the same checkmark). Cached per colour; main thread only.
private func titleMenu2k17Checkmark(color: UIColor) -> UIImage {
    let key = color.argb
    if let image = titleMenu2k17CheckmarkImages[key] {
        return image
    }
    let inkSize = Tokens2k17.TitleMenu.checkmarkSize
    let margin = titleMenu2k17CheckmarkMargin
    let size = CGSize(width: inkSize.width + margin.width * 2.0, height: inkSize.height + margin.height * 2.0)
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.translateBy(x: margin.width, y: margin.height)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(Tokens2k17.TitleMenu.checkmarkLineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: CGPoint(x: 0.9, y: 7.25))
        context.addLine(to: CGPoint(x: 5.25, y: 11.6))
        context.addLine(to: CGPoint(x: 16.1, y: 0.9))
        context.strokePath()
    }
    titleMenu2k17CheckmarkImages[key] = image
    return image
}

/// A row of the menu: the grey glyph, the title, the checkmark on the checked row; shaded while pressed.
private final class TitleMenu2k17RowView: UIControl {
    private let glyphView: UIImageView
    private let titleLabel: UILabel
    private let checkmarkView: UIImageView
    private var highlightedBackground: UIColor?
    private(set) var itemId: String?

    /// The left and right safe insets the content keeps inside.
    var contentInsets: (left: CGFloat, right: CGFloat) = (0.0, 0.0) {
        didSet {
            if self.contentInsets != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false
        self.glyphView.contentMode = .center
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.TitleMenu.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false
        self.checkmarkView = UIImageView()
        self.checkmarkView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the row gets touches over the blur, not only its glyph and letters.
        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.glyphView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.checkmarkView)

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
            if self.isHighlighted != oldValue {
                self.backgroundColor = self.isHighlighted ? self.highlightedBackground : nil
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(item: TitleMenu2k17Item, colors: Tokens2k17.TitleMenu.Colors) {
        self.itemId = item.id
        self.highlightedBackground = colors.highlightedBackground
        self.backgroundColor = self.isHighlighted ? colors.highlightedBackground : nil
        self.glyphView.image = item.icon.image(color: colors.glyph)
        self.titleLabel.text = item.title
        self.titleLabel.textColor = colors.title
        self.checkmarkView.image = titleMenu2k17Checkmark(color: colors.checkmark)
        self.checkmarkView.isHidden = !item.isChecked
        self.accessibilityLabel = item.title
        self.accessibilityTraits = item.isChecked ? [.button, .selected] : .button
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.TitleMenu.self
        let size = self.bounds.size
        let leftInset = self.contentInsets.left
        let rightInset = self.contentInsets.right

        // The glyph's square centred glyphCenterX from the left safe edge and on the row.
        let glyphSize = tokens.glyphSize
        self.glyphView.frame = CGRect(x: moreScreen2k17Round(leftInset + tokens.glyphCenterX - glyphSize / 2.0), y: moreScreen2k17Round((size.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)

        // The checkmark's ink ends checkmarkRightInset before the right safe edge, centred on the row.
        let margin = titleMenu2k17CheckmarkMargin
        let inkSize = tokens.checkmarkSize
        let checkmarkSize = CGSize(width: inkSize.width + margin.width * 2.0, height: inkSize.height + margin.height * 2.0)
        let checkmarkFrame = CGRect(x: size.width - rightInset - tokens.checkmarkRightInset - inkSize.width - margin.width, y: moreScreen2k17Round((size.height - checkmarkSize.height) / 2.0), width: checkmarkSize.width, height: checkmarkSize.height)
        self.checkmarkView.frame = checkmarkFrame

        let titleX = leftInset + tokens.titleLeft
        let titleMaxX = self.checkmarkView.isHidden ? size.width - rightInset - tokens.titleRightSpacing : checkmarkFrame.minX - tokens.titleRightSpacing
        self.titleLabel.frame = moreScreen2k17TextFrame(font: tokens.titleFont, x: titleX, baseline: tokens.titleBaseline, maxX: titleMaxX)
    }
}
