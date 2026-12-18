import Foundation
import UIKit
import Display

// OldGram: the 2к17 tab bar's icons, drawn in code with CoreGraphics after the 2017 originals. Each one is drawn in a
// Tokens2k17.TabBar.iconSize square (30 pt), in points with y going down; its geometry was measured from the
// screenshots and checked against them in an HTML canvas copy of this code (same primitives, same numbers).
public enum TabBar2k17Icon: Int, CaseIterable {
    /// A news item: a rounded frame with a headline and a picture.
    case news
    /// A magnifier.
    case search
    /// A speech bubble.
    case messages
    /// A bell.
    case notifications
    // OldGram: the menu icon's tab is More (MoreScreen2k17) now, with Telegram's settings behind its gear.
    /// Three lines (the More tab).
    case menu

    /// The icon filled with `color`, at the screen's scale. Images are cached per icon and colour; main thread only.
    public func image(color: UIColor) -> UIImage {
        return self.image(color: color, size: Tokens2k17.TabBar.iconSize)
    }

    /// The icon scaled to a `size` pt square (the News title menu's glyph, NewsMenu2k17View), drawn at that size rather
    /// than scaled from the bar's image. Cached as `image(color:)`.
    func image(color: UIColor, size: CGFloat) -> UIImage {
        let key = TabBar2k17IconCacheKey(icon: self, color: color.argb, size: size)
        if let image = tabBar2k17IconCache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { rendererContext in
            let context = rendererContext.cgContext
            let scale = size / Tokens2k17.TabBar.iconSize
            context.scaleBy(x: scale, y: scale)
            context.setFillColor(color.cgColor)
            context.setStrokeColor(color.cgColor)
            self.draw(in: context)
        }
        tabBar2k17IconCache[key] = image
        return image
    }

    /// Draws the icon in the current fill and stroke colours. The context's y axis goes down (UIKit's).
    /// Shapes are filled or stroked one at a time, so overlapping ones never cancel each other out.
    private func draw(in context: CGContext) {
        switch self {
        case .news:
            TabBar2k17Icon.drawNews(in: context)
        case .search:
            TabBar2k17Icon.drawSearch(in: context)
        case .messages:
            TabBar2k17Icon.drawMessages(in: context)
        case .notifications:
            TabBar2k17Icon.drawNotifications(in: context)
        case .menu:
            TabBar2k17Icon.drawMenu(in: context)
        }
    }

    /// The length of a Bezier handle, relative to the radius, for a quarter of an ellipse.
    private static let quarterEllipseHandle: CGFloat = 0.5522847498

    private static func drawNews(in context: CGContext) {
        let stroke: CGFloat = 2.05
        let outer = CGRect(x: 4.65, y: 4.0, width: 20.7, height: 22.85)
        let outerRadius: CGFloat = 4.3

        // The frame, stroked along its centre line.
        context.setLineWidth(stroke)
        let frameRect = outer.insetBy(dx: stroke / 2.0, dy: stroke / 2.0)
        context.addPath(CGPath(roundedRect: frameRect, cornerWidth: outerRadius - stroke / 2.0, cornerHeight: outerRadius - stroke / 2.0, transform: nil))
        context.strokePath()

        // The headline: a short pill.
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 9.975, y: 9.175))
        context.addLine(to: CGPoint(x: 15.795, y: 9.175))
        context.strokePath()

        // The picture.
        context.addPath(CGPath(roundedRect: CGRect(x: 8.8, y: 12.3, width: 12.4, height: 10.4), cornerWidth: 1.3, cornerHeight: 1.3, transform: nil))
        context.fillPath()
    }

    private static func drawSearch(in context: CGContext) {
        let stroke: CGFloat = 2.8
        let center = CGPoint(x: 13.985, y: 14.41)
        let radius: CGFloat = 7.92
        // The handle's round end, from the lens's centre, at 45 degrees down and to the right.
        let handleEnd: CGFloat = 16.03
        let diagonal = CGFloat(0.5).squareRoot()

        context.setLineWidth(stroke)
        context.setLineCap(.round)
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
        context.strokePath()

        context.move(to: CGPoint(x: center.x + radius * diagonal, y: center.y + radius * diagonal))
        context.addLine(to: CGPoint(x: center.x + handleEnd * diagonal, y: center.y + handleEnd * diagonal))
        context.strokePath()
    }

    private static func drawMessages(in context: CGContext) {
        // The bubble.
        let center = CGPoint(x: 15.0, y: 15.02)
        let radiusX: CGFloat = 11.36
        let radiusY: CGFloat = 9.73
        context.addEllipse(in: CGRect(x: center.x - radiusX, y: center.y - radiusY, width: radiusX * 2.0, height: radiusY * 2.0))
        context.fillPath()

        // The tail: from inside the bubble's lower left side down to its tip, and back along the bubble's bottom.
        context.move(to: CGPoint(x: 6.6, y: 20.75))
        context.addCurve(to: CGPoint(x: 5.15, y: 27.05), control1: CGPoint(x: 6.6, y: 23.15), control2: CGPoint(x: 5.9, y: 25.75))
        context.addCurve(to: CGPoint(x: 12.6, y: 24.15), control1: CGPoint(x: 7.5, y: 26.35), control2: CGPoint(x: 10.3, y: 25.15))
        context.closePath()
        context.fillPath()
    }

    private static func drawNotifications(in context: CGContext) {
        let k = TabBar2k17Icon.quarterEllipseHandle
        let centerX: CGFloat = 15.0

        // The knob on top.
        let knobCenterY: CGFloat = 5.1
        let knobRadius: CGFloat = 1.0
        context.addEllipse(in: CGRect(x: centerX - knobRadius, y: knobCenterY - knobRadius, width: knobRadius * 2.0, height: knobRadius * 2.0))
        context.fillPath()

        // The body: half an ellipse for the dome, straight sides, then a flare into a rim with round ends.
        let domeTop: CGFloat = 4.83
        let domeHalfWidth: CGFloat = 7.77
        let domeBase: CGFloat = 13.83
        let domeHeight = domeBase - domeTop
        let sideBottom: CGFloat = 18.8
        let rimBottom: CGFloat = 23.93
        let rimRadius: CGFloat = 1.25
        let rimEndX: CGFloat = 9.1
        let rimCenterY = rimBottom - rimRadius
        // Where the flare meets the rim's round end: up and out from the end's centre.
        let flareAngle: CGFloat = -CGFloat.pi / 3.0
        let flareX = rimEndX + rimRadius * cos(flareAngle)
        let flareY = rimCenterY + rimRadius * sin(flareAngle)

        context.move(to: CGPoint(x: centerX - domeHalfWidth, y: domeBase))
        context.addCurve(to: CGPoint(x: centerX, y: domeTop), control1: CGPoint(x: centerX - domeHalfWidth, y: domeBase - domeHeight * k), control2: CGPoint(x: centerX - domeHalfWidth * k, y: domeTop))
        context.addCurve(to: CGPoint(x: centerX + domeHalfWidth, y: domeBase), control1: CGPoint(x: centerX + domeHalfWidth * k, y: domeTop), control2: CGPoint(x: centerX + domeHalfWidth, y: domeBase - domeHeight * k))
        context.addLine(to: CGPoint(x: centerX + domeHalfWidth, y: sideBottom))
        context.addCurve(to: CGPoint(x: centerX + flareX, y: flareY), control1: CGPoint(x: centerX + domeHalfWidth, y: sideBottom + 1.4), control2: CGPoint(x: centerX + flareX - 1.25, y: flareY - 0.75))
        // Angles grow from the start to the end (clockwise: false): round the outer side of each end.
        context.addArc(center: CGPoint(x: centerX + rimEndX, y: rimCenterY), radius: rimRadius, startAngle: flareAngle, endAngle: CGFloat.pi / 2.0, clockwise: false)
        context.addLine(to: CGPoint(x: centerX - rimEndX, y: rimBottom))
        context.addArc(center: CGPoint(x: centerX - rimEndX, y: rimCenterY), radius: rimRadius, startAngle: CGFloat.pi / 2.0, endAngle: CGFloat.pi - flareAngle, clockwise: false)
        context.addCurve(to: CGPoint(x: centerX - domeHalfWidth, y: sideBottom), control1: CGPoint(x: centerX - flareX + 1.25, y: flareY - 0.75), control2: CGPoint(x: centerX - domeHalfWidth, y: sideBottom + 1.4))
        context.closePath()
        context.fillPath()

        // The clapper: half an ellipse under the rim.
        let clapperTop: CGFloat = 25.0
        let clapperHalfWidth: CGFloat = 2.95
        let clapperHeight: CGFloat = 2.6
        context.move(to: CGPoint(x: centerX - clapperHalfWidth, y: clapperTop))
        context.addLine(to: CGPoint(x: centerX + clapperHalfWidth, y: clapperTop))
        context.addCurve(to: CGPoint(x: centerX, y: clapperTop + clapperHeight), control1: CGPoint(x: centerX + clapperHalfWidth, y: clapperTop + clapperHeight * k), control2: CGPoint(x: centerX + clapperHalfWidth * k, y: clapperTop + clapperHeight))
        context.addCurve(to: CGPoint(x: centerX - clapperHalfWidth, y: clapperTop), control1: CGPoint(x: centerX - clapperHalfWidth * k, y: clapperTop + clapperHeight), control2: CGPoint(x: centerX - clapperHalfWidth, y: clapperTop + clapperHeight * k))
        context.closePath()
        context.fillPath()
    }

    private static func drawMenu(in context: CGContext) {
        context.setLineWidth(2.73)
        context.setLineCap(.round)
        let lineYs: [CGFloat] = [9.0, 15.58, 22.16]
        for y in lineYs {
            context.move(to: CGPoint(x: 6.025, y: y))
            context.addLine(to: CGPoint(x: 23.975, y: y))
        }
        context.strokePath()
    }
}

private struct TabBar2k17IconCacheKey: Hashable {
    let icon: TabBar2k17Icon
    let color: UInt32
    let size: CGFloat
}

/// Drawn icons, per icon and colour (a handful in all: five icons in two or three colours per theme). Main thread only.
private var tabBar2k17IconCache: [TabBar2k17IconCacheKey: UIImage] = [:]
