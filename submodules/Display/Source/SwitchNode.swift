import Foundation
import UIKit
import AsyncDisplayKit

// OldGram: no liquid glass: the switch is the app's classic switch (`ClassicSwitchView`), not UIKit's UISwitch, which
// is Liquid Glass on iOS 26 and later.
open class SwitchNode: ASDisplayNode {
    public var valueUpdated: ((Bool) -> Void)?
    
    private var switchView: ClassicSwitchView {
        return self.view as! ClassicSwitchView
    }
    
    public var frameColor = UIColor(rgb: 0xe0e0e0) {
        didSet {
            if self.isNodeLoaded {
                if oldValue != self.frameColor {
                    self.switchView.tintColor = self.frameColor
                }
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
                if oldValue != self.contentColor {
                    self.switchView.onTintColor = self.contentColor
                }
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
    
    override public init() {
        super.init()
        
        self.setViewBlock({
            return ClassicSwitchView()
        })
    }
    
    override open func didLoad() {
        super.didLoad()
        
        self.view.isAccessibilityElement = false
        
        self.switchView.backgroundColor = self.backgroundColor
        self.switchView.tintColor = self.frameColor
        self.switchView.onTintColor = self.contentColor
        
        self.switchView.setOn(self._isOn, animated: false)
        
        self.switchView.addTarget(self, action: #selector(switchValueChanged(_:)), for: .valueChanged)
    }
    
    public func setOn(_ value: Bool, animated: Bool) {
        self._isOn = value
        if self.isNodeLoaded {
            self.switchView.setOn(value, animated: animated)
        }
    }
    
    override open func calculateSizeThatFits(_ constrainedSize: CGSize) -> CGSize {
        // OldGram: no liquid glass: the classic 51×31 switch on every iOS (UIKit's glass switch is 63×28).
        return CGSize(width: 51.0, height: 31.0)
    }
    
    @objc func switchValueChanged(_ view: ClassicSwitchView) {
        self._isOn = view.isOn
        self.valueUpdated?(view.isOn)
    }
}
