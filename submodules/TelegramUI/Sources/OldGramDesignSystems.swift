import Foundation
import UIKit
import Display
import OldGramDesignSystemCore
import DesignSystem2k17
import DesignSystem2k14

// OldGram: the only place in the app that knows both design systems. They never import each other: their
// BUILD files let only TelegramUI depend on them. See submodules/OldGram/README.md.
func oldGramDesignSystemEntry(_ designSystem: OldGramDesignSystem) -> OldGramDesignSystemEntry {
    switch designSystem {
    case .y2k17:
        return DesignSystem2k17Entry()
    case .y2k14:
        return DesignSystem2k14Entry()
    }
}

// OldGram: the fade the app used for its main interface on launch, now shared with the design system picker.
func oldGramFadeIn(layer: CALayer) {
    layer.allowsGroupOpacity = true
    layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.16, completion: { [weak layer] _ in
        if let layer = layer {
            layer.allowsGroupOpacity = false
        }
    })
}
