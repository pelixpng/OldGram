import Foundation
import UIKit
import Display

// OldGram: the 2к17 settings' glyphs (SettingsScreen2k17), drawn in code with CoreGraphics after the reference app's
// (March 2018): the main list's rows, in a Tokens2k17.More.iconSize square (30 pt) placed as More's row glyphs are.
// Points, y going down. Each was fitted to the reference's screen rendered by the iOS Simulator at exactly 2 px per
// point, with no blur, by drawing this code with CoreGraphics at the same scale and comparing it with the screenshot
// pixel by pixel: every glyph is within 0.25 of 255 of it on average, no pixel more than 23 off. The reference draws
// them on the axis of the square, not half a point right of it as More's 2017 glyphs. The rows' chevron and the bar's
// back chevron are More's (MoreIcon2k17).
enum SettingsIcon2k17: CaseIterable {
    /// A bell (Notifications).
    case bell
    /// One person (Account).
    case person
    /// A gear (General).
    case gear
    /// A raised open hand (Privacy).
    case hand
    /// Two people, the one behind cut out around the one in front (Blacklist).
    case twoPeople
    /// An "i" cut out of a disc (About).
    case info

    /// The image's size in points.
    var size: CGSize {
        return CGSize(width: Tokens2k17.More.iconSize, height: Tokens2k17.More.iconSize)
    }

    /// The glyph in `color`, at the screen's scale. Images are cached per glyph and colour; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = SettingsIcon2k17CacheKey(icon: self, color: color.argb)
        if let image = settingsIcon2k17Cache[key] {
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
        settingsIcon2k17Cache[key] = image
        return image
    }

    /// Draws the glyph in the current fill and stroke colours. The context's y axis goes down (UIKit's). Holes are
    /// cut with the clear blend mode, so the image stays transparent through them.
    private func draw(in context: CGContext) {
        switch self {
        case .bell:
            SettingsIcon2k17.drawBell(in: context)
        case .person:
            SettingsIcon2k17.drawPerson(in: context)
        case .gear:
            SettingsIcon2k17.drawGear(in: context)
        case .hand:
            SettingsIcon2k17.drawHand(in: context)
        case .twoPeople:
            SettingsIcon2k17.drawTwoPeople(in: context)
        case .info:
            SettingsIcon2k17.drawInfo(in: context)
        }
    }

    private static func drawBell(in context: CGContext) {
        let centerX: CGFloat = 15.0
        // The knob on top: a disc standing out of the dome's top.
        let knobCenterY: CGFloat = 7.08
        let knobRadius: CGFloat = 1.03
        // The dome, from its top on the axis to the shoulders, where the straight sides begin `halfWidth` from the axis.
        // Its Bezier handles are `domeHandle` of its half width (at the top) and of its height (at the shoulders).
        let domeTop: CGFloat = 6.73
        let shoulderY: CGFloat = 15.12
        let halfWidth: CGFloat = 6.0
        let domeHandle: CGFloat = 0.66
        // The rim: the sides flare out from `flareTop` to the rim's ends, `rimHalfWidth` from the axis, which round off
        // into the flat bottom. The flare's handles are vertical: `flareHandle` down from the side, `rimHandle` up from
        // the rim's end.
        let flareTop: CGFloat = 17.68
        let rimHalfWidth: CGFloat = 8.13
        let rimCornerRadius: CGFloat = 1.33
        let bottom: CGFloat = 22.0
        let flareHandle: CGFloat = 1.74
        let rimHandle: CGFloat = 0.8
        // The clapper: the lower half of an ellipse centred on its flat top, a 1 pt gap under the bell.
        let clapperTop: CGFloat = 23.0
        let clapperRadiusX: CGFloat = 3.03
        let clapperRadiusY: CGFloat = 2.5

        // The clapper: the whole ellipse, its upper half cleared by the gap and covered by the bell.
        context.addEllipse(in: CGRect(x: centerX - clapperRadiusX, y: clapperTop - clapperRadiusY, width: clapperRadiusX * 2.0, height: clapperRadiusY * 2.0))
        context.fillPath()
        context.setBlendMode(.clear)
        context.fill(CGRect(x: centerX - clapperRadiusX, y: bottom, width: clapperRadiusX * 2.0, height: clapperTop - bottom))
        context.setBlendMode(.normal)

        // The knob.
        context.addEllipse(in: CGRect(x: centerX - knobRadius, y: knobCenterY - knobRadius, width: knobRadius * 2.0, height: knobRadius * 2.0))
        context.fillPath()

        // The bell, from the dome's top, counterclockwise on screen: the left half, the bottom, the right half.
        let left = centerX - halfWidth
        let right = centerX + halfWidth
        let rimLeft = centerX - rimHalfWidth
        let rimRight = centerX + rimHalfWidth
        let rimEndY = bottom - rimCornerRadius
        let domeHandleX = halfWidth * domeHandle
        let domeHandleY = (shoulderY - domeTop) * domeHandle
        context.move(to: CGPoint(x: centerX, y: domeTop))
        context.addCurve(to: CGPoint(x: left, y: shoulderY), control1: CGPoint(x: centerX - domeHandleX, y: domeTop), control2: CGPoint(x: left, y: shoulderY - domeHandleY))
        context.addLine(to: CGPoint(x: left, y: flareTop))
        context.addCurve(to: CGPoint(x: rimLeft, y: rimEndY), control1: CGPoint(x: left, y: flareTop + flareHandle), control2: CGPoint(x: rimLeft, y: rimEndY - rimHandle))
        context.addArc(tangent1End: CGPoint(x: rimLeft, y: bottom), tangent2End: CGPoint(x: centerX, y: bottom), radius: rimCornerRadius)
        context.addArc(tangent1End: CGPoint(x: rimRight, y: bottom), tangent2End: CGPoint(x: rimRight, y: rimEndY), radius: rimCornerRadius)
        context.addCurve(to: CGPoint(x: right, y: flareTop), control1: CGPoint(x: rimRight, y: rimEndY - rimHandle), control2: CGPoint(x: right, y: flareTop + flareHandle))
        context.addLine(to: CGPoint(x: right, y: shoulderY))
        context.addCurve(to: CGPoint(x: centerX, y: domeTop), control1: CGPoint(x: right, y: shoulderY - domeHandleY), control2: CGPoint(x: centerX + domeHandleX, y: domeTop))
        context.closePath()
        context.fillPath()
    }

    private static func drawPerson(in context: CGContext) {
        let centerX: CGFloat = 15.0
        let headCenterY: CGFloat = 11.0
        let headRadius: CGFloat = 4.0
        // The body: the upper half of an ellipse, `halfWidth` to each side and `domeHeight` tall above `domeBase`, then
        // straight sides down to the flat `bottom`, its corners rounded by `cornerRadius`.
        let halfWidth: CGFloat = 8.0
        let domeBase: CGFloat = 21.0
        let domeHeight: CGFloat = 4.5
        let bottom: CGFloat = 23.0
        let cornerRadius: CGFloat = 1.0
        // A Bezier handle's length, relative to the radius, for a quarter of an ellipse.
        let handle: CGFloat = 0.55

        context.addEllipse(in: CGRect(x: centerX - headRadius, y: headCenterY - headRadius, width: headRadius * 2.0, height: headRadius * 2.0))
        context.fillPath()

        let left = centerX - halfWidth
        let right = centerX + halfWidth
        let top = domeBase - domeHeight
        context.move(to: CGPoint(x: left, y: domeBase))
        context.addCurve(to: CGPoint(x: centerX, y: top), control1: CGPoint(x: left, y: domeBase - domeHeight * handle), control2: CGPoint(x: centerX - halfWidth * handle, y: top))
        context.addCurve(to: CGPoint(x: right, y: domeBase), control1: CGPoint(x: centerX + halfWidth * handle, y: top), control2: CGPoint(x: right, y: domeBase - domeHeight * handle))
        context.addLine(to: CGPoint(x: right, y: bottom - cornerRadius))
        context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - cornerRadius, y: bottom), radius: cornerRadius)
        context.addLine(to: CGPoint(x: left + cornerRadius, y: bottom))
        context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - cornerRadius), radius: cornerRadius)
        context.closePath()
        context.fillPath()
    }

    private static func drawGear(in context: CGContext) {
        let center = CGPoint(x: 15.0, y: 15.0)
        let toothCount = 8
        let step = CGFloat.pi * 2.0 / CGFloat(toothCount)
        // Each tooth's flat tip: its distance from the centre and its half width.
        let tipDistance: CGFloat = 10.0
        let tipHalfWidth: CGFloat = 0.86
        // The flanks run straight from the tip's corners to the points halfway between the teeth, this far from the
        // centre; the corner there is rounded with `valleyRadius`, which makes each gap between two teeth a U.
        let valleyDistance: CGFloat = 6.54
        let valleyRadius: CGFloat = 2.47
        let holeRadius: CGFloat = 4.75

        // A point `along` the axis at `axis` (an angle) and `across` it, towards growing angles.
        func point(axis: CGFloat, along: CGFloat, across: CGFloat) -> CGPoint {
            return CGPoint(x: center.x + along * cos(axis) - across * sin(axis), y: center.y + along * sin(axis) + across * cos(axis))
        }

        // The teeth from the top, clockwise on screen (angles grow in a y-down context).
        for index in 0 ..< toothCount {
            let axis = -CGFloat.pi / 2.0 + CGFloat(index) * step
            let valley = point(axis: axis + step / 2.0, along: valleyDistance, across: 0.0)
            let nextTipStart = point(axis: axis + step, along: tipDistance, across: -tipHalfWidth)
            if index == 0 {
                context.move(to: point(axis: axis, along: tipDistance, across: -tipHalfWidth))
            }
            context.addLine(to: point(axis: axis, along: tipDistance, across: tipHalfWidth))
            context.addArc(tangent1End: valley, tangent2End: nextTipStart, radius: valleyRadius)
            context.addLine(to: nextTipStart)
        }
        context.closePath()
        context.addEllipse(in: CGRect(x: center.x - holeRadius, y: center.y - holeRadius, width: holeRadius * 2.0, height: holeRadius * 2.0))
        context.fillPath(using: .evenOdd)
    }

    private static func drawHand(in context: CGContext) {
        // Four fingers 2 pt wide with round tops, 1 pt apart, from the little finger on the left (the lowest).
        let fingerWidth: CGFloat = 2.0
        let fingerPitch: CGFloat = 3.0
        let fingerTops: [CGFloat] = [8.2, 5.8, 5.0, 6.6]
        let palmLeft: CGFloat = 8.0
        let palmRight = palmLeft + fingerPitch * 3.0 + fingerWidth
        // Where the gaps between the fingers end; the little finger's goes deeper.
        let palmTop: CGFloat = 14.2
        let littleGapBottom: CGFloat = 15.15
        // The palm's lowest point, and where its left side starts to round into it.
        let bottom = CGPoint(x: 13.8, y: 24.5)
        let leftCurveTop: CGFloat = 19.8
        // The Bezier handles of the palm's bottom: along the left side, either way from the lowest point, and back
        // along the thumb from where the palm joins it.
        let leftSideHandle: CGFloat = 2.8
        let bottomLeftHandle: CGFloat = 3.6
        let bottomRightHandle: CGFloat = 4.3
        let thumbJoinHandle: CGFloat = 1.45
        // The thumb: a stroke with round caps, its tip's centre, its tilt up from the horizontal, its width and its
        // length (its base end is hidden in the palm).
        let thumbTip = CGPoint(x: 22.25, y: 16.6)
        let thumbAngle: CGFloat = 48.4 * CGFloat.pi / 180.0
        let thumbWidth: CGFloat = 2.4
        let thumbLength: CGFloat = 6.0
        // How far back from the tip the palm's bottom meets the thumb's lower edge.
        let thumbJoin: CGFloat = 3.4

        for (index, fingerTop) in fingerTops.enumerated() {
            let finger = CGRect(x: palmLeft + CGFloat(index) * fingerPitch, y: fingerTop, width: fingerWidth, height: palmTop + 1.0 - fingerTop)
            context.addPath(CGPath(roundedRect: finger, cornerWidth: fingerWidth / 2.0, cornerHeight: fingerWidth / 2.0, transform: nil))
        }
        context.fillPath()

        // The thumb's direction, towards the tip, and the normal to it on the palm's side.
        let along = CGPoint(x: cos(thumbAngle), y: -sin(thumbAngle))
        let across = CGPoint(x: sin(thumbAngle), y: cos(thumbAngle))
        let join = CGPoint(x: thumbTip.x - along.x * thumbJoin + across.x * thumbWidth / 2.0, y: thumbTip.y - along.y * thumbJoin + across.y * thumbWidth / 2.0)

        // The palm: straight sides, its bottom left corner rounded, its bottom right curving up into the thumb.
        context.move(to: CGPoint(x: palmLeft, y: palmTop))
        context.addLine(to: CGPoint(x: palmRight, y: palmTop))
        context.addLine(to: CGPoint(x: palmRight, y: join.y))
        context.addLine(to: join)
        context.addCurve(to: bottom, control1: CGPoint(x: join.x - along.x * thumbJoinHandle, y: join.y - along.y * thumbJoinHandle), control2: CGPoint(x: bottom.x + bottomRightHandle, y: bottom.y))
        context.addCurve(to: CGPoint(x: palmLeft, y: leftCurveTop), control1: CGPoint(x: bottom.x - bottomLeftHandle, y: bottom.y), control2: CGPoint(x: palmLeft, y: leftCurveTop + leftSideHandle))
        context.closePath()
        context.fillPath()

        context.setLineWidth(thumbWidth)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: thumbTip.x - along.x * thumbLength, y: thumbTip.y - along.y * thumbLength))
        context.addLine(to: thumbTip)
        context.strokePath()

        // The little finger's gap, cut deeper into the palm.
        context.setBlendMode(.clear)
        context.fill(CGRect(x: palmLeft + fingerWidth, y: palmTop, width: fingerPitch - fingerWidth, height: littleGapBottom - palmTop))
        context.setBlendMode(.normal)
    }

    private static func drawTwoPeople(in context: CGContext) {
        let frontX: CGFloat = 11.0
        let backX: CGFloat = 20.0
        let headCenterY: CGFloat = 11.0
        let headRadius: CGFloat = 3.0
        // A body: the upper half of an ellipse, `halfWidth` to each side and `domeHeight` tall above `domeBase`, then
        // straight sides down to the flat `bottom`, its corners rounded by `cornerRadius`.
        let halfWidth: CGFloat = 6.5
        let domeBase: CGFloat = 19.5
        let domeHeight: CGFloat = 4.0
        let bottom: CGFloat = 21.5
        let cornerRadius: CGFloat = 1.0
        // The space left around the front body where it hides the one behind.
        let gap: CGFloat = 2.0
        // A Bezier handle's length, relative to the radius, for a quarter of an ellipse.
        let handle: CGFloat = 0.55

        func addHead(centerX: CGFloat) {
            context.addEllipse(in: CGRect(x: centerX - headRadius, y: headCenterY - headRadius, width: headRadius * 2.0, height: headRadius * 2.0))
        }

        func addBody(centerX: CGFloat) {
            let left = centerX - halfWidth
            let right = centerX + halfWidth
            let top = domeBase - domeHeight
            context.move(to: CGPoint(x: left, y: domeBase))
            context.addCurve(to: CGPoint(x: centerX, y: top), control1: CGPoint(x: left, y: domeBase - domeHeight * handle), control2: CGPoint(x: centerX - halfWidth * handle, y: top))
            context.addCurve(to: CGPoint(x: right, y: domeBase), control1: CGPoint(x: centerX + halfWidth * handle, y: top), control2: CGPoint(x: right, y: domeBase - domeHeight * handle))
            context.addLine(to: CGPoint(x: right, y: bottom - cornerRadius))
            context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - cornerRadius, y: bottom), radius: cornerRadius)
            context.addLine(to: CGPoint(x: left + cornerRadius, y: bottom))
            context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - cornerRadius), radius: cornerRadius)
            context.closePath()
        }

        // The person behind, on the right.
        addHead(centerX: backX)
        context.fillPath()
        addBody(centerX: backX)
        context.fillPath()

        // The front body widened by the gap, cut out of the one behind.
        context.setBlendMode(.clear)
        context.setLineWidth(gap * 2.0)
        context.setLineJoin(.round)
        addBody(centerX: frontX)
        context.drawPath(using: .fillStroke)
        context.setBlendMode(.normal)

        // The person in front, on the left.
        addBody(centerX: frontX)
        context.fillPath()
        addHead(centerX: frontX)
        context.fillPath()
    }

    private static func drawInfo(in context: CGContext) {
        let center = CGPoint(x: 15.0, y: 15.0)
        let discRadius: CGFloat = 9.97
        // The "i"'s dot: a square with rounded corners, centred 4 pt above the disc's centre.
        let dotSize: CGFloat = 2.48
        let dotCornerRadius: CGFloat = 0.96
        let dotCenterY: CGFloat = 11.0
        // The "i"'s bar: 2 pt wide with round ends, from 1 pt below the disc's centre down 6 pt.
        let barWidth: CGFloat = 2.0
        let barTop: CGFloat = 14.0
        let barHeight: CGFloat = 6.0

        context.addEllipse(in: CGRect(x: center.x - discRadius, y: center.y - discRadius, width: discRadius * 2.0, height: discRadius * 2.0))
        context.fillPath()

        // The "i", cut out of the disc.
        let dot = CGRect(x: center.x - dotSize / 2.0, y: dotCenterY - dotSize / 2.0, width: dotSize, height: dotSize)
        let bar = CGRect(x: center.x - barWidth / 2.0, y: barTop, width: barWidth, height: barHeight)
        context.setBlendMode(.clear)
        context.addPath(CGPath(roundedRect: dot, cornerWidth: dotCornerRadius, cornerHeight: dotCornerRadius, transform: nil))
        context.addPath(CGPath(roundedRect: bar, cornerWidth: barWidth / 2.0, cornerHeight: barWidth / 2.0, transform: nil))
        context.fillPath()
        context.setBlendMode(.normal)
    }
}

private struct SettingsIcon2k17CacheKey: Hashable {
    let icon: SettingsIcon2k17
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour (a dozen at most: six glyphs in a colour per theme). Main thread only.
private var settingsIcon2k17Cache: [SettingsIcon2k17CacheKey: UIImage] = [:]
