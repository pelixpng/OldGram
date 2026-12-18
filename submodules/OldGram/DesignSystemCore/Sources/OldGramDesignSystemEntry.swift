import Foundation
import Display
import TelegramCore
import AccountContext

// OldGram: a design system's own page of a person (2к17's page) opens in place of Telegram's profile, and may still
// need Telegram's (its tabs, its edit mode, what the page does not have): the app gives the page a way to open it.
/// Opens Telegram's own profile of `peer` in `mode`, bypassing the design system: the system is not asked for its page
/// again. It opens as `SharedAccountContext.pushPeerInfoController` opens a profile (with `source` and `push` as there):
/// a later profile open supersedes it while it is in flight.
public typealias OldGramOpenTelegramProfile = (_ peer: EnginePeer, _ mode: PeerInfoControllerMode, _ source: ViewController?, _ push: @escaping (ViewController) -> Void) -> Void

// OldGram: how a design system hands its interface to the app. Each system module has exactly one entry;
// TelegramUI (OldGramDesignSystems.swift) is the only place that knows both of them.
public protocol OldGramDesignSystemEntry: AnyObject {
    var designSystem: OldGramDesignSystem { get }

    /// The system's main screen, put up after sign-in in place of Telegram's.
    ///
    /// Return nil to show the standard Telegram interface: both systems do so until their own screens are
    /// ready. A controller returned here takes the place of Telegram's root (AuthorizedApplicationContext.rootController)
    /// in the window. Telegram's root is still created, and calls, alerts, the terms of service and chats opened
    /// from notifications and links are all presented through it: route them to the system's own screens
    /// before returning a controller, or they will not be seen.
    func makeRootController(context: AccountContext) -> ContainableController?

    // OldGram: the last two paragraphs are new: the settings need not be a tab (2к17 pushes them from its More tab),
    // nor the chat list (2к17's Messages stands in for it).
    /// The system's own root tabs, around Telegram's chat list and settings controllers, or nil for Telegram's tabs.
    ///
    /// The tabs go into Telegram's root (TelegramRootController), so everything presented through it keeps working.
    /// They are asked for again for every account and every time the system is applied: return new controllers
    /// (apart from the two given) and a new bar each time.
    ///
    /// The settings controller is either one of the tabs or behind the tab at `OldGramRootTabs.settingsHostIndex`,
    /// which pushes it on its stack (the root's). That tab may push settings of the system's own instead
    /// (`OldGramRootTabs.settingsHomeController`), with Telegram's settings controller pushed over them when it is
    /// asked for.
    ///
    /// The chat list is either one of the tabs or kept off screen behind the tab at
    /// `OldGramRootTabs.chatListHostIndex`, which then shows the chats itself and the list's tab bar badge: what would
    /// show the list (the chats, compose, search) selects that tab instead, and the search is asked of it
    /// (`OldGramChatsSearchHost`).
    func makeRootTabs(context: AccountContext, chatListController: ViewController, settingsController: ViewController) -> OldGramRootTabs?

    // OldGram: a person's or a broadcast channel's profile may be the system's own page (2к17's pages,
    // ProfileScreen2k17 and ChannelScreen2k17).
    /// The system's own page of a person or a broadcast channel, opened wherever Telegram opens its profile
    /// (`pushPeerInfoController` and `makePeerInfoController` of the shared context), or nil for Telegram's profile.
    ///
    /// The app asks for users that are not bots, deleted accounts, the service notifications, Replies, Verification
    /// Codes or anonymous saved messages, and only for the account's own page (`isMyProfile`, Telegram's `.myProfile`)
    /// and for another person's where Telegram opens the generic profile, a group message author's (`.group`) or a
    /// reaction's (`.reaction`). It also asks for broadcast channels (not supergroups or gigagroups, not a channel's
    /// direct messages; a community is not a channel) in the same three modes, `.generic`, `.group` (a channel posting
    /// in a group) and `.reaction`, with `isMyProfile` false. Telegram's profile stays for every other mode (its gifts,
    /// media, similar channels, story albums and groups in common tabs, the calls) and for the account's Saved
    /// Messages. The controller returned is pushed (or returned) where Telegram's profile would have been, presented as
    /// Telegram's is (`.modalInLargeLayout`, which the app sets). `openTelegramProfile` opens Telegram's own profile, for
    /// what the page does not have itself.
    func makePeerProfile(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, openTelegramProfile: @escaping OldGramOpenTelegramProfile) -> ViewController?
}
