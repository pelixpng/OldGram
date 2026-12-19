import Foundation
import UIKit
import CoreText
import Display

// OldGram: the glyphs of the 2к17 title menu (TitleMenu2k17View), drawn in code with CoreGraphics like the other 2к17
// glyphs, in a Tokens2k17.TitleMenu.glyphSize square centred on the row. Fitted to the reference app's menus of 2018: a
// group dialog's title menu (2 px per pt: the gallery, the crossed speaker, the two people, the bin) and the
// attachments' kinds (1.635 px per pt: the camera, the film strip, the notes, the page, the arrow in a circle, which
// are the 2017 More tab's glyphs, MoreIcon2k17, at this size), and the «Группы» title's (the gear). The plain speaker,
// the microphone, the «GIF» badge, the poll's bars, the person and the bells are ours, in the same flat grey style.
// Points, y going down, from the square's centre.
enum TitleMenu2k17Icon: Hashable {
    /// Two cards, the front one with mountains («Показать вложения»).
    case gallery
    /// A speaker with two sound waves («Включить уведомления»).
    case speaker
    /// The reference's crossed speaker («Отключить уведомления»).
    case speakerMuted
    /// Two people, the one in front on the left («Настройки беседы», «Группы»).
    case people
    /// A bin with a lid («Очистить историю»).
    case bin
    /// A camera («Фотографии»).
    case camera
    /// A film strip («Видео»).
    case film
    /// Two beamed notes («Музыка»).
    case note
    /// A page with a folded corner («Документы»).
    case document
    /// An arrow up and to the right in a circle («Ссылки»).
    case link
    /// A microphone («Голосовые»).
    case microphone
    /// «GIF» cut out of a rounded badge.
    case gif
    /// Three bars of different lengths, a poll's results («Опросы»).
    case poll
    /// A gear («Управление»).
    case gear
    /// One person («Профиль»).
    case person
    /// A bell.
    case bell
    /// A crossed bell.
    case bellMuted
}

extension TitleMenu2k17Icon {
    /// The glyph in `color`, in a Tokens2k17.TitleMenu.glyphSize square at the screen's scale, to be centred on the
    /// row's glyph column. Cached per glyph and colour; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = TitleMenu2k17IconCacheKey(icon: self, color: color.argb)
        if let image = titleMenu2k17IconCache[key] {
            return image
        }
        let side = Tokens2k17.TitleMenu.glyphSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.translateBy(x: side / 2.0, y: side / 2.0)
            context.setFillColor(color.cgColor)
            context.setStrokeColor(color.cgColor)
            self.draw(in: context)
        }
        titleMenu2k17IconCache[key] = image
        return image
    }

    /// The «GIF» badge's letters: the system's heavy face.
    fileprivate static var gifFont: CTFont {
        return UIFont.systemFont(ofSize: TitleMenu2k17Icon.gifFontSize, weight: .heavy) as CTFont
    }
}

private struct TitleMenu2k17IconCacheKey: Hashable {
    let icon: TitleMenu2k17Icon
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour (a few dozen at most). Main thread only.
private var titleMenu2k17IconCache: [TitleMenu2k17IconCacheKey: UIImage] = [:]

// MARK: - Drawing

extension TitleMenu2k17Icon {
    /// The size of the «GIF» badge's letters.
    fileprivate static let gifFontSize: CGFloat = 9.5

    /// Draws the glyph about the origin (the square's centre) in the context's fill and stroke colours, y going down.
    /// Holes and gaps are cut with the clear blend mode, so the image stays transparent through them.
    fileprivate func draw(in context: CGContext) {
        switch self {
        case .gallery:
            TitleMenu2k17Icon.drawGallery(in: context)
        case .speaker:
            TitleMenu2k17Icon.drawSpeaker(in: context)
        case .speakerMuted:
            TitleMenu2k17Icon.drawSpeakerMuted(in: context)
        case .people:
            TitleMenu2k17Icon.drawPeople(in: context)
        case .bin:
            TitleMenu2k17Icon.drawBin(in: context)
        case .camera:
            TitleMenu2k17Icon.drawCamera(in: context)
        case .film:
            TitleMenu2k17Icon.drawFilm(in: context)
        case .note:
            TitleMenu2k17Icon.drawNote(in: context)
        case .document:
            TitleMenu2k17Icon.drawDocument(in: context)
        case .link:
            TitleMenu2k17Icon.drawLink(in: context)
        case .microphone:
            TitleMenu2k17Icon.drawMicrophone(in: context)
        case .gif:
            TitleMenu2k17Icon.drawGif(in: context, font: TitleMenu2k17Icon.gifFont)
        case .poll:
            TitleMenu2k17Icon.drawPoll(in: context)
        case .gear:
            TitleMenu2k17Icon.drawGear(in: context)
        case .person:
            TitleMenu2k17Icon.drawPerson(in: context)
        case .bell:
            TitleMenu2k17Icon.drawBell(in: context)
        case .bellMuted:
            TitleMenu2k17Icon.drawBellMuted(in: context)
        }
    }

    /// The length of a Bezier handle, relative to the radius, for a quarter of an ellipse.
    private static let quarterEllipseHandle: CGFloat = 0.5522847498

    private static func addCircle(_ context: CGContext, center: CGPoint, radius: CGFloat) {
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
    }

    /// A rectangle whose top corners are rounded by `topRadius` and bottom ones by `bottomRadius`.
    private static func addRect(_ context: CGContext, _ rect: CGRect, topRadius: CGFloat, bottomRadius: CGFloat) {
        context.move(to: CGPoint(x: rect.midX, y: rect.minY))
        context.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: topRadius)
        context.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: bottomRadius)
        context.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: bottomRadius)
        context.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.midX, y: rect.minY), radius: topRadius)
        context.closePath()
    }

    /// A slash at 45 degrees from `start` (top left) to `end` with round ends, `lineWidth` thick, with `gap` of air cut
    /// on both sides of it through what is under it (the reference's crossed speaker).
    private static func drawSlash(_ context: CGContext, from start: CGPoint, to end: CGPoint, lineWidth: CGFloat, gap: CGFloat) {
        context.setLineCap(.round)
        context.setBlendMode(.clear)
        context.setLineWidth(lineWidth + gap * 2.0)
        context.move(to: start)
        context.addLine(to: end)
        context.strokePath()
        context.setBlendMode(.normal)
        context.setLineWidth(lineWidth)
        context.move(to: start)
        context.addLine(to: end)
        context.strokePath()
    }

    /// The reference's gallery: a 16 pt card with rounded corners, two mountains cut out of its lower part; behind it,
    /// 4 pt up and to the right, the outline of a second card (2 pt), of which the 2 pt gap around the front one leaves
    /// the top and right edges. Its ink is 20 x 20 pt, centred.
    private static func drawGallery(in context: CGContext) {
        let front = CGRect(x: -10.0, y: -6.0, width: 16.0, height: 16.0)
        let back = front.offsetBy(dx: 4.0, dy: -4.0)
        let lineWidth: CGFloat = 2.0
        let gap: CGFloat = 2.0

        context.setLineWidth(lineWidth)
        context.addPath(CGPath(roundedRect: back.insetBy(dx: lineWidth / 2.0, dy: lineWidth / 2.0), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
        context.strokePath()

        context.setBlendMode(.clear)
        context.addPath(CGPath(roundedRect: front.insetBy(dx: -gap, dy: -gap), cornerWidth: 2.0 + gap, cornerHeight: 2.0 + gap, transform: nil))
        context.fillPath()
        context.setBlendMode(.normal)
        context.addPath(CGPath(roundedRect: front, cornerWidth: 2.0, cornerHeight: 2.0, transform: nil))
        context.fillPath()

        // The mountains: a smaller one on the left, a taller one on the right, overlapping, on a common base 3 pt above
        // the card's bottom.
        context.setBlendMode(.clear)
        context.move(to: CGPoint(x: -7.5, y: 7.0))
        context.addLine(to: CGPoint(x: -5.0, y: 3.2))
        context.addLine(to: CGPoint(x: -2.5, y: 7.0))
        context.closePath()
        context.move(to: CGPoint(x: -4.5, y: 7.0))
        context.addLine(to: CGPoint(x: 0.0, y: 1.9))
        context.addLine(to: CGPoint(x: 3.0, y: 7.0))
        context.closePath()
        context.fillPath()
        context.setBlendMode(.normal)
    }

    /// The reference's speaker, moved `offsetX` right: a box 6 pt tall with rounded left corners (from x -8), a cone
    /// flaring from it at 45 degrees to a flat right side at x 5, 18 pt tall, its corners rounded.
    private static func addSpeaker(_ context: CGContext, offsetX: CGFloat) {
        context.addPath(CGPath(roundedRect: CGRect(x: -8.0 + offsetX, y: -3.0, width: 6.5, height: 6.0), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
        context.fillPath()

        let neckX: CGFloat = -3.5 + offsetX
        let rightX: CGFloat = 5.0 + offsetX
        let halfHeight: CGFloat = 9.0
        let neckHalfHeight: CGFloat = 3.0
        let flareEndX = neckX + (halfHeight - neckHalfHeight)
        context.move(to: CGPoint(x: neckX, y: -neckHalfHeight))
        context.addArc(tangent1End: CGPoint(x: flareEndX, y: -halfHeight), tangent2End: CGPoint(x: rightX, y: -halfHeight), radius: 1.0)
        context.addArc(tangent1End: CGPoint(x: rightX, y: -halfHeight), tangent2End: CGPoint(x: rightX, y: halfHeight), radius: 1.25)
        context.addArc(tangent1End: CGPoint(x: rightX, y: halfHeight), tangent2End: CGPoint(x: flareEndX, y: halfHeight), radius: 1.25)
        context.addArc(tangent1End: CGPoint(x: flareEndX, y: halfHeight), tangent2End: CGPoint(x: neckX, y: neckHalfHeight), radius: 1.0)
        context.addLine(to: CGPoint(x: neckX, y: neckHalfHeight))
        context.closePath()
        context.fillPath()
    }

    /// The speaker moved left, two sound waves (arcs, 1.8 pt, round ends) on its right; the ink centred.
    private static func drawSpeaker(in context: CGContext) {
        TitleMenu2k17Icon.addSpeaker(context, offsetX: -2.5)

        let center = CGPoint(x: 1.5, y: 0.0)
        context.setLineWidth(1.8)
        context.setLineCap(.round)
        let waves: [(radius: CGFloat, angle: CGFloat)] = [(5.0, CGFloat.pi / 4.0), (8.5, CGFloat.pi * 50.0 / 180.0)]
        for wave in waves {
            context.addArc(center: center, radius: wave.radius, startAngle: -wave.angle, endAngle: wave.angle, clockwise: false)
            context.strokePath()
        }
    }

    /// The reference's crossed speaker: the speaker (ink x -8 to 5) and a 2.2 pt slash down to the right across it,
    /// with air on both sides; its ink 16 x 18 pt, centred.
    private static func drawSpeakerMuted(in context: CGContext) {
        TitleMenu2k17Icon.addSpeaker(context, offsetX: 0.0)
        TitleMenu2k17Icon.drawSlash(context, from: CGPoint(x: -5.75, y: -7.0), to: CGPoint(x: 7.15, y: 5.9), lineWidth: 2.2, gap: 0.8)
    }

    /// A person's body: the upper half of an ellipse (`halfWidth` on each side, `domeHeight` tall from `top`), straight
    /// sides down to `bottom`, the bottom corners slightly rounded.
    private static func addBody(_ context: CGContext, centerX: CGFloat, halfWidth: CGFloat, top: CGFloat, domeHeight: CGFloat, bottom: CGFloat) {
        let k = TitleMenu2k17Icon.quarterEllipseHandle
        let left = centerX - halfWidth
        let right = centerX + halfWidth
        let domeBase = top + domeHeight
        let cornerRadius: CGFloat = 0.75
        context.move(to: CGPoint(x: left, y: domeBase))
        context.addCurve(to: CGPoint(x: centerX, y: top), control1: CGPoint(x: left, y: domeBase - domeHeight * k), control2: CGPoint(x: centerX - halfWidth * k, y: top))
        context.addCurve(to: CGPoint(x: right, y: domeBase), control1: CGPoint(x: centerX + halfWidth * k, y: top), control2: CGPoint(x: right, y: domeBase - domeHeight * k))
        context.addLine(to: CGPoint(x: right, y: bottom - cornerRadius))
        context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - cornerRadius, y: bottom), radius: cornerRadius)
        context.addLine(to: CGPoint(x: left + cornerRadius, y: bottom))
        context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - cornerRadius), radius: cornerRadius)
        context.closePath()
    }

    /// The reference's two people, 9 pt apart, the one on the left in front: the body behind is cut 1.5 pt clear of the
    /// front one. Heads 6 pt across, bodies 13 x 6 with a 3.75 pt dome; the ink 22 x 13.5 pt.
    private static func drawPeople(in context: CGContext) {
        let frontX: CGFloat = -4.0
        let backX: CGFloat = 5.0
        let headY: CGFloat = -4.25
        let headRadius: CGFloat = 3.0
        let halfWidth: CGFloat = 6.5
        let top: CGFloat = 0.5
        let domeHeight: CGFloat = 3.75
        let bottom: CGFloat = 6.5
        let gap: CGFloat = 1.5

        TitleMenu2k17Icon.addCircle(context, center: CGPoint(x: backX, y: headY), radius: headRadius)
        context.fillPath()
        TitleMenu2k17Icon.addBody(context, centerX: backX, halfWidth: halfWidth, top: top, domeHeight: domeHeight, bottom: bottom)
        context.fillPath()

        context.setBlendMode(.clear)
        context.setLineWidth(gap * 2.0)
        context.setLineJoin(.round)
        TitleMenu2k17Icon.addBody(context, centerX: frontX, halfWidth: halfWidth, top: top, domeHeight: domeHeight, bottom: bottom)
        context.drawPath(using: .fillStroke)
        context.setBlendMode(.normal)

        TitleMenu2k17Icon.addBody(context, centerX: frontX, halfWidth: halfWidth, top: top, domeHeight: domeHeight, bottom: bottom)
        context.fillPath()
        TitleMenu2k17Icon.addCircle(context, center: CGPoint(x: frontX, y: headY), radius: headRadius)
        context.fillPath()
    }

    /// The reference's bin: a handle on a 16 x 2 lid, a 1 pt gap, a body narrowing from 14 to 12 pt over 16 with its
    /// bottom corners rounded and three 1 pt slots cut down it; its ink 16 x 20.5 pt.
    private static func drawBin(in context: CGContext) {
        // The handle, a low trapezoid with rounded top corners, sitting in the lid.
        context.move(to: CGPoint(x: -3.5, y: -8.5))
        context.addArc(tangent1End: CGPoint(x: -2.75, y: -10.5), tangent2End: CGPoint(x: 2.75, y: -10.5), radius: 1.25)
        context.addArc(tangent1End: CGPoint(x: 2.75, y: -10.5), tangent2End: CGPoint(x: 3.5, y: -8.5), radius: 1.25)
        context.addLine(to: CGPoint(x: 3.5, y: -8.5))
        context.closePath()
        context.fillPath()

        TitleMenu2k17Icon.addRect(context, CGRect(x: -8.0, y: -9.0, width: 16.0, height: 2.0), topRadius: 0.75, bottomRadius: 0.0)
        context.fillPath()

        let bodyTop: CGFloat = -6.0
        let bodyBottom: CGFloat = 10.0
        context.move(to: CGPoint(x: -7.0, y: bodyTop))
        context.addLine(to: CGPoint(x: 7.0, y: bodyTop))
        context.addArc(tangent1End: CGPoint(x: 6.0, y: bodyBottom), tangent2End: CGPoint(x: -6.0, y: bodyBottom), radius: 2.5)
        context.addArc(tangent1End: CGPoint(x: -6.0, y: bodyBottom), tangent2End: CGPoint(x: -7.0, y: bodyTop), radius: 2.5)
        context.closePath()
        context.fillPath()

        // The slots, the outer ones leaning in with the sides.
        context.setBlendMode(.clear)
        context.setLineWidth(1.0)
        context.setLineCap(.round)
        let slots: [(top: CGFloat, bottom: CGFloat)] = [(-3.0, -2.75), (0.0, 0.0), (3.0, 2.75)]
        for slot in slots {
            context.move(to: CGPoint(x: slot.top, y: -3.5))
            context.addLine(to: CGPoint(x: slot.bottom, y: 6.5))
        }
        context.strokePath()
        context.setBlendMode(.normal)
    }

    /// The camera of the reference's «Фотографии» (More's, MoreIcon2k17.photos): a 20 x 13.2 body, a hump on top with
    /// 45 degree sides, the lens a clear ring around a disc a little above the body's middle; its ink 20 x 16 pt.
    private static func drawCamera(in context: CGContext) {
        let body = CGRect(x: -10.0, y: -5.2, width: 20.0, height: 13.2)
        context.addPath(CGPath(roundedRect: body, cornerWidth: 3.2, cornerHeight: 3.2, transform: nil))
        context.fillPath()

        let humpTop: CGFloat = -8.0
        let humpHalfWidth: CGFloat = 3.5
        let humpBase = body.minY + 0.5
        let humpSpread = humpBase - humpTop
        context.move(to: CGPoint(x: -humpHalfWidth - humpSpread, y: humpBase))
        context.addArc(tangent1End: CGPoint(x: -humpHalfWidth, y: humpTop), tangent2End: CGPoint(x: humpHalfWidth, y: humpTop), radius: 0.8)
        context.addArc(tangent1End: CGPoint(x: humpHalfWidth, y: humpTop), tangent2End: CGPoint(x: humpHalfWidth + humpSpread, y: humpBase), radius: 0.8)
        context.addLine(to: CGPoint(x: humpHalfWidth + humpSpread, y: humpBase))
        context.closePath()
        context.fillPath()

        let lensCenter = CGPoint(x: 0.0, y: body.midY - 0.5)
        context.setBlendMode(.clear)
        TitleMenu2k17Icon.addCircle(context, center: lensCenter, radius: 4.9)
        context.fillPath()
        context.setBlendMode(.normal)
        TitleMenu2k17Icon.addCircle(context, center: lensCenter, radius: 3.4)
        context.fillPath()
    }

    /// The film strip of the reference's «Видео» (More's): a 17 x 18.4 rounded strip with two columns of three square
    /// holes.
    private static func drawFilm(in context: CGContext) {
        let strip = CGRect(x: -8.5, y: -9.2, width: 17.0, height: 18.4)
        context.addPath(CGPath(roundedRect: strip, cornerWidth: 3.0, cornerHeight: 3.0, transform: nil))
        context.fillPath()

        let holeSize: CGFloat = 2.4
        context.setBlendMode(.clear)
        for x in [-4.25, 4.25] as [CGFloat] {
            for y in [-4.95, 0.0, 4.95] as [CGFloat] {
                let hole = CGRect(x: x - holeSize / 2.0, y: y - holeSize / 2.0, width: holeSize, height: holeSize)
                context.addPath(CGPath(roundedRect: hole, cornerWidth: 0.5, cornerHeight: 0.5, transform: nil))
            }
        }
        context.fillPath()
        context.setBlendMode(.normal)
    }

    /// The two beamed notes of the reference's «Музыка» (More's): a beam rising to the right, two stems, two heads
    /// tilted up to the right; its ink 16 x 18 pt, centred.
    private static func drawNote(in context: CGContext) {
        let stemWidth: CGFloat = 1.95
        let left: CGFloat = -3.95
        let right: CGFloat = 8.0
        let beamLeftTop: CGFloat = -7.025
        let beamRightTop: CGFloat = -8.975
        let beamThickness: CGFloat = 3.9
        let leftHead = CGPoint(x: -5.15, y: 6.575)
        let rightHead = CGPoint(x: 4.85, y: 4.575)

        context.move(to: CGPoint(x: left, y: beamLeftTop))
        context.addLine(to: CGPoint(x: right, y: beamRightTop))
        context.addLine(to: CGPoint(x: right, y: beamRightTop + beamThickness))
        context.addLine(to: CGPoint(x: left, y: beamLeftTop + beamThickness))
        context.closePath()
        context.fillPath()

        context.fill(CGRect(x: left, y: beamLeftTop, width: stemWidth, height: leftHead.y - beamLeftTop))
        context.fill(CGRect(x: right - stemWidth, y: beamRightTop, width: stemWidth, height: rightHead.y - beamRightTop))

        for center in [leftHead, rightHead] {
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: -0.3)
            context.addEllipse(in: CGRect(x: -2.85, y: -2.4, width: 5.7, height: 4.8))
            context.fillPath()
            context.restoreGState()
        }
    }

    /// The page of the reference's «Документы» (More's): rounded corners, the top right one cut at 45 degrees, a clear
    /// triangle under the cut leaving a band of the page between them (the fold); its ink 17 x 18.8 pt.
    private static func drawDocument(in context: CGContext) {
        let left: CGFloat = -8.54
        let top: CGFloat = -9.4
        let right: CGFloat = 8.54
        let bottom: CGFloat = 9.4
        let cornerRadius: CGFloat = 2.95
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

        let foldCorner = CGPoint(x: 1.04, y: -3.1)
        let foldLeg: CGFloat = 4.9
        context.setBlendMode(.clear)
        context.move(to: CGPoint(x: foldCorner.x, y: foldCorner.y - foldLeg))
        context.addLine(to: foldCorner)
        context.addLine(to: CGPoint(x: foldCorner.x + foldLeg, y: foldCorner.y))
        context.closePath()
        context.fillPath()
        context.setBlendMode(.normal)
    }

    /// The reference's «Ссылки»: a circle (1.8 pt, 21.6 pt across) with an arrow up and to the right in it (2 pt: the
    /// head's two arms meeting at a square corner, the shaft from that corner down to the left).
    private static func drawLink(in context: CGContext) {
        context.setLineWidth(1.8)
        TitleMenu2k17Icon.addCircle(context, center: CGPoint(), radius: 9.9)
        context.strokePath()

        let corner = CGPoint(x: 3.4, y: -3.4)
        let arm: CGFloat = 6.6
        context.setLineWidth(2.0)
        context.setLineCap(.butt)
        context.setLineJoin(.miter)
        context.move(to: CGPoint(x: corner.x - arm, y: corner.y))
        context.addLine(to: corner)
        context.addLine(to: CGPoint(x: corner.x, y: corner.y + arm))
        context.strokePath()
        context.move(to: corner)
        context.addLine(to: CGPoint(x: -3.7, y: 3.7))
        context.strokePath()
    }

    /// A microphone: a filled capsule, the holder round its lower half, the stem and the foot (1.8 pt, round ends).
    private static func drawMicrophone(in context: CGContext) {
        let capsule = CGRect(x: -3.0, y: -9.75, width: 6.0, height: 12.0)
        context.addPath(CGPath(roundedRect: capsule, cornerWidth: 3.0, cornerHeight: 3.0, transform: nil))
        context.fillPath()

        context.setLineWidth(1.8)
        context.setLineCap(.round)
        // From the right arm's top down round the bottom and up to the left one (y goes down: growing angles pass
        // through the bottom).
        let holderCenter = CGPoint(x: 0.0, y: -1.25)
        let holderRadius: CGFloat = 6.0
        context.addArc(center: holderCenter, radius: holderRadius, startAngle: 0.0, endAngle: CGFloat.pi, clockwise: false)
        context.strokePath()
        context.move(to: CGPoint(x: 0.0, y: holderCenter.y + holderRadius))
        context.addLine(to: CGPoint(x: 0.0, y: 8.75))
        context.move(to: CGPoint(x: -3.5, y: 8.75))
        context.addLine(to: CGPoint(x: 3.5, y: 8.75))
        context.strokePath()
    }

    /// «GIF» in `font`, cut out of a 21 x 14 badge with rounded corners, its letters' ink centred in it.
    private static func drawGif(in context: CGContext, font: CTFont) {
        let badge = CGRect(x: -10.5, y: -7.0, width: 21.0, height: 14.0)
        context.addPath(CGPath(roundedRect: badge, cornerWidth: 3.0, cornerHeight: 3.0, transform: nil))
        context.fillPath()

        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "GIF", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        let letters = CGMutablePath()
        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else {
                continue
            }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: CGPoint(), count: count)
            CTRunGetGlyphs(run, CFRangeMake(0, count), &glyphs)
            CTRunGetPositions(run, CFRangeMake(0, count), &positions)
            for index in 0 ..< count {
                // The three Latin capitals are in the font itself: no fallback font takes a run.
                if let outline = CTFontCreatePathForGlyph(font, glyphs[index], nil) {
                    // Glyph outlines go up: turned over into the context's y going down.
                    letters.addPath(outline, transform: CGAffineTransform(a: 1.0, b: 0.0, c: 0.0, d: -1.0, tx: positions[index].x, ty: -positions[index].y))
                }
            }
        }
        if letters.isEmpty {
            return
        }
        let ink = letters.boundingBoxOfPath
        context.saveGState()
        context.translateBy(x: -ink.midX, y: -ink.midY)
        context.setBlendMode(.clear)
        context.addPath(letters)
        context.fillPath()
        context.restoreGState()
    }

    /// A poll's results as Telegram draws its polls: three bars 3.6 pt thick with round ends, left-aligned, 6.2 pt apart
    /// (18, 11 and 14.5 pt long); the ink 18 x 16 pt, centred.
    private static func drawPoll(in context: CGContext) {
        let thickness: CGFloat = 3.6
        let left: CGFloat = -9.0
        let bars: [(centerY: CGFloat, length: CGFloat)] = [(-6.2, 18.0), (0.0, 11.0), (6.2, 14.5)]
        for bar in bars {
            let rect = CGRect(x: left, y: bar.centerY - thickness / 2.0, width: bar.length, height: thickness)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: thickness / 2.0, cornerHeight: thickness / 2.0, transform: nil))
        }
        context.fillPath()
    }

    /// The «Группы» title's gear (More's, MoreIcon2k17.gear): eight teeth with straight flanks, a round hole; 20 pt
    /// across.
    private static func drawGear(in context: CGContext) {
        let toothCount = 8
        let tipRadius: CGFloat = 9.96
        let valleyRadius: CGFloat = 7.68
        let tipHalfAngle = asin(0.9 / tipRadius)
        let baseHalfAngle = asin(1.98 / valleyRadius)
        let holeRadius: CGFloat = 4.5
        let step = CGFloat.pi * 2.0 / CGFloat(toothCount)

        func point(angle: CGFloat, radius: CGFloat) -> CGPoint {
            return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
        }

        for index in 0 ..< toothCount {
            let angle = -CGFloat.pi / 2.0 + CGFloat(index) * step
            if index == 0 {
                context.move(to: point(angle: angle - baseHalfAngle, radius: valleyRadius))
            }
            context.addLine(to: point(angle: angle - tipHalfAngle, radius: tipRadius))
            context.addArc(center: CGPoint(), radius: tipRadius, startAngle: angle - tipHalfAngle, endAngle: angle + tipHalfAngle, clockwise: false)
            context.addLine(to: point(angle: angle + baseHalfAngle, radius: valleyRadius))
            context.addArc(center: CGPoint(), radius: valleyRadius, startAngle: angle + baseHalfAngle, endAngle: angle + step - baseHalfAngle, clockwise: false)
        }
        context.closePath()
        TitleMenu2k17Icon.addCircle(context, center: CGPoint(), radius: holeRadius)
        context.fillPath(using: .evenOdd)
    }

    /// One person, the two people's style a little larger: a head 7.2 pt across over a 14 x 7.6 body; 14 x 16.2 pt.
    private static func drawPerson(in context: CGContext) {
        TitleMenu2k17Icon.addCircle(context, center: CGPoint(x: 0.0, y: -4.6), radius: 3.6)
        context.fillPath()
        TitleMenu2k17Icon.addBody(context, centerX: 0.0, halfWidth: 7.0, top: 0.4, domeHeight: 4.4, bottom: 8.0)
        context.fillPath()
    }

    /// The tab bar's bell (TabBar2k17Icon.notifications) at 0.85 of its size: the knob, the dome flaring into a rim
    /// with round ends, the clapper under it; 17.6 x 20 pt, centred.
    private static func drawBell(in context: CGContext) {
        let k = TitleMenu2k17Icon.quarterEllipseHandle
        context.saveGState()
        context.scaleBy(x: 0.85, y: 0.85)
        // The tab bar's bell is drawn in its 30 pt square, its ink centred on (15, 15.85).
        context.translateBy(x: -15.0, y: -15.85)
        let centerX: CGFloat = 15.0

        let knobRadius: CGFloat = 1.0
        TitleMenu2k17Icon.addCircle(context, center: CGPoint(x: centerX, y: 5.1), radius: knobRadius)
        context.fillPath()

        let domeTop: CGFloat = 4.83
        let domeHalfWidth: CGFloat = 7.77
        let domeBase: CGFloat = 13.83
        let domeHeight = domeBase - domeTop
        let sideBottom: CGFloat = 18.8
        let rimBottom: CGFloat = 23.93
        let rimRadius: CGFloat = 1.25
        let rimEndX: CGFloat = 9.1
        let rimCenterY = rimBottom - rimRadius
        let flareAngle: CGFloat = -CGFloat.pi / 3.0
        let flareX = rimEndX + rimRadius * cos(flareAngle)
        let flareY = rimCenterY + rimRadius * sin(flareAngle)

        context.move(to: CGPoint(x: centerX - domeHalfWidth, y: domeBase))
        context.addCurve(to: CGPoint(x: centerX, y: domeTop), control1: CGPoint(x: centerX - domeHalfWidth, y: domeBase - domeHeight * k), control2: CGPoint(x: centerX - domeHalfWidth * k, y: domeTop))
        context.addCurve(to: CGPoint(x: centerX + domeHalfWidth, y: domeBase), control1: CGPoint(x: centerX + domeHalfWidth * k, y: domeTop), control2: CGPoint(x: centerX + domeHalfWidth, y: domeBase - domeHeight * k))
        context.addLine(to: CGPoint(x: centerX + domeHalfWidth, y: sideBottom))
        context.addCurve(to: CGPoint(x: centerX + flareX, y: flareY), control1: CGPoint(x: centerX + domeHalfWidth, y: sideBottom + 1.4), control2: CGPoint(x: centerX + flareX - 1.25, y: flareY - 0.75))
        context.addArc(center: CGPoint(x: centerX + rimEndX, y: rimCenterY), radius: rimRadius, startAngle: flareAngle, endAngle: CGFloat.pi / 2.0, clockwise: false)
        context.addLine(to: CGPoint(x: centerX - rimEndX, y: rimBottom))
        context.addArc(center: CGPoint(x: centerX - rimEndX, y: rimCenterY), radius: rimRadius, startAngle: CGFloat.pi / 2.0, endAngle: CGFloat.pi - flareAngle, clockwise: false)
        context.addCurve(to: CGPoint(x: centerX - domeHalfWidth, y: sideBottom), control1: CGPoint(x: centerX - flareX + 1.25, y: flareY - 0.75), control2: CGPoint(x: centerX - domeHalfWidth, y: sideBottom + 1.4))
        context.closePath()
        context.fillPath()

        let clapperTop: CGFloat = 25.0
        let clapperHalfWidth: CGFloat = 2.95
        let clapperHeight: CGFloat = 2.6
        context.move(to: CGPoint(x: centerX - clapperHalfWidth, y: clapperTop))
        context.addLine(to: CGPoint(x: centerX + clapperHalfWidth, y: clapperTop))
        context.addCurve(to: CGPoint(x: centerX, y: clapperTop + clapperHeight), control1: CGPoint(x: centerX + clapperHalfWidth, y: clapperTop + clapperHeight * k), control2: CGPoint(x: centerX + clapperHalfWidth * k, y: clapperTop + clapperHeight))
        context.addCurve(to: CGPoint(x: centerX - clapperHalfWidth, y: clapperTop), control1: CGPoint(x: centerX - clapperHalfWidth * k, y: clapperTop + clapperHeight), control2: CGPoint(x: centerX - clapperHalfWidth, y: clapperTop + clapperHeight * k))
        context.closePath()
        context.fillPath()
        context.restoreGState()
    }

    /// The bell crossed as the reference crosses its speaker: a 2 pt slash down to the right with air on both sides.
    private static func drawBellMuted(in context: CGContext) {
        TitleMenu2k17Icon.drawBell(in: context)
        TitleMenu2k17Icon.drawSlash(context, from: CGPoint(x: -7.0, y: -7.5), to: CGPoint(x: 7.0, y: 6.5), lineWidth: 2.0, gap: 0.8)
    }
}
