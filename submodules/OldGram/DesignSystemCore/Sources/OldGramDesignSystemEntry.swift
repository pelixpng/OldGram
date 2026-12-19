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

// OldGram: a design system's own screen of a one-to-one chat, a group chat, a channel or a forum's topic (2к17's dialog)
// opens in place of Telegram's chat, and sends what it does not do itself (attachments, voice, content it does not draw)
// to Telegram's chat.
/// Opens Telegram's own chat with the dialog's peer, pushed on `navigationController`, bypassing the design system: the
/// system is not asked for its screen again. `inputText`, if any, is put in the chat's input field.
public typealias OldGramOpenTelegramChat = (_ navigationController: NavigationController, _ inputText: String?) -> Void

/// A design system's own chat screen, so the app can find the screen of a peer on a navigation stack.
public protocol OldGramChatScreen: AnyObject {
    var oldGramChatPeerId: EnginePeer.Id { get }
    /// The forum topic the screen shows, or nil for the whole chat (a forum's list of topics is nil too).
    var oldGramChatThreadId: Int64? { get }

    // OldGram: an open of a chat at one of its messages (the gallery's «Показать в чате», a link to a post, a search
    // result, a notification of a reply) may go to the system's screen too.
    /// Asks the screen to show the message `id` (scrolled to and marked for a moment, as Telegram's chat shows a message
    /// it is opened at) and tells whether it will. The app asks a screen of `id`'s chat (for a topic's screen, a message
    /// of that topic), new or already on the stack, before it pushes the screen or goes back to it, for an open that asks
    /// for nothing else of the chat (no video time, no reply to set up). The screen may show it later, once it has
    /// loaded. False leaves the open to Telegram's chat, as for a screen without messages (a forum's list of topics),
    /// which the default does.
    func oldGramShowMessage(_ id: EngineMessage.Id) -> Bool
}

public extension OldGramChatScreen {
    /// A screen that does not show messages leaves an open at a message to Telegram's chat.
    func oldGramShowMessage(_ id: EngineMessage.Id) -> Bool {
        return false
    }
}

// OldGram: a design system's own list of a forum's topics (2к17's) opens in place of Telegram's.
/// Opens Telegram's own list of the forum's topics, pushed on `navigationController`, bypassing the design system.
public typealias OldGramOpenTelegramForum = (_ navigationController: NavigationController) -> Void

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
    /// The app asks for users that are not deleted accounts, the service notifications, Replies, Verification Codes or
    /// anonymous saved messages, and only for the account's own page (`isMyProfile`, Telegram's `.myProfile`) and for
    /// another person's where Telegram opens the generic profile, a group message author's (`.group`) or a reaction's
    /// (`.reaction`). Bots are users too (`botInfo` set): the app asks for them in these three modes, unless the bot's
    /// profile is its widget page, which stays Telegram's. It also asks for broadcast channels (not supergroups or
    /// gigagroups, not a channel's direct messages; a community is not a channel) in the same three modes, `.generic`,
    /// `.group` (a channel posting in a group) and `.reaction`, with `isMyProfile` false. Telegram's profile stays for
    /// every other mode (its gifts, media, similar channels, story albums and groups in common tabs, the calls) and for
    /// the account's Saved Messages. The controller returned is pushed (or returned) where Telegram's profile would
    /// have been, presented as Telegram's is (`.modalInLargeLayout`, which the app sets). `openTelegramProfile` opens
    /// Telegram's own profile, for what the page does not have itself.
    func makePeerProfile(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, openTelegramProfile: @escaping OldGramOpenTelegramProfile) -> ViewController?

    // OldGram: a one-to-one chat, a group chat or a forum's topic may be the system's own screen (2к17's dialog,
    // DialogScreen2k17); a broadcast channel's chat is the system's page of the channel where it has one.
    /// The system's own screen of a chat with `peer`, opened for an ordinary open of that chat (`navigateToChatController`
    /// with nothing special asked: no bot start, no attachment; a message to go to only when the screen agrees to show
    /// it, `OldGramChatScreen.oldGramShowMessage`), or nil for Telegram's chat. The app asks for people: not bots, the
    /// account itself, service notifications, Replies, verification codes, anonymous saved messages, deleted accounts or
    /// secret chats; for groups: basic groups (`.legacyGroup`, not one upgraded to a supergroup) and supergroups (a
    /// `.channel` whose info is `.group`), the account in them or not (a public group seen from a link, which the screen
    /// offers to join); and for a forum's topics (`threadId`: the topic's id, `peer` the forum; also for an open of the
    /// forum at a message, with that message's topic; a forum itself is `makeForum`'s and is never asked for here with a
    /// nil `threadId`). A broadcast channel (followed or not) opens as the system's page of the channel instead, through
    /// the profile route (`makePeerProfile` in the generic mode, a page that conforms to `OldGramChatScreen`), since only
    /// that route gives the page Telegram's profile behind it; the app asks here for a broadcast channel only when the
    /// system has no such page, and a system with one returns nil for it (2к17 does: its dialog's channel mode is pushed
    /// by the page itself). Never for a channel's direct messages. The screen returned is pushed where Telegram's chat
    /// would have been and conforms to `OldGramChatScreen`. `openTelegramChat` opens Telegram's own chat with the peer
    /// (the topic's chat for a topic), for what the screen does not do itself.
    func makeChat(context: AccountContext, peer: EnginePeer, threadId: Int64?, openTelegramChat: @escaping OldGramOpenTelegramChat) -> ViewController?

    // OldGram: a forum (a supergroup with topics) may be the system's own list of topics, its topics the system's chat
    // screens (`makeChat` with `threadId`).
    /// The system's own list of the forum `peer`'s topics, opened for an ordinary open of the forum (however Telegram
    /// would show it: its list of the topics or the forum's messages), right after the forum is created, or nil for
    /// Telegram's. The app asks for supergroups with topics, the account in them or not, never a channel's direct
    /// messages. The screen returned is pushed over the stack, as Telegram's list is (after a creation, it takes the
    /// creation screen's place), and conforms to `OldGramChatScreen` (thread nil). `openTelegramForum` opens Telegram's
    /// own list of the topics.
    func makeForum(context: AccountContext, peer: EnginePeer, openTelegramForum: @escaping OldGramOpenTelegramForum) -> ViewController?
}

public extension OldGramDesignSystemEntry {
    /// A system without its own chat screen keeps Telegram's chat.
    func makeChat(context: AccountContext, peer: EnginePeer, threadId: Int64?, openTelegramChat: @escaping OldGramOpenTelegramChat) -> ViewController? {
        return nil
    }

    /// A system without its own list of a forum's topics keeps Telegram's.
    func makeForum(context: AccountContext, peer: EnginePeer, openTelegramForum: @escaping OldGramOpenTelegramForum) -> ViewController? {
        return nil
    }
}
