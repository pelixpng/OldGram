import XCTest
import UIKit
import ComponentFlow
import LiquidLens

/// OldGram: no liquid glass. The lens used to be UIKit's private `_UILiquidLensView` on iOS 26 and later, with a
/// `destOut` punch-out cutting the regular content where the glass was. Now no OS gets it: the selection is the flat pill
/// on every OS, the regular content is masked to everything but the pill, the selected content to the pill, and nothing
/// is punched out.
final class LiquidLensPunchoutTests: XCTestCase {
    private let size = CGSize(width: 364.0, height: 34.0)

    private func makeLens() -> LiquidLensView {
        let lensView = LiquidLensView(kind: .noContainer)
        lensView.frame = CGRect(origin: CGPoint(), size: self.size)
        lensView.update(size: self.size, selectionOrigin: CGPoint(), selectionSize: CGSize(width: 48.0, height: 34.0), inset: 0.0, liftedInset: 6.0, isDark: false, isLifted: false, transition: .immediate)
        return lensView
    }

    private func subviews(of view: UIView, where predicate: (UIView) -> Bool) -> [UIView] {
        var result: [UIView] = []
        var stack: [UIView] = [view]
        while let current = stack.popLast() {
            if predicate(current) {
                result.append(current)
            }
            stack.append(contentsOf: current.subviews)
        }
        return result
    }

    private func punchouts(in view: LiquidLensView) -> [UIView] {
        return self.subviews(of: view, where: { ($0.layer.compositingFilter as? String) == "destOut" })
    }

    /// The pill's frame in the lens: the blob in the selected content's mask, which is laid out where the pill is.
    private func pillFrame(in lensView: LiquidLensView) throws -> CGRect {
        let mask = try XCTUnwrap(lensView.selectedContentView.mask)
        return mask.frame
    }

    /// UIKit's lens is never made, on any OS, so nothing lifts, refracts or flexes.
    func testNoSystemLens() {
        let lensView = self.makeLens()
        XCTAssertFalse(lensView.hasSystemLens)
        XCTAssertTrue(self.subviews(of: lensView, where: { NSStringFromClass(type(of: $0)) == "_UILiquidLensView" }).isEmpty)
    }

    /// Without the lens there is no punch-out: the regular content is masked instead (the flat pill's content mask).
    func testNoPunchoutAndTheContentIsMasked() {
        let lensView = self.makeLens()
        XCTAssertTrue(self.punchouts(in: lensView).isEmpty)
        XCTAssertNotNil(lensView.contentView.mask)
        XCTAssertNotNil(lensView.selectedContentView.mask)
    }

    /// A move to a tab of another width: the pill takes the tab's frame.
    func testPillFollowsTheSelectionThroughASizeChange() throws {
        let lensView = self.makeLens()
        lensView.update(size: self.size, selectionOrigin: CGPoint(x: 47.0, y: 0.0), selectionSize: CGSize(width: 160.0, height: 34.0), inset: 0.0, liftedInset: 6.0, isDark: false, isLifted: false, transition: .immediate)
        XCTAssertEqual(try self.pillFrame(in: lensView), CGRect(x: 47.0, y: 0.0, width: 160.0, height: 34.0))
    }

    /// A lifted (dragged) selection stays the flat pill: it does not grow, and nothing is punched out.
    func testLiftedSelectionDoesNotGrow() throws {
        let lensView = self.makeLens()
        lensView.update(size: self.size, selectionOrigin: CGPoint(x: 206.0, y: 0.0), selectionSize: CGSize(width: 159.0, height: 34.0), inset: 0.0, liftedInset: 6.0, isDark: false, isLifted: true, transition: .immediate)
        XCTAssertEqual(try self.pillFrame(in: lensView), CGRect(x: 206.0, y: 0.0, width: 159.0, height: 34.0))
        XCTAssertTrue(self.punchouts(in: lensView).isEmpty)
        XCTAssertFalse(lensView.hasSystemLens)
    }
}
