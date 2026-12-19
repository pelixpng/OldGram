import Foundation
import UIKit
import Display

// OldGram: the glyphs of a channel's «Музыка» in 2к17 (MusicList2k17Screen), drawn in code with CoreGraphics as the other
// 2к17 screens' are: the tile's note, the «•••», and the play and pause over the playing track's tile. Points, y going
// down. The note and the dots are measured from the reference's screenshot (Tokens2k17.MediaLists.Music).
enum MediaLists2k17Icon: Hashable {
    /// The note in a track's tile, Tokens2k17.MediaLists.Music.noteSize.
    case note
    /// The row's «•••»: three dots in a row.
    case dots
    /// The playing track's tile while the player is paused: a triangle pointing right.
    case play
    /// The playing track's tile while it plays: two bars.
    case pause

    /// The image's size in points.
    var size: CGSize {
        let music = Tokens2k17.MediaLists.Music.self
        switch self {
        case .note:
            return music.noteSize
        case .dots:
            return CGSize(width: music.dotSize + music.dotSpacing * 2.0, height: music.dotSize)
        case .play, .pause:
            return CGSize(width: music.playbackGlyphSize, height: music.playbackGlyphSize)
        }
    }

    /// The glyph in `color`, at the screen's scale. Images are cached per glyph and colour; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = MediaLists2k17IconCacheKey(icon: self, color: color.argb)
        if let image = mediaLists2k17IconCache[key] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let size = self.size
        let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.setFillColor(color.cgColor)
            switch self {
            case .note:
                MediaLists2k17Icon.drawNote(in: context)
            case .dots:
                MediaLists2k17Icon.drawDots(in: context)
            case .play:
                MediaLists2k17Icon.drawPlay(in: context, size: size, color: color)
            case .pause:
                MediaLists2k17Icon.drawPause(in: context, size: size)
            }
        }
        mediaLists2k17IconCache[key] = image
        return image
    }

    /// The reference's note in its 14 x 22 box (the screenshot's ink, read at 2 px a point): the stem 2 wide at x 6 … 8
    /// from the flag down into the head; the flag off the stem's top, its top edge rising in a curve from (6, 2.4) to the
    /// box's top right corner, its right side down to y 5, its bottom edge slanting back to the stem at y 6.6; the head an
    /// oval 8 across and 6.6 high centred at (4, 18.6), tilted 20 degrees up to the right, its right end under the stem.
    private static func drawNote(in context: CGContext) {
        let stemLeft: CGFloat = 6.0
        let stemRight: CGFloat = 8.0
        let headCenter = CGPoint(x: 4.0, y: 18.6)

        let flag = CGMutablePath()
        flag.move(to: CGPoint(x: stemLeft, y: 2.4))
        flag.addQuadCurve(to: CGPoint(x: 13.2, y: 0.0), control: CGPoint(x: 8.6, y: 0.4))
        flag.addLine(to: CGPoint(x: 14.0, y: 0.0))
        flag.addLine(to: CGPoint(x: 14.0, y: 5.0))
        flag.addLine(to: CGPoint(x: stemRight, y: 6.6))
        flag.addLine(to: CGPoint(x: stemRight, y: headCenter.y - 1.0))
        flag.addLine(to: CGPoint(x: stemLeft, y: headCenter.y - 1.0))
        flag.closeSubpath()
        context.addPath(flag)
        context.fillPath()

        context.saveGState()
        context.translateBy(x: headCenter.x, y: headCenter.y)
        context.rotate(by: -20.0 * CGFloat.pi / 180.0)
        context.fillEllipse(in: CGRect(x: -4.0, y: -3.3, width: 8.0, height: 6.6))
        context.restoreGState()
    }

    /// Three dots Tokens2k17.MediaLists.Music.dotSize across, dotSpacing apart centre to centre.
    private static func drawDots(in context: CGContext) {
        let music = Tokens2k17.MediaLists.Music.self
        for index in 0 ..< 3 {
            context.fillEllipse(in: CGRect(x: CGFloat(index) * music.dotSpacing, y: 0.0, width: music.dotSize, height: music.dotSize))
        }
    }

    /// A triangle pointing right, its corners slightly rounded (a round-joined stroke in `color`), a little right of the
    /// box's middle, where it looks centred.
    private static func drawPlay(in context: CGContext, size: CGSize, color: UIColor) {
        let height = size.height * 0.875
        let width = height * 0.87
        let x = (size.width - width) / 2.0 + width * 0.08
        let y = (size.height - height) / 2.0
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: x + width, y: y + height / 2.0))
        path.addLine(to: CGPoint(x: x, y: y + height))
        path.closeSubpath()
        context.setLineJoin(.round)
        context.setLineWidth(1.5)
        context.setStrokeColor(color.cgColor)
        context.addPath(path)
        context.drawPath(using: .fillStroke)
    }

    /// Two bars with rounded ends, a bar's width apart.
    private static func drawPause(in context: CGContext, size: CGSize) {
        let barWidth = floor(size.width * 0.25)
        let height = size.height * 0.875
        let gap = barWidth
        let x = (size.width - barWidth * 2.0 - gap) / 2.0
        let y = (size.height - height) / 2.0
        for index in 0 ..< 2 {
            let rect = CGRect(x: x + CGFloat(index) * (barWidth + gap), y: y, width: barWidth, height: height)
            context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: 1.0).cgPath)
            context.fillPath()
        }
    }
}

private struct MediaLists2k17IconCacheKey: Hashable {
    let icon: MediaLists2k17Icon
    let color: UInt32
}

private var mediaLists2k17IconCache: [MediaLists2k17IconCacheKey: UIImage] = [:]
