import Foundation
import UIKit
import Display

// OldGram: the News feed's glyphs (NewsPostCard2k17View), drawn in code with CoreGraphics after the reference app's images
// (March 2018): the footer's comment bubble, a repost's arrow, the signature's person, the verified badge, a poll's voted
// check, a video's play button, an audio row's play button and the round icons of a document's and of a link's row. The
// heart, the megaphone, the eye and "•••" are the wall's (ProfileIcon2k17). Points, y going down, each in its own square
// (`size`), placed in it as the reference placed it. Each was fitted to the reference's own image (exported from the
// reference app's asset catalog at 2 px per point, `@2x`) by drawing this code with CoreGraphics at the same scale and
// comparing the two pixel by pixel, both composited over white (the play button over grey): the mean difference over the
// square, in 255ths, and the largest one are on each draw function.
enum NewsFeedIcon2k17: CaseIterable {
    /// A speech bubble's outline (the footer's comments), in a 24 pt square.
    case comment
    /// An arrow turning right (a repost's header), 11 pt.
    case repost
    /// A person (the author's signature), 16 pt.
    case signer
    /// A scalloped badge with a check cut out of it (a verified channel), 16 pt.
    case verified
    /// A check in a ring (a poll's voted answer), 16 pt.
    case pollCheck
    /// A ring with a triangle on a translucent disc (a video's play button), 44 pt.
    case videoPlay
    /// A ring with a triangle (an audio row's play button), 40 pt.
    case audioPlay
    /// A page with a folded corner on a disc (a document's row), 40 pt.
    case document
    /// An arrow up and to the right on a disc (a link's row), 40 pt.
    case link

    /// The image's size in points.
    var size: CGSize {
        let side: CGFloat
        switch self {
        case .comment:
            side = 24.0
        case .repost:
            side = 11.0
        case .signer, .verified, .pollCheck:
            side = 16.0
        case .videoPlay:
            side = 44.0
        case .audioPlay, .document, .link:
            side = 40.0
        }
        return CGSize(width: side, height: side)
    }

    /// The glyph in `color`, at the screen's scale; the disc under it (videoPlay, document, link) in `backgroundColor`,
    /// none if nil. The other glyphs ignore `backgroundColor`. Images are cached per glyph and colours; main thread only.
    func image(color: UIColor, backgroundColor: UIColor? = nil) -> UIImage {
        let key = NewsFeedIcon2k17CacheKey(icon: self, color: color.argb, backgroundColor: backgroundColor?.argb)
        if let image = newsFeedIcon2k17Cache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: self.size, format: format).image { rendererContext in
            self.draw(in: rendererContext.cgContext, color: color.cgColor, backgroundColor: backgroundColor?.cgColor)
        }
        newsFeedIcon2k17Cache[key] = image
        return image
    }

    /// Draws the glyph. The context's y axis goes down (UIKit's). Holes are cut with the clear blend mode, so the image
    /// stays transparent through them.
    private func draw(in context: CGContext, color: CGColor, backgroundColor: CGColor?) {
        switch self {
        case .comment:
            NewsFeedIcon2k17.drawComment(in: context, color: color)
        case .repost:
            NewsFeedIcon2k17.drawRepost(in: context, color: color)
        case .signer:
            NewsFeedIcon2k17.drawSigner(in: context, color: color)
        case .verified:
            NewsFeedIcon2k17.drawVerified(in: context, color: color)
        case .pollCheck:
            NewsFeedIcon2k17.drawPollCheck(in: context, color: color)
        case .videoPlay:
            NewsFeedIcon2k17.drawVideoPlay(in: context, color: color, backgroundColor: backgroundColor)
        case .audioPlay:
            NewsFeedIcon2k17.drawAudioPlay(in: context, color: color)
        case .document:
            NewsFeedIcon2k17.drawDocument(in: context, color: color, backgroundColor: backgroundColor)
        case .link:
            NewsFeedIcon2k17.drawLink(in: context, color: color, backgroundColor: backgroundColor)
        }
    }
}

// MARK: - Drawing

extension NewsFeedIcon2k17 {
    private static func addCircle(_ context: CGContext, center: CGPoint, radius: CGFloat) {
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
    }

    /// A triangle pointing right, its left side from (`left`, `top`) to (`left`, `bottom`), its tip at (`tipX`, the
    /// middle), its corners rounded by `cornerRadius`.
    private static func addPlayTriangle(_ context: CGContext, left: CGFloat, top: CGFloat, bottom: CGFloat, tipX: CGFloat, cornerRadius: CGFloat) {
        let topLeft = CGPoint(x: left, y: top)
        let tip = CGPoint(x: tipX, y: (top + bottom) / 2.0)
        let bottomLeft = CGPoint(x: left, y: bottom)
        context.move(to: CGPoint(x: left, y: (top + bottom) / 2.0))
        context.addArc(tangent1End: topLeft, tangent2End: tip, radius: cornerRadius)
        context.addArc(tangent1End: tip, tangent2End: bottomLeft, radius: cornerRadius)
        context.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: cornerRadius)
        context.closePath()
    }

    /// The reference's `post/button/comment/light/normal`, #a0a6ad on white. Fit: 0.12 of 255 on average, at most 12
    /// off.
    static func drawComment(in context: CGContext, color: CGColor) {
        // A 1.5 pt stroke with round joins along the middle of the outline: a rounded box, and a tail under its left part
        // whose left side drops straight down from the box's bottom edge and whose right side rises at 45 degrees back to
        // it; the tail's tip is rounded.
        let lineWidth: CGFloat = 1.5
        let left: CGFloat = 3.75
        let right: CGFloat = 20.25
        let top: CGFloat = 5.25
        let bottom: CGFloat = 17.75
        let cornerRadius: CGFloat = 2.05
        let tailX: CGFloat = 8.75
        let tailRightX: CGFloat = 13.8
        let tipY: CGFloat = 23.3
        let tipRadius: CGFloat = 1.0

        context.setStrokeColor(color)
        context.setLineWidth(lineWidth)
        context.setLineJoin(.round)
        context.move(to: CGPoint(x: tailX, y: bottom))
        context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: top), radius: cornerRadius)
        context.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: right, y: top), radius: cornerRadius)
        context.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: bottom), radius: cornerRadius)
        context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: tailRightX, y: bottom), radius: cornerRadius)
        context.addLine(to: CGPoint(x: tailRightX, y: bottom))
        context.addArc(tangent1End: CGPoint(x: tailX, y: tipY), tangent2End: CGPoint(x: tailX, y: bottom), radius: tipRadius)
        context.closePath()
        context.strokePath()
    }

    /// The reference's `post/repost`, #93aecc on white. Fit: 0.18 of 255 on average, at most 40 off (an antialiased
    /// edge pixel).
    static func drawRepost(in context: CGContext, color: CGColor) {
        // A filled outline: a bar 2 pt thick down the left from the top bar to the bottom bar, the top bar running into an
        // arrowhead (its base at `headX`, from `headTop` to `headBottom`, its tip at `tipX`), the bottom bar shorter; the
        // left corners rounded.
        let barWidth: CGFloat = 2.0
        let topBarY: CGFloat = 2.5
        let bottomBarY: CGFloat = 9.0
        let bottomBarRight: CGFloat = 6.8
        let headX: CGFloat = 7.0
        let headTop: CGFloat = 0.0
        let headBottom: CGFloat = 7.0
        let tipX: CGFloat = 10.5
        let cornerRadius: CGFloat = 0.75

        context.setFillColor(color)
        context.move(to: CGPoint(x: headX, y: topBarY))
        context.addLine(to: CGPoint(x: headX, y: headTop))
        context.addLine(to: CGPoint(x: tipX, y: (headTop + headBottom) / 2.0))
        context.addLine(to: CGPoint(x: headX, y: headBottom))
        context.addLine(to: CGPoint(x: headX, y: topBarY + barWidth))
        context.addLine(to: CGPoint(x: barWidth, y: topBarY + barWidth))
        context.addLine(to: CGPoint(x: barWidth, y: bottomBarY))
        context.addLine(to: CGPoint(x: bottomBarRight, y: bottomBarY))
        context.addLine(to: CGPoint(x: bottomBarRight, y: bottomBarY + barWidth))
        context.addArc(tangent1End: CGPoint(x: 0.0, y: bottomBarY + barWidth), tangent2End: CGPoint(x: 0.0, y: topBarY), radius: cornerRadius)
        context.addArc(tangent1End: CGPoint(x: 0.0, y: topBarY), tangent2End: CGPoint(x: headX, y: topBarY), radius: cornerRadius)
        context.closePath()
        context.fillPath()
    }

    /// The reference's `post/author_icon`, #93aecc on white. Fit: 0.57 of 255 on average, at most 26 off.
    static func drawSigner(in context: CGContext, color: CGColor) {
        // The head: an ellipse 6 x 7.2 pt; the shoulders: a box 12 pt wide under it, its top corners rounded by 4.6 pt
        // (nearly half its width), its bottom ones by 1 pt.
        let head = CGRect(x: 8.0 - 3.0, y: 4.45 - 3.6, width: 6.0, height: 7.2)
        let bodyLeft: CGFloat = 2.0
        let bodyRight: CGFloat = 14.0
        let bodyTop: CGFloat = 9.1
        let bodyBottom: CGFloat = 15.0
        let topRadius: CGFloat = 4.6
        let bottomRadius: CGFloat = 1.0

        context.setFillColor(color)
        context.addEllipse(in: head)
        context.fillPath()
        context.move(to: CGPoint(x: 8.0, y: bodyTop))
        context.addArc(tangent1End: CGPoint(x: bodyRight, y: bodyTop), tangent2End: CGPoint(x: bodyRight, y: bodyBottom), radius: topRadius)
        context.addArc(tangent1End: CGPoint(x: bodyRight, y: bodyBottom), tangent2End: CGPoint(x: bodyLeft, y: bodyBottom), radius: bottomRadius)
        context.addArc(tangent1End: CGPoint(x: bodyLeft, y: bodyBottom), tangent2End: CGPoint(x: bodyLeft, y: bodyTop), radius: bottomRadius)
        context.addArc(tangent1End: CGPoint(x: bodyLeft, y: bodyTop), tangent2End: CGPoint(x: 8.0, y: bodyTop), radius: topRadius)
        context.closePath()
        context.fillPath()
    }

    /// The reference's `verified_blue_16`, #74a2d6 on white. Fit: 0.74 of 255 on average, at most 21 off.
    static func drawVerified(in context: CGContext, color: CGColor) {
        // A disc with twelve small lobes round its edge (one every 30 degrees, the first to the right), and a check cut
        // out of it: a 1.6 pt stroke with round caps and joins.
        let center = CGPoint(x: 8.0, y: 8.0)
        let discRadius: CGFloat = 7.2
        let lobeRadius: CGFloat = 1.25
        let lobeDistance: CGFloat = 6.7
        let checkWidth: CGFloat = 1.6
        let checkStart = CGPoint(x: 4.8, y: 8.3)
        let checkCorner = CGPoint(x: 7.0, y: 10.5)
        let checkEnd = CGPoint(x: 11.45, y: 6.05)

        context.setFillColor(color)
        NewsFeedIcon2k17.addCircle(context, center: center, radius: discRadius)
        for index in 0 ..< 12 {
            let angle = CGFloat(index) * CGFloat.pi / 6.0
            NewsFeedIcon2k17.addCircle(context, center: CGPoint(x: center.x + cos(angle) * lobeDistance, y: center.y + sin(angle) * lobeDistance), radius: lobeRadius)
        }
        context.fillPath(using: .winding)

        context.setBlendMode(.clear)
        context.setLineWidth(checkWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: checkStart)
        context.addLine(to: checkCorner)
        context.addLine(to: checkEnd)
        context.strokePath()
        context.setBlendMode(.normal)
    }

    /// The reference's `post/poll_voted_check`, #5181b8 on white. Fit: 0.57 of 255 on average, at most 45 off (the
    /// check's ends).
    static func drawPollCheck(in context: CGContext, color: CGColor) {
        // A ring 1.5 pt wide, its middle 7.24 pt from the centre; a check inside it, a stroke as wide with square ends.
        let center = CGPoint(x: 8.0, y: 8.0)
        let ringRadius: CGFloat = 7.24
        let lineWidth: CGFloat = 1.49
        let checkStart = CGPoint(x: 4.825, y: 8.7)
        let checkCorner = CGPoint(x: 6.72, y: 10.6)
        let checkEnd = CGPoint(x: 11.55, y: 5.76)

        context.setStrokeColor(color)
        context.setLineWidth(lineWidth)
        NewsFeedIcon2k17.addCircle(context, center: center, radius: ringRadius)
        context.strokePath()
        context.setLineCap(.square)
        context.setLineJoin(.round)
        context.move(to: checkStart)
        context.addLine(to: checkCorner)
        context.addLine(to: checkEnd)
        context.strokePath()
    }

    /// The reference's `attachments/play_big`, white over #0b0b0b at 0.25. Fit (over grey): 0.66 of 255 on average, at
    /// most 24 off.
    static func drawVideoPlay(in context: CGContext, color: CGColor, backgroundColor: CGColor?) {
        // A disc in `backgroundColor`; on it a ring 1.5 pt wide, its middle 19.24 pt from the centre (its outer edge
        // 20 pt), and a triangle pointing right, its corners rounded by 0.7 pt.
        let center = CGPoint(x: 22.0, y: 22.0)
        let ringRadius: CGFloat = 19.24
        let ringWidth: CGFloat = 1.475

        if let backgroundColor {
            context.setFillColor(backgroundColor)
            NewsFeedIcon2k17.addCircle(context, center: center, radius: ringRadius)
            context.fillPath()
        }
        context.setStrokeColor(color)
        context.setLineWidth(ringWidth)
        NewsFeedIcon2k17.addCircle(context, center: center, radius: ringRadius)
        context.strokePath()
        context.setFillColor(color)
        NewsFeedIcon2k17.addPlayTriangle(context, left: 17.0, top: 14.46, bottom: 29.59, tipX: 29.36, cornerRadius: 0.725)
        context.fillPath()
    }

    /// The reference's `attachments/audio/play`, #5885b8 on white. Fit: 0.30 of 255 on average, at most 31 off.
    static func drawAudioPlay(in context: CGContext, color: CGColor) {
        // A ring 1 pt wide round the whole square, and a triangle pointing right, its corners rounded by 0.7 pt.
        context.setStrokeColor(color)
        context.setLineWidth(1.0)
        NewsFeedIcon2k17.addCircle(context, center: CGPoint(x: 20.0, y: 20.0), radius: 19.5)
        context.strokePath()
        context.setFillColor(color)
        NewsFeedIcon2k17.addPlayTriangle(context, left: 15.5, top: 11.9, bottom: 28.1, tipX: 28.5, cornerRadius: 0.7)
        context.fillPath()
    }

    /// The reference's `attachment_document_40`, its disc #272731 at 0.1 and the page #222931 at 0.41 (on white:
    /// #e9e9ea, #a5a8ab). Fit: 0.06 of 255 on average, at most 33 off (an antialiased edge pixel).
    static func drawDocument(in context: CGContext, color: CGColor, backgroundColor: CGColor?) {
        // The page: 17 x 19 pt, its corners rounded by 3 pt, its top right corner cut off along a 45 degree line from
        // (23, 10) to (29, 16); the fold: a right triangle cut out of the page under that line, its legs along x = 21.5
        // and y = 16.5, its long side parallel to the cut, 3 pt to the left of it.
        let left: CGFloat = 12.0
        let right: CGFloat = 29.0
        let top: CGFloat = 10.0
        let bottom: CGFloat = 29.0
        let cornerRadius: CGFloat = 3.0
        let cutTop = CGPoint(x: 23.0, y: top)
        let cutRight = CGPoint(x: right, y: 16.0)
        let foldLeft: CGFloat = 21.5
        let foldBottom: CGFloat = 16.5
        let foldOffset: CGFloat = 10.0

        let page = CGMutablePath()
        page.move(to: CGPoint(x: left, y: (top + bottom) / 2.0))
        page.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: cutTop, radius: cornerRadius)
        page.addLine(to: cutTop)
        page.addLine(to: cutRight)
        page.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: left, y: bottom), radius: cornerRadius)
        page.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: top), radius: cornerRadius)
        page.closeSubpath()
        page.move(to: CGPoint(x: foldLeft, y: foldLeft - foldOffset))
        page.addLine(to: CGPoint(x: foldLeft, y: foldBottom))
        page.addLine(to: CGPoint(x: foldBottom + foldOffset, y: foldBottom))
        page.closeSubpath()

        NewsFeedIcon2k17.drawOnDisc(context, glyph: page, glyphRule: .evenOdd, color: color, backgroundColor: backgroundColor)
    }

    /// The reference's `attachment_link_40`, its disc and arrow as the document's. Fit: 0.12 of 255 on average, at most
    /// 68 off (an antialiased pixel at the arrow's tail).
    static func drawLink(in context: CGContext, color: CGColor, backgroundColor: CGColor?) {
        // A 2.5 pt stroke with round caps and joins: the arrowhead's two arms meeting at its corner, and the shaft from
        // the corner down to the left at 45 degrees.
        let corner = CGPoint(x: 25.75, y: 14.25)
        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: 16.75, y: corner.y))
        arrow.addLine(to: corner)
        arrow.addLine(to: CGPoint(x: corner.x, y: 23.25))
        arrow.move(to: corner)
        arrow.addLine(to: CGPoint(x: 13.4, y: 26.6))
        let glyph = arrow.copy(strokingWithWidth: 2.5, lineCap: .round, lineJoin: .round, miterLimit: 10.0)

        NewsFeedIcon2k17.drawOnDisc(context, glyph: glyph, glyphRule: .winding, color: color, backgroundColor: backgroundColor)
    }

    /// The 40 pt disc in `backgroundColor` (none if nil) with `glyph` cut out of it and filled with `color`, so that
    /// translucent colours do not add up.
    private static func drawOnDisc(_ context: CGContext, glyph: CGPath, glyphRule: CGPathFillRule, color: CGColor, backgroundColor: CGColor?) {
        if let backgroundColor {
            context.setFillColor(backgroundColor)
            NewsFeedIcon2k17.addCircle(context, center: CGPoint(x: 20.0, y: 20.0), radius: 20.0)
            context.fillPath()
            context.setBlendMode(.clear)
            context.addPath(glyph)
            context.fillPath(using: glyphRule)
            context.setBlendMode(.normal)
        }
        context.setFillColor(color)
        context.addPath(glyph)
        context.fillPath(using: glyphRule)
    }
}

// MARK: - End of drawing

private struct NewsFeedIcon2k17CacheKey: Hashable {
    let icon: NewsFeedIcon2k17
    let color: UInt32
    let backgroundColor: UInt32?
}

/// Drawn glyphs, per glyph and colours (a few dozen at most: nine glyphs in one or two colours per theme). Main thread
/// only.
private var newsFeedIcon2k17Cache: [NewsFeedIcon2k17CacheKey: UIImage] = [:]
