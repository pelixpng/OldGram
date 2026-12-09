import Foundation
import Display
import UIKit
import AsyncDisplayKit

import LegacyComponents

// OldGram: no liquid glass: the icon switch is the app's classic switch (`ClassicSwitchView`) with TGIconSwitchView's
// icons on its knob, a check when on and a cross when off over a red track, instead of TGIconSwitchView, a UISwitch,
// which is Liquid Glass on iOS 26 and later.
private final class IconSwitchNodeView: ClassicSwitchView {
    private let onIconLayer = SimpleLayer()
    private let offIconLayer = SimpleLayer()
    private var positiveContentColor: UIColor?
    private var negativeContentColor: UIColor?
    private var isLocked: Bool = false
    /// The state the icons show; it follows the knob's side.
    private var iconsShowOn: Bool = false
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        self.offTintColor = UIColor.red
        self.knobContentLayer.addSublayer(self.onIconLayer)
        self.knobContentLayer.addSublayer(self.offIconLayer)
        self.updateIconImages()
        self.updateIconVisibility()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    /// A clear positive color: no icons, the plain track, and a lock while locked (TGIconSwitchView's mode).
    private var isPlain: Bool {
        return self.positiveContentColor == UIColor.clear
    }
    
    func setPositiveContentColor(_ color: UIColor) {
        self.positiveContentColor = color
        self.offTintColor = self.isPlain ? nil : UIColor.red
        self.updateIconImages()
        self.updateIconVisibility()
    }
    
    func setNegativeContentColor(_ color: UIColor) {
        self.negativeContentColor = color
        self.updateIconImages()
    }
    
    func updateIsLocked(_ isLocked: Bool) {
        if self.isLocked == isLocked {
            return
        }
        self.isLocked = isLocked
        self.updateIconImages()
        let previousOffIconAlpha = CGFloat(self.offIconLayer.opacity)
        self.updateIconVisibility()
        if self.isPlain {
            self.offIconLayer.animateAlpha(from: previousOffIconAlpha, to: CGFloat(self.offIconLayer.opacity), duration: 0.2)
        }
    }
    
    override func knobSideUpdated(isOn: Bool, animated: Bool) {
        super.knobSideUpdated(isOn: isOn, animated: animated)
        
        if self.iconsShowOn == isOn {
            return
        }
        self.iconsShowOn = isOn
        self.updateIconVisibility()
        
        if animated && !self.isPlain {
            let incomingLayer = isOn ? self.onIconLayer : self.offIconLayer
            let outgoingLayer = isOn ? self.offIconLayer : self.onIconLayer
            outgoingLayer.animateAlpha(from: 1.0, to: 0.0, duration: 0.25)
            outgoingLayer.animateScale(from: 1.0, to: 0.2, duration: 0.25)
            incomingLayer.animateAlpha(from: 0.0, to: 1.0, duration: 0.25)
            incomingLayer.animateSpring(from: 0.2 as NSNumber, to: 1.0 as NSNumber, keyPath: "transform.scale", duration: 0.5)
        }
    }
    
    private func updateIconImages() {
        let onImage = self.positiveContentColor.flatMap { color in
            generateTintedImage(image: TGComponentsImageNamed("PermissionSwitchOn.png"), color: color)
        }
        let offImageName = (self.isLocked || self.isPlain) ? "Item List/SwitchLockIcon" : "PermissionSwitchOff.png"
        let offImage = self.negativeContentColor.flatMap { color in
            generateTintedImage(image: TGComponentsImageNamed(offImageName), color: color)
        }
        // The icons sit at the knob's center (the knob content layer's origin).
        for (layer, image) in [(self.onIconLayer, onImage), (self.offIconLayer, offImage)] {
            layer.contents = image?.cgImage
            layer.contentsScale = image?.scale ?? UIScreenScale
            layer.bounds = CGRect(origin: CGPoint(), size: image?.size ?? CGSize())
            layer.position = CGPoint()
        }
    }
    
    private func updateIconVisibility() {
        if self.isPlain {
            self.onIconLayer.isHidden = true
            self.offIconLayer.opacity = (self.isLocked && !self.iconsShowOn) ? 1.0 : 0.0
        } else {
            self.onIconLayer.isHidden = false
            self.onIconLayer.opacity = self.iconsShowOn ? 1.0 : 0.0
            self.offIconLayer.opacity = self.iconsShowOn ? 0.0 : 1.0
        }
    }
}

open class IconSwitchNode: ASDisplayNode {
    public var valueUpdated: ((Bool) -> Void)?
    
    private var switchView: IconSwitchNodeView {
        return self.view as! IconSwitchNodeView
    }
    
    public var frameColor = UIColor(rgb: 0xe0e0e0) {
        didSet {
            if self.isNodeLoaded {
                self.switchView.tintColor = self.frameColor
            }
        }
    }
    public var handleColor = UIColor(rgb: 0xffffff) {
        didSet {
            if self.isNodeLoaded {
                //self.switchView.thumbTintColor = self.handleColor
            }
        }
    }
    public var contentColor = UIColor(rgb: 0x42d451) {
        didSet {
            if self.isNodeLoaded {
                self.switchView.onTintColor = self.contentColor
            }
        }
    }
    public var positiveContentColor = UIColor(rgb: 0x00ff00) {
        didSet {
            if self.isNodeLoaded {
                self.switchView.setPositiveContentColor(self.positiveContentColor)
            }
        }
    }
    public var negativeContentColor = UIColor(rgb: 0xff0000) {
        didSet {
            if self.isNodeLoaded {
                self.switchView.setNegativeContentColor(self.negativeContentColor)
            }
        }
    }
    
    private var _isOn: Bool = false
    public var isOn: Bool {
        get {
            return self._isOn
        } set(value) {
            if (value != self._isOn) {
                self._isOn = value
                if self.isNodeLoaded {
                    self.switchView.setOn(value, animated: false)
                }
            }
        }
    }
    
    private var _isLocked: Bool = false
    
    override public init() {
        super.init()
        
        self.setViewBlock({
            return IconSwitchNodeView()
        })
    }
    
    override open func didLoad() {
        super.didLoad()
        
        self.switchView.backgroundColor = self.backgroundColor
        self.switchView.tintColor = self.frameColor
        self.switchView.onTintColor = self.contentColor
        self.switchView.updateIsLocked(self._isLocked)
        self.switchView.setNegativeContentColor(self.negativeContentColor)
        self.switchView.setPositiveContentColor(self.positiveContentColor)
        
        self.switchView.setOn(self._isOn, animated: false)
        
        self.switchView.addTarget(self, action: #selector(switchValueChanged(_:)), for: .valueChanged)
    }
    
    public func setOn(_ value: Bool, animated: Bool) {
        self._isOn = value
        if self.isNodeLoaded {
            self.switchView.setOn(value, animated: animated)
        }
    }
    
    public func updateIsLocked(_ value: Bool) {
        if self._isLocked == value {
            return
        }
        self._isLocked = value
        if self.isNodeLoaded {
            self.switchView.updateIsLocked(value)
        }
    }
    
    override open func calculateSizeThatFits(_ constrainedSize: CGSize) -> CGSize {
        return CGSize(width: 51.0, height: 31.0)
    }
    
    @objc func switchValueChanged(_ view: ClassicSwitchView) {
        self.valueUpdated?(view.isOn)
    }
}
