import Foundation
import Display
import TelegramCore
import AccountContext
import OldGramDesignSystemCore

// OldGram: the entry of the 2к14 design system. Nothing in this module may use DesignSystem2k17.
public final class DesignSystem2k14Entry: OldGramDesignSystemEntry {
    public init() {
    }

    public var designSystem: OldGramDesignSystem {
        return .y2k14
    }

    public func makeRootController(context: AccountContext) -> ContainableController? {
        // The 2к14 screens are not written yet: the standard Telegram interface is shown.
        return nil
    }

    public func makeRootTabs(context: AccountContext, chatListController: ViewController, settingsController: ViewController) -> OldGramRootTabs? {
        // 2к14 keeps Telegram's tabs and bar for now.
        return nil
    }

    public func makePeerProfile(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, openTelegramProfile: @escaping OldGramOpenTelegramProfile) -> ViewController? {
        // 2к14 has no page of a person yet: Telegram's profile opens.
        return nil
    }
}
