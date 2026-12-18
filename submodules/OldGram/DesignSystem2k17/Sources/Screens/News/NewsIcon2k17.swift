import Foundation
import UIKit
import Display

// OldGram: the News tab's glyphs (NewsScreen2k17): the reference's story camera, in the bar and in the camera's circle
// at the head of the stories. Drawn in code with CoreGraphics after the 2017 screenshot: a rounded body with a bump on
// top and the lens as a thin ring cut out of the body, so that what is under the glyph (the bar's blue, the circle's)
// shows through it. Points, y going down, in a 24 pt design square scaled to the image's size. And the title menu's
// archive (NewsMenu2k17View), in a 26 pt design square.
enum NewsIcon2k17 {
    /// The camera in a `size` pt square, in `color`, at the screen's scale. Images are cached per size and colour; main
    /// thread only.
    static func camera(size: CGFloat, color: UIColor) -> UIImage {
        let key = NewsIcon2k17CacheKey(glyph: .camera, size: size, color: color.argb)
        if let image = newsIcon2k17Cache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.scaleBy(x: size / 24.0, y: size / 24.0)
            context.setFillColor(color.cgColor)
            NewsIcon2k17.drawCamera(in: context)
        }
        newsIcon2k17Cache[key] = image
        return image
    }

    /// The title menu's «Архив» in a `size` pt square, in `color`, at the screen's scale; cached as the camera.
    static func archive(size: CGFloat, color: UIColor) -> UIImage {
        let key = NewsIcon2k17CacheKey(glyph: .archive, size: size, color: color.argb)
        if let image = newsIcon2k17Cache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.scaleBy(x: size / 26.0, y: size / 26.0)
            context.setStrokeColor(color.cgColor)
            NewsIcon2k17.drawArchive(in: context)
        }
        newsIcon2k17Cache[key] = image
        return image
    }

    /// An archive box in the 26 pt square, in the line of the menu's «Новости» (the tab bar's news glyph at 26 pt: a
    /// frame 18 x 20 with 1.8 pt strokes): a lid 19 wide across the top, the box under it 16 wide with rounded bottom
    /// corners, and the slot of its handle under the lid; all of it 1.8 pt strokes, 19 x 18 in all, centred.
    private static func drawArchive(in context: CGContext) {
        let stroke: CGFloat = 1.8
        context.setLineWidth(stroke)
        context.setLineJoin(.round)
        context.setLineCap(.round)

        // The lid, stroked along its centre line: 19 x 6.8 at its outer edge.
        let lid = CGRect(x: 4.4, y: 5.4, width: 17.2, height: 5.0)
        context.addPath(CGPath(roundedRect: lid, cornerWidth: 1.6, cornerHeight: 1.6, transform: nil))
        context.strokePath()

        // The box: its sides down from under the lid and its bottom, the corners rounded.
        let left: CGFloat = 5.9
        let right: CGFloat = 20.1
        let top: CGFloat = 10.4
        let bottom: CGFloat = 21.6
        let radius: CGFloat = 2.2
        let box = CGMutablePath()
        box.move(to: CGPoint(x: left, y: top))
        box.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: right, y: bottom), radius: radius)
        box.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: top), radius: radius)
        box.addLine(to: CGPoint(x: right, y: top))
        context.addPath(box)
        context.strokePath()

        // The handle's slot.
        context.move(to: CGPoint(x: 10.6, y: 14.4))
        context.addLine(to: CGPoint(x: 15.4, y: 14.4))
        context.strokePath()
    }

    /// The camera in the 24 pt square: the body 22 x 14.5 with corners of 3, the bump 10 wide over its middle, the lens a
    /// ring of 1.1 around (12, 14.25), 8.9 across at its outer edge, as on the screenshot (the bar's glyph: body 22 x
    /// 14.6, 18 tall with the bump, the lens 8.9 across).
    private static func drawCamera(in context: CGContext) {
        let body = CGRect(x: 1.0, y: 7.0, width: 22.0, height: 14.5)
        context.addPath(CGPath(roundedRect: body, cornerWidth: 3.0, cornerHeight: 3.0, transform: nil))
        context.fillPath()

        // The bump: wider at its foot, where it joins the body, rounded at its top corners.
        let bump = CGMutablePath()
        bump.move(to: CGPoint(x: 6.0, y: 8.0))
        bump.addLine(to: CGPoint(x: 7.4, y: 4.9))
        bump.addQuadCurve(to: CGPoint(x: 8.9, y: 3.6), control: CGPoint(x: 7.9, y: 3.6))
        bump.addLine(to: CGPoint(x: 15.1, y: 3.6))
        bump.addQuadCurve(to: CGPoint(x: 16.6, y: 4.9), control: CGPoint(x: 16.1, y: 3.6))
        bump.addLine(to: CGPoint(x: 18.0, y: 8.0))
        bump.closeSubpath()
        context.addPath(bump)
        context.fillPath()

        // The lens: a ring cut out of the body.
        let lensCenter = CGPoint(x: 12.0, y: 14.25)
        let lensRadius: CGFloat = 3.9
        context.saveGState()
        context.setBlendMode(.clear)
        context.setLineWidth(1.1)
        context.strokeEllipse(in: CGRect(x: lensCenter.x - lensRadius, y: lensCenter.y - lensRadius, width: lensRadius * 2.0, height: lensRadius * 2.0))
        context.restoreGState()
    }
}

private enum NewsIcon2k17Glyph: Hashable {
    case camera
    case archive
}

private struct NewsIcon2k17CacheKey: Hashable {
    let glyph: NewsIcon2k17Glyph
    let size: CGFloat
    let color: UInt32
}

private var newsIcon2k17Cache: [NewsIcon2k17CacheKey: UIImage] = [:]
