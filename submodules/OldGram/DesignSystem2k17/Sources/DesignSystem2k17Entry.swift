import Foundation
import Display
import AccountContext
import OldGramDesignSystemCore

// OldGram: the entry of the 2к17 design system. Nothing in this module may use DesignSystem2k14.
public final class DesignSystem2k17Entry: OldGramDesignSystemEntry {
    public init() {
    }

    public var designSystem: OldGramDesignSystem {
        return .y2k17
    }

    public func makeRootController(context: AccountContext) -> ContainableController? {
        // The 2к17 screens are not written yet: the standard Telegram interface is shown.
        return nil
    }
}
