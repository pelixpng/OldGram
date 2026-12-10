import Foundation
import UIKit
import Display

// OldGram: the More tab's glyphs (MoreScreen2k17), drawn in code with CoreGraphics after the 2017 originals: the section
// rows' glyphs in a Tokens2k17.More.iconSize square (30 pt), the rows' chevron, the bar's gear, the birthday rows' gift
// and the back chevron of the screens pushed from the tab (BirthdaysScreen2k17). Points, y going down.
// The geometry was fitted to screenshots of the 2017 screen (rendered with the screenshot's blur and compared pixel by
// pixel) and checked against them in an HTML canvas copy of this code (same primitives, same numbers). The row glyphs sit
// half a point right of the square's middle, where the screenshot has them; the square itself stays on whole points
// so that its image is never resampled.
public enum MoreIcon2k17: CaseIterable {
    /// One person (Friends).
    case friends
    /// Two people, the one behind cut out around the one in front (Groups).
    case groups
    /// A camera (Photos).
    case photos
    /// Two beamed notes (Music).
    case music
    /// A film strip (Videos).
    case videos
    /// A star (Bookmarks).
    case bookmarks
    /// A page with a folded corner (Documents).
    case documents
    /// The rows' chevron.
    case chevron
    /// The bar's gear (Telegram's settings).
    case gear
    /// A gift box with a bow (a birthday row), in a Tokens2k17.More.Birthdays.giftSize square.
    case gift
    /// The back chevron of a screen pushed from the tab.
    case back

    /// The image's size in points.
    public var size: CGSize {
        switch self {
        case .friends, .groups, .photos, .music, .videos, .bookmarks, .documents:
            return CGSize(width: Tokens2k17.More.iconSize, height: Tokens2k17.More.iconSize)
        case .chevron:
            return Tokens2k17.More.chevronSize
        case .gear:
            return CGSize(width: Tokens2k17.More.gearSize, height: Tokens2k17.More.gearSize)
        case .gift:
            return CGSize(width: Tokens2k17.More.Birthdays.giftSize, height: Tokens2k17.More.Birthdays.giftSize)
        case .back:
            return Tokens2k17.More.backSize
        }
    }

    /// The glyph in `color`, at the screen's scale. Images are cached per glyph and colour; main thread only.
    public func image(color: UIColor) -> UIImage {
        let key = MoreIcon2k17CacheKey(icon: self, color: color.argb)
        if let image = moreIcon2k17Cache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: self.size, format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.setFillColor(color.cgColor)
            context.setStrokeColor(color.cgColor)
            self.draw(in: context)
        }
        moreIcon2k17Cache[key] = image
        return image
    }

    /// Draws the glyph in the current fill and stroke colours. The context's y axis goes down (UIKit's). Holes are
    /// cut with the clear blend mode, so the image stays transparent through them.
    private func draw(in context: CGContext) {
        switch self {
        case .friends:
            MoreIcon2k17.drawFriends(in: context)
        case .groups:
            MoreIcon2k17.drawGroups(in: context)
        case .photos:
            MoreIcon2k17.drawPhotos(in: context)
        case .music:
            MoreIcon2k17.drawMusic(in: context)
        case .videos:
            MoreIcon2k17.drawVideos(in: context)
        case .bookmarks:
            MoreIcon2k17.drawBookmarks(in: context)
        case .documents:
            MoreIcon2k17.drawDocuments(in: context)
        case .chevron:
            MoreIcon2k17.drawChevron(in: context)
        case .gear:
            MoreIcon2k17.drawGear(in: context)
        case .gift:
            MoreIcon2k17.drawGift(in: context)
        case .back:
            MoreIcon2k17.drawBack(in: context)
        }
    }

    /// The length of a Bezier handle, relative to the radius, for a quarter of an ellipse.
    private static let quarterEllipseHandle: CGFloat = 0.5522847498

    private static func addCircle(_ context: CGContext, center: CGPoint, radius: CGFloat) {
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
    }

    /// A person's body: the upper half of an ellipse (`halfWidth` wide on each side, `domeHeight` tall above `domeBase`),
    /// straight sides down to `bottom`, and the bottom corners rounded.
    private static func addBody(_ context: CGContext, centerX: CGFloat, halfWidth: CGFloat, domeBase: CGFloat, domeHeight: CGFloat, bottom: CGFloat, cornerRadius: CGFloat) {
        let k = MoreIcon2k17.quarterEllipseHandle
        let left = centerX - halfWidth
        let right = centerX + halfWidth
        let top = domeBase - domeHeight
        context.move(to: CGPoint(x: left, y: domeBase))
        context.addCurve(to: CGPoint(x: centerX, y: top), control1: CGPoint(x: left, y: domeBase - domeHeight * k), control2: CGPoint(x: centerX - halfWidth * k, y: top))
        context.addCurve(to: CGPoint(x: right, y: domeBase), control1: CGPoint(x: centerX + halfWidth * k, y: top), control2: CGPoint(x: right, y: domeBase - domeHeight * k))
        context.addLine(to: CGPoint(x: right, y: bottom - cornerRadius))
        context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - cornerRadius, y: bottom), radius: cornerRadius)
        context.addLine(to: CGPoint(x: left + cornerRadius, y: bottom))
        context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - cornerRadius), radius: cornerRadius)
        context.closePath()
    }

    private static func drawFriends(in context: CGContext) {
        MoreIcon2k17.addCircle(context, center: CGPoint(x: 15.5, y: 10.2), radius: 3.95)
        context.fillPath()
        MoreIcon2k17.addBody(context, centerX: 15.5, halfWidth: 7.95, domeBase: 19.95, domeHeight: 4.27, bottom: 22.25, cornerRadius: 1.0)
        context.fillPath()
    }

    private static func drawGroups(in context: CGContext) {
        let frontX: CGFloat = 11.5
        let backX: CGFloat = 20.5
        let headY: CGFloat = 10.2
        let headRadius: CGFloat = 2.95
        // The space left around the front body where it hides the one behind.
        let gap: CGFloat = 2.05

        // The person behind, on the right.
        MoreIcon2k17.addCircle(context, center: CGPoint(x: backX, y: headY), radius: headRadius)
        context.fillPath()
        MoreIcon2k17.addBody(context, centerX: backX, halfWidth: 6.525, domeBase: 19.075, domeHeight: 4.42, bottom: 20.7, cornerRadius: 1.25)
        context.fillPath()

        // The front body widened by the gap, cut out of the one behind.
        context.setBlendMode(.clear)
        context.setLineWidth(gap * 2.0)
        context.setLineJoin(.round)
        MoreIcon2k17.addBody(context, centerX: frontX, halfWidth: 6.525, domeBase: 19.075, domeHeight: 4.42, bottom: 20.7, cornerRadius: 1.25)
        context.drawPath(using: .fillStroke)
        context.setBlendMode(.normal)

        // The person in front, on the left.
        MoreIcon2k17.addBody(context, centerX: frontX, halfWidth: 6.525, domeBase: 19.075, domeHeight: 4.42, bottom: 20.7, cornerRadius: 1.25)
        context.fillPath()
        MoreIcon2k17.addCircle(context, center: CGPoint(x: frontX, y: headY), radius: headRadius)
        context.fillPath()
    }

    private static func drawPhotos(in context: CGContext) {
        let centerX: CGFloat = 15.5

        // The body.
        context.addPath(CGPath(roundedRect: CGRect(x: 5.5, y: 8.56, width: 20.0, height: 13.58), cornerWidth: 3.45, cornerHeight: 3.45, transform: nil))
        context.fillPath()

        // The hump on top: a trapezoid with sides at 45 degrees, its base inside the body.
        let humpTop: CGFloat = 6.3
        let humpHalfWidth: CGFloat = 3.15
        let humpBase: CGFloat = 9.0
        let humpSpread = humpBase - humpTop
        context.move(to: CGPoint(x: centerX - humpHalfWidth, y: humpTop))
        context.addLine(to: CGPoint(x: centerX + humpHalfWidth, y: humpTop))
        context.addLine(to: CGPoint(x: centerX + humpHalfWidth + humpSpread, y: humpBase))
        context.addLine(to: CGPoint(x: centerX - humpHalfWidth - humpSpread, y: humpBase))
        context.closePath()
        context.fillPath()

        // The lens: a clear ring around a disc.
        let lensCenter = CGPoint(x: centerX, y: 14.95)
        context.setBlendMode(.clear)
        MoreIcon2k17.addCircle(context, center: lensCenter, radius: 5.0)
        context.fillPath()
        context.setBlendMode(.normal)
        MoreIcon2k17.addCircle(context, center: lensCenter, radius: 3.3)
        context.fillPath()
    }

    private static func drawMusic(in context: CGContext) {
        let stemWidth: CGFloat = 1.95
        let left: CGFloat = 10.55
        let right: CGFloat = 22.5
        let beamLeftTop: CGFloat = 7.1
        let beamRightTop: CGFloat = 5.15
        let beamThickness: CGFloat = 3.9
        // The left note's head; the right one is `noteOffset` from it.
        let headCenter = CGPoint(x: 9.35, y: 20.7)
        let noteOffset = CGPoint(x: 10.0, y: -2.0)

        // The beam, rising to the right.
        context.move(to: CGPoint(x: left, y: beamLeftTop))
        context.addLine(to: CGPoint(x: right, y: beamRightTop))
        context.addLine(to: CGPoint(x: right, y: beamRightTop + beamThickness))
        context.addLine(to: CGPoint(x: left, y: beamLeftTop + beamThickness))
        context.closePath()
        context.fillPath()

        // The stems, from the beam down to the heads' centres.
        context.fill(CGRect(x: left, y: beamLeftTop, width: stemWidth, height: headCenter.y - beamLeftTop))
        context.fill(CGRect(x: right - stemWidth, y: beamRightTop, width: stemWidth, height: headCenter.y + noteOffset.y - beamRightTop))

        // The heads: ellipses tilted up to the right.
        for center in [headCenter, CGPoint(x: headCenter.x + noteOffset.x, y: headCenter.y + noteOffset.y)] {
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: -0.3)
            context.addEllipse(in: CGRect(x: -2.85, y: -2.4, width: 5.7, height: 4.8))
            context.fillPath()
            context.restoreGState()
        }
    }

    private static func drawVideos(in context: CGContext) {
        let strip = CGRect(x: 6.5, y: 5.2, width: 17.0, height: 18.5)
        context.addPath(CGPath(roundedRect: strip, cornerWidth: 3.05, cornerHeight: 3.05, transform: nil))
        context.fillPath()

        // Two columns of three holes, each 4.23 pt in from its side.
        let holeSize: CGFloat = 2.4
        let holeInset: CGFloat = 4.23
        let holeXs: [CGFloat] = [strip.minX + holeInset, strip.maxX - holeInset]
        let holeYs: [CGFloat] = [9.45, 14.42, 19.39]
        context.setBlendMode(.clear)
        for x in holeXs {
            for y in holeYs {
                let hole = CGRect(x: x - holeSize / 2.0, y: y - holeSize / 2.0, width: holeSize, height: holeSize)
                context.addPath(CGPath(roundedRect: hole, cornerWidth: 0.5, cornerHeight: 0.5, transform: nil))
            }
        }
        context.fillPath()
        context.setBlendMode(.normal)
    }

    private static func drawBookmarks(in context: CGContext) {
        // A five-pointed star, filled and then stroked with round joins, which rounds its points.
        let center = CGPoint(x: 15.5, y: 14.875)
        let outerRadius: CGFloat = 9.19
        let innerRadius: CGFloat = 4.2
        for index in 0 ..< 10 {
            let angle = -CGFloat.pi / 2.0 + CGFloat(index) * CGFloat.pi / 5.0
            let radius = index % 2 == 0 ? outerRadius : innerRadius
            let point = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            if index == 0 {
                context.move(to: point)
            } else {
                context.addLine(to: point)
            }
        }
        context.closePath()
        context.setLineWidth(1.0)
        context.setLineJoin(.round)
        context.drawPath(using: .fillStroke)
    }

    private static func drawDocuments(in context: CGContext) {
        let left: CGFloat = 7.475
        let top: CGFloat = 4.3
        let right: CGFloat = 24.55
        let bottom: CGFloat = 23.1
        let cornerRadius: CGFloat = 2.95
        // The top right corner is cut at 45 degrees, this far along each side.
        let cut: CGFloat = 6.0

        context.move(to: CGPoint(x: right - cut, y: top))
        context.addLine(to: CGPoint(x: right, y: top + cut))
        context.addLine(to: CGPoint(x: right, y: bottom - cornerRadius))
        context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - cornerRadius, y: bottom), radius: cornerRadius)
        context.addLine(to: CGPoint(x: left + cornerRadius, y: bottom))
        context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - cornerRadius), radius: cornerRadius)
        context.addLine(to: CGPoint(x: left, y: top + cornerRadius))
        context.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: left + cornerRadius, y: top), radius: cornerRadius)
        context.closePath()
        context.fillPath()

        // The folded corner: a clear right triangle under the cut, a band of the page left between them.
        let foldCorner = CGPoint(x: 17.05, y: 10.6)
        let foldLeg: CGFloat = 4.9
        context.setBlendMode(.clear)
        context.move(to: CGPoint(x: foldCorner.x, y: foldCorner.y - foldLeg))
        context.addLine(to: foldCorner)
        context.addLine(to: CGPoint(x: foldCorner.x + foldLeg, y: foldCorner.y))
        context.closePath()
        context.fillPath()
        context.setBlendMode(.normal)
    }

    private static func drawChevron(in context: CGContext) {
        // Two arms at 45 degrees meeting at the apex, with round ends.
        let apex = Tokens2k17.More.chevronApex
        let armWidth: CGFloat = 4.85
        let armHeight: CGFloat = 5.075
        context.setLineWidth(2.0)
        context.setLineCap(.round)
        context.setLineJoin(.miter)
        context.move(to: CGPoint(x: apex.x - armWidth, y: apex.y - armHeight))
        context.addLine(to: apex)
        context.addLine(to: CGPoint(x: apex.x - armWidth, y: apex.y + armHeight))
        context.strokePath()
    }

    private static func drawGear(in context: CGContext) {
        let size = Tokens2k17.More.gearSize
        let center = CGPoint(x: size / 2.0, y: size / 2.0)
        let toothCount = 8
        let tipRadius: CGFloat = 9.96
        let valleyRadius: CGFloat = 7.68
        // Each tooth's half width at its tip and where it leaves the valley circle; its flanks are straight.
        let tipHalfAngle = asin(0.9 / tipRadius)
        let baseHalfAngle = asin(1.98 / valleyRadius)
        let holeRadius: CGFloat = 4.73
        let step = CGFloat.pi * 2.0 / CGFloat(toothCount)

        func point(angle: CGFloat, radius: CGFloat) -> CGPoint {
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }

        // The teeth from the top, clockwise on screen (angles grow; clockwise: false in a y-down context).
        for index in 0 ..< toothCount {
            let angle = -CGFloat.pi / 2.0 + CGFloat(index) * step
            if index == 0 {
                context.move(to: point(angle: angle - baseHalfAngle, radius: valleyRadius))
            }
            context.addLine(to: point(angle: angle - tipHalfAngle, radius: tipRadius))
            context.addArc(center: center, radius: tipRadius, startAngle: angle - tipHalfAngle, endAngle: angle + tipHalfAngle, clockwise: false)
            context.addLine(to: point(angle: angle + baseHalfAngle, radius: valleyRadius))
            context.addArc(center: center, radius: valleyRadius, startAngle: angle + baseHalfAngle, endAngle: angle + step - baseHalfAngle, clockwise: false)
        }
        context.closePath()
        MoreIcon2k17.addCircle(context, center: center, radius: holeRadius)
        context.fillPath(using: .evenOdd)
    }

    private static func drawGift(in context: CGContext) {
        // The box's axis, a quarter point right of the square's middle, where the screenshot has it.
        let axis: CGFloat = 12.25
        let lid = CGRect(x: axis - 8.75, y: 7.55, width: 17.5, height: 4.07)
        // The body under the lid, narrower, with a gap between them. The screenshot cuts it off at the tab bar: its
        // bottom is where it centres the glyph in the square.
        let body = CGRect(x: axis - 6.8, y: 14.17, width: 13.6, height: 7.43)
        // The ribbon: a clear band down the lid and the body.
        let ribbonWidth: CGFloat = 2.3

        context.addPath(CGPath(roundedRect: lid, cornerWidth: 0.5, cornerHeight: 0.5, transform: nil))
        context.fillPath()
        context.addPath(CGPath(roundedRect: body, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
        context.fillPath()
        context.setBlendMode(.clear)
        context.fill(CGRect(x: axis - ribbonWidth / 2.0, y: lid.minY, width: ribbonWidth, height: body.maxY - lid.minY))
        context.setBlendMode(.normal)

        // The bow: two loops, ellipses leaning out from the knot above the lid's middle.
        let loopSides: [CGFloat] = [-1.0, 1.0]
        for side in loopSides {
            context.saveGState()
            context.translateBy(x: axis + side * 3.4, y: 4.7)
            context.rotate(by: side * 1.0)
            context.addEllipse(in: CGRect(x: -2.0, y: -3.0, width: 4.0, height: 6.0))
            context.fillPath()
            context.restoreGState()
        }
    }

    private static func drawBack(in context: CGContext) {
        // Two arms at 45 degrees meeting at the apex on the left, with round ends.
        let apex = Tokens2k17.More.backApex
        let arm: CGFloat = 9.0
        context.setLineWidth(2.6)
        context.setLineCap(.round)
        context.setLineJoin(.miter)
        context.move(to: CGPoint(x: apex.x + arm, y: apex.y - arm))
        context.addLine(to: apex)
        context.addLine(to: CGPoint(x: apex.x + arm, y: apex.y + arm))
        context.strokePath()
    }
}

private struct MoreIcon2k17CacheKey: Hashable {
    let icon: MoreIcon2k17
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour (a few dozen at most: eleven glyphs in a colour or two per theme). Main thread only.
private var moreIcon2k17Cache: [MoreIcon2k17CacheKey: UIImage] = [:]
