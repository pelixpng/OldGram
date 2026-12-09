import Foundation
import UIKit
import Display
import ComponentFlow
import MeshTransform

private let backdropLayerClass: NSObject? = {
    let name = ("CA" as NSString).appendingFormat("BackdropLayer")
    if let cls = NSClassFromString(name as String) as AnyObject as? NSObject {
        return cls
    }
    return nil
}()

@inline(__always)
private func getMethod<T>(object: NSObject, selector: String) -> T? {
    guard let method = object.method(for: NSSelectorFromString(selector)) else {
        return nil
    }
    return unsafeBitCast(method, to: T.self)
}

private var cachedBackdropLayerAllocMethod: (@convention(c) (AnyObject, Selector) -> NSObject?, Selector)?
private func invokeBackdropLayerCreateMethod() -> NSObject? {
    guard let backdropLayerClass = backdropLayerClass else {
        return nil
    }
    if let cachedBackdropLayerAllocMethod {
        return cachedBackdropLayerAllocMethod.0(backdropLayerClass, cachedBackdropLayerAllocMethod.1)
    } else {
        let method: (@convention(c) (AnyObject, Selector) -> NSObject?)? = getMethod(object: backdropLayerClass, selector: "alloc")
        if let method {
            let selector = NSSelectorFromString("alloc")
            cachedBackdropLayerAllocMethod = (method, selector)
            return method(backdropLayerClass, selector)
        } else {
            return nil
        }
    }
}

private var cachedBackdropLayerInitMethod: (@convention(c) (NSObject, Selector) -> NSObject?, Selector)?
private func invokeBackdropLayerInitMethod(object: NSObject) -> NSObject? {
    if let cachedBackdropLayerInitMethod {
        return cachedBackdropLayerInitMethod.0(object, cachedBackdropLayerInitMethod.1)
    } else {
        let method: (@convention(c) (AnyObject, Selector) -> NSObject?)? = getMethod(object: object, selector: "init")
        if let method {
            let selector = NSSelectorFromString("init")
            cachedBackdropLayerInitMethod = (method, selector)
            return method(object, selector)
        } else {
            return nil
        }
    }
}

public func createBackdropLayer() -> CALayer? {
    return invokeBackdropLayerCreateMethod().flatMap(invokeBackdropLayerInitMethod) as? CALayer
}


private var cachedBackdropLayerSetScaleMethod: (@convention(c) (NSObject, Selector, Double) -> Void, Selector)?
private func invokeBackdropLayerSetScaleMethod(object: NSObject, scale: Double) {
    if let cachedBackdropLayerSetScaleMethod {
        cachedBackdropLayerSetScaleMethod.0(object, cachedBackdropLayerSetScaleMethod.1, scale)
    } else {
        let method: (@convention(c) (AnyObject, Selector, Double) -> Void)? = getMethod(object: object, selector: "setScale:")
        if let method {
            let selector = NSSelectorFromString("setScale:")
            cachedBackdropLayerSetScaleMethod = (method, selector)
            return method(object, selector, scale)
        }
    }
}

private final class BackdropLayerDelegate: NSObject, CALayerDelegate {
    func action(for layer: CALayer, forKey event: String) -> CAAction? {
        return nullAction
    }
}

/// OldGram: no liquid glass: the classic panel, the tint's flat fill over the classic frosted blur (Display's
/// NavigationBackgroundView: a blur only under a translucent fill, none under Reduce Transparency) with a hairline
/// outline, clipped to the shape. No saturation-boosting colour matrix, no refraction mesh.
final class LegacyGlassView: UIView {
    private struct Params: Equatable {
        let size: CGSize
        let shape: GlassBackgroundView.Shape
        let fillColor: UIColor
        let outlineColor: UIColor?
        let isReduceTransparencyEnabled: Bool
        
        init(size: CGSize, shape: GlassBackgroundView.Shape, fillColor: UIColor, outlineColor: UIColor?, isReduceTransparencyEnabled: Bool) {
            self.size = size
            self.shape = shape
            self.fillColor = fillColor
            self.outlineColor = outlineColor
            self.isReduceTransparencyEnabled = isReduceTransparencyEnabled
        }
    }
    
    private var params: Params?
    private var maskLayer: CAShapeLayer?
    
    private let backdropLayer: CALayer?
    private let backdropLayerDelegate: BackdropLayerDelegate
    /// OldGram: the panel's fill, over the blur (internal for the tests).
    let fillLayer: SimpleLayer
    
    /// OldGram: the layers laid out by the panel's size, for `GlassBackgroundView.animateShape`'s keyframes.
    var shapeLayers: [CALayer] {
        var result: [CALayer] = []
        if let backdropLayer = self.backdropLayer {
            result.append(backdropLayer)
        }
        result.append(self.fillLayer)
        return result
    }
    
    override init(frame: CGRect) {
        self.backdropLayerDelegate = BackdropLayerDelegate()
        self.backdropLayer = createBackdropLayer()
        self.fillLayer = SimpleLayer()
        
        super.init(frame: frame)
        
        self.layer.cornerCurve = .circular
        self.clipsToBounds = true
        
        if let backdropLayer = self.backdropLayer {
            self.layer.addSublayer(backdropLayer)
            backdropLayer.delegate = self.backdropLayerDelegate
            
            // OldGram: the classic frosted blur, sampled at half scale as Telegram's VariableBlurView does (the glass
            // sampled at full scale for its refraction), shown by `update` only under a translucent fill.
            invokeBackdropLayerSetScaleMethod(object: backdropLayer, scale: 0.5)
            backdropLayer.rasterizationScale = 1.0
            if let blurFilter = CALayer.blur() {
                blurFilter.setValue(20.0 as NSNumber, forKey: "inputRadius")
                backdropLayer.filters = [blurFilter]
            }
            backdropLayer.isHidden = true
        }
        self.layer.addSublayer(self.fillLayer)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func update(size: CGSize, cornerRadius: CGFloat, fillColor: UIColor, outlineColor: UIColor?, transition: ComponentTransition) {
        self.update(size: size, shape: .roundedRect(cornerRadius: cornerRadius), fillColor: fillColor, outlineColor: outlineColor, transition: transition)
    }

    func update(size: CGSize, shape: GlassBackgroundView.Shape, fillColor: UIColor, outlineColor: UIColor?, transition: ComponentTransition) {
        let params = Params(size: size, shape: shape, fillColor: fillColor, outlineColor: outlineColor, isReduceTransparencyEnabled: UIAccessibility.isReduceTransparencyEnabled)
        let previousParams = self.params
        if previousParams == params {
            return
        }
        self.params = params
        
        // OldGram: as NavigationBackgroundView: a translucent fill is frosted, and a bar fill (mostly opaque already) is
        // made opaque under Reduce Transparency. A light veil or dim (the clear kind, a custom tint) keeps its colour
        // there, unblurred: made opaque it would hide the content drawn for it (white digits on a white veil).
        // The first fill is set at once, so a panel made inside an animated update does not fade in.
        let fillAlpha = fillColor.alpha
        let colorTransition: ComponentTransition = previousParams == nil ? .immediate : transition
        if params.isReduceTransparencyEnabled && fillAlpha >= 0.5 {
            colorTransition.setBackgroundColor(layer: self.fillLayer, color: fillColor.withAlphaComponent(1.0))
        } else {
            colorTransition.setBackgroundColor(layer: self.fillLayer, color: fillColor)
        }
        // OldGram: the classic hairline (the theme's separator colour), drawn over the fill along the shape.
        if let outlineColor {
            self.layer.borderColor = outlineColor.cgColor
            self.layer.borderWidth = UIScreenPixel
        } else {
            self.layer.borderWidth = 0.0
        }
        
        if let backdropLayer = self.backdropLayer {
            backdropLayer.isHidden = params.isReduceTransparencyEnabled || fillAlpha <= .ulpOfOne || fillAlpha >= 0.95
            transition.setFrame(layer: backdropLayer, frame: CGRect(origin: CGPoint(), size: size))
        }
        transition.setFrame(layer: self.fillLayer, frame: CGRect(origin: CGPoint(), size: size))
        
        switch shape {
        case let .roundedRect(cornerRadius):
            self.maskLayer = nil
            self.layer.mask = nil
            // OldGram: undoes the per-corner radii a custom shape left.
            _ = self.layer.applyCornerRadiiIfNeeded(nil)
            transition.setCornerRadius(layer: self.layer, cornerRadius: cornerRadius)
        case let .customRoundedRect(cornerRadii):
            if CALayer.cornerRadiiSupported {
                // OldGram: the layer's own per-corner radii, where the OS has them: they clip the fill and the blur, round
                // the outline, and take `animateShape`'s keyframes.
                self.maskLayer = nil
                self.layer.mask = nil
                let radii = GlassBackgroundView.clampedCornerRadii(size: size, cornerRadii: cornerRadii)
                transition.setCornerRadii(layer: self.layer, cornerRadii: CornerRadii(topLeft: radii.topLeft, topRight: radii.topRight, bottomLeft: radii.bottomLeft, bottomRight: radii.bottomRight))
            } else {
                transition.setCornerRadius(layer: self.layer, cornerRadius: 0.0)

                let maskLayer: CAShapeLayer
                if let current = self.maskLayer {
                    maskLayer = current
                } else {
                    maskLayer = CAShapeLayer()
                    maskLayer.fillColor = UIColor.black.cgColor
                    self.maskLayer = maskLayer
                    self.layer.mask = maskLayer
                }
                transition.setFrame(layer: maskLayer, frame: CGRect(origin: CGPoint(), size: size))
                transition.setShapeLayerPath(layer: maskLayer, path: GlassBackgroundView.generateRoundedRectPath(size: size, cornerRadii: cornerRadii))
            }
        }
    }
}
