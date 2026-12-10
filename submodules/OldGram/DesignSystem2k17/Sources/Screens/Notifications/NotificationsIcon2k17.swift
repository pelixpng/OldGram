import Foundation
import UIKit
import Display

// OldGram: the 2к17 Notifications tab's drawn images (NotificationsScreen2k17), in code with CoreGraphics, as the More
// tab's glyphs are (MoreIcon2k17): the badges at the corner of a row's avatar and the pieces of the bar's segmented
// control. Points, y going down. Sizes are in Tokens2k17.Notifications.
//
// - The like badge: a red circle with a white heart, measured on both screenshots (the heart 7.9 x 6.4 pt, centred: two
//   round lobes of r 2.15 whose centres are 1.78 either side of the axis and 2.15 below the top, joined by their
//   tangents to a point 6.4 below the top, which leaves the 0.9 pt notch between the lobes the dark one shows).
// - The birthday badge: the reference had none (its green badge with a tick was for accepted friend requests). A gift, in the blue
//   that the More tab's birthday rows draw their gift in, so that the tabs mark a birthday alike; the gift is
//   MoreIcon2k17.gift's drawing scaled from its 24 pt square to Tokens2k17.Notifications.giftGlyphSize, its ribbon in the
//   badge's colour rather than cut out.
// - The segmented control: a rounded frame stroked inside its edge, and the fill of a selected (or pressed) segment, round
//   on the control's outer side only; both stretch to any size (resizable images).

/// The badge at the corner of a row's avatar.
enum NotificationsBadge2k17: Hashable {
    /// A reaction to a story: a heart.
    case like
    /// A birthday: a gift.
    case birthday
}

/// Which end of the segmented control a segment's fill is at.
enum NotificationsSegmentPosition2k17: Hashable {
    case left
    case right
}

enum NotificationsIcon2k17 {
    /// The badge `kind` in `color` with its glyph in `glyphColor`, a Tokens2k17.Notifications.badgeSize circle. Cached
    /// per badge and colours; main thread only.
    static func badge(_ kind: NotificationsBadge2k17, color: UIColor, glyphColor: UIColor) -> UIImage {
        let key = NotificationsIcon2k17CacheKey(kind: .badge(kind), color: color.argb, secondaryColor: glyphColor.argb)
        if let image = notificationsIcon2k17Cache[key] {
            return image
        }
        let size = Tokens2k17.Notifications.badgeSize
        let image = notificationsIcon2k17Render(size: CGSize(width: size, height: size), draw: { context in
            let center = CGPoint(x: size / 2.0, y: size / 2.0)
            context.setFillColor(color.cgColor)
            context.fillEllipse(in: CGRect(x: 0.0, y: 0.0, width: size, height: size))
            context.setFillColor(glyphColor.cgColor)
            switch kind {
            case .like:
                NotificationsIcon2k17.drawHeart(in: context, center: center)
            case .birthday:
                NotificationsIcon2k17.drawGift(in: context, center: center, ribbonColor: color)
            }
        })
        notificationsIcon2k17Cache[key] = image
        return image
    }

    /// The segmented control's frame in `color`: a rounded rectangle (Tokens2k17.Notifications.segmentedCornerRadius)
    /// stroked Tokens2k17.Notifications.segmentedBorderWidth inside its edge, stretching to the control's size. Cached
    /// per colour; main thread only.
    static func segmentedFrame(color: UIColor) -> UIImage {
        let key = NotificationsIcon2k17CacheKey(kind: .segmentedFrame, color: color.argb, secondaryColor: 0)
        if let image = notificationsIcon2k17Cache[key] {
            return image
        }
        let radius = Tokens2k17.Notifications.segmentedCornerRadius
        let borderWidth = Tokens2k17.Notifications.segmentedBorderWidth
        // The corners and a middle point that stretches.
        let side = radius * 2.0 + 1.0
        let image = notificationsIcon2k17Render(size: CGSize(width: side, height: side), draw: { context in
            let rect = CGRect(x: 0.0, y: 0.0, width: side, height: side).insetBy(dx: borderWidth / 2.0, dy: borderWidth / 2.0)
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(borderWidth)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius - borderWidth / 2.0, cornerHeight: radius - borderWidth / 2.0, transform: nil))
            context.strokePath()
        }).resizableImage(withCapInsets: UIEdgeInsets(top: radius, left: radius, bottom: radius, right: radius), resizingMode: .stretch)
        notificationsIcon2k17Cache[key] = image
        return image
    }

    /// The fill of the segment at `position` in `color`: round (Tokens2k17.Notifications.segmentedCornerRadius) on the
    /// control's outer side, square on the inner one, stretching to the segment's size. The frame is drawn over it.
    /// Cached per position and colour; main thread only.
    static func segmentFill(position: NotificationsSegmentPosition2k17, color: UIColor) -> UIImage {
        let key = NotificationsIcon2k17CacheKey(kind: .segmentFill(position), color: color.argb, secondaryColor: 0)
        if let image = notificationsIcon2k17Cache[key] {
            return image
        }
        let radius = Tokens2k17.Notifications.segmentedCornerRadius
        // The round side's corners, and a column and a row that stretch.
        let size = CGSize(width: radius + 1.0, height: radius * 2.0 + 1.0)
        let corners: UIRectCorner
        let capInsets: UIEdgeInsets
        switch position {
        case .left:
            corners = [.topLeft, .bottomLeft]
            capInsets = UIEdgeInsets(top: radius, left: radius, bottom: radius, right: 0.0)
        case .right:
            corners = [.topRight, .bottomRight]
            capInsets = UIEdgeInsets(top: radius, left: 0.0, bottom: radius, right: radius)
        }
        let image = notificationsIcon2k17Render(size: size, draw: { context in
            context.setFillColor(color.cgColor)
            context.addPath(UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: size), byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius)).cgPath)
            context.fillPath()
        }).resizableImage(withCapInsets: capInsets, resizingMode: .stretch)
        notificationsIcon2k17Cache[key] = image
        return image
    }

    /// The heart, in the current fill colour, its 7.86 x 6.4 pt box centred on `center`: two lobes, and between them and
    /// the point the region their outer tangents bound.
    private static func drawHeart(in context: CGContext, center: CGPoint) {
        let lobeRadius: CGFloat = 2.15
        let lobeOffset: CGFloat = 1.78
        let height: CGFloat = 6.4
        let top = center.y - height / 2.0
        let tip = CGPoint(x: center.x, y: top + height)

        var lobeCenters: [CGPoint] = []
        var tangentPoints: [CGPoint] = []
        // The left lobe (side -1), then the right one (side 1).
        let sides: [CGFloat] = [-1.0, 1.0]
        for side in sides {
            let lobeCenter = CGPoint(x: center.x + side * lobeOffset, y: top + lobeRadius)
            context.fillEllipse(in: CGRect(x: lobeCenter.x - lobeRadius, y: lobeCenter.y - lobeRadius, width: lobeRadius * 2.0, height: lobeRadius * 2.0))
            // The tangent from the tip that touches the lobe on its outer side.
            let dx = tip.x - lobeCenter.x
            let dy = tip.y - lobeCenter.y
            let toTip = atan2(dy, dx)
            let spread = acos(lobeRadius / sqrt(dx * dx + dy * dy))
            let angle = toTip - side * spread
            lobeCenters.append(lobeCenter)
            tangentPoints.append(CGPoint(x: lobeCenter.x + lobeRadius * cos(angle), y: lobeCenter.y + lobeRadius * sin(angle)))
        }
        context.move(to: tangentPoints[0])
        context.addLine(to: tip)
        context.addLine(to: tangentPoints[1])
        context.addLine(to: lobeCenters[1])
        context.addLine(to: lobeCenters[0])
        context.closePath()
        context.fillPath()
    }

    /// The gift, in the current fill colour, its ink centred on `center`: MoreIcon2k17.gift's geometry (a 24 pt square,
    /// its ink 17.5 pt wide around x 12.25 and 19.2 pt tall around y 11.98), scaled to giftGlyphSize, with the ribbon
    /// drawn in `ribbonColor` (the badge's) where the More glyph cuts it out.
    private static func drawGift(in context: CGContext, center: CGPoint, ribbonColor: UIColor) {
        let scale = Tokens2k17.Notifications.giftGlyphSize / 24.0
        let inkCenter = CGPoint(x: 12.25, y: 11.98)
        let axis: CGFloat = 12.25
        let lid = CGRect(x: axis - 8.75, y: 7.55, width: 17.5, height: 4.07)
        let body = CGRect(x: axis - 6.8, y: 14.17, width: 13.6, height: 7.43)
        let ribbonWidth: CGFloat = 2.3

        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -inkCenter.x, y: -inkCenter.y)

        context.addPath(CGPath(roundedRect: lid, cornerWidth: 0.5, cornerHeight: 0.5, transform: nil))
        context.fillPath()
        context.addPath(CGPath(roundedRect: body, cornerWidth: 1.0, cornerHeight: 1.0, transform: nil))
        context.fillPath()

        // The ribbon down the lid and the body, in the badge's colour.
        context.saveGState()
        context.setFillColor(ribbonColor.cgColor)
        context.fill(CGRect(x: axis - ribbonWidth / 2.0, y: lid.minY, width: ribbonWidth, height: body.maxY - lid.minY))
        context.restoreGState()

        // The bow: two loops leaning out from the knot above the lid's middle.
        let loopSides: [CGFloat] = [-1.0, 1.0]
        for side in loopSides {
            context.saveGState()
            context.translateBy(x: axis + side * 3.4, y: 4.7)
            context.rotate(by: side * 1.0)
            context.addEllipse(in: CGRect(x: -2.0, y: -3.0, width: 4.0, height: 6.0))
            context.fillPath()
            context.restoreGState()
        }

        context.restoreGState()
    }
}

/// An image `size` points large at the screen's scale, drawn by `draw` in a context whose y axis goes down.
private func notificationsIcon2k17Render(size: CGSize, draw: (CGContext) -> Void) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        draw(rendererContext.cgContext)
    }
}

private enum NotificationsIcon2k17Kind: Hashable {
    case badge(NotificationsBadge2k17)
    case segmentedFrame
    case segmentFill(NotificationsSegmentPosition2k17)
}

private struct NotificationsIcon2k17CacheKey: Hashable {
    let kind: NotificationsIcon2k17Kind
    let color: UInt32
    let secondaryColor: UInt32
}

/// Drawn images, per kind and colours (a handful per theme). Main thread only.
private var notificationsIcon2k17Cache: [NotificationsIcon2k17CacheKey: UIImage] = [:]
