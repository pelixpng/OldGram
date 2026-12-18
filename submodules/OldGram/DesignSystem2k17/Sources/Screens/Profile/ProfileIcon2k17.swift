import Foundation
import UIKit
import Display

// OldGram: the 2к17 profile's glyphs (ProfileScreen2k17), drawn in code with CoreGraphics after the reference app's
// (March 2018): the header's (i), the bar's and the posts' "•••", the phone after "online", the action row's pencil,
// camera and pin, the gift, the post footer's heart, megaphone and eye, the stories tile's mark and the details
// screen's house. Points, y going down, each in its own square (`size`), placed in it as the reference places it. Each
// was fitted to the reference's screens rendered by the iOS Simulator at exactly 2 px per point, with no blur, by
// drawing this code with CoreGraphics at the same scale, compositing it over the screenshot's background in the
// reference's colour and comparing the two pixel by pixel over the square: the heart is within 0.53 of 255 of it on
// average, every other glyph within 0.4, and no pixel is more than 24 off (each glyph's numbers are on its draw
// function). The reference's own logo, on the details screen's link row, is not copied: `at` stands in for it, drawn to
// the house's size and weight.
enum ProfileIcon2k17: CaseIterable {
    /// An "i" in a ring (the header's details button).
    case info
    /// Three dots in a row (the bar's and each post's menu button).
    case more
    /// A phone (after "online" and "last seen"), in a `deviceSize` image.
    case device
    /// A pencil over a square, the square cut away around it (a new post).
    case post
    /// A camera (a new photo).
    case photo
    /// A map pin (a new place).
    case place
    /// A gift box with a bow (a gift).
    case gift
    /// A heart's outline (likes).
    case like
    /// The same heart filled (liked).
    case likeFilled
    /// A megaphone (shares).
    case share
    /// An eye (views).
    case views
    /// A rounded square with a ring cut out of it (the stories tile of the photo strip), in a `storyTileSize` square.
    case storyTile
    /// A house (the details screen's city row).
    case house
    /// An "@" (the details screen's username row).
    case at

    /// The square most glyphs are drawn in, in points: the reference's icon size of 2018.
    static let squareSize: CGFloat = 24.0
    /// The phone's image, in points: the glyph's own bounds, on whole points as the reference draws it.
    static let deviceSize = CGSize(width: 8.0, height: 12.0)
    /// The stories mark's square, in points: the glyph's own bounds, centred on the tile.
    static let storyTileSize: CGFloat = 22.0

    /// The image's size in points.
    var size: CGSize {
        switch self {
        case .device:
            return ProfileIcon2k17.deviceSize
        case .storyTile:
            return CGSize(width: ProfileIcon2k17.storyTileSize, height: ProfileIcon2k17.storyTileSize)
        default:
            return CGSize(width: ProfileIcon2k17.squareSize, height: ProfileIcon2k17.squareSize)
        }
    }

    /// The glyph in `color`, at the screen's scale. Images are cached per glyph and colour; main thread only.
    func image(color: UIColor) -> UIImage {
        let key = ProfileIcon2k17CacheKey(icon: self, color: color.argb)
        if let image = profileIcon2k17Cache[key] {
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
        profileIcon2k17Cache[key] = image
        return image
    }

    /// Draws the glyph in the current fill and stroke colours. The context's y axis goes down (UIKit's). Holes are
    /// cut with the clear blend mode, so the image stays transparent through them.
    private func draw(in context: CGContext) {
        switch self {
        case .info:
            ProfileIcon2k17.drawInfo(in: context)
        case .more:
            ProfileIcon2k17.drawMore(in: context)
        case .device:
            ProfileIcon2k17.drawDevice(in: context)
        case .post:
            ProfileIcon2k17.drawPost(in: context)
        case .photo:
            ProfileIcon2k17.drawPhoto(in: context)
        case .place:
            ProfileIcon2k17.drawPlace(in: context)
        case .gift:
            ProfileIcon2k17.drawGift(in: context)
        case .like:
            ProfileIcon2k17.drawLike(in: context, filled: false)
        case .likeFilled:
            ProfileIcon2k17.drawLike(in: context, filled: true)
        case .share:
            ProfileIcon2k17.drawShare(in: context)
        case .views:
            ProfileIcon2k17.drawViews(in: context)
        case .storyTile:
            ProfileIcon2k17.drawStoryTile(in: context)
        case .house:
            ProfileIcon2k17.drawHouse(in: context)
        case .at:
            ProfileIcon2k17.drawAt(in: context)
        }
    }

    private static func addCircle(_ context: CGContext, center: CGPoint, radius: CGFloat) {
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
    }

    /// In the reference: #528bcc on white, the square centred in the 44 pt button. Fit: 0.33 of 255 on average, at most
    /// 8 off.
    private static func drawInfo(in context: CGContext) {
        let center = CGPoint(x: 12.0, y: 12.0)
        // The ring: 1.8 pt wide, its middle 10.075 pt from the centre (its outer edge 10.975 pt).
        let ringWidth: CGFloat = 1.8
        let ringRadius: CGFloat = 10.075
        // The "i"'s dot: a disc above the centre.
        let dotCenterY: CGFloat = 7.75
        let dotRadius: CGFloat = 1.25
        // The "i"'s bar: 2 pt wide, from 1.5 pt above the centre to 5.5 pt below it. Its corners are rounded 0.85 pt
        // across and 1 pt along it, so the ends come out nearly, not quite, round.
        let bar = CGRect(x: center.x - 1.0, y: 10.5, width: 2.0, height: 7.0)
        let barCornerWidth: CGFloat = 0.85
        let barCornerHeight: CGFloat = 1.0

        context.setLineWidth(ringWidth)
        ProfileIcon2k17.addCircle(context, center: center, radius: ringRadius)
        context.strokePath()
        ProfileIcon2k17.addCircle(context, center: CGPoint(x: center.x, y: dotCenterY), radius: dotRadius)
        context.addPath(CGPath(roundedRect: bar, cornerWidth: barCornerWidth, cornerHeight: barCornerHeight, transform: nil))
        context.fillPath()
    }

    /// In the reference: white on the bar's #5080b7, the square the bar button's own 24 pt frame; #d9d9d9 on white in a
    /// post's header. Fit: 0.20 (bar) and 0.03 (post) of 255 on average, at most 8 off.
    private static func drawMore(in context: CGContext) {
        // Three discs 4.5 pt across, 7 pt apart. The reference's image has them a quarter point up and left of the
        // square's middle.
        let centerY: CGFloat = 11.75
        let firstCenterX: CGFloat = 4.75
        let pitch: CGFloat = 7.0
        let radius: CGFloat = 2.25

        for index in 0 ..< 3 {
            ProfileIcon2k17.addCircle(context, center: CGPoint(x: firstCenterX + CGFloat(index) * pitch, y: centerY), radius: radius)
        }
        context.fillPath()
    }

    /// In the reference: #aaaeb3 on white, its image's top 3 pt below the status label's (its frame's) top. Fit: 0.04
    /// of 255 on average, at most 1 off.
    private static func drawDevice(in context: CGContext) {
        // The body fills the image, its corners rounded by 1 pt. The screen is cut out of it 1.5 pt from the top and the
        // sides, 5 pt by 7 pt, with barely rounded corners; the 3.5 pt below it is the phone's chin.
        let body = CGRect(origin: CGPoint(), size: ProfileIcon2k17.deviceSize)
        let bodyCornerRadius: CGFloat = 1.0
        let screenInset: CGFloat = 1.5
        let screenBottom: CGFloat = 8.5
        let screenCornerRadius: CGFloat = 0.25

        let screen = CGRect(x: screenInset, y: screenInset, width: body.width - screenInset * 2.0, height: screenBottom - screenInset)
        context.addPath(CGPath(roundedRect: body, cornerWidth: bodyCornerRadius, cornerHeight: bodyCornerRadius, transform: nil))
        context.addPath(CGPath(roundedRect: screen, cornerWidth: screenCornerRadius, cornerHeight: screenCornerRadius, transform: nil))
        context.fillPath(using: .evenOdd)
    }

    /// In the reference: #528bcc on white (the action row's "Post").
    /// Fit: 0.15 of 255 on average, at most 24 off.
    private static func drawPost(in context: CGContext) {
        // The page: a 16 pt square outline 2 pt wide, its outer corners rounded by 3 pt, 1 pt left of and below the
        // square's middle.
        let page = CGRect(x: 3.0, y: 5.0, width: 16.0, height: 16.0)
        let pageLineWidth: CGFloat = 2.0
        let pageCornerRadius: CGFloat = 3.0
        // The pencil lies on the square's rising diagonal. Lengths along it are measured from the square's middle,
        // towards the top right: its point, the end of the sharpened part 3 pt on (where it reaches its full 3 pt width),
        // the end of its body, then, after a gap, the cap, whose far end is a half disc.
        let halfWidth: CGFloat = 1.5
        let point: CGFloat = -4.95
        let sharpenedEnd: CGFloat = -1.95
        let bodyEnd: CGFloat = 8.2
        let capStart: CGFloat = 9.5
        let capEnd: CGFloat = 12.5
        // The page is cut away 3.5 pt to either side of the diagonal, from the pencil's point on (2 pt clear of it).
        let clearance: CGFloat = 3.5

        let inner = page.insetBy(dx: pageLineWidth, dy: pageLineWidth)
        context.addPath(CGPath(roundedRect: page, cornerWidth: pageCornerRadius, cornerHeight: pageCornerRadius, transform: nil))
        context.addPath(CGPath(roundedRect: inner, cornerWidth: pageCornerRadius - pageLineWidth, cornerHeight: pageCornerRadius - pageLineWidth, transform: nil))
        context.fillPath(using: .evenOdd)

        // From here on x runs along the diagonal and y across it, down and right.
        context.saveGState()
        context.translateBy(x: 12.0, y: 12.0)
        context.rotate(by: -CGFloat.pi / 4.0)

        context.setBlendMode(.clear)
        context.fill(CGRect(x: point, y: -clearance, width: ProfileIcon2k17.squareSize, height: clearance * 2.0))
        context.setBlendMode(.normal)

        context.move(to: CGPoint(x: point, y: 0.0))
        context.addLine(to: CGPoint(x: sharpenedEnd, y: -halfWidth))
        context.addLine(to: CGPoint(x: bodyEnd, y: -halfWidth))
        context.addLine(to: CGPoint(x: bodyEnd, y: halfWidth))
        context.addLine(to: CGPoint(x: sharpenedEnd, y: halfWidth))
        context.closePath()

        context.move(to: CGPoint(x: capStart, y: -halfWidth))
        context.addArc(center: CGPoint(x: capEnd - halfWidth, y: 0.0), radius: halfWidth, startAngle: -CGFloat.pi / 2.0, endAngle: CGFloat.pi / 2.0, clockwise: false)
        context.addLine(to: CGPoint(x: capStart, y: halfWidth))
        context.closePath()
        context.fillPath()
        context.restoreGState()
    }

    /// In the reference: #528bcc on white (the action row's "Photo"). Fit: 0.25 of 255 on average, at most 17 off.
    private static func drawPhoto(in context: CGContext) {
        let centerX: CGFloat = 12.0
        // The body: 20 pt wide, its top corners rounded by 3 pt, its bottom ones by 3.5 pt.
        let bodyLeft: CGFloat = 2.0
        let bodyRight: CGFloat = 22.0
        let bodyTop: CGFloat = 6.5
        let bodyBottom: CGFloat = 20.0
        let bodyTopRadius: CGFloat = 3.0
        let bodyBottomRadius: CGFloat = 3.5
        // The viewfinder's hump on top: a trapezoid from `baseHalfWidth` either side of the axis on the body's top up to
        // `topHalfWidth` at `humpTop`, its top corners rounded by `humpCornerRadius`, its feet curving into the body's top
        // with `humpFootRadius`.
        let humpTop: CGFloat = 4.0
        let topHalfWidth: CGFloat = 3.25
        let baseHalfWidth: CGFloat = 5.4
        let humpCornerRadius: CGFloat = 1.9
        let humpFootRadius: CGFloat = 2.25
        // The lens: a disc in a round hole, below the body's middle.
        let lensCenter = CGPoint(x: centerX, y: 12.75)
        let holeRadius: CGFloat = 5.0
        let lensRadius: CGFloat = 3.4

        context.move(to: CGPoint(x: centerX, y: bodyTop))
        context.addArc(tangent1End: CGPoint(x: bodyRight, y: bodyTop), tangent2End: CGPoint(x: bodyRight, y: bodyBottom), radius: bodyTopRadius)
        context.addArc(tangent1End: CGPoint(x: bodyRight, y: bodyBottom), tangent2End: CGPoint(x: bodyLeft, y: bodyBottom), radius: bodyBottomRadius)
        context.addArc(tangent1End: CGPoint(x: bodyLeft, y: bodyBottom), tangent2End: CGPoint(x: bodyLeft, y: bodyTop), radius: bodyBottomRadius)
        context.addArc(tangent1End: CGPoint(x: bodyLeft, y: bodyTop), tangent2End: CGPoint(x: centerX, y: bodyTop), radius: bodyTopRadius)
        context.closePath()
        context.fillPath()

        // The hump, from the body's top left of it, over it, back to the body's top right of it, closed inside the body.
        let footLeft = CGPoint(x: centerX - baseHalfWidth, y: bodyTop)
        let footRight = CGPoint(x: centerX + baseHalfWidth, y: bodyTop)
        let topLeft = CGPoint(x: centerX - topHalfWidth, y: humpTop)
        let topRight = CGPoint(x: centerX + topHalfWidth, y: humpTop)
        let start = CGPoint(x: footLeft.x - humpFootRadius, y: bodyTop)
        let end = CGPoint(x: footRight.x + humpFootRadius, y: bodyTop)
        context.move(to: start)
        context.addArc(tangent1End: footLeft, tangent2End: topLeft, radius: humpFootRadius)
        context.addArc(tangent1End: topLeft, tangent2End: topRight, radius: humpCornerRadius)
        context.addArc(tangent1End: topRight, tangent2End: footRight, radius: humpCornerRadius)
        context.addArc(tangent1End: footRight, tangent2End: end, radius: humpFootRadius)
        context.addLine(to: end)
        context.addLine(to: CGPoint(x: end.x, y: bodyTop + 1.0))
        context.addLine(to: CGPoint(x: start.x, y: bodyTop + 1.0))
        context.closePath()
        context.fillPath()

        context.setBlendMode(.clear)
        ProfileIcon2k17.addCircle(context, center: lensCenter, radius: holeRadius)
        context.fillPath()
        context.setBlendMode(.normal)
        ProfileIcon2k17.addCircle(context, center: lensCenter, radius: lensRadius)
        context.fillPath()
    }

    /// In the reference: #528bcc on white (the action row's "Place"). Fit: 0.24 of 255 on average, at most 17 off.
    private static func drawPlace(in context: CGContext) {
        // The head: the upper half of a circle. Below its widest points each side curves (a Bezier leaving the side
        // straight down, handle `sideHandle`) into a straight edge aimed at the point, `edgeAngle` off the vertical, which
        // it joins `edgeLength` from the point (handle `edgeHandle` along the edge). The point is rounded by
        // `pointRadius`.
        let center = CGPoint(x: 12.0, y: 9.5)
        let radius: CGFloat = 7.0
        let point = CGPoint(x: 12.0, y: 22.9)
        let edgeAngle: CGFloat = 37.0 * CGFloat.pi / 180.0
        let edgeLength: CGFloat = 4.0
        let sideHandle: CGFloat = 3.3
        let edgeHandle: CGFloat = 2.2
        let pointRadius: CGFloat = 1.3
        // The hole: a circle on the head's centre.
        let holeRadius: CGFloat = 2.5

        let left = center.x - radius
        let right = center.x + radius
        let edgeDx = sin(edgeAngle)
        let edgeDy = cos(edgeAngle)
        let rightEdgeTop = CGPoint(x: point.x + edgeDx * edgeLength, y: point.y - edgeDy * edgeLength)
        let leftEdgeTop = CGPoint(x: point.x - edgeDx * edgeLength, y: point.y - edgeDy * edgeLength)
        context.move(to: CGPoint(x: left, y: center.y))
        context.addArc(center: center, radius: radius, startAngle: CGFloat.pi, endAngle: CGFloat.pi * 2.0, clockwise: false)
        context.addCurve(to: rightEdgeTop, control1: CGPoint(x: right, y: center.y + sideHandle), control2: CGPoint(x: rightEdgeTop.x + edgeDx * edgeHandle, y: rightEdgeTop.y - edgeDy * edgeHandle))
        context.addArc(tangent1End: point, tangent2End: leftEdgeTop, radius: pointRadius)
        context.addLine(to: leftEdgeTop)
        context.addCurve(to: CGPoint(x: left, y: center.y), control1: CGPoint(x: leftEdgeTop.x - edgeDx * edgeHandle, y: leftEdgeTop.y - edgeDy * edgeHandle), control2: CGPoint(x: left, y: center.y + sideHandle))
        context.closePath()
        ProfileIcon2k17.addCircle(context, center: center, radius: holeRadius)
        context.fillPath(using: .evenOdd)
    }

    /// In the reference: #528bcc on white (the action row's "Gift" on another person's profile). Fit: 0.36 of 255 on
    /// average, at most 22 off.
    private static func drawGift(in context: CGContext) {
        let centerX: CGFloat = 12.0
        // The lid: 18 pt wide, its top corners rounded by 2 pt, its bottom ones by 1 pt.
        let lidLeft: CGFloat = 3.0
        let lidTop: CGFloat = 8.0
        let lidBottom: CGFloat = 13.0
        let lidTopRadius: CGFloat = 2.0
        let lidBottomRadius: CGFloat = 1.0
        // The box under it, 2 pt lower: 14 pt wide, square on top, its bottom corners rounded by 2.5 pt.
        let boxLeft: CGFloat = 5.0
        let boxTop: CGFloat = 15.0
        let boxBottom: CGFloat = 22.0
        let boxBottomRadius: CGFloat = 2.5
        // The ribbon: a 2 pt gap down the middle of both.
        let ribbonWidth: CGFloat = 2.0
        // The bow: two loops meeting on the lid's top middle. The left one runs from there along the lid, round to its
        // left end (`loopLeft`), round its top (`loopTop`), and back down. Each piece is a Bezier, its handles leaving
        // the meeting point level and the left end and the top along the loop, and coming back into the meeting point
        // `returnAngle` from the horizontal.
        let loopBase = CGPoint(x: centerX, y: lidTop)
        let loopLeft = CGPoint(x: 5.5, y: 5.5)
        let loopTop = CGPoint(x: 8.5, y: 2.9)
        let baseHandle: CGFloat = 3.5
        let leftLowerHandle: CGFloat = 1.5
        let leftUpperHandle: CGFloat = 1.8
        let topLeftHandle: CGFloat = 0.7
        let topRightHandle: CGFloat = 1.75
        let returnHandle: CGFloat = 2.6
        let returnAngle: CGFloat = 65.0 * CGFloat.pi / 180.0

        func addBox(left: CGFloat, top: CGFloat, bottom: CGFloat, topRadius: CGFloat, bottomRadius: CGFloat) {
            let right = centerX * 2.0 - left
            context.move(to: CGPoint(x: centerX, y: top))
            if topRadius > 0.0 {
                context.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: bottom), radius: topRadius)
            } else {
                context.addLine(to: CGPoint(x: right, y: top))
            }
            context.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: left, y: bottom), radius: bottomRadius)
            context.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: top), radius: bottomRadius)
            if topRadius > 0.0 {
                context.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: centerX, y: top), radius: topRadius)
            } else {
                context.addLine(to: CGPoint(x: left, y: top))
            }
            context.closePath()
        }

        addBox(left: lidLeft, top: lidTop, bottom: lidBottom, topRadius: lidTopRadius, bottomRadius: lidBottomRadius)
        addBox(left: boxLeft, top: boxTop, bottom: boxBottom, topRadius: 0.0, bottomRadius: boxBottomRadius)
        context.fillPath()
        context.setBlendMode(.clear)
        context.fill(CGRect(x: centerX - ribbonWidth / 2.0, y: lidTop, width: ribbonWidth, height: boxBottom - lidTop))
        context.setBlendMode(.normal)

        // The left loop, then the right one, mirrored about the axis.
        for side: CGFloat in [1.0, -1.0] {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                return CGPoint(x: centerX + (x - centerX) * side, y: y)
            }
            context.move(to: point(loopBase.x, loopBase.y))
            context.addCurve(to: point(loopLeft.x, loopLeft.y), control1: point(loopBase.x - baseHandle, loopBase.y), control2: point(loopLeft.x, loopLeft.y + leftLowerHandle))
            context.addCurve(to: point(loopTop.x, loopTop.y), control1: point(loopLeft.x, loopLeft.y - leftUpperHandle), control2: point(loopTop.x - topLeftHandle, loopTop.y))
            context.addCurve(to: point(loopBase.x, loopBase.y), control1: point(loopTop.x + topRightHandle, loopTop.y), control2: point(loopBase.x - cos(returnAngle) * returnHandle, loopBase.y - sin(returnAngle) * returnHandle))
            context.closePath()
            context.fillPath()
        }
    }

    /// The heart's outline, as a path along the middle of its stroke.
    private static func addHeart(_ context: CGContext) {
        let centerX: CGFloat = 12.0
        // The lobes: arcs of two circles `lobeOffset` either side of the axis, from their outer sides (level with their
        // centres) over the top to where they cross on the axis.
        let lobeOffset: CGFloat = 4.66
        let lobeCenterY: CGFloat = 9.39
        let lobeRadius: CGFloat = 5.11
        // The sides: Beziers from the lobes' outer sides (leaving straight down, handle `sideHandle`) to the point
        // (arriving `pointAngle` below the horizontal, handle `pointHandle`).
        let point = CGPoint(x: centerX, y: 20.45)
        let sideHandle: CGFloat = 4.7
        let pointHandle: CGFloat = 5.06
        let pointAngle: CGFloat = 40.0 * CGFloat.pi / 180.0

        let crossing = atan2(-(lobeRadius * lobeRadius - lobeOffset * lobeOffset).squareRoot(), lobeOffset)
        let leftSide = CGPoint(x: centerX - lobeOffset - lobeRadius, y: lobeCenterY)
        let rightSide = CGPoint(x: centerX + lobeOffset + lobeRadius, y: lobeCenterY)
        context.move(to: point)
        context.addCurve(to: leftSide, control1: CGPoint(x: point.x - pointHandle * cos(pointAngle), y: point.y - pointHandle * sin(pointAngle)), control2: CGPoint(x: leftSide.x, y: leftSide.y + sideHandle))
        context.addArc(center: CGPoint(x: centerX - lobeOffset, y: lobeCenterY), radius: lobeRadius, startAngle: CGFloat.pi, endAngle: CGFloat.pi * 2.0 + crossing, clockwise: false)
        context.addArc(center: CGPoint(x: centerX + lobeOffset, y: lobeCenterY), radius: lobeRadius, startAngle: CGFloat.pi - crossing, endAngle: CGFloat.pi * 2.0, clockwise: false)
        context.addCurve(to: point, control1: CGPoint(x: rightSide.x, y: rightSide.y + sideHandle), control2: CGPoint(x: point.x + pointHandle * cos(pointAngle), y: point.y - pointHandle * sin(pointAngle)))
        context.closePath()
    }

    /// In the reference: #a0a6ad on white (a post's footer); it filled the liked heart in red. Fit (the outline): 0.53
    /// of 255 on average, at most 21 off.
    private static func drawLike(in context: CGContext, filled: Bool) {
        // A 1.47 pt stroke with round joins along the outline; filled, the same outline with its inside filled too.
        let lineWidth: CGFloat = 1.47

        ProfileIcon2k17.addHeart(context)
        context.setLineWidth(lineWidth)
        context.setLineJoin(.round)
        context.drawPath(using: filled ? .fillStroke : .stroke)
    }

    /// In the reference: #a0a6ad on white (a post's footer). Fit: 0.39 of 255 on average, at most 21 off.
    private static func drawShare(in context: CGContext) {
        // A 1.5 pt stroke with round joins along the outline of a megaphone pointing right; points along the middle of
        // the stroke.
        let lineWidth: CGFloat = 1.5
        // The mouth: a vertical edge on the right, from its top corner down to its bottom one (both rounded).
        let mouthX: CGFloat = 20.25
        let mouthTop: CGFloat = 3.0
        let mouthBottom: CGFloat = 21.0
        let mouthCornerRadius: CGFloat = 1.15
        // The back: a box on the left, its left corners rounded by 2.5 pt.
        let backLeft: CGFloat = 3.9
        let backTop: CGFloat = 8.75
        let backBottom: CGFloat = 15.25
        let backCornerRadius: CGFloat = 2.5
        // The cone's top and bottom edges run from the mouth's corners to the back's top and bottom, curving into them
        // (the corners at `topJoinX` and `bottomJoinX`, rounded by large radii).
        let topJoinX: CGFloat = 14.1
        let topJoinRadius: CGFloat = 9.25
        let bottomJoinX: CGFloat = 14.3
        let bottomJoinRadius: CGFloat = 7.15
        // The handle under the back: its right side straight down, its left side leaning right, its bottom corners
        // rounded.
        let handleRight: CGFloat = 11.8
        let handleTopLeft: CGFloat = 7.65
        let handleBottomLeft: CGFloat = 9.25
        let handleBottom: CGFloat = 20.0
        let handleCornerRadius: CGFloat = 1.35

        let middle = CGPoint(x: mouthX, y: 12.0)
        context.move(to: middle)
        context.addArc(tangent1End: CGPoint(x: mouthX, y: mouthBottom), tangent2End: CGPoint(x: bottomJoinX, y: backBottom), radius: mouthCornerRadius)
        context.addArc(tangent1End: CGPoint(x: bottomJoinX, y: backBottom), tangent2End: CGPoint(x: handleRight, y: backBottom), radius: bottomJoinRadius)
        context.addLine(to: CGPoint(x: handleRight, y: backBottom))
        context.addArc(tangent1End: CGPoint(x: handleRight, y: handleBottom), tangent2End: CGPoint(x: handleBottomLeft, y: handleBottom), radius: handleCornerRadius)
        context.addArc(tangent1End: CGPoint(x: handleBottomLeft, y: handleBottom), tangent2End: CGPoint(x: handleTopLeft, y: backBottom), radius: handleCornerRadius)
        context.addLine(to: CGPoint(x: handleTopLeft, y: backBottom))
        context.addArc(tangent1End: CGPoint(x: backLeft, y: backBottom), tangent2End: CGPoint(x: backLeft, y: backTop), radius: backCornerRadius)
        context.addArc(tangent1End: CGPoint(x: backLeft, y: backTop), tangent2End: CGPoint(x: topJoinX, y: backTop), radius: backCornerRadius)
        context.addArc(tangent1End: CGPoint(x: topJoinX, y: backTop), tangent2End: CGPoint(x: mouthX, y: mouthTop), radius: topJoinRadius)
        context.addArc(tangent1End: CGPoint(x: mouthX, y: mouthTop), tangent2End: middle, radius: mouthCornerRadius)
        context.closePath()
        context.setLineWidth(lineWidth)
        context.setLineJoin(.round)
        context.strokePath()
    }

    /// In the reference: #c0c5cc on white (a post's footer, before the count). Fit: 0.18 of 255 on average, at most
    /// 8 off.
    private static func drawViews(in context: CGContext) {
        let center = CGPoint(x: 12.0, y: 12.0)
        // The eye: two arcs through its corners, `halfWidth` either side of the centre, and its top and bottom,
        // `halfHeight` above and below it; then grown by `rounding` all round, which rounds the corners.
        let halfWidth: CGFloat = 6.5
        let halfHeight: CGFloat = 4.4
        let rounding: CGFloat = 0.5
        // The iris: a ring, a round hole with the pupil in it.
        let holeRadius: CGFloat = 3.5
        let pupilRadius: CGFloat = 1.5

        let arcRadius = (halfWidth * halfWidth + halfHeight * halfHeight) / (halfHeight * 2.0)
        let arcHalfAngle = asin(halfWidth / arcRadius)
        context.move(to: CGPoint(x: center.x - halfWidth, y: center.y))
        context.addArc(center: CGPoint(x: center.x, y: center.y - halfHeight + arcRadius), radius: arcRadius, startAngle: -CGFloat.pi / 2.0 - arcHalfAngle, endAngle: -CGFloat.pi / 2.0 + arcHalfAngle, clockwise: false)
        context.addArc(center: CGPoint(x: center.x, y: center.y + halfHeight - arcRadius), radius: arcRadius, startAngle: CGFloat.pi / 2.0 - arcHalfAngle, endAngle: CGFloat.pi / 2.0 + arcHalfAngle, clockwise: false)
        context.closePath()
        context.setLineWidth(rounding * 2.0)
        context.setLineJoin(.round)
        context.drawPath(using: .fillStroke)

        context.setBlendMode(.clear)
        ProfileIcon2k17.addCircle(context, center: center, radius: holeRadius)
        context.fillPath()
        context.setBlendMode(.normal)
        ProfileIcon2k17.addCircle(context, center: center, radius: pupilRadius)
        context.fillPath()
    }

    /// In the reference: white over the tile's photo, the square centred on the tile (100 pt wide) 30 pt from its top.
    /// Fit: 0.25 of 255 on average, at most 11 off (over the photo, interpolated across each row under the glyph).
    private static func drawStoryTile(in context: CGContext) {
        // The square fills the image, its corners rounded by 5 pt; the ring cut out of it is 2 pt wide, 4 pt to 6 pt from
        // its centre.
        let size = ProfileIcon2k17.storyTileSize
        let cornerRadius: CGFloat = 5.0
        let ringInnerRadius: CGFloat = 4.0
        let ringOuterRadius: CGFloat = 6.0

        let center = CGPoint(x: size / 2.0, y: size / 2.0)
        context.addPath(CGPath(roundedRect: CGRect(x: 0.0, y: 0.0, width: size, height: size), cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
        context.fillPath()
        context.setBlendMode(.clear)
        ProfileIcon2k17.addCircle(context, center: center, radius: ringOuterRadius)
        ProfileIcon2k17.addCircle(context, center: center, radius: ringInnerRadius)
        context.fillPath(using: .evenOdd)
        context.setBlendMode(.normal)
    }

    /// In the reference: #abafb3 on white (the details screen's contacts, the square 16 pt from the row's left). Fit:
    /// 0.03 of 255 on average, at most 1 off.
    private static func drawHouse(in context: CGContext) {
        let centerX: CGFloat = 12.0
        // The roof: a triangle from its top down to the eaves, 20 pt wide.
        let roofTop: CGFloat = 3.5
        let eavesY: CGFloat = 12.5
        let eavesHalfWidth: CGFloat = 10.0
        // The walls under it, 14 pt wide, and the door cut out of them, 4 pt wide and 6 pt tall.
        let wallsHalfWidth: CGFloat = 7.0
        let bottom: CGFloat = 20.5
        let doorHalfWidth: CGFloat = 2.0
        let doorTop: CGFloat = 14.5

        context.move(to: CGPoint(x: centerX, y: roofTop))
        context.addLine(to: CGPoint(x: centerX + eavesHalfWidth, y: eavesY))
        context.addLine(to: CGPoint(x: centerX - eavesHalfWidth, y: eavesY))
        context.closePath()
        context.addRect(CGRect(x: centerX - wallsHalfWidth, y: eavesY, width: wallsHalfWidth * 2.0, height: bottom - eavesY))
        context.fillPath()
        context.setBlendMode(.clear)
        context.fill(CGRect(x: centerX - doorHalfWidth, y: doorTop, width: doorHalfWidth * 2.0, height: bottom - doorTop))
        context.setBlendMode(.normal)
    }

    /// Not the reference's: an "@" in the house's box and weight, for the username row, where it had its logo.
    private static func drawAt(in context: CGContext) {
        // A 2 pt stroke with round caps (the house's door frame is as thick); points along the middle of the stroke.
        // The "a": a circle round the centre, its stem down its right side from its top to its middle; there a half
        // circle under it turns the stroke up into the outer circle's right end, which runs round the top and the left
        // and stops at its lower right. The outer edge is 17 pt across, as the house is tall.
        let lineWidth: CGFloat = 2.0
        let center = CGPoint(x: 12.0, y: 12.0)
        let innerRadius: CGFloat = 3.25
        let outerRadius: CGFloat = 7.5
        let outerEndAngle: CGFloat = CGFloat.pi / 4.0

        let stemX = center.x + innerRadius
        let turnRadius = (outerRadius - innerRadius) / 2.0
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        ProfileIcon2k17.addCircle(context, center: center, radius: innerRadius)
        context.strokePath()
        context.move(to: CGPoint(x: stemX, y: center.y - innerRadius))
        context.addLine(to: CGPoint(x: stemX, y: center.y))
        context.addArc(center: CGPoint(x: stemX + turnRadius, y: center.y), radius: turnRadius, startAngle: CGFloat.pi, endAngle: 0.0, clockwise: true)
        context.addArc(center: center, radius: outerRadius, startAngle: 0.0, endAngle: outerEndAngle - CGFloat.pi * 2.0, clockwise: true)
        context.strokePath()
    }
}

private struct ProfileIcon2k17CacheKey: Hashable {
    let icon: ProfileIcon2k17
    let color: UInt32
}

/// Drawn glyphs, per glyph and colour (a few dozen at most: fourteen glyphs in two or three colours per theme). Main
/// thread only.
private var profileIcon2k17Cache: [ProfileIcon2k17CacheKey: UIImage] = [:]
