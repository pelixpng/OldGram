import Foundation
import UIKit

// OldGram: no liquid glass: the classic switch, drawn by the app. On iOS 26 and later UIKit draws UISwitch as Liquid
// Glass (a 63×28 track whose knob turns into a refracting lens while it is touched), and the iOS 27 SDK has no way to
// turn that off, so the app's switches (SwitchNode, IconSwitchNode, SwitchComponent, the profile's rows) use this
// control instead. It is the iOS 13–18 look: a 51×31 track filled with `tintColor` when off and `onTintColor` when on,
// and a round white knob with a soft shadow that widens while it is pressed. A tap flips it; a drag moves the knob to
// the side under the finger, and the switch takes that side when the finger lifts. Like UISwitch it sends
// `.valueChanged` only for the user's changes (not for `isOn` or `setOn(_:animated:)`), plays a light tap, and reads
// to VoiceOver as a switch whose value is "1" or "0".
// It follows its touches itself rather than through UIControl's tracking, as UISwitch does since iOS 13, so `isTracking`
// stays false: a list's vertical pan that starts on it still scrolls the list (`ListViewScroller` refuses to pan while
// a control under the finger is tracking). As UISwitch, it keeps a single tap and a drag along it from the recognizers
// around it.
open class ClassicSwitchView: UIControl {
    /// The classic switch's size (UISwitch's before iOS 26).
    public static let classicSize = CGSize(width: 51.0, height: 31.0)

    private static let knobInset: CGFloat = 2.0
    /// How much wider the knob grows while a finger is on the switch.
    private static let pressedKnobExtension: CGFloat = 7.0
    /// How far a finger moves before a touch is a drag rather than a tap.
    private static let dragThreshold: CGFloat = 4.0
    /// How far outside the switch a finger may lift and still flip it with a tap.
    private static let tapSlop: CGFloat = 44.0
    private static let animationDuration: Double = 0.25
    private static let defaultOnTintColor = UIColor(rgb: 0x34c759)
    private static let defaultOffTintColor = UIColor(dynamicProvider: { traitCollection in
        return traitCollection.userInterfaceStyle == .dark ? UIColor(rgb: 0x39393d) : UIColor(rgb: 0xe9e9ea)
    })
    private static let defaultThumbTintColor = UIColor.white

    private static var switchAccessibilityTraits: UIAccessibilityTraits {
        if #available(iOS 17.0, *) {
            return [.button, .toggleButton]
        } else {
            // UISwitch's own trait, which iOS 17 made public as `.toggleButton`.
            return [.button, UIAccessibilityTraits(rawValue: 0x20000000000000)]
        }
    }

    private let contentLayer = CALayer()
    private let trackLayer = CALayer()
    private let knobShadowLayer = CALayer()
    private let knobLayer = CALayer()
    /// What the knob shows (an icon switch's icons): it moves and widens with the knob, without a shadow. Its origin is
    /// the knob's center, so a sublayer at (0, 0) stays centered on the knob.
    public let knobContentLayer = CALayer()

    private var _isOn: Bool = false
    /// The side the knob is on: `isOn`, or while a finger drags it, the side it was dragged to.
    public private(set) var isKnobOn: Bool = false
    private var isPressed: Bool = false
    /// The finger the switch follows, from its touch down to its lift or cancel.
    private var trackingTouch: UITouch?
    private var trackingStartLocation = CGPoint()
    private var trackingDidMove: Bool = false
    private var explicitTintColor: UIColor?
    private let hapticFeedback = HapticFeedback()

    /// The track's color when on (UISwitch's green when nil).
    public var onTintColor: UIColor? {
        didSet {
            self.updateLayers(animated: false)
        }
    }

    /// The knob's color (white when nil).
    public var thumbTintColor: UIColor? {
        didSet {
            self.updateLayers(animated: false)
        }
    }

    /// The track's color when off, over `tintColor` (an icon switch's red track).
    public var offTintColor: UIColor? {
        didSet {
            self.updateLayers(animated: false)
        }
    }

    /// The track's color when off, as UISwitch's `tintColor` (the system's light gray when nil).
    override open var tintColor: UIColor! {
        get {
            return super.tintColor
        } set(value) {
            self.explicitTintColor = value
            super.tintColor = value
            self.updateLayers(animated: false)
        }
    }

    override open var isEnabled: Bool {
        didSet {
            self.updateLayers(animated: false)
        }
    }

    public var isOn: Bool {
        get {
            return self._isOn
        } set(value) {
            self.setOn(value, animated: false)
        }
    }

    override public init(frame: CGRect) {
        super.init(frame: frame)

        self.isAccessibilityElement = true
        self.accessibilityTraits = ClassicSwitchView.switchAccessibilityTraits

        self.knobShadowLayer.shadowColor = UIColor.black.cgColor
        self.knobShadowLayer.shadowOpacity = 0.15
        self.knobShadowLayer.shadowRadius = 4.0
        self.knobShadowLayer.shadowOffset = CGSize(width: 0.0, height: 3.0)

        self.knobLayer.shadowColor = UIColor.black.cgColor
        self.knobLayer.shadowOpacity = 0.06
        self.knobLayer.shadowRadius = 0.5
        self.knobLayer.shadowOffset = CGSize(width: 0.0, height: 3.0)
        self.knobLayer.borderWidth = UIScreenPixel
        self.knobLayer.borderColor = UIColor(white: 0.0, alpha: 0.04).cgColor

        self.contentLayer.addSublayer(self.trackLayer)
        self.contentLayer.addSublayer(self.knobShadowLayer)
        self.contentLayer.addSublayer(self.knobLayer)
        self.knobLayer.addSublayer(self.knobContentLayer)
        self.layer.addSublayer(self.contentLayer)

        self.updateLayers(animated: false)
    }

    required public init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    open func setOn(_ on: Bool, animated: Bool) {
        self._isOn = on
        self.setKnobOn(on, animated: animated)
    }

    /// The knob moved to a side: a drag past the middle, a tap, or `setOn`. A subclass updates what the knob shows.
    open func knobSideUpdated(isOn: Bool, animated: Bool) {
    }

    override open func sizeThatFits(_ size: CGSize) -> CGSize {
        return ClassicSwitchView.classicSize
    }

    override open var intrinsicContentSize: CGSize {
        return ClassicSwitchView.classicSize
    }

    override open func layoutSubviews() {
        super.layoutSubviews()

        self.updateLayers(animated: false)
    }

    override open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        self.updateLayers(animated: false)
    }

    private func setKnobOn(_ isKnobOn: Bool, animated: Bool) {
        let sideChanged = self.isKnobOn != isKnobOn
        self.isKnobOn = isKnobOn
        self.updateLayers(animated: animated)
        if sideChanged {
            self.knobSideUpdated(isOn: isKnobOn, animated: animated)
        }
    }

    private func knobFrame(bounds: CGRect) -> CGRect {
        let inset = ClassicSwitchView.knobInset
        let height = max(0.0, bounds.height - inset * 2.0)
        var width = height
        if self.isPressed {
            width = max(height, min(bounds.width - inset * 2.0, height + ClassicSwitchView.pressedKnobExtension))
        }
        let x = self.isKnobOn ? (bounds.width - inset - width) : inset
        return CGRect(origin: CGPoint(x: x, y: inset), size: CGSize(width: width, height: height))
    }

    private func updateLayers(animated: Bool) {
        let bounds = CGRect(origin: CGPoint(), size: self.bounds.size)
        let knobFrame = self.knobFrame(bounds: bounds)
        let knobBounds = CGRect(origin: CGPoint(), size: knobFrame.size)
        let knobRadius = knobFrame.height * 0.5
        let knobPath = UIBezierPath(roundedRect: knobBounds, cornerRadius: knobRadius).cgPath

        let trackColor: UIColor
        if self.isKnobOn {
            trackColor = self.onTintColor ?? ClassicSwitchView.defaultOnTintColor
        } else {
            trackColor = self.offTintColor ?? self.explicitTintColor ?? ClassicSwitchView.defaultOffTintColor
        }
        let thumbColor = self.thumbTintColor ?? ClassicSwitchView.defaultThumbTintColor

        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(ClassicSwitchView.animationDuration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        } else {
            CATransaction.setDisableActions(true)
        }

        self.contentLayer.frame = bounds
        self.contentLayer.opacity = self.isEnabled ? 1.0 : 0.5

        self.trackLayer.frame = bounds
        self.trackLayer.cornerRadius = bounds.height * 0.5
        self.trackLayer.backgroundColor = trackColor.resolvedColor(with: self.traitCollection).cgColor

        for layer in [self.knobShadowLayer, self.knobLayer] {
            layer.frame = knobFrame
            layer.cornerRadius = knobRadius
            layer.shadowPath = knobPath
        }
        self.knobLayer.backgroundColor = thumbColor.resolvedColor(with: self.traitCollection).cgColor

        self.knobContentLayer.bounds = CGRect(origin: CGPoint(x: -knobFrame.width * 0.5, y: -knobFrame.height * 0.5), size: knobFrame.size)
        self.knobContentLayer.position = CGPoint(x: knobFrame.width * 0.5, y: knobFrame.height * 0.5)

        CATransaction.commit()
    }

    // The switch's own touch handling (UIControl's, which would set `isTracking`, is not called).
    override open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard self.isEnabled, self.trackingTouch == nil, let touch = touches.first else {
            return
        }
        self.trackingTouch = touch
        self.trackingStartLocation = touch.location(in: self)
        self.trackingDidMove = false
        self.isPressed = true
        self.updateLayers(animated: true)
    }

    override open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = self.trackingTouch, touches.contains(touch) else {
            return
        }
        let location = touch.location(in: self)
        if !self.trackingDidMove {
            if abs(location.x - self.trackingStartLocation.x) < ClassicSwitchView.dragThreshold {
                return
            }
            self.trackingDidMove = true
        }
        let isKnobOn = location.x > self.bounds.width * 0.5
        if isKnobOn != self.isKnobOn {
            self.setKnobOn(isKnobOn, animated: true)
        }
    }

    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = self.trackingTouch, touches.contains(touch) else {
            return
        }
        let value: Bool
        if self.trackingDidMove {
            value = self.isKnobOn
        } else if self.bounds.insetBy(dx: -ClassicSwitchView.tapSlop, dy: -ClassicSwitchView.tapSlop).contains(touch.location(in: self)) {
            value = !self._isOn
        } else {
            value = self._isOn
        }
        self.finishTracking(value: value)
    }

    override open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = self.trackingTouch, touches.contains(touch) else {
            return
        }
        self.finishTracking(value: self._isOn)
    }

    /// As UISwitch's: a single tap that lands on the switch and a drag along it are the switch's, not those of the
    /// recognizers around it (a row's tap, a list item's swipe, the tab or page swipe). A list's vertical pan begins.
    override open func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer.view !== self && self.isEnabled {
            if let tapRecognizer = gestureRecognizer as? UITapGestureRecognizer, tapRecognizer.numberOfTapsRequired == 1, tapRecognizer.numberOfTouchesRequired == 1 {
                return false
            }
            if let panRecognizer = gestureRecognizer as? UIPanGestureRecognizer {
                let translation = panRecognizer.translation(in: self)
                if abs(translation.x) > abs(translation.y) {
                    return false
                }
            }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    private func finishTracking(value: Bool) {
        let valueChanged = value != self._isOn
        self.isPressed = false
        self.trackingTouch = nil
        self.trackingDidMove = false
        self._isOn = value
        self.setKnobOn(value, animated: true)
        if valueChanged {
            self.hapticFeedback.impact(.light)
            self.sendActions(for: .valueChanged)
        }
    }

    override open var accessibilityValue: String? {
        get {
            return self._isOn ? "1" : "0"
        } set(value) {
            super.accessibilityValue = value
        }
    }

    override open func accessibilityActivate() -> Bool {
        guard self.isEnabled else {
            return false
        }
        self.setOn(!self._isOn, animated: true)
        self.sendActions(for: .valueChanged)
        return true
    }
}
