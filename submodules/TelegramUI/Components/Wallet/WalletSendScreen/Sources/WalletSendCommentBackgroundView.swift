import UIKit
import Display
import TelegramPresentationData
import GlassBackgroundComponent

public final class WalletSendCommentBackgroundView: UIView {
    private struct Parameters: Equatable {
        let size: CGSize
        let scale: CGFloat
        let maxCornerRadius: CGFloat
        let minCornerRadius: CGFloat
        let incoming: Bool
        let hasTail: Bool
        // OldGram: no liquid glass: the flat bubble's one colour (`generateImage`).
        let fillColor: UIColor
    }

    private let imageView = UIImageView()
    private let glassHighlightRecognizer = GlassHighlightGestureRecognizer(target: nil, action: nil)
    private var parameters: Parameters?

    override public var isUserInteractionEnabled: Bool {
        didSet {
            self.glassHighlightRecognizer.isEnabled = self.isUserInteractionEnabled
            if !self.isUserInteractionEnabled {
                self.layer.removeAnimation(forKey: "sublayerTransform")
                self.layer.sublayerTransform = CATransform3DIdentity
            }
        }
    }

    override public init(frame: CGRect) {
        super.init(frame: frame)

        self.imageView.contentMode = .scaleToFill
        self.addSubview(self.imageView)
        self.addGestureRecognizer(self.glassHighlightRecognizer)
        self.isUserInteractionEnabled = false
    }

    required public init?(coder: NSCoder) {
        preconditionFailure()
    }

    public func update(size: CGSize, maxCornerRadius: CGFloat, minCornerRadius: CGFloat, theme: PresentationTheme, incoming: Bool = false, hasTail: Bool = true) {
        guard size.width > 0.0, size.height > 0.0 else { return }
        self.imageView.frame = CGRect(origin: .zero, size: size)
        // Keep the rounded ends and their glow fixed while the center stretches.
        // OldGram: no liquid glass: there is no glow any more; the padding only widens the fixed ends.
        let glowPadding = ceil(min(10.0, size.height * 0.24) * 2.0)
        let imageSize = CGSize(width: hasTail ? size.width : min(size.width, maxCornerRadius * 2.0 + glowPadding * 2.0 + 1.0), height: size.height)
        let parameters = Parameters(
            size: imageSize,
            scale: self.window?.screen.scale ?? UIScreen.main.scale,
            maxCornerRadius: maxCornerRadius,
            minCornerRadius: minCornerRadius,
            incoming: incoming,
            hasTail: hasTail,
            // OldGram: no liquid glass: the plate colour the send screen gives its own placeholders on the sheet.
            fillColor: Self.fillColor(theme: theme)
        )
        guard self.parameters != parameters else { return }
        if let image = Self.generateImage(parameters: parameters) {
            self.parameters = parameters
            if hasTail {
                self.imageView.image = image
            } else {
                let capWidth = max(0.0, (imageSize.width - 1.0) * 0.5)
                self.imageView.image = image.resizableImage(withCapInsets: UIEdgeInsets(top: 0.0, left: capWidth, bottom: 0.0, right: capWidth), resizingMode: .stretch)
            }
        }
    }

    /// OldGram: no liquid glass: the flat bubble's colour: the plate colour of the screen's own placeholders, the input
    /// field's in light themes and the modal blocks' in dark ones.
    /// OldGram: review fix: the tinted night themes give the modal blocks the sheet's own colour (the send screen's
    /// `modalPlainBackgroundColor`, the transaction sheet's `actionSheet.opaqueItemBackgroundColor`), where the bubble
    /// vanished (the glass bubble kept its rim there); there it takes the input field's colour, which differs from it.
    private static func fillColor(theme: PresentationTheme) -> UIColor {
        if !theme.overallDarkAppearance {
            return theme.list.itemInputField.backgroundColor
        }
        let plateColor = theme.list.itemModalBlocksBackgroundColor
        if plateColor.argb == theme.list.modalPlainBackgroundColor.argb || plateColor.argb == theme.actionSheet.opaqueItemBackgroundColor.argb {
            return theme.list.itemInputField.backgroundColor
        }
        return plateColor
    }

    // OldGram: no liquid glass: a flat bubble (a capsule without the tail) in one theme colour, as the screen's own
    // plates are: no contour, no specular rim, no edge glow and no shaded fill.
    private static func generateImage(parameters: Parameters) -> UIImage? {
        let size = parameters.size
        let bounds = CGRect(origin: .zero, size: size)
        let shapeMask: UIImage?
        if parameters.hasTail {
            let bubble = messageBubbleImage(
                maxCornerRadius: parameters.maxCornerRadius,
                minCornerRadius: parameters.minCornerRadius,
                incoming: parameters.incoming,
                fillColor: .white,
                strokeColor: .clear,
                neighbors: .none,
                shadow: nil,
                wallpaper: .color(0),
                knockout: false,
                mask: true
            )
            shapeMask = Display.generateImage(size, scale: parameters.scale, rotatedContext: { _, context in
                context.clear(bounds)
                UIGraphicsPushContext(context)
                bubble.draw(in: bounds)
                UIGraphicsPopContext()
            })
        } else {
            shapeMask = Display.generateImage(size, scale: parameters.scale, rotatedContext: { _, context in
                context.clear(bounds)
                let cornerRadius = max(0.0, min(parameters.maxCornerRadius, min(size.width, size.height) * 0.5))
                context.addPath(CGPath(roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
                context.setFillColor(UIColor.white.cgColor)
                context.fillPath()
            })
        }
        guard let mask = shapeMask else { return nil }

        return Display.generateImage(size, scale: parameters.scale, rotatedContext: { _, context in
            context.clear(bounds)
            UIGraphicsPushContext(context)
            mask.draw(in: bounds)
            UIGraphicsPopContext()
            context.setBlendMode(.sourceIn)
            context.setFillColor(parameters.fillColor.cgColor)
            context.fill(bounds)
        })
    }
}
