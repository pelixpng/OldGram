import Foundation
import Display
import TelegramCore
import AccountContext
import TabBarUI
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

    public func makeRootTabs(context: AccountContext, chatListController: ViewController, settingsController: ViewController) -> OldGramRootTabs? {
        // News, Search, Messages, Notifications, More, under the 2к17 bar. Messages is the reference's dialogs
        // (MessagesScreen2k17), with Telegram's chat list off screen behind it; News shows the stories (its feed is not
        // written yet); Search is empty for now.
        // OldGram: Messages shows only chats with people and groups; channels and the Replies chat (which Notifications
        // shows) are left out of the chat list behind it too, so that its badge, which Messages shows, does not count
        // them, and the archive the root opens over it (after a story is posted) leaves them out.
        if let messagesController = chatListController as? ChatListController {
            messagesController.oldGramHidesChannels = true
        }
        let icons: [TabBar2k17Icon] = [.news, .search, .messages, .notifications, .menu]
        // OldGram: the contacts' birthdays, shared by Notifications (today's and tomorrow's) and More (its birthdays
        // block and the list of all of them), so that a read made as either tab appears serves both.
        let birthdays = ContactBirthdays2k17(context: context)
        // OldGram: the settings More's gear pushes: the reference's «Настройки» (SettingsScreen2k17), with Telegram's
        // screens behind its rows; the root shows them wherever it showed Telegram's settings, which go over them when
        // a caller needs Telegram's settings controller itself (`settingsHomeController`).
        let settings = SettingsScreen2k17(context: context, page: .main)
        let controllers: [ViewController] = [
            // OldGram: News: the stories of the people and channels the account follows, as the reference's 2017 news
            // began.
            NewsScreen2k17(context: context),
            EmptyTabScreen2k17(context: context, icon: .search),
            // OldGram: Messages is the reference's dialogs (MessagesScreen2k17); Telegram's chat list stays alive off
            // screen behind it (`chatListHostIndex`), for its badge and for what the root still asks of it.
            MessagesScreen2k17(context: context, chatListController: chatListController),
            // OldGram: the bell is the reference's notifications: birthdays and reactions to the account's stories, and
            // the replies to its comments (Telegram's Replies chat).
            NotificationsScreen2k17(context: context, birthdays: birthdays),
            // OldGram: the menu tab is More, as in 2017: the settings are behind its gear rather than a tab of their own,
            // so the root shows them by selecting More and pushing them (`settingsHostIndex`): the reference's list,
            // and Telegram's settings over it when they are asked for.
            MoreScreen2k17(context: context, settingsController: settingsController, settingsHomeController: settings, birthdays: birthdays)
        ]
        let bar: TabBarControllerCustomBar = TabBar2k17(context: context, icons: icons)
        // OldGram: the chat list is behind the Messages tab rather than a tab (`chatListHostIndex`).
        return OldGramRootTabs(controllers: controllers, selectedIndex: 2, bar: bar, settingsHostIndex: 4, chatListHostIndex: 2, settingsHomeController: settings)
    }

    public func makePeerProfile(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, openTelegramProfile: @escaping OldGramOpenTelegramProfile) -> ViewController? {
        switch peer {
        case .user:
            // OldGram: a person's page is the reference's (ProfileScreen2k17): the account's own (Telegram's "My
            // Profile") and anyone else's, wherever Telegram opens a person's profile; Telegram's profile is behind
            // what the page lacks. A bot's page is this one too, made for a bot (its users under the name, «Открыть»
            // for its mini app, its description on the details screen); the app keeps Telegram's profile for a bot
            // whose profile is its widget page.
            return ProfileScreen2k17(context: context, peer: peer, isMyProfile: isMyProfile, openTelegramProfile: openTelegramProfile)
        case let .channel(channel):
            // OldGram: a broadcast channel's page is the reference's community page (ChannelScreen2k17), its posts the
            // wall; not a group's or a gigagroup's (`.group` info), nor a channel's direct messages (a monoforum),
            // which the app does not ask for either. The app opens this page for the channel's chat too (its hook's
            // `oldGramChatScreen`): the page is the channel's chat screen (OldGramChatScreen), a post it is asked to
            // show opening over it.
            guard case .broadcast = channel.info, !channel.flags.contains(.isMonoforum) else {
                return nil
            }
            return ChannelScreen2k17(context: context, peer: peer, openTelegramProfile: openTelegramProfile)
        default:
            return nil
        }
    }

    public func makeChat(context: AccountContext, peer: EnginePeer, threadId: Int64?, openTelegramChat: @escaping OldGramOpenTelegramChat) -> ViewController? {
        // OldGram: the reference's dialog (DialogScreen2k17), wherever the app opens the chat plainly: a one-to-one chat
        // with a person or a bot (its keyboards, commands and «Запустить» drawn by the dialog), a group chat (a basic
        // group or a supergroup: the reference's «беседа»), a forum's topic (`threadId`: the topic's own messages, its
        // title on the bar) and a channel's direct messages (a monoforum), which the app asks for only for a
        // subscriber: a person's dialog under the channel's name (its admins' list of threads stays Telegram's).
        // Telegram's chat is behind what the dialog does not do itself (attachments, voice, content it does not draw).
        // A forum itself is the list of its topics (makeForum), never a dialog. A broadcast channel's
        // chat is its page, the wall (ChannelScreen2k17), as the user asked: the page needs Telegram's profile behind it
        // (`openTelegramProfile`), which only makePeerProfile is given, so the app opens the page through the profile
        // route (its hook's `oldGramChatScreen`) and nil is returned here. The dialog's channel mode is what the page
        // pushes itself: its compose pencil, «Сообщение» without direct messages, a post the «Запись» card cannot open.
        switch peer {
        case .user, .legacyGroup:
            guard threadId == nil else {
                return nil
            }
            return DialogScreen2k17(context: context, peer: peer, openTelegramChat: openTelegramChat)
        case let .channel(channel):
            if channel.flags.contains(.isMonoforum) {
                guard threadId == nil else {
                    return nil
                }
                return DialogScreen2k17(context: context, peer: peer, openTelegramChat: openTelegramChat)
            }
            if case .broadcast = channel.info {
                return nil
            }
            if case .group = channel.info, channel.flags.contains(.isForum) {
                guard let threadId else {
                    return nil
                }
                return DialogScreen2k17(context: context, peer: peer, threadId: threadId, openTelegramChat: openTelegramChat)
            }
            guard threadId == nil else {
                return nil
            }
            return DialogScreen2k17(context: context, peer: peer, openTelegramChat: openTelegramChat)
        default:
            return nil
        }
    }

    public func makeForum(context: AccountContext, peer: EnginePeer, openTelegramForum: @escaping OldGramOpenTelegramForum) -> ViewController? {
        // OldGram: a forum (a supergroup with topics, not a channel's direct messages) is the 2к17 list of its topics
        // (ForumTopics2k17Screen), the Messages tab's rows under the dialog's bar; its topics open as the 2к17 dialog
        // (makeChat with the topic's id). Telegram's list of the topics is behind its title's menu.
        guard case let .channel(channel) = peer, case .group = channel.info, channel.flags.contains(.isForum), !channel.flags.contains(.isMonoforum) else {
            return nil
        }
        return ForumTopics2k17Screen(context: context, peer: peer, openTelegramForum: openTelegramForum)
    }
}
