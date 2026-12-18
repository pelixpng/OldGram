import Foundation
import UIKit
import Display
import TelegramPresentationData

// OldGram: the 2к17 News tab's title menu (NewsScreen2k17), as the 2018 reference app's news title opened its list of
// feeds: the title «Новости ⌄» (the Messages tab's title button, MessagesTitleButton2k17) opens, under the bar, a light
// blurred panel over the dimmed feed with a row per feed, the one shown checked. There are two: «Новости», the posts and
// stories of what is in the main chat list, and «Архив», the same feed of what is in Telegram's archive. The reference's
// «Друзья», «Фотографии», «Видеозаписи», «Трансляции» and «Настроить новости» are left out. A row closes the menu and
// shows its feed, the title then naming it («Архив ⌄»); a tap on the dimmed feed, on the title, on the tab or leaving the
// screen closes it. The choice is remembered (NewsSettings2k17). Metrics and colours are in Tokens2k17.News.Menu, the
// archive's glyph in NewsIcon2k17.

/// What the News tab shows: the app's (UserDefaults), the same for every account; the news until the archive is chosen.
enum NewsSettings2k17 {
    private static let showsArchiveKey = "OldGram.2k17.News.showsArchive"

    /// The archive's feed and stories rather than the main ones.
    static var showsArchive: Bool {
        get {
            return UserDefaults.standard.bool(forKey: NewsSettings2k17.showsArchiveKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: NewsSettings2k17.showsArchiveKey)
        }
    }
}

/// The title menu's colours for `theme`: night for a dark theme, day otherwise.
func newsMenu2k17Colors(theme: PresentationTheme) -> Tokens2k17.News.Menu.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.News.Menu.night : Tokens2k17.News.Menu.day
}

/// The margin around the checkmark's ink in its image, so that the image's size is whole points.
private let newsMenu2k17CheckmarkMargin = CGSize(width: 0.5, height: 0.75)

/// The reference's checkmark (UIKit's cell checkmark of the time) in `color`: a short arm down to the corner and a long
/// one up to the right, 1.8 pt strokes with round ends, its ink Tokens2k17.News.Menu.checkmarkSize with
/// newsMenu2k17CheckmarkMargin around it. Traced from the screenshot, in the ink's box: the short arm from (0.9, 7.25) to
/// the corner at (5.25, 11.6), the long one up to (16.1, 0.9). Cached per colour; main thread only.
private func newsMenu2k17Checkmark(color: UIColor) -> UIImage {
    let key = color.argb
    if let image = newsMenu2k17CheckmarkImages[key] {
        return image
    }
    let inkSize = Tokens2k17.News.Menu.checkmarkSize
    let margin = newsMenu2k17CheckmarkMargin
    let size = CGSize(width: inkSize.width + margin.width * 2.0, height: inkSize.height + margin.height * 2.0)
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.translateBy(x: margin.width, y: margin.height)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(1.8)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: CGPoint(x: 0.9, y: 7.25))
        context.addLine(to: CGPoint(x: 5.25, y: 11.6))
        context.addLine(to: CGPoint(x: 16.1, y: 0.9))
        context.strokePath()
    }
    newsMenu2k17CheckmarkImages[key] = image
    return image
}

private var newsMenu2k17CheckmarkImages: [UInt32: UIImage] = [:]

/// The menu under the bar: the rows «Новости» and «Архив» on a blurred panel over the dimmed feed; a tap on the dimmed
/// part closes it.
final class NewsMenu2k17View: UIView {
    private let dimView: UIControl
    /// The panel's clip, from the bar's bottom edge down to the panel's bottom: the panel slides out from under that
    /// edge, and under the clip only the dimming takes touches.
    private let panelClipView: UIView
    private let panelView: UIVisualEffectView
    /// «Новости», then «Архив».
    private let rows: [NewsMenu2k17Row]
    private let separatorView: UIView
    private var isDark: Bool = false
    private var blurStyle: UIBlurEffect.Style = Tokens2k17.News.Menu.day.blurStyle
    private var currentLayout: (size: CGSize, top: CGFloat, leftInset: CGFloat, rightInset: CGFloat)?

    /// A row was pressed: true for «Архив».
    var selected: ((Bool) -> Void)?
    var dismissRequested: (() -> Void)?

    override init(frame: CGRect) {
        self.dimView = UIControl()
        self.dimView.backgroundColor = UIColor.black
        self.panelClipView = UIView()
        self.panelClipView.clipsToBounds = true
        self.panelView = UIVisualEffectView(effect: UIBlurEffect(style: Tokens2k17.News.Menu.day.blurStyle))
        self.panelView.clipsToBounds = true
        self.rows = [NewsMenu2k17Row(), NewsMenu2k17Row()]
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // The dimming under the panel too: the panel blurs the dimmed feed, as the reference's did.
        self.addSubview(self.dimView)
        self.addSubview(self.panelClipView)
        self.panelClipView.addSubview(self.panelView)
        for row in self.rows {
            self.panelView.contentView.addSubview(row)
        }
        self.panelView.contentView.addSubview(self.separatorView)

        self.dimView.addTarget(self, action: #selector(self.dimTapped), for: .touchUpInside)
        self.dimView.isAccessibilityElement = false
        self.rows[0].pressed = { [weak self] in
            self?.selected?(false)
        }
        self.rows[1].pressed = { [weak self] in
            self?.selected?(true)
        }
        self.accessibilityViewIsModal = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func dimTapped() {
        self.dismissRequested?()
    }

    /// VoiceOver's escape gesture closes the menu, as a tap on the dimmed feed does.
    override func accessibilityPerformEscape() -> Bool {
        self.dismissRequested?()
        return true
    }

    func update(strings: NewsScreen2k17Strings, colors: Tokens2k17.News.Menu.Colors, isDark: Bool, showsArchive: Bool) {
        self.isDark = isDark
        if self.blurStyle != colors.blurStyle {
            self.blurStyle = colors.blurStyle
            self.panelView.effect = UIBlurEffect(style: colors.blurStyle)
        }
        self.separatorView.backgroundColor = colors.separator
        let glyphSize = Tokens2k17.News.Menu.glyphSize
        let checkmark = newsMenu2k17Checkmark(color: colors.checkmark)
        self.rows[0].update(glyph: TabBar2k17Icon.news.image(color: colors.glyph, size: glyphSize), title: strings.title, isSelected: !showsArchive, checkmark: checkmark, colors: colors)
        self.rows[1].update(glyph: NewsIcon2k17.archive(size: glyphSize, color: colors.glyph), title: strings.archive, isSelected: showsArchive, checkmark: checkmark, colors: colors)
        if let currentLayout = self.currentLayout {
            self.updateLayout(size: currentLayout.size, top: currentLayout.top, leftInset: currentLayout.leftInset, rightInset: currentLayout.rightInset)
        }
    }

    private var panelHeight: CGFloat {
        return Tokens2k17.News.Menu.rowHeight * CGFloat(self.rows.count)
    }

    /// The menu over a screen `size` big, its panel from `top` (the bar's bottom).
    func updateLayout(size: CGSize, top: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        self.currentLayout = (size, top, leftInset, rightInset)
        self.dimView.frame = CGRect(x: 0.0, y: top, width: size.width, height: max(0.0, size.height - top))
        if self.dimView.layer.animationKeys() == nil {
            self.dimView.alpha = self.dimAlpha
        }
        let rowHeight = Tokens2k17.News.Menu.rowHeight
        self.panelClipView.frame = CGRect(x: 0.0, y: top, width: size.width, height: min(self.panelHeight, max(0.0, size.height - top)))
        if self.panelView.layer.animationKeys() == nil {
            self.panelView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: self.panelHeight)
        }
        for (index, row) in self.rows.enumerated() {
            row.frame = CGRect(x: 0.0, y: rowHeight * CGFloat(index), width: size.width, height: rowHeight)
            row.updateLayout(leftInset: leftInset, rightInset: rightInset)
        }
        // The hairline under the first row, from the titles' left edge; the last row has none, as in the reference.
        let separatorX = leftInset + Tokens2k17.News.Menu.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: rowHeight - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }

    private var dimAlpha: CGFloat {
        return self.isDark ? Tokens2k17.News.Menu.nightDimAlpha : Tokens2k17.News.Menu.dimAlpha
    }

    /// Nothing above the bar's bottom edge: the bar under the menu keeps its touches there (its title closes the menu).
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if let currentLayout = self.currentLayout, point.y < currentLayout.top {
            return false
        }
        return super.point(inside: point, with: event)
    }

    /// The panel slides down from the bar's bottom edge (its clip hides it above that edge) and the dimming fades in.
    func animateIn() {
        let panelFrame = self.panelView.frame
        self.panelView.frame = panelFrame.offsetBy(dx: 0.0, dy: -panelFrame.height)
        self.dimView.alpha = 0.0
        UIView.animate(withDuration: Tokens2k17.News.Menu.animationDuration, delay: 0.0, options: [.curveEaseOut], animations: {
            self.panelView.frame = panelFrame
            self.dimView.alpha = self.dimAlpha
        })
    }

    /// The panel slides back up and the dimming fades out; then `completion`.
    func animateOut(completion: @escaping () -> Void) {
        self.isUserInteractionEnabled = false
        let panelFrame = self.panelView.frame
        UIView.animate(withDuration: Tokens2k17.News.Menu.animationDuration, delay: 0.0, options: [.curveEaseIn], animations: {
            self.panelView.frame = panelFrame.offsetBy(dx: 0.0, dy: -panelFrame.height)
            self.dimView.alpha = 0.0
        }, completion: { _ in
            completion()
        })
    }
}

/// A row of the menu: the grey glyph, the title, and the checkmark on the row shown; shaded while pressed.
private final class NewsMenu2k17Row: UIControl {
    private let glyphView: UIImageView
    private let titleLabel: UILabel
    private let checkmarkView: UIImageView
    private var colors: Tokens2k17.News.Menu.Colors?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.News.Menu.titleFont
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
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                self.backgroundColor = self.isHighlighted ? self.colors?.highlightedBackground : nil
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(glyph: UIImage, title: String, isSelected: Bool, checkmark: UIImage, colors: Tokens2k17.News.Menu.Colors) {
        self.colors = colors
        self.backgroundColor = self.isHighlighted ? colors.highlightedBackground : nil
        self.glyphView.image = glyph
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.title
        self.checkmarkView.image = checkmark
        self.checkmarkView.isHidden = !isSelected
        self.accessibilityLabel = title
        self.accessibilityTraits = isSelected ? [.button, .selected] : .button
    }

    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size
        let glyphSize = Tokens2k17.News.Menu.glyphSize
        self.glyphView.frame = CGRect(x: moreScreen2k17Round(leftInset + Tokens2k17.News.Menu.glyphCenterX - glyphSize / 2.0), y: moreScreen2k17Round((size.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)

        // The checkmark's ink ends checkmarkRightInset before the right safe edge, centred on the row.
        let margin = newsMenu2k17CheckmarkMargin
        let inkSize = Tokens2k17.News.Menu.checkmarkSize
        let checkmarkSize = CGSize(width: inkSize.width + margin.width * 2.0, height: inkSize.height + margin.height * 2.0)
        let checkmarkFrame = CGRect(x: size.width - rightInset - Tokens2k17.News.Menu.checkmarkRightInset - inkSize.width - margin.width, y: moreScreen2k17Round((size.height - checkmarkSize.height) / 2.0), width: checkmarkSize.width, height: checkmarkSize.height)
        self.checkmarkView.frame = checkmarkFrame

        let titleX = leftInset + Tokens2k17.News.Menu.titleLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.News.Menu.titleFont, x: titleX, baseline: Tokens2k17.News.Menu.titleBaseline, maxX: checkmarkFrame.minX - Tokens2k17.More.titleTrailingSpacing)
    }
}
