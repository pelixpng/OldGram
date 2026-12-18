import Foundation
import UIKit
import Display

// OldGram: the glyphs of the «Запись» screen's comments and input bar (PostComments2k17Views), drawn in code with
// CoreGraphics after the reference app's images (March 2018): the input bar's paperclip, smile and send button, the
// comment's heart, and the reply's cancel, a failed comment's mark and a video's play triangle (the reference had none of
// these three: drawn in its style). Points, y going down, each in its own square (`size`), placed in it as the reference
// placed it. Each of the reference's glyphs was fitted to its own image (exported from the reference app's asset catalog
// at 2 px per point, `@2x`) by drawing this code with CoreGraphics at the same scale and comparing the two pixel by pixel,
// their coverage (the send button: the arrow's share of white over the disc): the mean difference over the square, in
// 255ths, and the largest one are on each draw function.
enum PostCommentsIcon2k17: CaseIterable {
    /// A paperclip lying at 45 degrees (the input bar's attachments), 28 pt.
    case attach
    /// A smiling face in a ring (the input bar's emoji), 28 pt.
    case smile
    /// A disc with an arrow up cut into it (the input bar's send), 48 pt.
    case send
    /// A heart's outline (a comment's like), 16 pt.
    case like
    /// The same heart filled (a comment the account liked), 16 pt.
    case likeFilled
    /// A cross (the input bar's reply: cancel it), 16 pt.
    case cancel
    /// A disc with an exclamation mark cut into it (a comment that could not be sent), 20 pt.
    case failed
    /// A small triangle pointing right (before a video's duration), 8 pt wide, 10 pt tall.
    case play

    /// The image's size in points.
    var size: CGSize {
        switch self {
        case .attach, .smile:
            return CGSize(width: 28.0, height: 28.0)
        case .send:
            return CGSize(width: 48.0, height: 48.0)
        case .like, .likeFilled, .cancel:
            return CGSize(width: 16.0, height: 16.0)
        case .failed:
            return CGSize(width: 20.0, height: 20.0)
        case .play:
            return CGSize(width: 8.0, height: 10.0)
        }
    }

    /// The glyph in `color`, at the screen's scale; the send button's arrow in `secondaryColor` (white if nil). The
    /// other glyphs ignore `secondaryColor`. Images are cached per glyph and colours; main thread only.
    func image(color: UIColor, secondaryColor: UIColor? = nil) -> UIImage {
        let key = PostCommentsIcon2k17CacheKey(icon: self, color: color.argb, secondaryColor: secondaryColor?.argb)
        if let image = postCommentsIcon2k17Cache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: self.size, format: format).image { rendererContext in
            self.draw(in: rendererContext.cgContext, color: color.cgColor, secondaryColor: (secondaryColor ?? UIColor.white).cgColor)
        }
        postCommentsIcon2k17Cache[key] = image
        return image
    }

    /// Draws the glyph. The context's y axis goes down (UIKit's). Holes are cut with the clear blend mode, so the image
    /// stays transparent through them.
    private func draw(in context: CGContext, color: CGColor, secondaryColor: CGColor) {
        switch self {
        case .attach:
            PostCommentsIcon2k17.drawAttach(in: context, color: color)
        case .smile:
            PostCommentsIcon2k17.drawSmile(in: context, color: color)
        case .send:
            PostCommentsIcon2k17.drawSend(in: context, color: color, arrowColor: secondaryColor)
        case .like:
            PostCommentsIcon2k17.drawLike(in: context, color: color, filled: false)
        case .likeFilled:
            PostCommentsIcon2k17.drawLike(in: context, color: color, filled: true)
        case .cancel:
            PostCommentsIcon2k17.drawCancel(in: context, color: color)
        case .failed:
            PostCommentsIcon2k17.drawFailed(in: context, color: color)
        case .play:
            PostCommentsIcon2k17.drawPlay(in: context, color: color)
        }
    }
}

// MARK: - Drawing

extension PostCommentsIcon2k17 {
    /// The reference's `attach_28`, a white template tinted #99a2ad. Fit: 0.82 of 255 on average, at most 36 off (the
    /// outer end's cap, which the reference cuts a little differently).
    private static func drawAttach(in context: CGContext, color: CGColor) {
        // One wire, a 1.8 pt stroke with round caps, drawn in a frame turned 45 degrees: u runs up and to the right along
        // the clip, v down and to the right across it (x = (u + v) / √2, y = (v - u) / √2). Four straight runs along u at
        // v = a, b, c, d (outer left, inner left, inner right, outer right), joined by half circles: the outer one at the
        // bottom (a to d), the top one (a to c), the inner one at the bottom (c to b). The wire starts at the outer right
        // run's end and ends at the inner left run's.
        let a: CGFloat = 14.24
        let b: CGFloat = 18.71
        let c: CGFloat = 23.34
        let d: CGFloat = 27.55
        let outerEnd: CGFloat = 3.54
        let innerEnd: CGFloat = 3.53
        let topCenter: CGFloat = 7.51
        let outerBottomCenter: CGFloat = -3.80
        let innerBottomCenter: CGFloat = -4.03
        let lineWidth: CGFloat = 1.8

        let path = CGMutablePath()
        path.move(to: CGPoint(x: outerEnd, y: d))
        path.addLine(to: CGPoint(x: outerBottomCenter, y: d))
        path.addArc(center: CGPoint(x: outerBottomCenter, y: (a + d) / 2.0), radius: (d - a) / 2.0, startAngle: CGFloat.pi / 2.0, endAngle: CGFloat.pi * 1.5, clockwise: false)
        path.addLine(to: CGPoint(x: topCenter, y: a))
        path.addArc(center: CGPoint(x: topCenter, y: (a + c) / 2.0), radius: (c - a) / 2.0, startAngle: -CGFloat.pi / 2.0, endAngle: CGFloat.pi / 2.0, clockwise: false)
        path.addLine(to: CGPoint(x: innerBottomCenter, y: c))
        path.addArc(center: CGPoint(x: innerBottomCenter, y: (b + c) / 2.0), radius: (c - b) / 2.0, startAngle: CGFloat.pi / 2.0, endAngle: CGFloat.pi * 1.5, clockwise: false)
        path.addLine(to: CGPoint(x: innerEnd, y: b))
        let factor = 1.0 / CGFloat(2.0).squareRoot()
        var rotation = CGAffineTransform(a: factor, b: -factor, c: factor, d: factor, tx: 0.0, ty: 0.0)
        guard let rotated = path.copy(using: &rotation) else {
            return
        }

        context.setStrokeColor(color)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addPath(rotated)
        context.strokePath()
    }

    /// The reference's `smile_28`, #99a2ae. Fit: 0.62 of 255 on average, at most 15 off.
    private static func drawSmile(in context: CGContext, color: CGColor) {
        // A ring 1.8 pt wide round the square's middle, two round eyes above the middle, and the mouth: an arc 1.8 pt wide
        // with round caps, 107 degrees of a circle centred just under the middle.
        let center = CGPoint(x: 14.0, y: 14.0)
        let ringRadius: CGFloat = 10.08
        let ringWidth: CGFloat = 1.8
        let eyeOffset: CGFloat = 3.5
        let eyeY: CGFloat = 12.0
        let eyeRadius: CGFloat = 1.48
        let mouthCenterY: CGFloat = 13.88
        let mouthRadius: CGFloat = 5.1
        let mouthWidth: CGFloat = 1.79
        let mouthHalfAngle: CGFloat = 0.935

        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(ringWidth)
        context.addEllipse(in: CGRect(x: center.x - ringRadius, y: center.y - ringRadius, width: ringRadius * 2.0, height: ringRadius * 2.0))
        context.strokePath()
        for side in [-1.0, 1.0] as [CGFloat] {
            let eye = CGPoint(x: center.x + side * eyeOffset, y: eyeY)
            context.addEllipse(in: CGRect(x: eye.x - eyeRadius, y: eye.y - eyeRadius, width: eyeRadius * 2.0, height: eyeRadius * 2.0))
        }
        context.fillPath()
        context.setLineWidth(mouthWidth)
        context.setLineCap(.round)
        context.addArc(center: CGPoint(x: center.x, y: mouthCenterY), radius: mouthRadius, startAngle: CGFloat.pi / 2.0 - mouthHalfAngle, endAngle: CGFloat.pi / 2.0 + mouthHalfAngle, clockwise: false)
        context.strokePath()
    }

    /// The reference's `input_panel/send_48`, a #528bcc disc with a white arrow. Fit: the disc exact (0.00 of 255, at
    /// most 0), the arrow 0.02 of 255 on average, at most 1 off.
    private static func drawSend(in context: CGContext, color: CGColor, arrowColor: CGColor) {
        // A disc 34 pt across in the square's middle; on it an arrow up, a 2 pt stroke with round caps and joins: the
        // shaft from the tip down, and two arms at 45 degrees.
        let center = CGPoint(x: 24.0, y: 24.0)
        let radius: CGFloat = 17.0
        let tipY: CGFloat = 18.0
        let arm: CGFloat = 5.5
        let shaftBottom: CGFloat = 30.5
        let lineWidth: CGFloat = 2.0

        context.setFillColor(color)
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
        context.fillPath()

        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: center.x - arm, y: tipY + arm))
        arrow.addLine(to: CGPoint(x: center.x, y: tipY))
        arrow.addLine(to: CGPoint(x: center.x + arm, y: tipY + arm))
        arrow.move(to: CGPoint(x: center.x, y: tipY))
        arrow.addLine(to: CGPoint(x: center.x, y: shaftBottom))
        // Over the disc, as the reference's image has it (the disabled button is the whole image at half alpha, not a
        // lighter disc).
        let glyph = arrow.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10.0)
        context.setFillColor(arrowColor)
        context.addPath(glyph)
        context.fillPath()
    }

    /// The heart's outline, as the reference's filled hearts (`like_16`, #aaaeb3, and `like_active_16`, #ff3347, which
    /// have the same shape). Fit of the filled heart: 1.21 of 255 on average, at most 34 off (the reference's sides bow
    /// out a little). The outline (the design's grey heart) keeps the filled heart's outer edge, 1.4 pt wide inside it.
    private static func drawLike(in context: CGContext, color: CGColor, filled: Bool) {
        let path = PostCommentsIcon2k17.heartPath()
        context.setFillColor(color)
        context.setStrokeColor(color)
        if filled {
            context.addPath(path)
            context.fillPath()
        } else {
            let lineWidth: CGFloat = 1.4
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.setLineWidth(lineWidth * 2.0)
            context.setLineJoin(.round)
            context.addPath(path)
            context.strokePath()
            context.restoreGState()
        }
    }

    /// The heart: two round lobes (radius 3.84, their centres 3.16 either side of the middle, 6.66 down) stretched 1.09
    /// times downwards about their centres, the dip where they meet, and straight sides from each lobe's outer tangent
    /// to the tip (8, 14.62), the tip rounded by 1.62 pt.
    private static func heartPath() -> CGPath {
        let radius: CGFloat = 3.84
        let offset: CGFloat = 3.16
        let centerY: CGFloat = 6.66
        let tipY: CGFloat = 14.62
        let tipRadius: CGFloat = 1.62
        let stretch: CGFloat = 1.09
        let middleX: CGFloat = 8.0

        // Drawn unstretched (the tip as far as it is once stretched), then stretched.
        let left = CGPoint(x: middleX - offset, y: centerY)
        let right = CGPoint(x: middleX + offset, y: centerY)
        let tip = CGPoint(x: middleX, y: centerY + (tipY - centerY) / stretch)
        func tangentAngle(_ center: CGPoint, outerSideIsLeft: Bool) -> CGFloat {
            let distance = hypot(tip.x - center.x, tip.y - center.y)
            let toTip = atan2(tip.y - center.y, tip.x - center.x)
            let spread = acos(min(1.0, radius / distance))
            return outerSideIsLeft ? toTip + spread : toTip - spread
        }
        let leftAngle = tangentAngle(left, outerSideIsLeft: true)
        let rightAngle = tangentAngle(right, outerSideIsLeft: false)
        let leftTangent = CGPoint(x: left.x + radius * cos(leftAngle), y: left.y + radius * sin(leftAngle))
        let dip = CGPoint(x: middleX, y: centerY - (max(0.0, radius * radius - offset * offset)).squareRoot())
        var leftDipAngle = atan2(dip.y - left.y, dip.x - left.x)
        while leftDipAngle < leftAngle {
            leftDipAngle += CGFloat.pi * 2.0
        }
        let rightDipAngle = atan2(dip.y - right.y, dip.x - right.x)
        var rightEndAngle = rightAngle
        while rightEndAngle < rightDipAngle {
            rightEndAngle += CGFloat.pi * 2.0
        }

        let path = CGMutablePath()
        path.move(to: CGPoint(x: (tip.x + leftTangent.x) / 2.0, y: (tip.y + leftTangent.y) / 2.0))
        path.addLine(to: leftTangent)
        path.addArc(center: left, radius: radius, startAngle: leftAngle, endAngle: leftDipAngle, clockwise: false)
        path.addArc(center: right, radius: radius, startAngle: rightDipAngle, endAngle: rightEndAngle, clockwise: false)
        path.addArc(tangent1End: tip, tangent2End: leftTangent, radius: tipRadius)
        path.closeSubpath()

        var transform = CGAffineTransform(translationX: 0.0, y: centerY).scaledBy(x: 1.0, y: stretch).translatedBy(x: 0.0, y: -centerY)
        return path.copy(using: &transform) ?? path
    }

    /// Not the reference's: a cross of two 1.5 pt strokes with round caps, 7 pt across, in the middle of the square.
    private static func drawCancel(in context: CGContext, color: CGColor) {
        let half: CGFloat = 3.5
        let center = CGPoint(x: 8.0, y: 8.0)
        context.setStrokeColor(color)
        context.setLineWidth(1.5)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: center.x - half, y: center.y - half))
        context.addLine(to: CGPoint(x: center.x + half, y: center.y + half))
        context.move(to: CGPoint(x: center.x + half, y: center.y - half))
        context.addLine(to: CGPoint(x: center.x - half, y: center.y + half))
        context.strokePath()
    }

    /// Not the reference's: a disc filling the square with an exclamation mark cut into it (a 2 pt bar with round ends
    /// and a dot).
    private static func drawFailed(in context: CGContext, color: CGColor) {
        context.setFillColor(color)
        context.addEllipse(in: CGRect(x: 1.0, y: 1.0, width: 18.0, height: 18.0))
        context.fillPath()
        context.setBlendMode(.clear)
        context.setLineWidth(2.0)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 10.0, y: 5.5))
        context.addLine(to: CGPoint(x: 10.0, y: 11.0))
        context.strokePath()
        context.addEllipse(in: CGRect(x: 9.0, y: 13.0, width: 2.0, height: 2.0))
        context.fillPath()
        context.setBlendMode(.normal)
    }

    /// Not the reference's: the design's small play triangle before a video's duration, its corners slightly rounded.
    private static func drawPlay(in context: CGContext, color: CGColor) {
        let left: CGFloat = 0.5
        let top: CGFloat = 0.5
        let bottom: CGFloat = 9.5
        let tipX: CGFloat = 7.8
        let cornerRadius: CGFloat = 0.6
        let topLeft = CGPoint(x: left, y: top)
        let tip = CGPoint(x: tipX, y: (top + bottom) / 2.0)
        let bottomLeft = CGPoint(x: left, y: bottom)
        context.setFillColor(color)
        context.move(to: CGPoint(x: left, y: (top + bottom) / 2.0))
        context.addArc(tangent1End: topLeft, tangent2End: tip, radius: cornerRadius)
        context.addArc(tangent1End: tip, tangent2End: bottomLeft, radius: cornerRadius)
        context.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: cornerRadius)
        context.closePath()
        context.fillPath()
    }
}

// MARK: - End of drawing

private struct PostCommentsIcon2k17CacheKey: Hashable {
    let icon: PostCommentsIcon2k17
    let color: UInt32
    let secondaryColor: UInt32?
}

/// Drawn glyphs, per glyph and colours (a few dozen at most). Main thread only.
private var postCommentsIcon2k17Cache: [PostCommentsIcon2k17CacheKey: UIImage] = [:]
