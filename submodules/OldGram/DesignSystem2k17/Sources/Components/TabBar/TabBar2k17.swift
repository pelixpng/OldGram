import Foundation
import UIKit
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import UIKitRuntimeUtils
import TabBarUI

// OldGram: the 2к17 bottom tab bar, shown by Telegram's tab bar controller in place of its own
// (TabBarControllerImpl.customBar). An opaque bar across the bottom edge with a hairline and a faint shadow on top,
// equal tabs with an icon each and no titles, and a red badge cut out of the icon under it. Metrics and colours are
// in Tokens2k17.TabBar, the icons in TabBar2k17Icon.
public final class TabBar2k17: TabBarControllerCustomBar {
    public var view: UIView {
        return self.barView
    }

    public var itemSelected: ((Int, Bool) -> Void)?

    private struct Layout {
        let width: CGFloat
        let selectedIndex: Int
        let colors: Tokens2k17.TabBar.Colors
    }

    /// The tabs' icons, in order. A tab past the end shows its tabBarItem's own image.
    private let icons: [TabBar2k17Icon]

    private let barView: UIView
    private let shadowView: TabBar2k17ShadowView
    private let backgroundView: UIView
    private let separatorView: UIView
    private var itemViews: [TabBar2k17ItemView] = []

    private var items: [UITabBarItem] = []
    private var badgeListenerKeys: [Int] = []

    private var strings: TabBar2k17Strings
    private var stringsDisposable: Disposable?

    private var layout: Layout?

    /// `icons` are the tabs' icons in order; VoiceOver names the tabs after them, in the app's language.
    public init(context: AccountContext, icons: [TabBar2k17Icon]) {
        self.icons = icons
        self.strings = TabBar2k17Strings(languageCode: context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)

        self.barView = UIView()
        // The shadow hangs above the bar's bounds.
        self.barView.clipsToBounds = false
        self.barView.accessibilityTraits = .tabBar

        self.shadowView = TabBar2k17ShadowView()
        self.backgroundView = UIView()
        self.backgroundView.isUserInteractionEnabled = false
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        self.barView.addSubview(self.shadowView)
        self.barView.addSubview(self.backgroundView)
        self.barView.addSubview(self.separatorView)

        self.stringsDisposable = (context.sharedContext.presentationData
        |> map { presentationData -> String in
            return presentationData.strings.baseLanguageCode
        }
        |> distinctUntilChanged
        |> deliverOnMainQueue).start(next: { [weak self] languageCode in
            guard let self else {
                return
            }
            self.strings = TabBar2k17Strings(languageCode: languageCode)
            self.updateItemViews(transition: .immediate)
        })
    }

    deinit {
        self.stringsDisposable?.dispose()
        self.removeBadgeListeners()
    }

    public func update(items: [UITabBarItem], selectedIndex: Int, theme: PresentationTheme, width: CGFloat, bottomInset: CGFloat, transition: ContainedViewLayoutTransition) -> CGFloat {
        self.setItems(items)

        let colors = theme.overallDarkAppearance ? Tokens2k17.TabBar.night : Tokens2k17.TabBar.day
        let layout = Layout(width: width, selectedIndex: selectedIndex, colors: colors)
        self.layout = layout

        let height = Tokens2k17.TabBar.height + bottomInset
        let shadowHeight = Tokens2k17.TabBar.shadowHeight

        self.backgroundView.backgroundColor = colors.background
        self.separatorView.backgroundColor = colors.separator
        self.shadowView.isHidden = !colors.hasShadow

        tabBar2k17UpdateFrame(view: self.shadowView, frame: CGRect(x: 0.0, y: -shadowHeight, width: width, height: shadowHeight), transition: transition)
        tabBar2k17UpdateFrame(view: self.backgroundView, frame: CGRect(x: 0.0, y: 0.0, width: width, height: height), transition: transition)
        tabBar2k17UpdateFrame(view: self.separatorView, frame: CGRect(x: 0.0, y: 0.0, width: width, height: UIScreenPixel), transition: transition)

        for index in 0 ..< self.itemViews.count {
            tabBar2k17UpdateFrame(view: self.itemViews[index], frame: TabBar2k17.itemFrame(index: index, count: self.itemViews.count, width: width), transition: transition)
        }
        self.updateItemViews(transition: transition)

        return height
    }

    public func frameForItem(at index: Int) -> CGRect? {
        guard let layout = self.layout, index >= 0, index < self.itemViews.count else {
            return nil
        }
        return TabBar2k17.itemFrame(index: index, count: self.itemViews.count, width: layout.width)
    }

    /// Equal tabs across the full width, each the bar's own height (the bottom inset under them takes no taps).
    private static func itemFrame(index: Int, count: Int, width: CGFloat) -> CGRect {
        let itemWidth = width / CGFloat(count)
        let minX = floorToScreenPixels(itemWidth * CGFloat(index))
        let maxX = index == count - 1 ? width : floorToScreenPixels(itemWidth * CGFloat(index + 1))
        return CGRect(x: minX, y: 0.0, width: maxX - minX, height: Tokens2k17.TabBar.height)
    }

    /// Follows the tabs' items: one item view each, and a badge listener on each item.
    private func setItems(_ items: [UITabBarItem]) {
        if items.count == self.items.count && zip(items, self.items).allSatisfy({ $0 === $1 }) {
            return
        }

        self.removeBadgeListeners()
        self.items = items

        while self.itemViews.count > items.count {
            self.itemViews.removeLast().removeFromSuperview()
        }
        while self.itemViews.count < items.count {
            let index = self.itemViews.count
            let itemView = TabBar2k17ItemView()
            itemView.tapped = { [weak self] in
                self?.itemSelected?(index, false)
            }
            itemView.longPressed = { [weak self] in
                self?.itemSelected?(index, true)
            }
            self.barView.addSubview(itemView)
            self.itemViews.append(itemView)
        }

        for (index, item) in items.enumerated() {
            self.itemViews[index].item = item
            self.itemViews[index].badgeValue = item.badgeValue
        }
        self.badgeListenerKeys = items.enumerated().map { index, item in
            return UITabBarItem_addSetBadgeListener(item, { [weak self] value in
                guard let self, index < self.itemViews.count else {
                    return
                }
                self.itemViews[index].badgeValue = value
                self.updateItemViews(transition: .immediate)
            })
        }
    }

    private func removeBadgeListeners() {
        for (item, key) in zip(self.items, self.badgeListenerKeys) {
            item.removeSetBadgeListener(key)
        }
        self.badgeListenerKeys = []
    }

    /// The items' icons, badges and accessibility, for the last layout.
    private func updateItemViews(transition: ContainedViewLayoutTransition) {
        guard let layout = self.layout else {
            return
        }
        for (index, itemView) in self.itemViews.enumerated() {
            let isSelected = index == layout.selectedIndex
            let color = isSelected ? layout.colors.selectedIcon : layout.colors.icon

            let image: UIImage?
            if index < self.icons.count {
                image = self.icons[index].image(color: color)
                itemView.accessibilityLabel = self.strings.name(of: self.icons[index])
            } else {
                image = itemView.item?.image?.withRenderingMode(.alwaysTemplate)
                itemView.accessibilityLabel = itemView.item?.title
            }
            itemView.accessibilityTraits = isSelected ? [.button, .selected] : .button
            itemView.update(image: image, tintColor: color, colors: layout.colors, transition: transition)
        }
    }
}

/// Moves `view` to `frame` with `transition`, or puts it there at once while it has no size yet (a view laid out for
/// the first time does not grow out of a corner).
private func tabBar2k17UpdateFrame(view: UIView, frame: CGRect, transition: ContainedViewLayoutTransition) {
    if view.bounds.isEmpty {
        view.frame = frame
    } else {
        transition.updateFrame(view: view, frame: frame)
    }
}

/// One tab: its icon, dimmed while pressed, and its badge.
private final class TabBar2k17ItemView: UIControl {
    private let iconView: UIImageView
    private let badgeView: TabBar2k17BadgeView

    var tapped: (() -> Void)?
    var longPressed: (() -> Void)?

    weak var item: UITabBarItem?
    /// The item's badgeValue; nothing is shown while it is nil or empty.
    var badgeValue: String?

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false
        self.iconView.contentMode = .center

        self.badgeView = TabBar2k17BadgeView()
        self.badgeView.isHidden = true

        super.init(frame: frame)

        // Transparent contents, so that the whole tab gets touches and not only its icon's pixels: a layer that
        // renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
        })?.cgImage

        self.addSubview(self.iconView)
        self.addSubview(self.badgeView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        // As UITabBar's buttons: one tab at a time, so two fingers never select two tabs at once.
        self.isExclusiveTouch = true

        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
        self.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(self.longPressGesture(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // The classic press: the icon dims at once and comes back when the finger lifts.
            if self.isHighlighted {
                self.iconView.layer.removeAllAnimations()
                self.iconView.alpha = Tokens2k17.TabBar.highlightedIconAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.iconView.alpha = 1.0
                })
            }
        }
    }

    /// The badge's text, or the item's description of it ("3 unread messages"); read when VoiceOver asks, as the item
    /// sets its description after its badge.
    override var accessibilityValue: String? {
        get {
            guard let badgeValue = self.badgeValue, !badgeValue.isEmpty else {
                return nil
            }
            return self.item?.accessibilityValue ?? badgeValue
        } set(value) {
        }
    }

    @objc private func touchUpInside() {
        self.tapped?()
    }

    @objc private func longPressGesture(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began {
            self.longPressed?()
        }
    }

    func update(image: UIImage?, tintColor: UIColor, colors: Tokens2k17.TabBar.Colors, transition: ContainedViewLayoutTransition) {
        let size = self.bounds.size
        let iconSize = Tokens2k17.TabBar.iconSize
        let iconFrame = CGRect(x: floorToScreenPixels((size.width - iconSize) / 2.0), y: Tokens2k17.TabBar.iconTop, width: iconSize, height: iconSize)

        self.iconView.image = image
        self.iconView.tintColor = tintColor
        tabBar2k17UpdateFrame(view: self.iconView, frame: iconFrame, transition: transition)

        if let badgeValue = self.badgeValue, !badgeValue.isEmpty {
            let badgeSize = self.badgeView.update(text: badgeValue, colors: colors)
            let offset = Tokens2k17.TabBar.badgeCenterOffset
            // The first character's circle is centred at the offset; wider badges grow to the right.
            let badgeOrigin = CGPoint(
                x: floorToScreenPixels(iconFrame.midX + offset.x - badgeSize.height / 2.0),
                y: floorToScreenPixels(iconFrame.midY + offset.y - badgeSize.height / 2.0)
            )
            let badgeFrame = CGRect(origin: badgeOrigin, size: badgeSize)
            if self.badgeView.isHidden {
                // A badge that appears is put in place at once.
                self.badgeView.frame = badgeFrame
                self.badgeView.isHidden = false
            } else {
                transition.updateFrame(view: self.badgeView, frame: badgeFrame)
            }
        } else {
            self.badgeView.isHidden = true
        }
    }
}

/// The red badge, with a ring in the bar's background colour around it that cuts it out of the icon under it. Its
/// bounds are the red shape's; the ring hangs outside them.
private final class TabBar2k17BadgeView: UIView {
    private let ringView: UIView
    private let fillView: UIView
    private let label: UILabel

    init() {
        self.ringView = UIView()
        self.fillView = UIView()
        self.label = UILabel()
        self.label.textAlignment = .center
        self.label.numberOfLines = 1
        self.label.font = Tokens2k17.TabBar.badgeFont

        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.clipsToBounds = false
        self.addSubview(self.ringView)
        self.addSubview(self.fillView)
        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Returns the badge's size: a circle for a single character, a capsule for wider text.
    func update(text: String, colors: Tokens2k17.TabBar.Colors) -> CGSize {
        let font = Tokens2k17.TabBar.badgeFont
        let height = Tokens2k17.TabBar.badgeHeight
        let ringWidth = Tokens2k17.TabBar.badgeRingWidth
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        let width = max(height, textWidth + Tokens2k17.TabBar.badgeHorizontalPadding * 2.0)

        self.ringView.backgroundColor = colors.background
        self.ringView.frame = CGRect(x: -ringWidth, y: -ringWidth, width: width + ringWidth * 2.0, height: height + ringWidth * 2.0)
        self.ringView.layer.cornerRadius = height / 2.0 + ringWidth

        self.fillView.backgroundColor = colors.badge
        self.fillView.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)
        self.fillView.layer.cornerRadius = height / 2.0

        self.label.text = text
        self.label.textColor = colors.badgeText
        self.label.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)

        return CGSize(width: width, height: height)
    }
}

/// The shadow above the separator: black fading out upwards (Tokens2k17.TabBar.shadowStops).
private final class TabBar2k17ShadowView: UIView {
    override class var layerClass: AnyClass {
        return CAGradientLayer.self
    }

    init() {
        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        if let gradientLayer = self.layer as? CAGradientLayer {
            gradientLayer.colors = Tokens2k17.TabBar.shadowStops.map { stop -> CGColor in
                return UIColor(white: 0.0, alpha: stop.alpha).cgColor
            }
            gradientLayer.locations = Tokens2k17.TabBar.shadowStops.map { stop -> NSNumber in
                return NSNumber(value: Double(stop.location))
            }
            gradientLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
            gradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
