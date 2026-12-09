import Foundation
import LiquidGlassShapes

/// The call status bar's look (the WaveLab prototype's defaults).
enum CallStatusBarWavesAppearance {
    /// Bottom to top.
    /// OldGram: no liquid glass: classic flat waves, the plain masked colors at their plain alphas: no rims, no
    /// refraction and no shadow under them. The shadow's blur, drop and the rim width stay as they were: they size the
    /// layer (`CallStatusBarWavesLayer.bottomOverflow`, the bar's overhang), and a zero blur would divide by zero in the
    /// shader even at no strength.
    static let appearance = LiquidGlassAppearance(
        layers: [
            LiquidGlassLayerStyle(alpha: 0.35, fill: 0.5, saturation: 0.0, matte: 0.0, rim: 0.0, refracts: false, plainAlpha: 0.35),
            LiquidGlassLayerStyle(alpha: 0.55, fill: 0.5, saturation: 0.0, matte: 0.0, rim: 0.0, refracts: false, plainAlpha: 0.55),
            LiquidGlassLayerStyle(alpha: 1.0, fill: 0.0, saturation: 1.0, matte: 0.3, rim: 0.0, refracts: false, plainAlpha: 1.0)
        ],
        shadowStrength: 0.0,
        shadowBlur: 6.0,
        shadowDrop: 2.0,
        rimWidth: 1.0,
        rimDarkAppearanceScale: 0.45,
        glassBand: 20.0,
        glassShift: 10.0
    )
}
