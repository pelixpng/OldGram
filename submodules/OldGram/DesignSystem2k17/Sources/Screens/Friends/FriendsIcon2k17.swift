import Foundation
import UIKit
import Display

// OldGram: the 2к17 Friends screen's glyphs (FriendsScreen2k17), drawn in code with CoreGraphics as the More tab's are
// (MoreIcon2k17): the bar's "+" and the search field's magnifier. Points, y going down. Their sizes are measured from the
// screenshot of the reference's screen (Tokens2k17.Friends).
enum FriendsIcon2k17: Hashable {
    /// The bar's "+" (Telegram's new contact screen), in a Tokens2k17.Friends.addSize square.
    case add
    /// The search field's magnifier, in a Tokens2k17.Friends.searchGlyphSize square.
    case search

    /// The image's size in points.
    var size: CGSize {
        switch self {
        case .add:
            return CGSize(width: Tokens2k17.Friends.addSize, height: Tokens2k17.Friends.addSize)
        case .search:
            return CGSize(width: Tokens2k17.Friends.searchGlyphSize, height: Tokens2k17.Friends.searchGlyphSize)
        }
    }

    /// The glyph in `color`, at the screen's scale. Images are cached per glyph and colour; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = FriendsIcon2k17CacheKey(icon: self, color: color.argb)
        if let image = friendsIcon2k17Cache[key] {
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
            case .add:
                FriendsIcon2k17.drawAdd(in: context)
            case .search:
                FriendsIcon2k17.drawSearch(in: context)
            }
        }
        friendsIcon2k17Cache[key] = image
        return image
    }

    /// Two strokes across the square's middle, upright and across, with square ends at its edges.
    private static func drawAdd(in context: CGContext) {
        let size = Tokens2k17.Friends.addSize
        let width = Tokens2k17.Friends.addStrokeWidth
        let middle = size / 2.0
        context.fill(CGRect(x: middle - width / 2.0, y: 0.0, width: width, height: size))
        context.fill(CGRect(x: 0.0, y: middle - width / 2.0, width: size, height: width))
    }

    /// The ring, its outer edge touching the square's top and left sides, and the handle from the ring's outer edge down
    /// to the right at 45 degrees, its round cap ending Tokens2k17.Friends.searchGlyphHandleEnd from the ring's centre.
    private static func drawSearch(in context: CGContext) {
        let ringRadius = Tokens2k17.Friends.searchGlyphRingRadius
        let ringWidth = Tokens2k17.Friends.searchGlyphRingWidth
        let handleWidth = Tokens2k17.Friends.searchGlyphHandleWidth
        let centerOffset = ringRadius + ringWidth / 2.0
        let center = CGPoint(x: centerOffset, y: centerOffset)

        context.setLineWidth(ringWidth)
        context.addEllipse(in: CGRect(x: center.x - ringRadius, y: center.y - ringRadius, width: ringRadius * 2.0, height: ringRadius * 2.0))
        context.strokePath()

        // Along the diagonal: from the ring's outer edge to the end of the handle less its cap.
        let diagonal: CGFloat = 1.0 / sqrt(2.0)
        let start = ringRadius + ringWidth / 2.0
        let end = Tokens2k17.Friends.searchGlyphHandleEnd - handleWidth / 2.0
        context.setLineWidth(handleWidth)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: center.x + start * diagonal, y: center.y + start * diagonal))
        context.addLine(to: CGPoint(x: center.x + end * diagonal, y: center.y + end * diagonal))
        context.strokePath()
    }
}

private struct FriendsIcon2k17CacheKey: Hashable {
    let icon: FriendsIcon2k17
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour (two glyphs in a colour or two per theme). Main thread only.
private var friendsIcon2k17Cache: [FriendsIcon2k17CacheKey: UIImage] = [:]
