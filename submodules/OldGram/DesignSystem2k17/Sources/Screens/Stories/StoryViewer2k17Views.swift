import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode

// OldGram: the card of the 2к17 story viewer (StoryViewer2k17Screen), drawn like the reference app's of 2018: the
// story's picture (StoryViewer2k17MediaView) with rounded corners; over its top the progress segments
// (StoryViewer2k17ProgressView), the author's round avatar, name and date, the ✕; over its bottom the caption, the pill
// «Сообщение…» field (a reply to the author) and two round buttons, the megaphone (share) and «•••»
// (StoryViewer2k17CircleButton); in the middle the spinner over a story not in yet, or the message for a story the
// viewer cannot show or that did not load in time (with «Открыть в Telegram»), or for stories that did not load at all.
// The glyphs are drawn in code after the reference's screenshots (StoryViewer2k17Glyph). Every number and colour is
// Tokens2k17.Stories'.

/// What the card shows for the story on screen.
struct StoryViewer2k17CardModel: Equatable {
    let author: EnginePeer
    let name: String
    let date: String
    let caption: String
    /// The progress: how many segments, which one is running.
    let segmentCount: Int
    let segmentIndex: Int
    let kind: StoryViewer2k17MediaKind
    /// The field (a reply to a person who is not the account), the megaphone (a shareable story), «•••».
    let canReply: Bool
    let canShare: Bool
    let hasMenu: Bool
    /// The avatar and the name open the author's page.
    let authorOpensPage: Bool
}

/// The glyphs of the card, white by default, drawn after the reference's 2x screenshots (points, y going down).
enum StoryViewer2k17Glyph {
    private static var cache: [String: UIImage] = [:]

    private static func image(key: String, size: CGSize, color: UIColor, draw: (CGContext) -> Void) -> UIImage {
        let cacheKey = "\(key)-\(color.argb)"
        if let image = StoryViewer2k17Glyph.cache[cacheKey] {
            return image
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreenScale
        format.opaque = false
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            let context = rendererContext.cgContext
            context.setFillColor(color.cgColor)
            context.setStrokeColor(color.cgColor)
            draw(context)
        }
        StoryViewer2k17Glyph.cache[cacheKey] = image
        return image
    }

    /// The ✕: two flat-ended strokes crossing at the image's centre.
    static func close(color: UIColor) -> UIImage {
        let arm = Tokens2k17.Stories.closeArm
        let lineWidth = Tokens2k17.Stories.closeLineWidth
        let side = ceil((arm + lineWidth) * 2.0)
        return StoryViewer2k17Glyph.image(key: "close", size: CGSize(width: side, height: side), color: color, draw: { context in
            let center = CGPoint(x: side * 0.5, y: side * 0.5)
            context.setLineWidth(lineWidth)
            context.setLineCap(.butt)
            context.move(to: CGPoint(x: center.x - arm, y: center.y - arm))
            context.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm))
            context.move(to: CGPoint(x: center.x + arm, y: center.y - arm))
            context.addLine(to: CGPoint(x: center.x - arm, y: center.y + arm))
            context.strokePath()
        })
    }

    /// The megaphone, in a Tokens2k17.Stories.megaphoneSize square: the body (a box rounded on the left), the horn
    /// widening to the right with a rounded mouth, and the handle under the body. Traced from tk_story.png (25 x 26 px
    /// of ink at 576, 1256): the body 1263 … 1275 px, the horn's mouth 1256.5 … 1281.5 px at 599 … 601 px, the handle
    /// 582 … 588 px down to 1282 px.
    static func megaphone(color: UIColor) -> UIImage {
        let side = Tokens2k17.Stories.megaphoneSize
        return StoryViewer2k17Glyph.image(key: "megaphone", size: CGSize(width: side, height: side), color: color, draw: { context in
            context.scaleBy(x: side / 13.0, y: side / 13.0)
            // The body.
            context.addPath(UIBezierPath(roundedRect: CGRect(x: 0.0, y: 3.5, width: 8.0, height: 6.0), byRoundingCorners: [.topLeft, .bottomLeft], cornerRadii: CGSize(width: 1.6, height: 1.6)).cgPath)
            context.fillPath()
            // The horn, its mouth rounded at both ends.
            let horn = UIBezierPath()
            horn.move(to: CGPoint(x: 6.5, y: 3.5))
            horn.addLine(to: CGPoint(x: 11.4, y: 0.45))
            horn.addQuadCurve(to: CGPoint(x: 12.5, y: 1.0), controlPoint: CGPoint(x: 12.5, y: -0.1))
            horn.addLine(to: CGPoint(x: 12.5, y: 12.0))
            horn.addQuadCurve(to: CGPoint(x: 11.4, y: 12.55), controlPoint: CGPoint(x: 12.5, y: 13.1))
            horn.addLine(to: CGPoint(x: 6.5, y: 9.5))
            horn.close()
            context.addPath(horn.cgPath)
            context.fillPath()
            // The handle, leaning a little to the right.
            let handle = UIBezierPath()
            handle.move(to: CGPoint(x: 2.9, y: 9.3))
            handle.addLine(to: CGPoint(x: 5.9, y: 9.3))
            handle.addLine(to: CGPoint(x: 5.7, y: 12.3))
            handle.addQuadCurve(to: CGPoint(x: 4.4, y: 12.9), controlPoint: CGPoint(x: 5.5, y: 13.2))
            handle.addLine(to: CGPoint(x: 2.9, y: 9.3))
            handle.close()
            context.addPath(handle.cgPath)
            context.fillPath()
        })
    }

    /// «•••»: three dots in a row, centred.
    static func dots(color: UIColor) -> UIImage {
        let diameter = Tokens2k17.Stories.dotDiameter
        let spacing = Tokens2k17.Stories.dotSpacing
        let size = CGSize(width: ceil(spacing * 2.0 + diameter + 1.0), height: ceil(diameter + 1.0))
        return StoryViewer2k17Glyph.image(key: "dots", size: size, color: color, draw: { context in
            let centerY = size.height * 0.5
            let centerX = size.width * 0.5
            for index in -1 ... 1 {
                let x = centerX + CGFloat(index) * spacing
                context.fillEllipse(in: CGRect(x: x - diameter * 0.5, y: centerY - diameter * 0.5, width: diameter, height: diameter))
            }
        })
    }
}

/// The progress segments: one per story, the ones before the current filled, the current filling to `progress`. Above
/// Tokens2k17.Stories.progressMaxSegments a single track, filled as far as the story shown.
final class StoryViewer2k17ProgressView: UIView {
    private var trackLayers: [CALayer] = []
    private var fillLayers: [CALayer] = []
    private var count: Int = 0
    private var index: Int = 0
    private var progress: CGFloat = 0.0
    private var colors: Tokens2k17.Stories.Colors?

    override init(frame: CGRect) {
        super.init(frame: frame)

        self.isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(count: Int, index: Int, progress: CGFloat, colors: Tokens2k17.Stories.Colors) {
        let count = max(1, count)
        let colorsChanged = self.colors?.progressTrack != colors.progressTrack || self.colors?.progressFill != colors.progressFill
        self.colors = colors
        if self.count != count || colorsChanged {
            self.count = count
            let layerCount = count > Tokens2k17.Stories.progressMaxSegments ? 1 : count
            for layer in self.trackLayers + self.fillLayers {
                layer.removeFromSuperlayer()
            }
            self.trackLayers = []
            self.fillLayers = []
            for _ in 0 ..< layerCount {
                let track = CALayer()
                track.backgroundColor = colors.progressTrack.cgColor
                track.cornerRadius = Tokens2k17.Stories.progressHeight * 0.5
                track.masksToBounds = true
                let fill = CALayer()
                fill.backgroundColor = colors.progressFill.cgColor
                fill.anchorPoint = CGPoint()
                track.addSublayer(fill)
                self.layer.addSublayer(track)
                self.trackLayers.append(track)
                self.fillLayers.append(fill)
            }
        }
        self.index = max(0, min(count - 1, index))
        self.progress = max(0.0, min(1.0, progress))
        self.layoutSegments()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.layoutSegments()
    }

    private func layoutSegments() {
        let size = self.bounds.size
        let height = Tokens2k17.Stories.progressHeight
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if self.trackLayers.count == 1 && self.count > 1 {
            // One track for many stories.
            let track = self.trackLayers[0]
            track.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: height)
            let fraction = (CGFloat(self.index) + self.progress) / CGFloat(self.count)
            self.fillLayers[0].frame = CGRect(x: 0.0, y: 0.0, width: floorToScreenPixels(size.width * fraction), height: height)
        } else {
            let spacing = Tokens2k17.Stories.progressSpacing
            let count = CGFloat(self.trackLayers.count)
            let width = max(0.0, (size.width - spacing * (count - 1.0)) / count)
            for (i, track) in self.trackLayers.enumerated() {
                let x = (width + spacing) * CGFloat(i)
                track.frame = CGRect(x: floorToScreenPixels(x), y: 0.0, width: floorToScreenPixels(x + width) - floorToScreenPixels(x), height: height)
                let fraction: CGFloat
                if i < self.index {
                    fraction = 1.0
                } else if i == self.index {
                    fraction = self.progress
                } else {
                    fraction = 0.0
                }
                self.fillLayers[i].frame = CGRect(x: 0.0, y: 0.0, width: track.bounds.width * fraction, height: height)
            }
        }
        CATransaction.commit()
    }
}

/// A round outlined button of the bottom bar with its glyph in the middle.
final class StoryViewer2k17CircleButton: UIButton {
    private let glyphView: UIImageView
    var glyphOffset: CGPoint = CGPoint() {
        didSet {
            self.setNeedsLayout()
        }
    }

    override init(frame: CGRect) {
        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.borderWidth = Tokens2k17.Stories.outlineWidth
        self.addSubview(self.glyphView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(glyph: UIImage, outline: UIColor) {
        self.glyphView.image = glyph
        self.layer.borderColor = outline.cgColor
        self.setNeedsLayout()
    }

    override var isHighlighted: Bool {
        didSet {
            self.alpha = self.isHighlighted ? 0.5 : 1.0
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.layer.cornerRadius = self.bounds.height * 0.5
        let glyphSize = self.glyphView.image?.size ?? CGSize()
        self.glyphView.frame = CGRect(x: floorToScreenPixels((self.bounds.width - glyphSize.width) * 0.5 + self.glyphOffset.x), y: floorToScreenPixels((self.bounds.height - glyphSize.height) * 0.5 + self.glyphOffset.y), width: glyphSize.width, height: glyphSize.height)
    }
}

/// The pill reply field: an outline and the text field inside it.
final class StoryViewer2k17FieldView: UIView, UITextFieldDelegate {
    let textField: UITextField
    /// Return pressed with some text.
    var send: ((String) -> Void)?

    override init(frame: CGRect) {
        self.textField = UITextField()
        self.textField.font = Tokens2k17.Stories.fieldFont
        self.textField.keyboardAppearance = .dark
        self.textField.returnKeyType = .send
        self.textField.enablesReturnKeyAutomatically = true
        self.textField.autocorrectionType = .default
        self.textField.contentVerticalAlignment = .center

        super.init(frame: frame)

        self.layer.borderWidth = Tokens2k17.Stories.outlineWidth
        self.textField.delegate = self
        self.addSubview(self.textField)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(placeholder: String, colors: Tokens2k17.Stories.Colors) {
        self.layer.borderColor = colors.outline.cgColor
        self.textField.textColor = colors.fieldText
        self.textField.tintColor = colors.fieldText
        self.textField.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.font: Tokens2k17.Stories.fieldFont, .foregroundColor: colors.fieldPlaceholder])
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        self.layer.cornerRadius = self.bounds.height * 0.5
        let inset = Tokens2k17.Stories.fieldTextInset
        self.textField.frame = CGRect(x: inset, y: 0.0, width: max(0.0, self.bounds.width - inset * 2.0), height: self.bounds.height)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let text = textField.text ?? ""
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.send?(text)
        }
        return false
    }
}

/// The author: the avatar, the name and the date; pressable when it opens the author's page.
private final class StoryViewer2k17AuthorView: UIControl {
    let avatarNode: AvatarNode
    let nameLabel: UILabel
    let dateLabel: UILabel

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 13.0))
        self.avatarNode.isUserInteractionEnabled = false
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Stories.nameFont
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.Stories.dateFont
        self.dateLabel.lineBreakMode = .byTruncatingTail

        super.init(frame: frame)

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.nameLabel)
        self.addSubview(self.dateLabel)
        self.isAccessibilityElement = true
        self.accessibilityTraits = .staticText
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            self.alpha = self.isHighlighted ? 0.6 : 1.0
        }
    }

    /// Lays the author out in the card's coordinates (this view starts at the card's left edge, `top` down).
    func layout(width: CGFloat, top: CGFloat) {
        let avatarSize = Tokens2k17.Stories.avatarSize
        self.avatarNode.frame = CGRect(x: Tokens2k17.Stories.avatarLeft, y: Tokens2k17.Stories.avatarCenterY - avatarSize * 0.5 - top, width: avatarSize, height: avatarSize)
        let textLeft = Tokens2k17.Stories.textLeft
        let textWidth = max(0.0, width - textLeft)
        let nameFont = Tokens2k17.Stories.nameFont
        let nameHeight = ceil(nameFont.lineHeight)
        self.nameLabel.frame = CGRect(x: textLeft, y: Tokens2k17.Stories.nameBaseline - nameFont.ascender - top, width: textWidth, height: nameHeight)
        let dateFont = Tokens2k17.Stories.dateFont
        let dateHeight = ceil(dateFont.lineHeight)
        self.dateLabel.frame = CGRect(x: textLeft, y: Tokens2k17.Stories.dateBaseline - dateFont.ascender - top, width: textWidth, height: dateHeight)
    }
}

/// The story's card: its picture and everything over it. The screen sets its frame and calls `layout`; the gestures on
/// the card are the screen's.
final class StoryViewer2k17CardView: UIView {
    let mediaView: StoryViewer2k17MediaView
    private let placeholderView: UIView
    private let topShade: CAGradientLayer
    private let bottomShade: CAGradientLayer
    private let dimView: UIView
    /// Everything over the picture, faded as one in the transitions.
    let overlayView: UIView
    private let progressView: StoryViewer2k17ProgressView
    private let authorView: StoryViewer2k17AuthorView
    private let closeButton: UIButton
    private let captionLabel: UILabel
    let fieldView: StoryViewer2k17FieldView
    private let shareButton: StoryViewer2k17CircleButton
    private let moreButton: StoryViewer2k17CircleButton
    private let spinner: UIActivityIndicatorView
    private let unsupportedLabel: UILabel
    private let unsupportedButton: UIButton

    private let context: AccountContext
    private var model: StoryViewer2k17CardModel?
    private var colors: Tokens2k17.Stories.Colors
    private var theme: PresentationTheme
    private var strings: StoryViewer2k17Strings
    private var isEditing: Bool = false
    private var spinnerTimer: SwiftSignalKit.Timer?
    /// The viewer's stories did not load in time.
    private var showsStoriesFailure: Bool = false

    var closePressed: (() -> Void)?
    var sharePressed: (() -> Void)?
    var morePressed: (() -> Void)?
    var authorPressed: (() -> Void)?
    var openInTelegramPressed: (() -> Void)?
    var dimPressed: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: StoryViewer2k17Strings, colors: Tokens2k17.Stories.Colors) {
        self.context = context
        self.theme = presentationData.theme
        self.strings = strings
        self.colors = colors

        self.mediaView = StoryViewer2k17MediaView(context: context)
        self.placeholderView = UIView()
        self.placeholderView.isUserInteractionEnabled = false

        self.topShade = CAGradientLayer()
        self.bottomShade = CAGradientLayer()
        let alpha = Tokens2k17.Stories.shadeAlpha
        self.topShade.colors = [UIColor(white: 0.0, alpha: alpha).cgColor, UIColor(white: 0.0, alpha: 0.0).cgColor]
        self.bottomShade.colors = [UIColor(white: 0.0, alpha: 0.0).cgColor, UIColor(white: 0.0, alpha: alpha).cgColor]

        self.dimView = UIView()
        self.dimView.alpha = 0.0

        self.overlayView = UIView()
        self.progressView = StoryViewer2k17ProgressView()
        self.authorView = StoryViewer2k17AuthorView()
        self.closeButton = UIButton(type: .custom)
        self.captionLabel = UILabel()
        self.captionLabel.font = Tokens2k17.Stories.captionFont
        self.captionLabel.numberOfLines = Tokens2k17.Stories.captionMaxLines
        self.captionLabel.lineBreakMode = .byTruncatingTail
        self.captionLabel.isUserInteractionEnabled = false
        self.fieldView = StoryViewer2k17FieldView()
        self.shareButton = StoryViewer2k17CircleButton()
        self.shareButton.glyphOffset = CGPoint(x: Tokens2k17.Stories.megaphoneOffsetX, y: 0.0)
        self.moreButton = StoryViewer2k17CircleButton()
        self.spinner = UIActivityIndicatorView(style: .large)
        self.spinner.color = .white
        self.spinner.hidesWhenStopped = true
        self.unsupportedLabel = UILabel()
        self.unsupportedLabel.font = Tokens2k17.Stories.unsupportedFont
        self.unsupportedLabel.numberOfLines = 0
        self.unsupportedLabel.textAlignment = .center
        self.unsupportedButton = UIButton(type: .custom)
        self.unsupportedButton.titleLabel?.font = Tokens2k17.Stories.unsupportedButtonFont

        super.init(frame: CGRect())

        self.clipsToBounds = true
        self.layer.cornerRadius = Tokens2k17.Stories.cardCornerRadius
        if #available(iOS 13.0, *) {
            self.layer.cornerCurve = .continuous
        }

        self.addSubview(self.placeholderView)
        self.addSubview(self.mediaView)
        self.addSubview(self.overlayView)
        self.overlayView.layer.addSublayer(self.topShade)
        self.overlayView.layer.addSublayer(self.bottomShade)
        self.overlayView.addSubview(self.unsupportedLabel)
        self.overlayView.addSubview(self.unsupportedButton)
        self.overlayView.addSubview(self.spinner)
        self.overlayView.addSubview(self.dimView)
        self.overlayView.addSubview(self.progressView)
        self.overlayView.addSubview(self.authorView)
        self.overlayView.addSubview(self.closeButton)
        self.overlayView.addSubview(self.captionLabel)
        self.overlayView.addSubview(self.fieldView)
        self.overlayView.addSubview(self.shareButton)
        self.overlayView.addSubview(self.moreButton)

        self.closeButton.addTarget(self, action: #selector(self.closeButtonPressed), for: .touchUpInside)
        self.shareButton.addTarget(self, action: #selector(self.shareButtonPressed), for: .touchUpInside)
        self.moreButton.addTarget(self, action: #selector(self.moreButtonPressed), for: .touchUpInside)
        self.authorView.addTarget(self, action: #selector(self.authorViewPressed), for: .touchUpInside)
        self.unsupportedButton.addTarget(self, action: #selector(self.unsupportedButtonPressed), for: .touchUpInside)
        self.dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.dimTapped)))

        self.applyAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.spinnerTimer?.invalidate()
    }

    func update(presentationData: PresentationData, strings: StoryViewer2k17Strings, colors: Tokens2k17.Stories.Colors) {
        self.theme = presentationData.theme
        self.strings = strings
        self.colors = colors
        self.applyAppearance()
        if let model = self.model {
            self.model = nil
            self.update(model: model)
        } else {
            self.updateNotice()
        }
    }

    private func applyAppearance() {
        let colors = self.colors
        self.backgroundColor = colors.cardPlaceholder
        self.placeholderView.backgroundColor = colors.cardPlaceholder
        self.dimView.backgroundColor = colors.keyboardDim
        self.authorView.nameLabel.textColor = colors.name
        self.authorView.dateLabel.textColor = colors.date
        self.closeButton.setImage(StoryViewer2k17Glyph.close(color: colors.close), for: .normal)
        self.closeButton.accessibilityLabel = self.strings.close
        self.captionLabel.textColor = colors.caption
        self.fieldView.update(placeholder: self.strings.messagePlaceholder, colors: colors)
        self.shareButton.update(glyph: StoryViewer2k17Glyph.megaphone(color: colors.glyph), outline: colors.outline)
        self.shareButton.accessibilityLabel = self.strings.share
        self.moreButton.update(glyph: StoryViewer2k17Glyph.dots(color: colors.glyph), outline: colors.outline)
        self.moreButton.accessibilityLabel = self.strings.more
        self.unsupportedLabel.textColor = colors.unsupportedText
        self.unsupportedButton.backgroundColor = colors.unsupportedButtonBackground
        self.unsupportedButton.setTitleColor(colors.unsupportedButtonText, for: .normal)
        self.unsupportedButton.setTitle(self.strings.openInTelegram, for: .normal)
        self.unsupportedButton.layer.cornerRadius = Tokens2k17.Stories.unsupportedButtonHeight * 0.5
    }

    /// Shows the story's texts and buttons; the picture is the media view's (the screen updates it).
    func update(model: StoryViewer2k17CardModel) {
        let previous = self.model
        self.model = model
        if previous?.author != model.author {
            let avatarSize = Tokens2k17.Stories.avatarSize
            self.authorView.avatarNode.setPeer(context: self.context, theme: self.theme, peer: model.author, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
        }
        self.authorView.nameLabel.text = model.name
        self.authorView.dateLabel.text = model.date
        self.authorView.accessibilityLabel = model.name + ", " + model.date
        self.authorView.isUserInteractionEnabled = model.authorOpensPage
        self.authorView.accessibilityTraits = model.authorOpensPage ? .button : .staticText
        self.captionLabel.text = model.caption
        self.updateNotice()
        self.progressView.accessibilityLabel = self.strings.position(model.segmentIndex, of: model.segmentCount)
        if !model.canReply && self.fieldView.textField.isFirstResponder {
            self.fieldView.textField.resignFirstResponder()
        }
        if previous?.author.id != model.author.id || previous?.canReply != model.canReply {
            self.fieldView.textField.text = nil
        }
        self.setNeedsLayout()
    }

    /// The message over the card: why the story is not shown (a live stream, a kind the viewer does not know, a story
    /// that did not load in time), or that the stories themselves did not load (`showsStoriesFailure`, before any
    /// story is known).
    private func updateNotice() {
        if self.model == nil && self.showsStoriesFailure {
            self.unsupportedLabel.text = self.strings.storiesLoadFailed
            return
        }
        switch self.model?.kind {
        case .liveStream:
            self.unsupportedLabel.text = self.strings.liveStream
        case .unsupported:
            self.unsupportedLabel.text = self.strings.unsupported
        case .failed:
            self.unsupportedLabel.text = self.strings.loadFailed
        case .photo, .video, .none:
            self.unsupportedLabel.text = nil
        }
    }

    /// The stories did not load in time (no story known): the card says so, without the button.
    func setStoriesFailure(_ failed: Bool) {
        if self.showsStoriesFailure == failed {
            return
        }
        self.showsStoriesFailure = failed
        self.updateNotice()
        self.setNeedsLayout()
    }

    /// The progress: segment `index` of `count` filled to `progress`.
    func updateProgress(count: Int, index: Int, progress: CGFloat) {
        self.progressView.update(count: count, index: index, progress: progress, colors: self.colors)
    }

    /// The spinner over a story that is not in yet, after Tokens2k17.Stories.spinnerDelay.
    func setLoading(_ loading: Bool) {
        if loading {
            if self.spinner.isAnimating || self.spinnerTimer != nil {
                return
            }
            let timer = SwiftSignalKit.Timer(timeout: Tokens2k17.Stories.spinnerDelay, repeat: false, completion: { [weak self] in
                guard let self else {
                    return
                }
                self.spinnerTimer = nil
                self.spinner.startAnimating()
            }, queue: Queue.mainQueue())
            self.spinnerTimer = timer
            timer.start()
        } else {
            self.spinnerTimer?.invalidate()
            self.spinnerTimer = nil
            self.spinner.stopAnimating()
        }
    }

    /// The reply field's keyboard is up: the card dims, the buttons and the caption give way to the field.
    func setEditing(_ editing: Bool) {
        if self.isEditing == editing {
            return
        }
        self.isEditing = editing
        self.dimView.alpha = editing ? 1.0 : 0.0
    }

    /// Lays the card out at `size`, the bottom bar's bottom at `barBottom` (in the card's coordinates: above the
    /// keyboard while it is up).
    func layout(size: CGSize, barBottom: CGFloat) {
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.placeholderView.frame = bounds
        self.mediaView.frame = bounds
        self.overlayView.frame = bounds
        self.dimView.frame = bounds

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.topShade.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: Tokens2k17.Stories.topShadeHeight)
        let bottomShadeHeight = Tokens2k17.Stories.bottomShadeHeight
        self.bottomShade.frame = CGRect(x: 0.0, y: size.height - bottomShadeHeight, width: size.width, height: bottomShadeHeight)
        CATransaction.commit()

        let sideInset = Tokens2k17.Stories.progressSideInset
        self.progressView.frame = CGRect(x: sideInset, y: Tokens2k17.Stories.progressTop, width: max(0.0, size.width - sideInset * 2.0), height: Tokens2k17.Stories.progressHeight)

        let authorTop = Tokens2k17.Stories.progressTop + Tokens2k17.Stories.progressHeight + 4.0
        let authorWidth = max(0.0, size.width - Tokens2k17.Stories.textRightInset)
        let authorHeight = Tokens2k17.Stories.avatarCenterY * 2.0 - authorTop
        self.authorView.frame = CGRect(x: 0.0, y: authorTop, width: authorWidth, height: authorHeight)
        self.authorView.layout(width: authorWidth, top: authorTop)

        let closeHit = Tokens2k17.Stories.closeHitSize
        let closeCenter = CGPoint(x: size.width - Tokens2k17.Stories.closeCenterRightInset, y: Tokens2k17.Stories.closeCenterY)
        self.closeButton.frame = CGRect(x: closeCenter.x - closeHit * 0.5, y: closeCenter.y - closeHit * 0.5, width: closeHit, height: closeHit)

        // The bottom bar from the right: «•••», the megaphone, then the field over the rest.
        let model = self.model
        let barHeight = Tokens2k17.Stories.barHeight
        let barTop = barBottom - barHeight
        let barInset = Tokens2k17.Stories.barSideInset
        let spacing = Tokens2k17.Stories.barSpacing
        var right = size.width - barInset
        let showsButtons = !self.isEditing
        let hasMenu = model?.hasMenu ?? false
        let canShare = model?.canShare ?? false
        let canReply = model?.canReply ?? false
        self.moreButton.isHidden = !hasMenu
        self.shareButton.isHidden = !canShare
        self.moreButton.alpha = showsButtons ? 1.0 : 0.0
        self.shareButton.alpha = showsButtons ? 1.0 : 0.0
        if hasMenu {
            self.moreButton.frame = CGRect(x: right - barHeight, y: barTop, width: barHeight, height: barHeight)
            if showsButtons {
                right -= barHeight + spacing
            }
        }
        if canShare {
            self.shareButton.frame = CGRect(x: right - barHeight, y: barTop, width: barHeight, height: barHeight)
            if showsButtons {
                right -= barHeight + spacing
            }
        }
        if !showsButtons {
            right = size.width - barInset
        }
        self.fieldView.isHidden = !canReply
        self.fieldView.frame = CGRect(x: barInset, y: barTop, width: max(0.0, right - barInset), height: barHeight)

        let hasBar = canReply || canShare || hasMenu
        let captionInset = Tokens2k17.Stories.captionSideInset
        let captionWidth = max(0.0, size.width - captionInset * 2.0)
        let captionSize = self.captionLabel.sizeThatFits(CGSize(width: captionWidth, height: CGFloat.greatestFiniteMagnitude))
        let captionHeight = min(ceil(captionSize.height), ceil(Tokens2k17.Stories.captionFont.lineHeight * CGFloat(Tokens2k17.Stories.captionMaxLines)) + 1.0)
        let captionBottom = (hasBar ? barTop : barBottom) - Tokens2k17.Stories.captionSpacing
        self.captionLabel.frame = CGRect(x: captionInset, y: captionBottom - captionHeight, width: captionWidth, height: captionHeight)
        self.captionLabel.alpha = self.isEditing ? 0.0 : 1.0

        self.spinner.center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)

        let showsStoriesFailure = model == nil && self.showsStoriesFailure
        let isUnsupported = model?.kind == .unsupported || model?.kind == .liveStream || model?.kind == .failed || showsStoriesFailure
        self.unsupportedLabel.isHidden = !isUnsupported
        self.unsupportedButton.isHidden = !isUnsupported || showsStoriesFailure
        if isUnsupported {
            let labelWidth = max(0.0, size.width - 64.0)
            let labelSize = self.unsupportedLabel.sizeThatFits(CGSize(width: labelWidth, height: CGFloat.greatestFiniteMagnitude))
            let buttonHeight = showsStoriesFailure ? 0.0 : Tokens2k17.Stories.unsupportedButtonHeight
            let titleWidth = (self.strings.openInTelegram as NSString).size(withAttributes: [.font: Tokens2k17.Stories.unsupportedButtonFont]).width
            let buttonWidth = ceil(titleWidth) + 36.0
            let totalHeight = ceil(labelSize.height) + (showsStoriesFailure ? 0.0 : 16.0 + buttonHeight)
            let top = floorToScreenPixels((size.height - totalHeight) * 0.5)
            self.unsupportedLabel.frame = CGRect(x: floorToScreenPixels((size.width - labelWidth) * 0.5), y: top, width: labelWidth, height: ceil(labelSize.height))
            self.unsupportedButton.frame = CGRect(x: floorToScreenPixels((size.width - buttonWidth) * 0.5), y: top + ceil(labelSize.height) + 16.0, width: buttonWidth, height: buttonHeight)
        }
    }

    /// Whether a touch at `point` (in the card) is on one of its controls rather than on the story.
    func isControl(at point: CGPoint) -> Bool {
        guard let view = self.hitTest(point, with: nil) else {
            return false
        }
        var current: UIView? = view
        while let candidate = current, candidate !== self {
            if candidate is UIControl || candidate === self.dimView {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    @objc private func closeButtonPressed() {
        self.closePressed?()
    }

    @objc private func shareButtonPressed() {
        self.sharePressed?()
    }

    @objc private func moreButtonPressed() {
        self.morePressed?()
    }

    @objc private func authorViewPressed() {
        self.authorPressed?()
    }

    @objc private func unsupportedButtonPressed() {
        self.openInTelegramPressed?()
    }

    @objc private func dimTapped() {
        self.dimPressed?()
    }
}
