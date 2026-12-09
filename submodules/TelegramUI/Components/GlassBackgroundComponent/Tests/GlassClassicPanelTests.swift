import XCTest
import UIKit
import Display
@testable import GlassBackgroundComponent

/// OldGram: no liquid glass: every glass view draws the classic panel: the theme's translucent bar colour (or the tint's
/// own colour) over the classic blur, with the bar's hairline, a flat press and no UIKit glass anywhere.
final class GlassClassicPanelTests: XCTestCase {
    private let dayPanel = UIColor(red: 242.0 / 255.0, green: 242.0 / 255.0, blue: 242.0 / 255.0, alpha: 0.9)
    private let nightPanel = UIColor(red: 29.0 / 255.0, green: 29.0 / 255.0, blue: 29.0 / 255.0, alpha: 0.9)

    private func components(_ color: UIColor?) -> [CGFloat] {
        guard let color else {
            return []
        }
        var r: CGFloat = 0.0, g: CGFloat = 0.0, b: CGFloat = 0.0, a: CGFloat = 0.0
        guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return []
        }
        return [r, g, b, a]
    }

    private func assertColor(_ color: UIColor?, _ expected: UIColor, file: StaticString = #filePath, line: UInt = #line) {
        let actual = self.components(color)
        let wanted = self.components(expected)
        XCTAssertEqual(actual.count, 4, "no colour", file: file, line: line)
        for (lhs, rhs) in zip(actual, wanted) {
            XCTAssertEqual(lhs, rhs, accuracy: 0.002, file: file, line: line)
        }
    }

    private func panel(_ glass: GlassBackgroundView) -> LegacyGlassView? {
        return glass.subviews.compactMap({ $0 as? LegacyGlassView }).first
    }

    func testUIKitGlassIsNeverUsed() {
        GlassBackgroundView.useCustomGlassImpl = false
        XCTAssertTrue(GlassBackgroundView.useCustomGlassImpl, "setting it does nothing")
        XCTAssertFalse(GlassBackgroundContainerView.mergesShapes)

        let glass = GlassBackgroundView()
        XCTAssertNotNil(self.panel(glass))
        XCTAssertFalse(glass.subviews.contains(where: { $0 is UIVisualEffectView }))
        XCTAssertTrue(glass.transitionView === glass)

        let container = GlassBackgroundContainerView()
        XCTAssertFalse(container.subviews.contains(where: { $0 is UIVisualEffectView }))
    }

    func testFillsByTint() {
        self.assertColor(GlassBackgroundView.TintColor(kind: .panel).classicFillColor(isDark: false), self.dayPanel)
        self.assertColor(GlassBackgroundView.TintColor(kind: .untinted).classicFillColor(isDark: false), self.dayPanel)
        self.assertColor(GlassBackgroundView.TintColor(kind: .panel).classicFillColor(isDark: true), self.nightPanel)
        self.assertColor(GlassBackgroundView.TintColor(kind: .untinted).classicFillColor(isDark: true), self.nightPanel)
        self.assertColor(GlassBackgroundView.TintColor(kind: .custom(style: .default, color: .red)).classicFillColor(isDark: false), .red)
        self.assertColor(GlassBackgroundView.TintColor(kind: .custom(style: .clear, color: .blue)).classicFillColor(isDark: true), .blue)

        // The clear kind is a light veil that still shows.
        for isDark in [false, true] {
            let veil = self.components(GlassBackgroundView.TintColor(kind: .clear).classicFillColor(isDark: isDark))
            XCTAssertEqual(veil.count, 4)
            XCTAssertGreaterThan(veil.last ?? 0.0, 0.1)
            XCTAssertLessThan(veil.last ?? 1.0, 0.5)
        }

        // The panel kinds have the bar's hairline; a veil and a custom fill have none.
        XCTAssertNotNil(GlassBackgroundView.TintColor(kind: .panel).classicOutlineColor(isDark: false))
        XCTAssertNotNil(GlassBackgroundView.TintColor(kind: .untinted).classicOutlineColor(isDark: true))
        XCTAssertNil(GlassBackgroundView.TintColor(kind: .clear).classicOutlineColor(isDark: false))
        XCTAssertNil(GlassBackgroundView.TintColor(kind: .custom(style: .default, color: .red)).classicOutlineColor(isDark: false))
    }

    func testThePanelDrawsItsFillShapeAndHairline() {
        let glass = GlassBackgroundView(frame: CGRect(x: 0.0, y: 0.0, width: 120.0, height: 44.0))
        glass.update(size: CGSize(width: 120.0, height: 44.0), cornerRadius: 22.0, isDark: true, tintColor: .init(kind: .panel), transition: .immediate)
        guard let panel = self.panel(glass) else {
            return XCTFail("no classic panel")
        }
        let expected = UIAccessibility.isReduceTransparencyEnabled ? self.nightPanel.withAlphaComponent(1.0) : self.nightPanel
        self.assertColor(panel.fillLayer.backgroundColor.flatMap { UIColor(cgColor: $0) }, expected)
        XCTAssertEqual(panel.fillLayer.frame, CGRect(x: 0.0, y: 0.0, width: 120.0, height: 44.0))
        XCTAssertEqual(panel.frame, CGRect(x: 0.0, y: 0.0, width: 120.0, height: 44.0))
        XCTAssertEqual(panel.layer.cornerRadius, 22.0, accuracy: 0.001)
        XCTAssertTrue(panel.clipsToBounds)
        XCTAssertGreaterThan(panel.layer.borderWidth, 0.0)
        XCTAssertNil(panel.layer.filters, "no colour matrix or other filter on the panel itself")

        glass.update(size: CGSize(width: 120.0, height: 44.0), cornerRadius: 22.0, isDark: true, tintColor: .init(kind: .custom(style: .default, color: .red)), transition: .immediate)
        self.assertColor(panel.fillLayer.backgroundColor.flatMap { UIColor(cgColor: $0) }, .red)
        XCTAssertEqual(panel.layer.borderWidth, 0.0)

        glass.update(size: CGSize(width: 120.0, height: 44.0), cornerRadius: 22.0, isDark: true, tintColor: .init(kind: .custom(style: .default, color: .red)), isVisible: false, transition: .immediate)
        XCTAssertEqual(panel.alpha, 0.0, accuracy: 0.001)
    }

    func testThePanelKeepsTheGlassHitArea() {
        let glass = GlassBackgroundView(frame: CGRect(x: 0.0, y: 0.0, width: 120.0, height: 44.0))
        glass.update(size: CGSize(width: 120.0, height: 44.0), cornerRadius: 22.0, isDark: false, tintColor: .init(kind: .panel), transition: .immediate)
        let item = UIView(frame: CGRect(x: 4.0, y: 4.0, width: 36.0, height: 36.0))
        glass.contentView.addSubview(item)
        XCTAssertTrue(glass.hitTest(CGPoint(x: 20.0, y: 20.0), with: nil) === item)
        XCTAssertNil(glass.hitTest(CGPoint(x: 200.0, y: 20.0), with: nil))
        if #available(iOS 26.0, *) {
            XCTAssertTrue(glass.hitTest(CGPoint(x: 80.0, y: 20.0), with: nil) === glass.contentView, "a tap between the items stays on the panel, as on UIKit's glass")
        } else {
            XCTAssertNil(glass.hitTest(CGPoint(x: 80.0, y: 20.0), with: nil), "the custom glass lets it through before iOS 26")
        }
    }

    func testBlendedMixesTheClassicFills() {
        let from = GlassBackgroundView.TintColor(kind: .panel)
        let to = GlassBackgroundView.TintColor(kind: .custom(style: .default, color: UIColor(red: 1.0, green: 0.0, blue: 0.0, alpha: 1.0)))
        XCTAssertEqual(GlassBackgroundView.TintColor.blended(from: from, to: to, fraction: 0.0, isDark: false), from)
        XCTAssertEqual(GlassBackgroundView.TintColor.blended(from: from, to: to, fraction: 1.0, isDark: false), to)
        let half = GlassBackgroundView.TintColor.blended(from: from, to: to, fraction: 0.5, isDark: false)
        guard case let .custom(_, color) = half.kind else {
            return XCTFail("not a mix")
        }
        let grey: CGFloat = 242.0 / 255.0
        self.assertColor(color, UIColor(red: (grey + 1.0) * 0.5, green: grey * 0.5, blue: grey * 0.5, alpha: 0.95))
        XCTAssertEqual(GlassBackgroundView.TintColor.blended(from: from, to: from, fraction: 0.5, isDark: true), from, "one kind, one panel")
    }

    func testThePressIsAFlatDim() {
        let view = UIView(frame: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 40.0))
        let highlightContainer = UIView(frame: view.bounds)
        let effect = TouchEffect(view: view, highlightContainerView: highlightContainer)
        effect.setTouchLocation(CGPoint(x: 10.0, y: 10.0))
        effect.setIsTracking(true)
        effect.setStretchVector(CGPoint(x: 30.0, y: 0.0))

        let pressed = view.layer.animation(forKey: "glassPressDim") as? CABasicAnimation
        XCTAssertNotNil(pressed)
        XCTAssertEqual(pressed?.isAdditive, true)
        XCTAssertEqual(pressed?.keyPath, "opacity")
        XCTAssertEqual((pressed?.toValue as? NSNumber)?.doubleValue ?? 0.0, -0.4, accuracy: 0.001)
        XCTAssertTrue(CATransform3DIsIdentity(view.layer.sublayerTransform), "no lift and no stretch")
        XCTAssertNil(view.layer.animation(forKey: "sublayerTransform"))
        XCTAssertEqual(view.alpha, 1.0, "the owner's alpha is kept")
        XCTAssertTrue(highlightContainer.layer.sublayers?.isEmpty ?? true, "no radial highlight")

        effect.setIsTracking(false)
        let released = view.layer.animation(forKey: "glassPressDim") as? CABasicAnimation
        XCTAssertEqual((released?.toValue as? NSNumber)?.doubleValue ?? -1.0, 0.0, accuracy: 0.001)
        XCTAssertTrue(CATransform3DIsIdentity(view.layer.sublayerTransform))
    }

    func testTintedHighlightDrawsNothing() {
        let layer = TintedGlassHighlightLayer()
        layer.update(size: CGSize(width: 40.0, height: 40.0), transition: .immediate)
        XCTAssertTrue(layer.sublayers?.isEmpty ?? true)
    }

    func testForegroundImageIsTheFillAlone() {
        let image = GlassBackgroundView.generateForegroundImage(size: CGSize(width: 30.0, height: 30.0), isDark: false, fillColor: .clear)
        XCTAssertEqual(image.size, CGSize(width: 30.0, height: 30.0))
        guard let cgImage = image.cgImage else {
            return XCTFail("no image")
        }
        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return
            }
            context.draw(cgImage, in: CGRect(x: 0.0, y: 0.0, width: CGFloat(width), height: CGFloat(height)))
        }
        XCTAssertFalse(stride(from: 3, to: pixels.count, by: 4).contains(where: { pixels[$0] != 0 }), "no rim or shading over the clear fill")
    }

    func testAnimateShapeKeyframesThePanelsFill() {
        let glass = GlassBackgroundView()
        glass.frame = CGRect(x: 0.0, y: 0.0, width: 140.0, height: 44.0)
        let timing = NavigationKeyframeTiming(origin: .explicit(CACurrentMediaTime()), duration: 0.1, factor: 1.0)
        let sizes = timing.sampleTimes.map { t in CGSize(width: 140.0 + 400.0 * CGFloat(t), height: 44.0 + 200.0 * CGFloat(t)) }
        glass.animateShape(sizes: sizes, timing: timing, isDark: false, tintColor: .init(kind: .panel))
        guard let panel = self.panel(glass), let last = sizes.last else {
            return XCTFail("no classic panel")
        }
        XCTAssertNotNil(panel.layer.animation(forKey: "navigationGlass.bounds"))
        XCTAssertNotNil(panel.layer.animation(forKey: "navigationGlass.cornerRadius"))
        XCTAssertNotNil(panel.fillLayer.animation(forKey: "navigationGlass.bounds"), "the fill follows the panel's size")
        XCTAssertEqual(panel.fillLayer.bounds.size, last, "the model is the last size")
        XCTAssertEqual(panel.layer.cornerRadius, min(last.width, last.height) * 0.5, accuracy: 0.001)
    }
}
