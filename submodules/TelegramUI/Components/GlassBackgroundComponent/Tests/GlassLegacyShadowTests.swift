import XCTest
import UIKit
@testable import GlassBackgroundComponent

/// OldGram: no liquid glass: the custom glass is the classic panel, which casts no glass shadow and has no rim image: no
/// shadow or foreground view, whatever the shape, the tint or the variant, and the shadow images are gone for every
/// caller.
final class GlassLegacyShadowTests: XCTestCase {
    private func tint(_ color: UIColor) -> GlassBackgroundView.TintColor {
        return GlassBackgroundView.TintColor(kind: .custom(style: .default, color: color))
    }

    func testTheClassicPanelHasNoShadowOrRimImage() {
        let glass = GlassBackgroundView(frame: CGRect(x: 0.0, y: 0.0, width: 48.0, height: 48.0))
        let size = CGSize(width: 48.0, height: 48.0)
        glass.update(size: size, cornerRadius: 24.0, isDark: false, tintColor: self.tint(.red), transition: .immediate)
        XCTAssertNil(glass.shadowView, "no glass shadow under the panel")
        glass.update(size: size, cornerRadius: 12.0, isDark: true, tintColor: .init(kind: .panel), transition: .immediate)
        XCTAssertNil(glass.shadowView)
        glass.update(size: size, cornerRadii: GlassBackgroundView.CornerRadii(topLeft: 8.0, topRight: 24.0, bottomLeft: 8.0, bottomRight: 24.0), isDark: false, tintColor: .init(kind: .clear), transition: .immediate)
        XCTAssertNil(glass.shadowView)
        XCTAssertFalse(glass.subviews.contains(where: { $0 is UIImageView }), "no rim or shadow image over or under the panel")
    }

    func testTheShadowImagesAreGone() {
        XCTAssertNil(GlassBackgroundView.generateLegacyShadowImage(cornerRadius: 24.0))
        XCTAssertNil(GlassBackgroundView.generateLegacyShadowImage(cornerRadius: 24.0, shadowInset: 32.0, shadowIntensity: 0.18, shadowBlur: 64.0))
        XCTAssertNil(GlassBackgroundView.generateLegacyShadowImage(cornerRadii: GlassBackgroundView.CornerRadii(topLeft: 8.0, topRight: 24.0, bottomLeft: 8.0, bottomRight: 24.0)))
    }
}
