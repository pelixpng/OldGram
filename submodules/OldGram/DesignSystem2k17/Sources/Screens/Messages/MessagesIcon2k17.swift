import Foundation
import UIKit
import Display

// OldGram: the 2к17 Messages tab's glyphs (MessagesScreen2k17), drawn in code with CoreGraphics as the Friends screen's are
// (FriendsIcon2k17): the bar's compose glyph, the two people before a group's name, the padlock before a secret chat's
// name and the struck-through speaker after a muted chat's. Points, y going down. Their geometry was fitted to the
// screenshots of the reference's screens through the screenshots' own resize (measurements.md, section 9;
// Tokens2k17.Messages); the padlock is not the reference's (it had no secret chats) and is drawn in the group glyph's
// box height and weight. OldGram: the push pin before a pinned chat's time is not the reference's either (it had no
// pinning): it is drawn in the mute glyph's box, as heavy.
enum MessagesIcon2k17: Hashable {
    /// The bar's compose glyph (Telegram's new message screen), in a Tokens2k17.Messages.composeSize square.
    case compose
    /// Two people before a group's name (basic groups, supergroups and forums), in Tokens2k17.Messages.groupGlyphSize.
    case group
    /// A padlock before a secret chat's name, in Tokens2k17.Messages.secretGlyphSize.
    case secret
    /// A speaker struck through after a muted chat's name, in Tokens2k17.Messages.muteGlyphSize.
    case mute
    /// A push pin leaning right before a pinned chat's time, in Tokens2k17.Messages.pinGlyphSize.
    case pin

    /// The image's size in points.
    var size: CGSize {
        switch self {
        case .compose:
            return CGSize(width: Tokens2k17.Messages.composeSize, height: Tokens2k17.Messages.composeSize)
        case .group:
            return Tokens2k17.Messages.groupGlyphSize
        case .secret:
            return Tokens2k17.Messages.secretGlyphSize
        case .mute:
            return Tokens2k17.Messages.muteGlyphSize
        case .pin:
            return Tokens2k17.Messages.pinGlyphSize
        }
    }

    /// The glyph in `color`, at the screen's scale. Images are cached per glyph and colour; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = MessagesIcon2k17CacheKey(icon: self, color: color.argb)
        if let image = messagesIcon2k17Cache[key] {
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
            switch self {
            case .compose:
                MessagesIcon2k17.drawCompose(in: context)
            case .group:
                MessagesIcon2k17.drawGroup(in: context)
            case .secret:
                MessagesIcon2k17.drawSecret(in: context)
            case .mute:
                MessagesIcon2k17.drawMute(in: context)
            case .pin:
                MessagesIcon2k17.drawPin(in: context)
            }
        }
        messagesIcon2k17Cache[key] = image
        return image
    }

    /// A 2 pt rounded square (its stroke's centre from 3.5 to 20.5, radius 3) with a pencil at 45 degrees across its
    /// top-right corner: the square's stroke is cut away around the pencil, leaving 2.15 pt of air on each side of it,
    /// then the pencil's body with its pointed tip and, after a gap, its rounded cap. The pencil is drawn in a frame turned
    /// about the square's centre, u running up and right along the pencil and v across it: its tip's apex lands at (8.46,
    /// 15.54) in the square, its body's end at (20.24, 3.76).
    private static func drawCompose(in context: CGContext) {
        context.setLineWidth(2.0)
        context.addPath(UIBezierPath(roundedRect: CGRect(x: 3.5, y: 3.5, width: 17.0, height: 17.0), cornerRadius: 3.0).cgPath)
        context.strokePath()

        context.saveGState()
        context.translateBy(x: 12.0, y: 12.0)
        context.rotate(by: -CGFloat.pi / 4.0)

        // The square's stroke cut away along the pencil, from behind its tip to past the square's corner.
        context.saveGState()
        context.setBlendMode(.clear)
        context.fill(CGRect(x: -5.0, y: -4.0, width: 25.0, height: 8.0))
        context.restoreGState()

        // The body, 3.7 wide, its tip a triangle 3.4 long.
        context.beginPath()
        context.move(to: CGPoint(x: -5.0, y: 0.0))
        context.addLine(to: CGPoint(x: -1.6, y: -1.85))
        context.addLine(to: CGPoint(x: 11.65, y: -1.85))
        context.addLine(to: CGPoint(x: 11.65, y: 1.85))
        context.addLine(to: CGPoint(x: -1.6, y: 1.85))
        context.closePath()
        context.fillPath()

        // The cap after a 1.3 gap: a short straight part, then a half circle (the circle's far half only, clipped).
        let capRadius: CGFloat = 1.85
        let capCenter: CGFloat = 13.5
        context.fill(CGRect(x: 12.95, y: -capRadius, width: capCenter - 12.95, height: capRadius * 2.0))
        context.saveGState()
        context.clip(to: CGRect(x: capCenter, y: -capRadius, width: capRadius, height: capRadius * 2.0))
        context.fillEllipse(in: CGRect(x: capCenter - capRadius, y: -capRadius, width: capRadius * 2.0, height: capRadius * 2.0))
        context.restoreGState()

        context.restoreGState()
    }

    /// Two people side by side, the back one on the right: each a head and the upper half of an ellipse on a short
    /// base with rounded bottom corners as the body. The back person is cut away 1.45 pt around the front one's body,
    /// which keeps the two apart where they overlap.
    private static func drawGroup(in context: CGContext) {
        let frontX: CGFloat = 5.0
        let backX: CGFloat = 11.8

        context.addPath(MessagesIcon2k17.groupBodyPath(centerX: backX).cgPath)
        context.fillPath()
        context.fillEllipse(in: MessagesIcon2k17.groupHeadRect(centerX: backX))

        let frontBody = MessagesIcon2k17.groupBodyPath(centerX: frontX).cgPath
        context.saveGState()
        context.setBlendMode(.clear)
        context.addPath(frontBody)
        context.fillPath()
        context.setLineWidth(2.9)
        context.addPath(frontBody)
        context.strokePath()
        context.restoreGState()

        context.addPath(frontBody)
        context.fillPath()
        context.fillEllipse(in: MessagesIcon2k17.groupHeadRect(centerX: frontX))
    }

    /// A person's body in the group glyph: the upper half of an ellipse centred at (centerX, 8.7), 4.9 by 3.2 (its top
    /// at 5.5), on a rectangle as wide down to the box's bottom, whose bottom corners are rounded by 0.6.
    private static func groupBodyPath(centerX: CGFloat) -> UIBezierPath {
        let halfWidth: CGFloat = 4.9
        let halfHeight: CGFloat = 3.2
        let ellipseCenterY: CGFloat = 8.7
        let bottom: CGFloat = 10.0
        let cornerRadius: CGFloat = 0.6

        // The unit circle's upper half, left to right over its top (clockwise in UIKit's y-down space), stretched to the
        // ellipse.
        let path = UIBezierPath(arcCenter: CGPoint(), radius: 1.0, startAngle: CGFloat.pi, endAngle: 2.0 * CGFloat.pi, clockwise: true)
        path.apply(CGAffineTransform(a: halfWidth, b: 0.0, c: 0.0, d: halfHeight, tx: centerX, ty: ellipseCenterY))
        path.addLine(to: CGPoint(x: centerX + halfWidth, y: bottom - cornerRadius))
        path.addArc(withCenter: CGPoint(x: centerX + halfWidth - cornerRadius, y: bottom - cornerRadius), radius: cornerRadius, startAngle: 0.0, endAngle: CGFloat.pi / 2.0, clockwise: true)
        path.addLine(to: CGPoint(x: centerX - halfWidth + cornerRadius, y: bottom))
        path.addArc(withCenter: CGPoint(x: centerX - halfWidth + cornerRadius, y: bottom - cornerRadius), radius: cornerRadius, startAngle: CGFloat.pi / 2.0, endAngle: CGFloat.pi, clockwise: true)
        path.close()
        return path
    }

    /// A person's head in the group glyph: a circle of radius 2.2 centred at (centerX, 2.15).
    private static func groupHeadRect(centerX: CGFloat) -> CGRect {
        let radius: CGFloat = 2.2
        return CGRect(x: centerX - radius, y: 2.15 - radius, width: radius * 2.0, height: radius * 2.0)
    }

    /// A padlock as heavy as the group glyph and as tall: a rounded body over the box's lower half, and a 1.5 pt shackle
    /// over it, its upper half a semicircle through the box's top. The ink spans x 0.5 to 8.5 and y 0 to 10.
    private static func drawSecret(in context: CGContext) {
        context.addPath(UIBezierPath(roundedRect: CGRect(x: 0.5, y: 4.5, width: 8.0, height: 5.5), cornerRadius: 1.25).cgPath)
        context.fillPath()

        let shackle = UIBezierPath()
        shackle.move(to: CGPoint(x: 2.25, y: 4.75))
        shackle.addLine(to: CGPoint(x: 2.25, y: 3.0))
        // From the left over the top to the right: clockwise in UIKit's y-down space.
        shackle.addArc(withCenter: CGPoint(x: 4.5, y: 3.0), radius: 2.25, startAngle: CGFloat.pi, endAngle: 0.0, clockwise: true)
        shackle.addLine(to: CGPoint(x: 6.75, y: 4.75))
        context.setLineWidth(1.5)
        context.setLineCap(.butt)
        context.addPath(shackle.cgPath)
        context.strokePath()
    }

    /// A speaker (a rounded body and a cone opening to the right) struck through from top left to bottom right: the
    /// speaker is cleared along the slash's lower left side, out to its half width and a 1.05 pt gap, then the slash is
    /// stroked with round caps.
    private static func drawMute(in context: CGContext) {
        context.addPath(UIBezierPath(roundedRect: CGRect(x: 0.5, y: 3.25, width: 4.17, height: 4.85), cornerRadius: 0.95).cgPath)
        context.fillPath()

        context.beginPath()
        context.move(to: CGPoint(x: 4.17, y: 3.25))
        context.addLine(to: CGPoint(x: 8.45, y: 0.05))
        context.addLine(to: CGPoint(x: 8.45, y: 12.0))
        context.addLine(to: CGPoint(x: 4.17, y: 8.1))
        context.closePath()
        context.fillPath()

        let start = CGPoint(x: 2.6, y: 1.1)
        let end = CGPoint(x: 10.4, y: 8.9)
        let length = sqrt((end.x - start.x) * (end.x - start.x) + (end.y - start.y) * (end.y - start.y))
        // Along the slash, and across it to its lower left.
        let along = CGPoint(x: (end.x - start.x) / length, y: (end.y - start.y) / length)
        let across = CGPoint(x: -along.y, y: along.x)
        let overshoot: CGFloat = 3.0
        let clearWidth: CGFloat = 1.785
        let clearStart = CGPoint(x: start.x - along.x * overshoot, y: start.y - along.y * overshoot)
        let clearEnd = CGPoint(x: end.x + along.x * overshoot, y: end.y + along.y * overshoot)

        context.saveGState()
        context.setBlendMode(.clear)
        context.beginPath()
        context.move(to: clearStart)
        context.addLine(to: clearEnd)
        context.addLine(to: CGPoint(x: clearEnd.x + across.x * clearWidth, y: clearEnd.y + across.y * clearWidth))
        context.addLine(to: CGPoint(x: clearStart.x + across.x * clearWidth, y: clearStart.y + across.y * clearWidth))
        context.closePath()
        context.fillPath()
        context.restoreGState()

        context.setLineWidth(1.47)
        context.setLineCap(.round)
        context.beginPath()
        context.move(to: start)
        context.addLine(to: end)
        context.strokePath()
    }
}

extension MessagesIcon2k17 {
    /// A push pin in a 12 pt box, drawn upright about its own origin and then turned 45 degrees clockwise about a point
    /// near the box's centre, so that its head leans to the upper right and its needle points to the lower left: a cap
    /// (4.5 x 1.25), a body narrowing under it, a flange (7 x 1.5), all filled, then a 1.2 pt needle 5 pt long with a
    /// round end. The ink spans about 1.4 to 10.6 both ways.
    fileprivate static func drawPin(in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 5.11, y: 6.97)
        context.rotate(by: CGFloat.pi / 4.0)

        context.addPath(UIBezierPath(roundedRect: CGRect(x: -2.25, y: -5.5, width: 4.5, height: 1.25), cornerRadius: 0.6).cgPath)
        context.fillPath()

        context.beginPath()
        context.move(to: CGPoint(x: -1.5, y: -4.5))
        context.addLine(to: CGPoint(x: 1.5, y: -4.5))
        context.addLine(to: CGPoint(x: 1.9, y: -1.25))
        context.addLine(to: CGPoint(x: -1.9, y: -1.25))
        context.closePath()
        context.fillPath()

        context.addPath(UIBezierPath(roundedRect: CGRect(x: -3.5, y: -1.5, width: 7.0, height: 1.5), cornerRadius: 0.75).cgPath)
        context.fillPath()

        context.setLineWidth(1.2)
        context.setLineCap(.round)
        context.beginPath()
        context.move(to: CGPoint(x: 0.0, y: 0.0))
        context.addLine(to: CGPoint(x: 0.0, y: 5.0))
        context.strokePath()

        context.restoreGState()
    }
}

private struct MessagesIcon2k17CacheKey: Hashable {
    let icon: MessagesIcon2k17
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour (four glyphs in a colour or two per theme). Main thread only.
private var messagesIcon2k17Cache: [MessagesIcon2k17CacheKey: UIImage] = [:]
