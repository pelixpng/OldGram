import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode
import UndoUI
import OverlayStatusController
import PresentationDataUtils
import FileMediaResourceStatus
import OldGramDesignSystemCore

// OldGram: the reference's dialog of 2018 for a one-to-one chat with a person or for a group chat («беседа»: a basic
// group or a supergroup that is not a forum), opened by the app wherever it opens that chat plainly
// (DesignSystem2k17Entry.makeChat). More's blue bar with the back chevron, the person's name (the group's title, a
// muted group's struck-through speaker after it) with a small down chevron and the status under it («печатает…», «в
// сети», «заходил(а) 15 дек в 03:21»; a group's «8 участников», «Иван печатает…»), their round avatar at the right (the
// person's 2к17 page, the group's 2к17 settings «Беседа»); a tap on the name opens the reference's title menu under the
// bar (TitleMenu2k17View), as the reference's: «Показать вложения» (the chat's 2к17 «Вложения»), «Отключить
// уведомления» (or «Включить уведомления»), a group's «Настройки беседы» (its «Беседа»), «Очистить историю» (a sheet:
// for the account, for both sides or for every member, where Telegram allows it). Under the bar the messages
// (DialogList2k17View, fed by DialogHistory2k17; in a group the authors' avatars beside the incoming bubbles), at the
// bottom the «Запись» screen's input bar (PostCommentInputBar2k17View) with the reference dialog's placeholder and its
// microphone while the field is empty, on the keyboard while it is up, the list's end following it; in a group the
// account left, was removed from or may not write in, a grey line saying so in its place. A long press on a bubble opens
// the reference's sheet («Ответить» with a panel over the field, «Переслать», «Копировать», «Удалить» for the account or
// for both sides, in a group for everyone, «Отправить заново» for a message that was not sent); a tap on media opens
// Telegram's viewers. What the dialog does not do itself goes to Telegram's chat with the person or the group
// (`openTelegramChat`), the text typed so far carried over: the paperclip, the microphone, content the list does not
// draw, a message to someone who asks for Stars or Premium or whom the account blocked.
//
// Not the reference's, which had none of them, drawn in its style: a broadcast channel (its posts as incoming bubbles,
// «N подписчиков» under its title, its 2к17 page, the wall, behind the avatar (back to it when the dialog was pushed from
// its compose pencil), a person's menu without «Очистить историю», a post's comments row opening the «Запись» screen;
// the input bar for admins who may post, else a blue «Выключить уведомления» / «Включить уведомления» in its place), a forum's topic (`threadId`: the topic's title over the forum's, the topic's
// messages, its menu only the topic's «Вложения» and notifications, otherwise a group's), a public group or channel the
// account is not in (its history, a blue «Вступить в беседу» / «Подписаться» in the input bar's place), and slow mode
// (the countdown in the send button's place, a toast on a tap on it or a send).
//
// Also ours, in the reference's style: a round button over the list's bottom right that goes down to the newest
// messages, with the chat's unread count (DialogList2k17View); a channel's direct messages seen by a subscriber (a
// monoforum: a person's dialog under the channel's name and avatar, «сообщения канала» under it, the avatar leading to
// the channel's page; a channel that asks for Stars gets its messages through Telegram's chat, as a person who does);
// and a bot's chat (`isBot`): «бот» under its name, a blue «Запустить» in the input bar's place while the chat has no
// messages (or the bot is blocked: it is unblocked first), its inline keyboards under its bubbles, its reply keyboard in
// the system keyboard's place with its toggle in the field, its commands («/» left of the paperclip, listed in the
// keyboard's place) or its web app menu (a pill there, Telegram's web app opener). A button's callback goes to the bot
// and its answer comes as a toast or an alert; a link opens (Telegram's confirmation for a link that hides its address);
// a web app button opens Telegram's web app; what only Telegram's chat does (a phone, a location, a poll, a payment, a
// login, a game, a chat to pick, a password check, an inline query for another chat) opens Telegram's chat at the
// message.
final class DialogScreen2k17: ViewController, OldGramChatScreen {
    /// How often the status is written again («заходил(а) сегодня в 11:12» moves on with the day).
    private static let statusUpdateInterval: Double = 30.0
    /// How long a wait goes on before Telegram's spinner covers the screen.
    private static let progressDelay: Double = 0.25

    let oldGramChatPeerId: EnginePeer.Id
    /// The forum topic shown, or nil for the whole chat.
    let oldGramChatThreadId: Int64?

    private let context: AccountContext
    /// A group chat (a basic group or a supergroup, a forum's topic too), not a person's: its bar, its menu, its sheet and
    /// its list differ.
    private let isGroup: Bool
    /// A broadcast channel: its posts without authors' avatars, its bar, its menu and the bars in the input bar's place
    /// differ.
    private let isChannel: Bool
    private let openTelegramChatImpl: OldGramOpenTelegramChat
    private let history: DialogHistory2k17

    private var peer: EnginePeer
    private var header: Dialog2k17Header
    private var state: Dialog2k17State
    private var networkState: AccountNetworkState = .online(proxy: nil)
    /// The person takes messages only through Telegram's chat: they ask for Stars or for Premium, or the account blocked
    /// them (Telegram's chat offers to unblock).
    private var sendsThroughTelegram = false
    private var presentationData: PresentationData
    private var strings: DialogScreen2k17Strings
    /// The input bar's own words (attach, emoji, send) are the «Запись» screen's.
    private var inputStrings: PostScreen2k17Strings
    /// The message answered (the panel over the field); nil for none.
    private var replyTarget: Dialog2k17Message?
    /// Between viewDidAppear and viewDidDisappear.
    private var isAppeared = false
    private var isMenuOpen = false
    /// The list has been given the history's state: after its first layout, so that it starts where the state says
    /// (the first unread message, or the bottom) with its size and insets known.
    private var listHasState = false
    /// A document being loaded to be opened once it is in.
    private var loadingDocumentId: EngineMessage.Id?
    /// The basic group was upgraded to a supergroup while the screen was open: the supergroup is being read
    /// (`isUpgradeFollowed`), then it is known (`upgradedPeer`), then its chat was opened over the screen
    /// (`isReplacedByUpgrade`), which leaves the stack once covered.
    private var isUpgradeFollowed = false
    private var upgradedPeer: EnginePeer?
    private var isReplacedByUpgrade = false
    /// A supergroup's slow mode interval (its cached info), shown in the send button's place while the account's last
    /// message is still being sent, as Telegram's chat shows it.
    private var slowModeTimeout: Int32?
    /// Ticks slow mode's countdown on every second while it runs.
    private var slowModeTimer: SwiftSignalKit.Timer?
    /// The last slow mode toast, which a new one replaces.
    private weak var slowModeToast: UndoOverlayController?
    /// A forum's topic is closed (its line in the input bar's place says so).
    private var isTopicClosed = false
    /// A supergroup's history may be cleared for every member by the account (Telegram's `canDeleteHistory`, an admin's
    /// right, known once the supergroup's member count is): the title menu's «Очистить историю» of a public supergroup.
    private var canClearGroupForEveryone = false
    /// A bot's chat (not a bot's with topics: the hook leaves those to Telegram): its «Запустить», its keyboards, its
    /// commands and its web app menu.
    private let isBot: Bool
    /// A channel's direct messages opened by a subscriber: a person's dialog under the channel's name and avatar.
    private let isMonoforum: Bool
    private var botStrings: DialogBots2k17Strings
    /// The account blocked the person or the bot (a bot's «Запустить» unblocks it, as Telegram's does).
    private var isBlocked = false
    /// A bot's chat with no messages yet, or a blocked bot: «Запустить» in the input bar's place.
    private var showsBotStart = false
    /// The bot's reply keyboard (the history's), its commands and its menu button (its cached info).
    private var replyKeyboard: Dialog2k17ReplyKeyboard?
    private var botCommands: [BotCommand] = []
    private var botMenu: BotMenuButton?
    /// What is in the system keyboard's place: nothing, the bot's reply keyboard, or its commands.
    private var bottomPanel: DialogScreen2k17BottomPanel = .none
    /// The chat's unread incoming messages: the go-down button's badge.
    private var unreadCount = 0
    private var botInfoDisposable: Disposable?
    private var replyKeyboardDisposable: Disposable?
    private var unreadCountDisposable: Disposable?
    /// A bot button's callback on its way.
    private let botCallbackDisposable = MetaDisposable()

    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?
    private var headerDisposable: Disposable?
    private var networkStateDisposable: Disposable?
    private var sendRestrictionDisposable: Disposable?
    private var slowModeTimeoutDisposable: Disposable?
    private var topicDisposable: Disposable?
    private var clearHistoryRightsDisposable: Disposable?
    private var joinResultDisposable: Disposable?
    private var statusTimer: SwiftSignalKit.Timer?
    /// A message's sheet waiting for what may be done with the message.
    private let messageMenuDisposable = MetaDisposable()
    /// A link being resolved and opened.
    private let urlDisposable = MetaDisposable()
    /// A mentioned peer being read.
    private let peerDisposable = MetaDisposable()
    /// A document being loaded, and the wait for it to be in.
    private let documentFetchDisposable = MetaDisposable()
    private let documentStatusDisposable = MetaDisposable()
    /// The supergroup a basic group became, being read.
    private let upgradeDisposable = MetaDisposable()

    private var contentView: DialogScreen2k17ContentView?

    /// `peer` is a person, a basic group, a supergroup or a broadcast channel; with `threadId`, a forum and the topic
    /// shown. `openTelegramChat` opens Telegram's own chat with `peer` (the topic's, with `threadId`; the hook's, bypassing
    /// this screen).
    init(context: AccountContext, peer: EnginePeer, threadId: Int64? = nil, openTelegramChat: @escaping OldGramOpenTelegramChat) {
        self.oldGramChatPeerId = peer.id
        self.oldGramChatThreadId = threadId
        self.context = context
        let isMonoforum = dialogScreen2k17IsMonoforum(peer)
        self.isMonoforum = isMonoforum
        self.isGroup = dialogScreen2k17IsGroup(peer) && !isMonoforum
        self.isChannel = dialogScreen2k17IsChannel(peer)
        self.isBot = dialogScreen2k17IsBot(peer)
        self.peer = peer
        self.openTelegramChatImpl = openTelegramChat
        let history = DialogHistory2k17(context: context, peerId: peer.id, threadId: threadId, isMonoforum: isMonoforum)
        self.history = history
        self.state = history.currentState
        // Until the history's header comes, the bar under the list is the one the peer's membership suggests: no input bar
        // that then gives way.
        self.header = Dialog2k17Header(peer: peer, composer: dialogScreen2k17InitialComposer(peer))
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = DialogScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.inputStrings = PostScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.botStrings = DialogBots2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder || previous.dateTimeFormat != presentationData.dateTimeFormat {
                self.presentationDataUpdated()
            }
        })
        self.stateDisposable = (history.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            self?.stateUpdated(state)
        })
        self.headerDisposable = (history.header
        |> deliverOnMainQueue).start(next: { [weak self] header in
            self?.headerUpdated(header)
        })
        self.joinResultDisposable = (history.joinResult
        |> deliverOnMainQueue).start(next: { [weak self] result in
            self?.joinEnded(result)
        })
        self.networkStateDisposable = (context.account.networkState
        |> distinctUntilChanged
        |> deliverOnMainQueue).start(next: { [weak self] networkState in
            guard let self else {
                return
            }
            self.networkState = networkState
            self.updateBar()
        })
        self.sendRestrictionDisposable = (context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.SendPaidMessageStars(id: peer.id),
            TelegramEngine.EngineData.Item.Peer.IsPremiumRequiredForMessaging(id: peer.id),
            TelegramEngine.EngineData.Item.Peer.IsBlocked(id: peer.id),
            TelegramEngine.EngineData.Item.Peer.CachedData(id: peer.id)
        )
        |> deliverOnMainQueue).start(next: { [weak self] paidStars, isPremiumRequired, isBlocked, cachedData in
            guard let self else {
                return
            }
            var isPaid = (paidStars?.value ?? 0) > 0
            if isPaid && self.isMonoforum, let cachedData = cachedData as? CachedChannelData, let personalStars = cachedData.sendPaidMessageStars, personalStars == .zero {
                // A channel's direct messages whose fee the channel waived for the account, as Telegram's chat reads it.
                isPaid = false
            }
            let blocked = isBlocked.knownValue == true
            self.sendsThroughTelegram = isPaid || isPremiumRequired || blocked
            if self.isBlocked != blocked {
                self.isBlocked = blocked
                self.updateBotStart()
            }
        })
        if isBot {
            // The bot's commands and its menu button (its cached info, which the history keeps updated), and its reply
            // keyboard (the history's newest message with one).
            self.botInfoDisposable = (context.engine.data.subscribe(
                TelegramEngine.EngineData.Item.Peer.BotCommands(id: peer.id),
                TelegramEngine.EngineData.Item.Peer.BotMenu(id: peer.id)
            )
            |> deliverOnMainQueue).start(next: { [weak self] commands, menu in
                guard let self else {
                    return
                }
                self.botCommands = commands ?? []
                self.botMenu = menu
                if self.bottomPanel == .commands && self.botCommands.isEmpty {
                    self.setBottomPanel(.none)
                } else if self.bottomPanel == .commands {
                    self.updateBottomPanel(animated: false)
                }
                self.updateBotInputButtons()
            })
            self.replyKeyboardDisposable = (history.replyKeyboard
            |> deliverOnMainQueue).start(next: { [weak self] keyboard in
                self?.replyKeyboardUpdated(keyboard)
            })
        }
        self.unreadCountDisposable = (history.unreadCount
        |> deliverOnMainQueue).start(next: { [weak self] count in
            guard let self else {
                return
            }
            self.unreadCount = count
            self.contentView?.listView.setUnreadCount(count)
        })
        if case let .channel(channel) = peer, case .group = channel.info, !isMonoforum {
            // The supergroup's slow mode interval: the send button's while the last message is being sent.
            self.slowModeTimeoutDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.SlowmodeTimeout(id: peer.id))
            |> distinctUntilChanged
            |> deliverOnMainQueue).start(next: { [weak self] timeout in
                guard let self else {
                    return
                }
                self.slowModeTimeout = timeout
                self.updateSlowMode()
            })
        }
        if let threadId {
            // Whether the topic is closed, for the line in the input bar's place.
            self.topicDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.ThreadInfo(peerId: peer.id, threadId: threadId))
            |> map { threadData -> Bool in
                return threadData?.isClosed ?? false
            }
            |> distinctUntilChanged
            |> deliverOnMainQueue).start(next: { [weak self] isClosed in
                guard let self else {
                    return
                }
                self.isTopicClosed = isClosed
                self.updateInputBar()
            })
        } else if case let .channel(channel) = peer, case .group = channel.info, !isMonoforum {
            // Whether the account may clear the supergroup for everyone, as Telegram's chat reads it: its right, once the
            // member count is known.
            self.clearHistoryRightsDisposable = (context.engine.data.subscribe(
                TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: peer.id),
                TelegramEngine.EngineData.Item.Peer.CanDeleteHistory(id: peer.id)
            )
            |> map { participantCount, canDeleteHistory -> Bool in
                return participantCount != nil && canDeleteHistory
            }
            |> distinctUntilChanged
            |> deliverOnMainQueue).start(next: { [weak self] canClearForEveryone in
                guard let self else {
                    return
                }
                self.canClearGroupForEveryone = canClearForEveryone
                if self.isMenuOpen {
                    // «Очистить историю» comes or goes.
                    self.contentView?.setMenu(isOpen: true, items: self.menuItems())
                }
            })
        }

        let statusTimer = SwiftSignalKit.Timer(timeout: DialogScreen2k17.statusUpdateInterval, repeat: true, completion: { [weak self] in
            self?.updateBar()
        }, queue: Queue.mainQueue())
        self.statusTimer = statusTimer
        statusTimer.start()

        // The dialog is read while the screen is on the stack: from now (its push) until it goes.
        history.start()
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
        self.headerDisposable?.dispose()
        self.networkStateDisposable?.dispose()
        self.sendRestrictionDisposable?.dispose()
        self.slowModeTimeoutDisposable?.dispose()
        self.topicDisposable?.dispose()
        self.clearHistoryRightsDisposable?.dispose()
        self.joinResultDisposable?.dispose()
        self.botInfoDisposable?.dispose()
        self.replyKeyboardDisposable?.dispose()
        self.unreadCountDisposable?.dispose()
        self.botCallbackDisposable.dispose()
        self.statusTimer?.invalidate()
        self.slowModeTimer?.invalidate()
        self.messageMenuDisposable.dispose()
        self.urlDisposable.dispose()
        self.peerDisposable.dispose()
        self.documentFetchDisposable.dispose()
        self.documentStatusDisposable.dispose()
        self.upgradeDisposable.dispose()
    }

    // MARK: - OldGramChatScreen

    /// A message of this chat (the app asks a topic's screen only for the topic's messages; scheduled and other
    /// messages outside the history stay Telegram's): the list goes to it, in the middle of the screen, and tints it for
    /// a moment once the screen is shown, now or when the screen has loaded (the history reads the window around it, as
    /// Telegram's chat opens at a message). The title's menu closes; the text typed stays.
    func oldGramShowMessage(_ id: EngineMessage.Id) -> Bool {
        guard id.peerId == self.oldGramChatPeerId, !Namespaces.Message.allNonRegular.contains(id.namespace) else {
            return false
        }
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        self.history.showMessage(id)
        return true
    }

    override func displayNodeDidLoad() {
        // The list paints its own background over all of the screen; under it, the input bar's.
        self.displayNode.backgroundColor = postComments2k17Colors(theme: self.presentationData.theme).barBackground

        let contentView = DialogScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, isGroup: self.isGroup, isChannel: self.isChannel, avatarOpensChannel: self.isChannel || self.isMonoforum, showsInlineKeyboards: self.isBot)
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.titlePressed = { [weak self] in
            guard let self else {
                return
            }
            self.setMenuOpen(!self.isMenuOpen)
        }
        contentView.avatarPressed = { [weak self] in
            self?.openProfile()
        }
        contentView.menuSelected = { [weak self] item in
            self?.menuItemSelected(item)
        }
        contentView.menuDismissRequested = { [weak self] in
            self?.setMenuOpen(false)
        }
        contentView.cancelReplyPressed = { [weak self] in
            self?.setReplyTarget(nil)
        }

        let listView = contentView.listView
        listView.action = { [weak self] action in
            self?.listAction(action)
        }
        listView.loadOlder = { [weak self] in
            self?.history.loadOlder()
        }
        listView.loadNewer = { [weak self] in
            self?.history.loadNewer()
        }
        listView.visibleMessagesChanged = { [weak self] ids in
            // The history reads up to the newest of them only while the screen is active (setActive).
            self?.history.setVisible(ids)
        }
        listView.goDownPressed = { [weak self] in
            // The newest messages, a new window when they are not loaded (the list goes down itself).
            self?.history.jumpToBottom()
        }
        listView.setUnreadCount(self.unreadCount)
        contentView.replyKeyboardButtonPressed = { [weak self] button in
            self?.replyKeyboardButtonPressed(button)
        }
        contentView.commandPressed = { [weak self] command in
            self?.botCommandPressed(command)
        }

        let inputBar = contentView.inputBar
        inputBar.sendPressed = { [weak self] text in
            self?.send(text: text)
        }
        inputBar.attachPressed = { [weak self] in
            // Telegram's chat has the attachments: its menu is behind its paperclip.
            self?.openTelegramChat()
        }
        inputBar.microphonePressed = { [weak self] in
            // Telegram's chat records voice messages (holding its microphone).
            self?.openTelegramChat()
        }
        inputBar.textUpdated = { [weak self] text in
            self?.history.composerTextChanged(isEmpty: text.isEmpty)
        }
        inputBar.countdownPressed = { [weak self] in
            self?.presentSlowModeToast()
        }
        inputBar.joinPressed = { [weak self] in
            // The blue button in the input bar's place: joining, a channel's notifications, a bot's «Запустить».
            self?.composerButtonPressed()
        }
        inputBar.leadingButtonPressed = { [weak self] in
            self?.botLeadingButtonPressed()
        }
        inputBar.fieldButtonPressed = { [weak self] in
            self?.toggleReplyKeyboard()
        }
        inputBar.editingBegan = { [weak self] in
            self?.inputEditingBegan()
        }
        inputBar.editingEnded = { [weak self] in
            self?.inputEditingEnded()
        }

        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        self.updateInputBar()
        self.updateBar()
        self.updateBottomPanel(animated: false)

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout, transition: transition)
            if !self.listHasState {
                self.listHasState = true
                contentView.listView.update(state: self.state, animated: false)
            }
        }
    }

    /// Puts the cursor in the input field when the screen first appears (a channel wall's compose pencil opens the
    /// channel's dialog to write a post). Once only.
    var focusesInputOnAppear: Bool = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        if self.focusesInputOnAppear {
            self.focusesInputOnAppear = false
            self.contentView?.inputBar.focus()
        }
        self.isAppeared = true
        self.history.setActive(true)
        // The tint of a message the screen was opened at (or gone back to for) starts now.
        self.contentView?.listView.setOnScreen(true)
        self.updateBar()
        self.openUpgradedGroupIfOnTop()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // The keyboard and the title's menu go with the screen (another screen is pushed over it, or it is closed); the
        // text stays.
        self.contentView?.inputBar.unfocus()
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        self.isAppeared = false
        // The history stops reading and stops showing the account typing.
        self.history.setActive(false)
        self.contentView?.listView.setOnScreen(false)
        // What was still being read or loaded to be shown is given up: it would come over another screen.
        self.messageMenuDisposable.set(nil)
        self.peerDisposable.set(nil)
        self.documentStatusDisposable.set(nil)
        self.loadingDocumentId = nil
        if self.isReplacedByUpgrade, let navigationController = self.navigationController as? NavigationController {
            // The supergroup's chat covers the screen: the screen leaves the stack under it, as Telegram's chat gives way
            // to the supergroup's; after the push that covered it is over.
            DispatchQueue.main.async { [weak self, weak navigationController] in
                guard let self, let navigationController, navigationController.viewControllers.last !== self, navigationController.viewControllers.contains(where: { $0 === self }) else {
                    return
                }
                navigationController.setViewControllers(navigationController.viewControllers.filter { $0 !== self }, animated: false)
            }
        }
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the status bar the theme's style: this screen's bar is blue by
        // day too, so the white one goes back (MoreScreen2k17 does the same).
        self.setStatusBarStyle(.White, animated: false)
        let languageCode = self.presentationData.strings.baseLanguageCode
        self.strings = DialogScreen2k17Strings(languageCode: languageCode)
        self.inputStrings = PostScreen2k17Strings(languageCode: languageCode)
        self.botStrings = DialogBots2k17Strings(languageCode: languageCode)
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = postComments2k17Colors(theme: self.presentationData.theme).barBackground
        }
        self.contentView?.update(presentationData: self.presentationData, strings: self.strings)
        self.updateInputBar()
        self.updateReplyPanel()
        self.updateBar()
        self.updateBottomPanel(animated: false)
        if self.isMenuOpen {
            self.contentView?.setMenu(isOpen: true, items: self.menuItems())
        }
    }

    // MARK: - The content

    private func stateUpdated(_ state: Dialog2k17State) {
        let previous = self.state
        self.state = state
        guard self.listHasState else {
            // The list gets the state after its first layout.
            return
        }
        // Changes are animated once the first window is shown.
        self.contentView?.listView.update(state: state, animated: previous.phase == .loaded)
        self.updateBotStart()
    }

    private func headerUpdated(_ header: Dialog2k17Header) {
        let previous = self.header
        self.header = header
        if let peer = header.peer {
            self.peer = peer
            if case let .legacyGroup(group) = peer, let migrationReference = group.migrationReference {
                self.openUpgradedGroup(migrationReference.peerId)
            }
        }
        self.updateBar()
        if self.isMenuOpen {
            // «Отключить уведомления» becomes «Включить уведомления».
            self.contentView?.setMenu(isOpen: true, items: self.menuItems())
        }
        if previous.composer != header.composer {
            if header.composer != .allowed {
                // The field goes (the account left the group, was removed, may not write, is not in the group or
                // channel, follows the channel without posting): the keyboard and the reply with it; the text stays in
                // the field for when it comes back.
                self.contentView?.inputBar.unfocus()
                self.setReplyTarget(nil)
            }
            self.updateInputBar()
        } else if previous.isMuted != header.isMuted && header.composer == .subscriber {
            // «Выключить уведомления» becomes «Включить уведомления».
            self.updateInputBar()
        } else if previous.slowMode != header.slowMode {
            self.updateSlowMode()
        }
    }

    /// The basic group became the supergroup `peerId` (Telegram moves the chat there): the supergroup is read, then its
    /// chat takes this screen's place (openUpgradedGroupIfOnTop). Once only.
    private func openUpgradedGroup(_ peerId: EnginePeer.Id) {
        if self.isUpgradeFollowed {
            return
        }
        self.isUpgradeFollowed = true
        self.upgradeDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self, let peer else {
                return
            }
            self.upgradedPeer = peer
            self.openUpgradedGroupIfOnTop()
        }))
    }

    /// The supergroup's chat, once known, opens over this screen as the app opens it (this screen again, for the
    /// supergroup, or Telegram's chat) when the screen is shown on top (now, or when it comes back); the screen then leaves
    /// the stack (viewDidDisappear).
    private func openUpgradedGroupIfOnTop() {
        guard let peer = self.upgradedPeer, !self.isReplacedByUpgrade, self.isAppeared, let navigationController = self.navigationController as? NavigationController, navigationController.viewControllers.last === self else {
            return
        }
        self.isReplacedByUpgrade = true
        self.contentView?.inputBar.unfocus()
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), keepStack: .always, useExisting: false, animated: false))
    }

    /// The bar's name, status and avatar for the person, their presence and typing, and the connection now; for a group,
    /// its title (and whether it is muted), its member count or who types in it; for a channel, its title and its
    /// subscriber count; for a forum's topic, the topic's title over the forum's (or who types in the topic).
    private func updateBar() {
        guard let contentView = self.contentView else {
            return
        }
        let presentationData = self.presentationData
        if self.isMonoforum || self.isBot {
            // A channel's direct messages: the channel's name and avatar (the chat's until the channel is read),
            // «сообщения канала»; a bot: its name, «бот». The connection's state or the typing first, as a person's.
            let barPeer = self.barPeer
            let barName = barPeer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
            var status = self.strings.channelStatus(subscriberCount: nil, networkState: self.networkState)
            if status.isEmpty {
                if self.header.isTyping {
                    status = self.strings.typing
                } else {
                    status = self.isBot ? self.botStrings.botStatus : self.botStrings.directMessagesStatus
                }
            }
            contentView.updateBar(peer: barPeer, name: barName, status: status, showsDevice: false, showsMuted: false)
            return
        }
        let name = self.peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder)
        if self.isChannel {
            let status = self.strings.channelStatus(subscriberCount: self.header.memberCount, networkState: self.networkState)
            contentView.updateBar(peer: self.peer, name: name, status: status, showsDevice: false, showsMuted: self.header.isMuted)
            return
        }
        if self.isGroup {
            // First names (a channel's or a nameless account's full title).
            let typingNames = self.header.typingPeers.map { peer -> String in
                let firstName = peer.compactDisplayTitle
                return firstName.isEmpty ? peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) : firstName
            }
            if self.oldGramChatThreadId != nil {
                // The topic's title (the forum's until it is known), the forum's under it.
                let title = self.header.threadTitle.flatMap { $0.isEmpty ? nil : $0 } ?? name
                let status = self.strings.topicStatus(forumTitle: name, isTyping: self.header.isTyping, typingNames: typingNames, networkState: self.networkState)
                contentView.updateBar(peer: self.peer, name: title, status: status, showsDevice: false, showsMuted: self.header.isMuted)
                return
            }
            let status = self.strings.groupStatus(memberCount: self.header.memberCount, isTyping: self.header.isTyping, typingNames: typingNames, networkState: self.networkState)
            contentView.updateBar(peer: self.peer, name: name, status: status, showsDevice: false, showsMuted: self.header.isMuted)
            return
        }
        let now = Int32(Date().timeIntervalSince1970)
        let dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
        let status = self.strings.status(presence: self.header.presence, isTyping: self.header.isTyping, networkState: self.networkState, dateFormatter: dateFormatter, now: now)
        contentView.updateBar(peer: self.peer, name: name, status: status.text, showsDevice: status.showsDevice, showsMuted: false)
    }

    // MARK: - The title's menu

    /// The title's menu (TitleMenu2k17View) opens under the bar, or closes.
    private func setMenuOpen(_ isOpen: Bool) {
        if isOpen {
            self.contentView?.inputBar.unfocus()
        }
        self.isMenuOpen = isOpen
        self.contentView?.setMenu(isOpen: isOpen, items: isOpen ? self.menuItems() : [])
    }

    /// The reference's rows: «Показать вложения» (a topic's own), the notifications' switch, a group's «Настройки беседы»
    /// (not a topic's), «Очистить историю» where Telegram lets the account clear something (not in a topic or a channel).
    /// A channel's (the reference had no channels in its dialog) are a person's: its «Вложения» and the notifications'
    /// switch; its page is behind the avatar. No menu leads to Telegram's chat.
    private func menuItems() -> [TitleMenu2k17Item] {
        let strings = self.strings
        // The reference's crossed speaker turns notifications off; the plain one turns them back on.
        let muteItem = TitleMenu2k17Item(id: DialogScreen2k17MenuItem.toggleMute.rawValue, title: self.header.isMuted ? strings.unmute : strings.mute, icon: self.header.isMuted ? .speaker : .speakerMuted, isChecked: false)
        var items: [TitleMenu2k17Item] = [
            TitleMenu2k17Item(id: DialogScreen2k17MenuItem.attachments.rawValue, title: strings.showAttachments, icon: .gallery, isChecked: false),
            muteItem
        ]
        if self.isGroup && self.oldGramChatThreadId == nil {
            items.append(TitleMenu2k17Item(id: DialogScreen2k17MenuItem.groupSettings.rawValue, title: strings.groupSettings, icon: .people, isChecked: false))
        }
        let clearOptions = self.clearHistoryOptions
        if clearOptions.forMe || clearOptions.forEveryone {
            items.append(TitleMenu2k17Item(id: DialogScreen2k17MenuItem.clearHistory.rawValue, title: strings.clearHistory, icon: .bin, isChecked: false))
        }
        return items
    }

    private func menuItemSelected(_ id: String) {
        guard let item = DialogScreen2k17MenuItem(rawValue: id) else {
            return
        }
        self.setMenuOpen(false)
        switch item {
        case .attachments:
            self.openAttachments()
        case .toggleMute:
            if self.presentAccountFrozenInfoIfNeeded() {
                return
            }
            self.history.toggleMuted()
        case .groupSettings:
            self.openGroupSettings()
        case .clearHistory:
            self.openClearHistorySheet()
        }
    }

    /// What «Очистить историю» may clear here, by Telegram's rules (its chat's «Очистить историю»,
    /// ChatControllerNavigationButtonAction's `.clearHistory`): a person's history for the account and for both sides (a
    /// bot's for the account only); a basic group's and a private supergroup's for the account; a public supergroup's only
    /// for every member, where the account has the right; nothing in a forum's topic or a channel.
    private var clearHistoryOptions: (forMe: Bool, forEveryone: Bool) {
        if self.oldGramChatThreadId != nil || self.isChannel || self.isMonoforum {
            return (false, false)
        }
        switch self.peer {
        case let .user(user):
            return (true, user.botInfo == nil)
        case .legacyGroup:
            return (true, false)
        case let .channel(channel):
            if let addressName = channel.addressName, !addressName.isEmpty {
                return (false, self.canClearGroupForEveryone)
            }
            return (true, false)
        default:
            return (false, false)
        }
    }

    /// The reference's sheet for «Очистить историю»: «Очистить историю» (for the account), «Очистить для меня и для
    /// Кирилла» (a person's history for both sides) or «Очистить для всех» (a supergroup's for every member), where
    /// Telegram allows each, then «Отмена». The sheet is the confirmation: the history goes at once.
    private func openClearHistorySheet() {
        let options = self.clearHistoryOptions
        if !options.forMe && !options.forEveryone {
            return
        }
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.contentView?.inputBar.unfocus()
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        if options.forMe {
            items.append(ActionSheetButtonItem(title: strings.clearHistory, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.clearHistory(type: .forLocalPeer)
            }))
        }
        if options.forEveryone {
            let title = self.isGroup ? strings.clearHistoryForEveryone : strings.clearHistoryForBoth(self.barPeer.compactDisplayTitle)
            items.append(ActionSheetButtonItem(title: title, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.clearHistory(type: .forEveryone)
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Clears the chat's history as Telegram's chat does once its undo toast is gone (`clearHistoryInteractively`): the
    /// list empties as the messages go (a person's chat keeps the service message Telegram leaves for the clearing). The
    /// reply goes with the message answered.
    private func clearHistory(type: InteractiveHistoryClearingType) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.setReplyTarget(nil)
        let _ = self.context.engine.messages.clearHistoryInteractively(peerId: self.peer.id, threadId: nil, type: type).startStandalone()
    }

    // MARK: - The input bar

    private func updateInputBar() {
        guard let contentView = self.contentView else {
            return
        }
        let inputBar = contentView.inputBar
        // Where the account may not write (a group it left, was removed from, or that does not let it, a closed topic), a
        // grey line in the bar's place says so: no field, no paperclip, no microphone. A public group or channel it is
        // not in has a blue «Вступить в беседу» / «Подписаться» there; a channel it follows without posting, its
        // notifications' switch.
        let composer: NewsCommentsComposer2k17
        var joinTitle: String?
        if self.showsBotStart {
            // A bot never started (or blocked): its «Запустить».
            composer = .join(isRequest: false)
            joinTitle = self.botStrings.start
        } else {
            switch self.header.composer {
            case .allowed:
                composer = .available(sendAsPeers: [], currentSendAs: nil, paidStars: nil)
            case .left:
                composer = .restricted(self.strings.composerLeft)
            case .removed:
                composer = .restricted(self.strings.composerRemoved)
            case .restricted:
                if self.isChannel {
                    composer = .restricted(self.strings.composerRestrictedChannel)
                } else if self.isMonoforum {
                    composer = .restricted(self.botStrings.directMessagesRestricted)
                } else if self.oldGramChatThreadId != nil && self.isTopicClosed {
                    composer = .restricted(self.strings.composerTopicClosed)
                } else {
                    composer = .restricted(self.strings.composerRestricted)
                }
            case .join:
                composer = .join(isRequest: false)
                joinTitle = self.isChannel ? self.strings.joinChannel : self.strings.joinGroup
            case .subscriber:
                composer = .join(isRequest: false)
                joinTitle = self.header.isMuted ? self.strings.channelUnmute : self.strings.channelMute
            }
        }
        inputBar.joinTitleOverride = joinTitle
        inputBar.update(composer: composer, sendAsName: nil, replyToName: nil, presentationData: self.presentationData, strings: self.inputStrings)
        inputBar.placeholderOverride = self.strings.placeholder
        let colors = postComments2k17Colors(theme: self.presentationData.theme)
        inputBar.microphone = (dialogScreen2k17Microphone(color: colors.attachGlyph), self.strings.microphone)
        self.updateSlowMode()
        self.updateBotInputButtons()
        contentView.inputBarUpdated()
    }

    /// The blue button in the input bar's place: joins the group or the channel (a group or channel whose admins approve
    /// the members gets the request, said in a toast, the button staying), or turns the channel's notifications off or
    /// on.
    private func composerButtonPressed() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if self.showsBotStart {
            // Telegram's /start (after unblocking a blocked bot); the bar comes back with the message.
            self.history.startBot(unblock: self.isBlocked)
            return
        }
        switch self.header.composer {
        case .join:
            // The bar follows the membership once the history's header has it; how the join ended comes back on
            // `joinResult` (joinEnded).
            self.history.join()
        case .subscriber:
            self.history.toggleMuted()
        case .allowed, .left, .removed, .restricted:
            break
        }
    }

    /// How «Вступить в беседу» / «Подписаться» ended, said as Telegram's chat says it (as the channel page's «Подписаться»
    /// does): nothing when joined (the bar changes), the web view a chat asks for first, «Заявка отправлена» for a group or
    /// channel whose admins approve the members (the button stays), Telegram's screen of channels to leave, its alerts.
    private func joinEnded(_ result: Dialog2k17JoinResult) {
        guard self.isAppeared else {
            return
        }
        let presentationData = self.presentationData
        switch result {
        case .joined:
            break
        case let .webView(webView):
            self.contentView?.inputBar.unfocus()
            self.context.sharedContext.openJoinChatWebView(context: self.context, parentController: self, updatedPresentationData: nil, webView: webView, chatTitle: self.peer.compactDisplayTitle)
        case .inviteRequestSent:
            let text = self.isChannel ? presentationData.strings.MemberRequests_RequestToJoinSentDescriptionChannel : presentationData.strings.MemberRequests_RequestToJoinSentDescriptionGroup
            self.presentToast(.inviteRequestSent(title: self.strings.joinRequestSent, text: text))
        case .tooMuchJoined:
            self.contentView?.inputBar.unfocus()
            self.push(self.context.sharedContext.makeOldChannelsController(context: self.context, updatedPresentationData: nil, intent: .join, completed: { _ in
            }))
        case .tooMuchUsers:
            self.presentAlert(presentationData.strings.Conversation_UsersTooMuchError)
        case .failed:
            self.presentAlert(presentationData.strings.Channel_ErrorAccessDenied)
        }
    }

    // MARK: - Bots

    /// What the bar shows: the chat, or for a channel's direct messages the channel (once it is read).
    private var barPeer: EnginePeer {
        return self.header.displayPeer ?? self.peer
    }

    /// «Запустить» in the input bar's place, as Telegram's composer shows its «Start» (chatDisplaysBotStartButton): in a
    /// bot's chat whose history is loaded and empty, and in a blocked bot's chat.
    private func updateBotStart() {
        guard self.isBot else {
            return
        }
        let state = self.state
        let isEmpty = state.phase == .loaded && state.items.isEmpty && !state.canLoadOlder && !state.canLoadNewer
        let showsBotStart = self.isBlocked || isEmpty
        if showsBotStart == self.showsBotStart {
            return
        }
        self.showsBotStart = showsBotStart
        if showsBotStart {
            self.contentView?.inputBar.unfocus()
            self.setReplyTarget(nil)
            self.setBottomPanel(.none)
        }
        self.updateInputBar()
    }

    /// The bot's buttons in the input bar while the account may write to it: its web app menu as a pill, or «/» for its
    /// commands, left of the paperclip; the reply keyboard's toggle in the field (the keys while the keyboard is
    /// hidden, the text keyboard while it is shown); the keyboard's placeholder, if the bot gave one.
    private func updateBotInputButtons() {
        guard let inputBar = self.contentView?.inputBar else {
            return
        }
        guard self.isBot, !self.showsBotStart, self.header.composer == .allowed else {
            inputBar.leadingButton = nil
            inputBar.fieldButton = nil
            return
        }
        let colors = postComments2k17Colors(theme: self.presentationData.theme)
        if case let .webView(text, _)? = self.botMenu {
            inputBar.leadingButton = .title(text.isEmpty ? self.botStrings.menu : text)
        } else if !self.botCommands.isEmpty {
            inputBar.leadingButton = .glyph(DialogBots2k17Icon.commands.image(color: colors.attachGlyph), accessibilityLabel: self.botStrings.commands)
        } else {
            inputBar.leadingButton = nil
        }
        if let replyKeyboard = self.replyKeyboard {
            let isShown = self.bottomPanel == .replyKeyboard
            let icon: DialogBots2k17Icon = isShown ? .textKeyboard : .botKeyboard
            inputBar.fieldButton = (icon.image(color: colors.smileGlyph), isShown ? self.botStrings.hideKeyboard : self.botStrings.showKeyboard)
            inputBar.placeholderOverride = replyKeyboard.placeholder ?? self.strings.placeholder
        } else {
            inputBar.fieldButton = nil
            inputBar.placeholderOverride = self.strings.placeholder
        }
    }

    /// Puts `panel` in the system keyboard's place (the keyboard goes), or nothing.
    private func setBottomPanel(_ panel: DialogScreen2k17BottomPanel) {
        if self.bottomPanel == panel {
            return
        }
        self.bottomPanel = panel
        if panel != .none {
            self.contentView?.inputBar.unfocus()
        }
        self.updateBottomPanel(animated: true)
        self.updateBotInputButtons()
    }

    /// The panel in the keyboard's place as `bottomPanel` says, with the bot's keyboard or commands now.
    private func updateBottomPanel(animated: Bool) {
        guard let contentView = self.contentView else {
            return
        }
        let theme = self.presentationData.theme
        let colors = dialogBots2k17Colors(theme: theme)
        switch self.bottomPanel {
        case .none:
            contentView.setBottomPanel(.none, replyKeyboard: nil, commands: [], colors: colors, isDark: theme.overallDarkAppearance, animated: animated)
        case .replyKeyboard:
            if let replyKeyboard = self.replyKeyboard {
                contentView.setBottomPanel(.replyKeyboard, replyKeyboard: replyKeyboard, commands: [], colors: colors, isDark: theme.overallDarkAppearance, animated: animated)
            } else {
                self.bottomPanel = .none
                contentView.setBottomPanel(.none, replyKeyboard: nil, commands: [], colors: colors, isDark: theme.overallDarkAppearance, animated: animated)
            }
        case .commands:
            contentView.setBottomPanel(.commands, replyKeyboard: nil, commands: self.botCommands, colors: colors, isDark: theme.overallDarkAppearance, animated: animated)
        }
    }

    /// The bot's reply keyboard changed: a new one opens in the keyboard's place, as Telegram's chat opens it, unless the
    /// account closed it, writes something, or cannot write; a keyboard the bot took away goes.
    private func replyKeyboardUpdated(_ keyboard: Dialog2k17ReplyKeyboard?) {
        let previous = self.replyKeyboard
        self.replyKeyboard = keyboard
        if let keyboard {
            let isNew = previous?.message.id != keyboard.message.id
            let isClosed = dialogScreen2k17ClosedKeyboards[self.peer.id] == keyboard.message.id
            let fieldIsEmpty = self.contentView?.inputBar.text.isEmpty ?? true
            if isNew && !isClosed && fieldIsEmpty && !self.showsBotStart && self.header.composer == .allowed && self.replyTarget == nil {
                self.setBottomPanel(.replyKeyboard)
            } else if self.bottomPanel == .replyKeyboard {
                self.updateBottomPanel(animated: false)
            }
        } else if self.bottomPanel == .replyKeyboard {
            self.setBottomPanel(.none)
        }
        self.updateBotInputButtons()
    }

    /// The toggle in the field: the reply keyboard in the keyboard's place, or back to the text with the system keyboard
    /// (the keyboard stays closed until the bot sends another).
    private func toggleReplyKeyboard() {
        guard let keyboard = self.replyKeyboard else {
            return
        }
        if self.bottomPanel == .replyKeyboard {
            dialogScreen2k17ClosedKeyboards[self.peer.id] = keyboard.message.id
            self.setBottomPanel(.none)
            self.contentView?.inputBar.focus()
        } else {
            self.setBottomPanel(.replyKeyboard)
        }
    }

    /// The field is being written in: the bot's panel gives way to the system keyboard (a reply keyboard stays closed
    /// until the bot sends another, as Telegram's does).
    private func inputEditingBegan() {
        if self.bottomPanel == .none {
            return
        }
        if self.bottomPanel == .replyKeyboard, let keyboard = self.replyKeyboard, !keyboard.flags.contains(.persistent) {
            dialogScreen2k17ClosedKeyboards[self.peer.id] = keyboard.message.id
        }
        self.setBottomPanel(.none)
    }

    /// The system keyboard went: a bot's persistent reply keyboard comes back in its place, as Telegram's does.
    private func inputEditingEnded() {
        guard let keyboard = self.replyKeyboard, keyboard.flags.contains(.persistent), self.bottomPanel == .none, self.isAppeared, !self.showsBotStart, self.header.composer == .allowed else {
            return
        }
        if dialogScreen2k17ClosedKeyboards[self.peer.id] == keyboard.message.id {
            return
        }
        self.setBottomPanel(.replyKeyboard)
    }

    /// The button left of the paperclip: the bot's web app (its menu), or its commands in the keyboard's place (again: they
    /// go).
    private func botLeadingButtonPressed() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        if case let .webView(text, url)? = self.botMenu {
            self.setBottomPanel(.none)
            self.openBotWebApp(title: text, url: url, simple: false, source: .menu)
            return
        }
        if self.bottomPanel == .commands {
            self.setBottomPanel(.none)
        } else if !self.botCommands.isEmpty {
            self.setBottomPanel(.commands)
        }
    }

    /// A command from the list: sent as «/command», as Telegram's command list sends it; the list goes.
    private func botCommandPressed(_ command: BotCommand) {
        self.setBottomPanel(.none)
        self.sendBotText("/" + command.text, replyTo: nil)
    }

    /// A button of the reply keyboard; a one-time keyboard closes once its button sent its text.
    private func replyKeyboardButtonPressed(_ button: ReplyMarkupButton) {
        guard let keyboard = self.replyKeyboard else {
            return
        }
        if case .text = button.action, keyboard.flags.contains(.once) {
            dialogScreen2k17ClosedKeyboards[self.peer.id] = keyboard.message.id
            self.setBottomPanel(.none)
        }
        self.performBotButton(button, message: keyboard.message, fromReplyKeyboard: true)
    }

    /// A bot's button (of an inline keyboard under `message`, or of the reply keyboard `message` carries), as Telegram's
    /// chat performs it (ChatMessageItemView.performMessageButtonAction, ChatButtonKeyboardInputNode): its text sent, its
    /// link opened (a link whose address the button hides, behind Telegram's confirmation), its callback asked of the
    /// bot (its answer as a toast or an alert, or a link), its web app in Telegram's opener, an inline query in this chat
    /// typed in Telegram's chat, a profile opened, a text copied; anything else in Telegram's chat (at the message for an
    /// inline button; a reply keyboard's in Telegram's chat with the keyboard).
    private func performBotButton(_ button: ReplyMarkupButton, message: EngineMessage, fromReplyKeyboard: Bool) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let openInTelegram: () -> Void = { [weak self] in
            guard let self else {
                return
            }
            if fromReplyKeyboard {
                self.openTelegramChat()
            } else {
                self.openTelegramChat(at: message.id)
            }
        }
        switch button.action {
        case .text:
            // An inline button's text answers its message; a reply keyboard's, the message being answered if any (as
            // Telegram's chat sends them).
            self.sendBotText(button.title, replyTo: fromReplyKeyboard ? nil : message.id)
        case let .url(url):
            self.openUrl(url, concealed: !url.hasPrefix("tg://"))
        case let .callback(requiresPassword, _):
            if requiresPassword {
                // Telegram's chat asks for the password.
                openInTelegram()
            } else {
                self.requestBotCallback(message: message, button: button)
            }
        case let .switchInline(samePeer, query, _):
            // The inline query in this chat: Telegram's chat with «@bot query» in its field; for another chat Telegram's
            // chat picks it.
            if samePeer, let addressName = self.inlineBotAddressName(message: message), let navigationController = self.navigationController as? NavigationController {
                self.contentView?.inputBar.unfocus()
                self.openTelegramChatImpl(navigationController, "@\(addressName) \(query)")
            } else {
                openInTelegram()
            }
        case let .openWebView(url, simple):
            self.openBotWebApp(title: button.title, url: url, simple: simple, source: .generic)
        case let .openUserProfile(peerId):
            self.openPeer(id: peerId)
        case let .copyText(payload):
            UIPasteboard.general.string = payload
            self.presentToast(.copy(text: self.strings.textCopied))
        case .disabled:
            break
        case .requestPhone, .requestMap, .openWebApp, .payment, .urlAuth, .setupPoll, .requestPeer:
            openInTelegram()
        }
    }

    /// The bot whose inline query a button switches to: the message's via-bot, else its author (Telegram's rule); its
    /// username.
    private func inlineBotAddressName(message: EngineMessage) -> String? {
        for attribute in message.attributes {
            if let attribute = attribute as? InlineBotMessageAttribute, let peerId = attribute.peerId, let peer = message.peers[peerId] {
                return EnginePeer(peer).addressName
            }
        }
        return message.author?.addressName ?? self.peer.addressName
    }

    /// A button's or a command's text sent to the bot as the account's message, as an answer to `replyTo` (else to the
    /// message being answered, whose panel goes) (through Telegram's chat for a bot that asks for Stars, with the text in
    /// its field).
    private func sendBotText(_ text: String, replyTo: EngineMessage.Id?) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        guard self.header.composer == .allowed, !self.showsBotStart else {
            return
        }
        if self.sendsThroughTelegram {
            guard let navigationController = self.navigationController as? NavigationController else {
                return
            }
            self.contentView?.inputBar.unfocus()
            self.openTelegramChatImpl(navigationController, text)
            return
        }
        var replyTo = replyTo
        if replyTo == nil, let replyTarget = self.replyTarget, replyTarget.message.id.namespace == Namespaces.Message.Cloud {
            replyTo = replyTarget.message.id
        }
        self.history.send(text: text, entities: [], replyTo: replyTo)
        self.setReplyTarget(nil)
    }

    /// A callback button: the bot is asked (Telegram's requestMessageActionCallback for the message, or the message that
    /// replaced it), and its answer shown as Telegram's chat shows it: an alert, a toast, or a link opened. One at a time.
    private func requestBotCallback(message: EngineMessage, button: ReplyMarkupButton) {
        guard case let .callback(_, data) = button.action else {
            return
        }
        let messageId = message._asMessage().callbackTargetMessageId
        self.botCallbackDisposable.set((self.context.engine.messages.requestMessageActionCallback(messageId: messageId, isGame: false, password: nil, data: data)
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self, self.isAppeared else {
                return
            }
            switch result {
            case .none:
                break
            case let .alert(text):
                self.presentAlert(text)
            case let .toast(text):
                self.presentToast(.info(title: nil, text: text, timeout: nil, customUndoText: nil))
            case let .url(url):
                self.openUrl(url, concealed: false)
            }
        }))
    }

    /// The bot's web app (a button's, or its menu's) in Telegram's opener, over this screen.
    private func openBotWebApp(title: String, url: String, simple: Bool, source: ChatOpenWebViewSource) {
        self.contentView?.inputBar.unfocus()
        self.context.sharedContext.openWebApp(context: self.context, parentController: self, updatedPresentationData: nil, botPeer: self.peer, chatPeer: self.peer, threadId: nil, buttonText: title, url: url, simple: simple, source: source, skipTermsOfService: false, payload: nil, verifyAgeCompletion: nil)
    }

    /// Telegram's own chat with the peer at `messageId`, pushed over this screen (what only it does with a bot's button).
    private func openTelegramChat(at messageId: EngineMessage.Id) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.contentView?.inputBar.unfocus()
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(self.peer), subject: .message(id: .id(messageId), highlight: nil, timecode: nil, setupReply: false), keepStack: .always, useExisting: false, forceOpenChat: true, showsUnreadChatsBackBadge: false))
    }

    // MARK: - Slow mode

    /// Slow mode holding the account back now: a time still to come, or the last message still being sent; nil while
    /// the account may send (or may not write at all).
    private var activeSlowMode: Dialog2k17SlowMode? {
        guard self.header.composer == .allowed, let slowMode = self.header.slowMode else {
            return nil
        }
        switch slowMode {
        case let .until(timestamp):
            return timestamp > Int32(Date().timeIntervalSince1970) ? slowMode : nil
        case .pendingMessage:
            return slowMode
        }
    }

    /// The countdown in the send button's place («0:45»; the interval while the last message is being sent), ticking on
    /// every second until it runs out, when the send button comes back.
    private func updateSlowMode() {
        guard let inputBar = self.contentView?.inputBar else {
            return
        }
        var countdown: (text: String, accessibilityLabel: String)?
        var ticks = false
        switch self.activeSlowMode {
        case let .until(timestamp):
            let time = self.inputStrings.slowmodeTime(timestamp - Int32(Date().timeIntervalSince1970))
            countdown = (time, self.strings.slowModeAccessibility(time))
            ticks = true
        case .pendingMessage:
            let time = self.slowModeTimeout.map { self.inputStrings.slowmodeTime($0) } ?? "…"
            countdown = (time, self.strings.slowModePending)
        case .none:
            break
        }
        inputBar.countdown = countdown
        self.slowModeTimer?.invalidate()
        self.slowModeTimer = nil
        if ticks {
            // The next tick on the next whole second, when the countdown's seconds change.
            let now = Date().timeIntervalSince1970
            let timeout = max(0.05, ceil(now) - now + 0.01)
            let timer = SwiftSignalKit.Timer(timeout: timeout, repeat: false, completion: { [weak self] in
                self?.updateSlowMode()
            }, queue: Queue.mainQueue())
            self.slowModeTimer = timer
            timer.start()
        }
    }

    /// Why nothing was sent: when the next message may go, or that the last one is still being sent. A new toast takes
    /// the place of the last one.
    private func presentSlowModeToast() {
        let text: String
        switch self.activeSlowMode {
        case let .until(timestamp):
            text = self.strings.slowModeWait(self.inputStrings.slowmodeTime(timestamp - Int32(Date().timeIntervalSince1970)))
        case .pendingMessage:
            text = self.strings.slowModePending
        case .none:
            return
        }
        let previousToast = self.slowModeToast
        previousToast?.dismissWithCommitActionAndReplacementAnimation()
        let controller = UndoOverlayController(presentationData: self.presentationData, content: .info(title: nil, text: text, timeout: nil, customUndoText: nil), elevatedLayout: false, animateInAsReplacement: previousToast != nil, action: { _ in
            return false
        })
        self.slowModeToast = controller
        self.present(controller, in: .current)
    }

    private func send(text: String) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || self.header.composer != .allowed || self.showsBotStart {
            return
        }
        if self.activeSlowMode != nil {
            // Slow mode: nothing goes, the text stays in the field.
            self.presentSlowModeToast()
            return
        }
        if self.sendsThroughTelegram {
            // Telegram's chat asks for the Stars, offers Premium or to unblock, with the text in its field.
            self.openTelegramChat()
            return
        }
        var replyTo: EngineMessage.Id?
        if let replyTarget = self.replyTarget, replyTarget.message.id.namespace == Namespaces.Message.Cloud {
            replyTo = replyTarget.message.id
        }
        // The field has no formatting: the history finds the links, mentions and hashtags itself.
        self.history.send(text: trimmed, entities: [], replyTo: replyTo)
        self.setReplyTarget(nil)
        // The list scrolls to the bottom (the state's sentCount); the typing stops with the empty field.
        self.contentView?.inputBar.text = ""
    }

    /// Reply mode on `message` (its panel over the field), the field focused; nil ends it.
    private func setReplyTarget(_ message: Dialog2k17Message?) {
        if self.replyTarget == nil && message == nil {
            return
        }
        self.replyTarget = message
        self.updateReplyPanel()
        if message != nil {
            self.contentView?.inputBar.focus()
        }
    }

    /// The panel over the field for the message answered: its author, one line of it.
    private func updateReplyPanel() {
        guard let contentView = self.contentView else {
            return
        }
        guard let replyTarget = self.replyTarget else {
            contentView.setReplyPanel(nil)
            return
        }
        let presentationData = self.presentationData
        let message = replyTarget.message
        let author = message.author ?? (replyTarget.isOutgoing ? nil : self.peer)
        let name = author?.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder) ?? ""
        var text = ""
        var isMedia = false
        switch messagesRow2k17MessagePreview(message: message, presentationData: presentationData, contentSettings: self.context.currentContentSettings.with { $0 }, accountPeerId: self.context.account.peerId) {
        case let .text(value):
            text = value
        case let .media(value):
            text = value
            isMedia = true
        case .none, .draft, .typing:
            break
        }
        contentView.setReplyPanel(DialogScreen2k17ReplyModel(name: name, text: text, isMedia: isMedia))
    }

    /// Telegram's chat with the person, pushed over this screen, with the text typed so far in its field (the bar is
    /// emptied, the reply dropped): the paperclip, the microphone, content the list does not draw, a message only
    /// Telegram's chat can send.
    private func openTelegramChat() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        var text: String?
        if let inputBar = self.contentView?.inputBar {
            inputBar.unfocus()
            if !inputBar.text.isEmpty {
                text = inputBar.text
                inputBar.text = ""
            }
        }
        self.setReplyTarget(nil)
        self.openTelegramChatImpl(navigationController, text)
    }

    // MARK: - The messages

    private func listAction(_ action: Dialog2k17MessageAction) {
        if self.isMenuOpen {
            self.setMenuOpen(false)
        }
        switch action {
        case let .menu(message, _):
            self.openMessageMenu(message)
        case let .openMedia(_, media):
            self.openMedia(media)
        case let .openUrl(url):
            self.openUrl(url, concealed: false)
        case let .openPeer(peerId):
            self.openPeer(id: peerId)
        case let .openHashtag(hashtag):
            self.openHashtag(hashtag)
        case let .resend(message):
            self.history.resend(message)
        case .openInTelegram:
            self.openTelegramChat()
        case let .openComments(message):
            self.openComments(message)
        case let .inlineButton(_, message, button):
            self.performBotButton(button, message: message, fromReplyKeyboard: false)
        }
    }

    /// A channel post's comments row: the reference's «Запись» screen (PostScreen2k17) with the post (an album's every
    /// message) on top, scrolled to its newest comments with the field focused, as the News tab opens it from a post.
    private func openComments(_ message: Dialog2k17Message) {
        guard let newest = message.album.last else {
            return
        }
        self.contentView?.inputBar.unfocus()
        // The post screen reads the channel's reactions itself (its thread watches the post).
        let post = NewsFeedPost2k17(key: newest.index, messages: message.album, channel: self.peer, allowedReactions: nil, maxReactionCount: nil)
        self.push(PostScreen2k17(context: self.context, post: post, focusComments: true))
    }

    /// A long press on a bubble: the reference's sheet, once Telegram tells what may be done with the message (an
    /// album's every message).
    private func openMessageMenu(_ message: Dialog2k17Message) {
        self.contentView?.inputBar.unfocus()
        let ids = Set(message.album.map { $0.id })
        let context = self.context
        self.messageMenuDisposable.set((combineLatest(
            context.sharedContext.chatAvailableMessageActions(engine: context.engine, accountPeerId: context.account.peerId, messageIds: ids, keepUpdated: false) |> take(1),
            self.history.canDeleteForEveryone([message]) |> take(1)
        )
        |> deliverOnMainQueue).start(next: { [weak self] actions, canDeleteForEveryone in
            guard let self, self.isAppeared else {
                return
            }
            self.presentMessageMenu(message, actions: actions, canDeleteForEveryone: canDeleteForEveryone)
        }))
    }

    /// «Отправить заново» (a message that was not sent), «Ответить», «Переслать», «Копировать», «Удалить», «Отмена».
    private func presentMessageMenu(_ message: Dialog2k17Message, actions: ChatAvailableMessageActions, canDeleteForEveryone: Bool) {
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        let isSent = !message.isSending && !message.isFailed
        if message.isFailed {
            items.append(ActionSheetButtonItem(title: strings.resend, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.history.resend(message)
            }))
        }
        if isSent && message.message.id.namespace == Namespaces.Message.Cloud && self.header.composer == .allowed {
            items.append(ActionSheetButtonItem(title: strings.reply, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                guard let self else {
                    return
                }
                if self.presentAccountFrozenInfoIfNeeded() {
                    return
                }
                self.setReplyTarget(message)
            }))
        }
        if isSent && actions.options.contains(.forward) && !actions.isCopyProtected {
            items.append(ActionSheetButtonItem(title: strings.forward, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.forward(message)
            }))
        }
        let text = dialogScreen2k17Text(message)
        if !text.isEmpty && !actions.isCopyProtected {
            items.append(ActionSheetButtonItem(title: strings.copy, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                guard let self else {
                    return
                }
                UIPasteboard.general.string = text
                self.presentToast(.copy(text: self.strings.textCopied))
            }))
        }
        // The account's copy may go where Telegram lets it (always in a person's chat and a basic group, not in a
        // supergroup), a message not sent always; everyone's where `canDeleteForEveryone` says (in a channel, only where
        // Telegram lets the account delete the post: an admin's right).
        let canDeleteForMe = !isSent || actions.options.contains(.deleteLocally)
        let deletesForEveryone = isSent && canDeleteForEveryone && (!self.isChannel || actions.options.contains(.deleteGlobally))
        if !actions.disableDelete && (canDeleteForMe || deletesForEveryone) {
            items.append(ActionSheetButtonItem(title: strings.delete, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.openDeleteSheet(message, canDeleteForMe: canDeleteForMe, canDeleteForEveryone: deletesForEveryone)
            }))
        }
        if items.isEmpty {
            return
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// «Удалить для меня» when the account's copy may go alone, «Удалить для меня и для Кирилла» when the person's copy may
    /// go too (in a group «Удалить для всех», when every member's may), «Отмена».
    private func openDeleteSheet(_ message: Dialog2k17Message, canDeleteForMe: Bool, canDeleteForEveryone: Bool) {
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        if canDeleteForMe {
            items.append(ActionSheetButtonItem(title: strings.deleteForMe, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.delete(message, forEveryone: false)
            }))
        }
        if canDeleteForEveryone {
            let title = (self.isGroup || self.isChannel) ? strings.deleteForEveryone : strings.deleteForBoth(self.barPeer.compactDisplayTitle)
            items.append(ActionSheetButtonItem(title: title, color: .destructive, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.delete(message, forEveryone: true)
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    private func delete(_ message: Dialog2k17Message, forEveryone: Bool) {
        if let replyTarget = self.replyTarget, replyTarget.stableId == message.stableId {
            self.setReplyTarget(nil)
        }
        self.history.delete([message], forEveryone: forEveryone)
    }

    /// Telegram's share sheet with the message (an album's every message), as the News screen shares a post.
    private func forward(_ message: Dialog2k17Message) {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .messages(message.album.map { $0._asMessage() }),
            externalShare: false
        ))
        self.present(shareController, in: .window(.root))
    }

    // MARK: - Opening

    /// The person's 2к17 page (the avatar), which the app opens for Telegram's profile of them; a group's 2к17 settings
    /// «Беседа» (the avatar; a topic's, the forum's: openGroupSettings); a channel's 2к17 page, its wall (the avatar),
    /// which the app opens for Telegram's profile of it: back to the wall when the dialog was pushed from it (its compose
    /// pencil), a new page otherwise.
    private func openProfile() {
        if self.isGroup {
            self.openGroupSettings()
            return
        }
        // A channel's direct messages: the channel's page, once the channel is known.
        let pagePeer: EnginePeer
        if self.isMonoforum {
            guard let channel = self.header.displayPeer else {
                return
            }
            pagePeer = channel
        } else {
            pagePeer = self.peer
        }
        self.contentView?.inputBar.unfocus()
        if self.isChannel || self.isMonoforum, let navigationController = self.navigationController as? NavigationController {
            let viewControllers = navigationController.viewControllers
            if let index = viewControllers.firstIndex(where: { $0 === self }), index > 0, let wall = viewControllers[index - 1] as? OldGramChatScreen, wall.oldGramChatPeerId == pagePeer.id, wall.oldGramChatThreadId == nil, !(wall is DialogScreen2k17) {
                let _ = navigationController.popToViewController(viewControllers[index - 1], animated: true)
                return
            }
        }
        let context = self.context
        let peer = pagePeer
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                (self?.navigationController as? NavigationController)?.pushViewController(controller)
            })
        }
    }

    /// The chat's «Вложения» (the menu's «Показать вложения»; a topic's own), pushed over the dialog.
    private func openAttachments() {
        self.contentView?.inputBar.unfocus()
        self.push(ChatAttachments2k17Screen(context: self.context, peer: self.peer, threadId: self.oldGramChatThreadId))
    }

    /// The group's «Беседа» (the menu's «Настройки беседы», the avatar; a forum topic's, the forum's), pushed over the
    /// dialog, in place of Telegram's group info.
    private func openGroupSettings() {
        self.contentView?.inputBar.unfocus()
        self.push(GroupSettings2k17Screen(context: self.context, peer: self.peer))
    }

    /// A mention, a forward's or a reply's author, a group message's author (their avatar): the person's own page for
    /// this dialog's person (the group's settings for the group), else the peer as the «Запись» screen opens one.
    private func openPeer(id peerId: EnginePeer.Id) {
        if peerId == self.peer.id || (self.isMonoforum && peerId == self.header.displayPeer?.id) {
            self.openProfile()
            return
        }
        self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self, let peer else {
                return
            }
            self.openPeer(peer)
        }))
    }

    /// A person's or a broadcast channel's page (the 2к17 pages, which the app opens for Telegram's profile of them;
    /// newsPost2k17OpensPage), any other chat's chat.
    private func openPeer(_ peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.contentView?.inputBar.unfocus()
        if newsPost2k17OpensPage(peer) {
            let context = self.context
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                    (self?.navigationController as? NavigationController)?.pushViewController(controller)
                })
            }
        } else {
            self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), keepStack: .always))
        }
    }

    /// A peer a resolved link opens, the way the link asks, as Telegram's chat opens one.
    private func openResolvedPeer(_ peer: EnginePeer, navigation: ChatControllerInteractionNavigateToPeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        let context = self.context
        switch navigation {
        case .default:
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
        case let .chat(_, subject, peekData):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), subject: subject, keepStack: .always, peekData: peekData))
        case .info:
            if peer.restrictionText(platform: "ios", contentSettings: context.currentContentSettings.with { $0 }) == nil {
                Task { @MainActor [weak self] in
                    guard let self else {
                        return
                    }
                    context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                        (self?.navigationController as? NavigationController)?.pushViewController(controller)
                    })
                }
            }
        case let .withBotStartPayload(botStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), botStart: botStart, keepStack: .always))
        case let .withAttachBot(attachBotStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), attachBotStart: attachBotStart, keepStack: .always))
        case let .withBotApp(botAppStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), botAppStart: botAppStart, keepStack: .always))
        }
    }

    /// A link's target through Telegram's resolver: an alert first for a link whose text shows something else
    /// (`concealed`), its spinner while it resolves, then whatever the link is. "@username" is the peer of that name.
    private func openUrl(_ url: String, concealed: Bool) {
        if url.hasPrefix("@") {
            self.openMention(url)
            return
        }
        self.contentView?.inputBar.unfocus()
        let context = self.context
        self.urlDisposable.set(context.sharedContext.openUserGeneratedUrl(context: context, peerId: self.peer.id, url: url, webpage: nil, concealed: concealed, forceConcealed: false, skipUrlAuth: false, skipConcealedAlert: false, forceDark: false, present: { [weak self] controller in
            self?.present(controller, in: .window(.root))
        }, openResolved: { [weak self] resolved in
            self?.openResolved(resolved)
        }, progress: nil, alertDisplayUpdated: nil, concealedAlertOption: nil))
    }

    private func openResolved(_ resolved: ResolvedUrl) {
        let context = self.context
        context.sharedContext.openResolvedUrl(resolved, context: context, urlContext: .generic, navigationController: self.navigationController as? NavigationController, forceExternal: false, forceUpdate: false, openPeer: { [weak self] peer, navigation in
            self?.openResolvedPeer(peer, navigation: navigation)
        }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak self] controller, arguments in
            self?.present(controller, in: .window(.root), with: arguments)
        }, dismissInput: { [weak self] in
            self?.contentView?.inputBar.unfocus()
        }, contentContext: nil, progress: nil, completion: nil)
    }

    /// "@username": the peer, read by its name (behind Telegram's spinner if it takes a moment), or Telegram's alert that
    /// there is none.
    private func openMention(_ mention: String) {
        let name = mention.hasPrefix("@") ? String(mention.dropFirst()) : mention
        if name.isEmpty {
            return
        }
        let progressDisposable = self.startDelayedProgress(cancelled: { [weak self] in
            self?.peerDisposable.set(nil)
        })
        self.peerDisposable.set((self.context.engine.peers.resolvePeerByName(name: name, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(peer) = result else {
                return .complete()
            }
            return .single(peer)
        }
        |> take(1)
        |> deliverOnMainQueue
        |> afterDisposed {
            Queue.mainQueue().async {
                progressDisposable.dispose()
            }
        }).start(next: { [weak self] peer in
            progressDisposable.dispose()
            guard let self else {
                return
            }
            if let peer {
                self.openPeer(peer)
            } else {
                let presentationData = self.presentationData
                self.present(textAlertController(context: self.context, title: nil, text: presentationData.strings.Resolve_ErrorNotFound, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
            }
        }))
    }

    /// Telegram's search of the hashtag, this chat's messages first, as a hashtag tapped in its chat opens it.
    private func openHashtag(_ hashtag: String) {
        self.contentView?.inputBar.unfocus()
        self.push(self.context.sharedContext.makeHashtagSearchController(context: self.context, peer: self.peer, query: hashtag, stories: false, forceDark: false))
    }

    /// A tap on media in a bubble: a link preview's page; a document once it is loaded; anything else Telegram's viewer
    /// at it, as the chat opens it (the gallery paging through the chat's media, a voice message or a track played, the
    /// map, a sticker's pack). What Telegram has no viewer for opens its chat.
    private func openMedia(_ message: EngineMessage) {
        if let webpage = message.media.first(where: { $0 is TelegramMediaWebpage }) as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content {
            self.openWebpage(message: message, content: content)
            return
        }
        if let file = message.media.first(where: { $0 is TelegramMediaFile }) as? TelegramMediaFile, dialogScreen2k17IsDocument(file) {
            self.openDocument(message: message, file: file)
            return
        }
        if !self.openChatMessage(message) {
            self.openTelegramChat()
        }
    }

    /// Telegram's viewer at `message` in this chat. False if Telegram has none for it.
    @discardableResult
    private func openChatMessage(_ message: EngineMessage) -> Bool {
        guard let navigationController = self.navigationController as? NavigationController else {
            return false
        }
        self.contentView?.inputBar.unfocus()
        // A forum topic's viewer pages through the topic's media, as the topic's chat does.
        var chatLocation: ChatLocation = .peer(id: self.peer.id)
        if let threadId = self.oldGramChatThreadId {
            chatLocation = .replyThread(message: ChatReplyThreadMessage(peerId: self.peer.id, threadId: threadId, channelMessageId: nil, isChannelPost: false, isForumPost: true, isMonoforumPost: false, maxMessage: nil, maxReadIncomingMessageId: nil, maxReadOutgoingMessageId: nil, unreadCount: 0, initialFilledHoles: IndexSet(), initialAnchor: .automatic, isNotAvailable: false))
        }
        return self.context.sharedContext.openChatMessage(OpenChatMessageParams(context: self.context, chatLocation: chatLocation, chatFilterTag: nil, chatLocationContextHolder: nil, message: message._asMessage(), standalone: false, reverseMessageGalleryOrder: false, navigationController: navigationController, dismissInput: { [weak self] in
            self?.contentView?.inputBar.unfocus()
        }, present: { [weak self] controller, arguments, _ in
            self?.present(controller, in: .window(.root), with: arguments)
        }, transitionNode: { _, _, _ in
            // The list does not hand out its tiles: the viewer opens without flying out of one.
            return nil
        }, addToTransitionSurface: { [weak self] view in
            self?.view.addSubview(view)
        }, openUrl: { [weak self] url in
            self?.openUrl(url, concealed: false)
        }, openPeer: { [weak self] peer, navigation in
            self?.openResolvedPeer(EnginePeer(peer), navigation: navigation)
        }, callPeer: { _, _ in
        }, openConferenceCall: { _ in
        }, enqueueMessage: { _ in
        }, sendSticker: nil, sendEmoji: nil, setupTemporaryHiddenMedia: { _, _, _ in
        }, chatAvatarHiddenMedia: { _, _ in
        }))
    }

    /// The link preview's card, as a tap on it in the chat opens it: the page's Instant View if it has one, a video
    /// site's player in the media viewer, else the link.
    private func openWebpage(message: EngineMessage, content: TelegramMediaWebpageLoadedContent) {
        if content.instantPage != nil, let controller = self.context.sharedContext.makeInstantPageController(context: self.context, message: message, sourcePeerType: nil) {
            self.contentView?.inputBar.unfocus()
            self.push(controller)
            return
        }
        if content.file == nil, content.image == nil || content.isMediaLargeByDefault != false, let embedUrl = content.embedUrl, !embedUrl.isEmpty, self.openChatMessage(message) {
            return
        }
        self.openUrl(content.url, concealed: false)
    }

    /// A document: Telegram's viewer once the file is on the device; until then it is loaded (as a tap on it in the
    /// chat does) and opened when it is in, if the screen is still shown. A tap while it loads stops it.
    private func openDocument(message: EngineMessage, file: TelegramMediaFile) {
        let context = self.context
        if self.loadingDocumentId == message.id {
            self.loadingDocumentId = nil
            self.documentStatusDisposable.set(nil)
            self.documentFetchDisposable.set(nil)
            messageMediaFileCancelInteractiveFetch(context: context, messageId: message.id, file: file)
            return
        }
        let isLocal = messageFileMediaResourceStatus(context: context, file: file, message: message, isRecentActions: false)
        |> map { status -> Bool in
            if case .Local = status.fetchStatus {
                return true
            }
            return false
        }
        self.loadingDocumentId = message.id
        var startedFetch = false
        self.documentStatusDisposable.set((isLocal
        |> deliverOnMainQueue).start(next: { [weak self] isLocal in
            guard let self, self.loadingDocumentId == message.id else {
                return
            }
            if isLocal {
                self.loadingDocumentId = nil
                self.documentStatusDisposable.set(nil)
                if self.isAppeared {
                    self.openChatMessage(message)
                }
            } else if !startedFetch {
                startedFetch = true
                self.documentFetchDisposable.set(messageMediaFileInteractiveFetched(context: context, message: message._asMessage(), file: file, userInitiated: true).start())
            }
        }))
    }

    // MARK: - Sheets and toasts

    /// A frozen account can do none of what it asks: Telegram's screen about the freeze instead. True if it was shown.
    private func presentAccountFrozenInfoIfNeeded() -> Bool {
        if self.context.isFrozen {
            self.contentView?.inputBar.unfocus()
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return true
        }
        return false
    }

    /// The sheet's last group: Cancel.
    private func cancelGroup(actionSheet: ActionSheetController) -> ActionSheetItemGroup {
        return ActionSheetItemGroup(items: [
            ActionSheetButtonItem(title: self.strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                actionSheet?.dismissAnimated()
            })
        ])
    }

    private func presentToast(_ content: UndoOverlayContent) {
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }

    /// Telegram's alert with `text` and OK.
    private func presentAlert(_ text: String) {
        let presentationData = self.presentationData
        self.present(textAlertController(context: self.context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
    }

    /// Telegram's spinner over the screen, shown only once a wait has lasted DialogScreen2k17.progressDelay; disposing of
    /// the result takes it away. Its cancel button calls `cancelled`.
    private func startDelayedProgress(cancelled: @escaping () -> Void) -> Disposable {
        let presentationData = self.presentationData
        return (Signal<Never, NoError> { [weak self] _ in
            let controller = OverlayStatusController(theme: presentationData.theme, type: .loading(cancelled: cancelled))
            self?.present(controller, in: .window(.root))
            return ActionDisposable { [weak controller] in
                Queue.mainQueue().async {
                    controller?.dismiss()
                }
            }
        }
        |> runOn(Queue.mainQueue())
        |> delay(DialogScreen2k17.progressDelay, queue: Queue.mainQueue())).start()
    }
}

/// A message's text, an album's texts one under the other.
private func dialogScreen2k17Text(_ message: Dialog2k17Message) -> String {
    return message.album.map { $0.text }.filter { !$0.isEmpty }.joined(separator: "\n")
}

/// A file Telegram opens as a document (its viewer reads it from the device), not one it plays or shows in its gallery
/// or as a sticker.
private func dialogScreen2k17IsDocument(_ file: TelegramMediaFile) -> Bool {
    if file.isVideo || file.isAnimated || file.isVoice || file.isMusic || file.isInstantVideo || file.isSticker || file.isAnimatedSticker || file.isVideoSticker {
        return false
    }
    return true
}

/// A group chat the dialog shows (a basic group, or a supergroup: a channel whose info is a group's), not a person.
private func dialogScreen2k17IsGroup(_ peer: EnginePeer) -> Bool {
    switch peer {
    case .legacyGroup:
        return true
    case let .channel(channel):
        if case .group = channel.info {
            return true
        }
        return false
    default:
        return false
    }
}

/// A broadcast channel the dialog shows (its posts), not a group's supergroup.
private func dialogScreen2k17IsChannel(_ peer: EnginePeer) -> Bool {
    if case let .channel(channel) = peer, case .broadcast = channel.info {
        return true
    }
    return false
}

/// A channel's direct messages (its monoforum): the hook opens them in the dialog for a subscriber only.
private func dialogScreen2k17IsMonoforum(_ peer: EnginePeer) -> Bool {
    if case let .channel(channel) = peer, channel.flags.contains(.isMonoforum) {
        return true
    }
    return false
}

/// A bot's chat.
private func dialogScreen2k17IsBot(_ peer: EnginePeer) -> Bool {
    if case let .user(user) = peer, user.botInfo != nil {
        return true
    }
    return false
}

/// What is in the system keyboard's place: nothing (the keyboard, or the input bar at the bottom), a bot's reply
/// keyboard, or its commands.
private enum DialogScreen2k17BottomPanel: Equatable {
    case none
    case replyKeyboard
    case commands
}

/// Per bot, the reply keyboard (its message) the account closed or used up (a one-time keyboard), while the app runs:
/// it does not open again by itself, as Telegram's chat keeps it closed, until the bot sends another. Main thread only.
private var dialogScreen2k17ClosedKeyboards: [EnginePeer.Id: EngineMessage.Id] = [:]

/// The bar under the list until the history's header comes, from the peer's membership as it was when the screen was
/// made: a channel's for its members (the input bar for those who may post, the notifications' switch for the others)
/// and for the others («Подписаться»); a supergroup's the account is not in («Вступить в беседу» for a public one, the
/// line saying it left or was removed); else the input bar. The history's header has the last word.
private func dialogScreen2k17InitialComposer(_ peer: EnginePeer) -> Dialog2k17Composer {
    // A channel's direct messages take a subscriber's messages as a person's chat does.
    guard case let .channel(channel) = peer, !channel.flags.contains(.isMonoforum) else {
        return .allowed
    }
    switch channel.info {
    case .broadcast:
        if channel.participationStatus != .member {
            return .join
        }
        return channel.hasPermission(.sendText) ? .allowed : .subscriber
    case .group:
        switch channel.participationStatus {
        case .member:
            return .allowed
        case .left:
            return channel.addressName != nil ? .join : .left
        case .kicked:
            return .removed
        }
    }
}

// MARK: - Glyphs

private var dialogScreen2k17ChevronImages: [UInt32: UIImage] = [:]
private var dialogScreen2k17MicrophoneImages: [UInt32: UIImage] = [:]

/// The chevron after the name, pointing down, in `color`: Tokens2k17.DialogBar.titleChevronSize, its strokes' round ends
/// inside it. Cached per colour; main thread only.
private func dialogScreen2k17TitleChevron(color: UIColor) -> UIImage {
    let key = color.argb
    if let image = dialogScreen2k17ChevronImages[key] {
        return image
    }
    let size = Tokens2k17.DialogBar.titleChevronSize
    let lineWidth = Tokens2k17.DialogBar.titleChevronLineWidth
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let inset = lineWidth / 2.0
        context.move(to: CGPoint(x: inset, y: inset))
        context.addLine(to: CGPoint(x: size.width / 2.0, y: size.height - inset))
        context.addLine(to: CGPoint(x: size.width - inset, y: inset))
        context.strokePath()
    }
    dialogScreen2k17ChevronImages[key] = image
    return image
}

/// The reference's microphone in the input bar's send slot (Tokens2k17.DialogBar.Microphone), in `color`, the slot's
/// size (Tokens2k17.PostComments.InputBar.sendSize square). Cached per colour; main thread only.
private func dialogScreen2k17Microphone(color: UIColor) -> UIImage {
    let key = color.argb
    if let image = dialogScreen2k17MicrophoneImages[key] {
        return image
    }
    let side = Tokens2k17.PostComments.InputBar.sendSize
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { rendererContext in
        let context = rendererContext.cgContext
        let microphone = Tokens2k17.DialogBar.Microphone.self
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(microphone.lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        // The capsule.
        let capsule = microphone.capsuleRect
        context.addPath(UIBezierPath(roundedRect: capsule, cornerRadius: capsule.width / 2.0).cgPath)
        context.strokePath()
        // The holder: an arc from the right arm's top down round the bottom and up to the left arm's top (the y axis
        // goes down, so growing angles pass through the bottom).
        let center = microphone.holderCenter
        let radius = microphone.holderRadius
        context.addArc(center: center, radius: radius, startAngle: microphone.holderStartAngle, endAngle: CGFloat.pi - microphone.holderStartAngle, clockwise: false)
        context.strokePath()
        // The stem.
        context.move(to: CGPoint(x: center.x, y: center.y + radius))
        context.addLine(to: CGPoint(x: center.x, y: microphone.stemBottom))
        context.strokePath()
    }
    dialogScreen2k17MicrophoneImages[key] = image
    return image
}

/// The bar's own colours for `theme`: night for a dark theme, day otherwise.
private func dialogScreen2k17BarColors(theme: PresentationTheme) -> Tokens2k17.DialogBar.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.DialogBar.night : Tokens2k17.DialogBar.day
}

// MARK: - The screen's view

/// What the reply panel shows.
private struct DialogScreen2k17ReplyModel {
    let name: String
    let text: String
    /// `text` describes the message's media («Фотография»), rather than being its text.
    let isMedia: Bool
}

/// The rows of the title's menu, their raw values the menu's item ids.
private enum DialogScreen2k17MenuItem: String {
    case attachments
    case toggleMute
    case groupSettings
    case clearHistory
}

/// The screen: the bar, the list under it (the whole screen, inset by the bar and the input bar), the input bar at the
/// bottom, the title's menu while it is open.
private final class DialogScreen2k17ContentView: UIView {
    private let context: AccountContext
    /// A group's screen: its title stops short of the avatar, which is the group's settings.
    private let isGroup: Bool
    /// A channel's screen: its title stops short of the avatar, which is the channel's page.
    private let isChannel: Bool
    /// The avatar is a channel's page (a channel's dialog, a channel's direct messages).
    private let avatarOpensChannel: Bool
    private var presentationData: PresentationData
    private var strings: DialogScreen2k17Strings
    private var currentLayout: ContainerViewLayout?

    let listView: DialogList2k17View
    /// Under the input bar, the full width and down to the screen's bottom (the home indicator's area, the keyboard's).
    private let inputBackgroundView: UIView
    let inputBar: PostCommentInputBar2k17View
    private let replyPanel: DialogScreen2k17ReplyPanelView
    private var showsReplyPanel = false
    private let barView: UIView
    private let barSeparatorView: UIView
    private let backButton: MoreScreen2k17BarButton
    private let titleButton: DialogScreen2k17TitleButton
    private let avatarButton: DialogScreen2k17AvatarButton
    /// The title's menu, hidden while closed.
    private let menuView: TitleMenu2k17View
    /// The menu's rows while it is open (they stay on the panel while it closes).
    private var menuItems: [TitleMenu2k17Item] = []
    private var peer: EnginePeer?
    /// A bot's reply keyboard and its commands in the system keyboard's place (below the screen while not shown), and
    /// which one is shown with how many rows.
    private let replyKeyboardView: Dialog2k17ReplyKeyboardView
    private let commandsView: Dialog2k17BotCommandsView
    private var bottomPanel: DialogScreen2k17BottomPanel = .none
    private var replyKeyboardRowCount = 0
    private var commandCount = 0

    var backPressed: (() -> Void)?
    var titlePressed: (() -> Void)?
    var avatarPressed: (() -> Void)?
    /// A row of the menu was pressed: its id (DialogScreen2k17MenuItem's raw value).
    var menuSelected: ((String) -> Void)?
    var menuDismissRequested: (() -> Void)?
    var cancelReplyPressed: (() -> Void)?
    var replyKeyboardButtonPressed: ((ReplyMarkupButton) -> Void)?
    var commandPressed: ((BotCommand) -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: DialogScreen2k17Strings, isGroup: Bool, isChannel: Bool, avatarOpensChannel: Bool, showsInlineKeyboards: Bool) {
        self.context = context
        self.isGroup = isGroup
        self.isChannel = isChannel
        self.avatarOpensChannel = avatarOpensChannel
        self.presentationData = presentationData
        self.strings = strings

        self.listView = DialogList2k17View(context: context, presentationData: presentationData)
        // In a group the incoming bubbles leave room for their authors' avatars; a channel's posts have none, their
        // view counts and comments instead: set before the list gets its first state.
        self.listView.isGroup = isGroup
        self.listView.isChannel = isChannel
        self.listView.showsInlineKeyboards = showsInlineKeyboards
        self.replyKeyboardView = Dialog2k17ReplyKeyboardView()
        self.replyKeyboardView.isHidden = true
        self.commandsView = Dialog2k17BotCommandsView()
        self.commandsView.isHidden = true
        self.inputBackgroundView = UIView()
        self.inputBar = PostCommentInputBar2k17View(context: context)
        self.replyPanel = DialogScreen2k17ReplyPanelView()
        self.barView = UIView()
        self.barSeparatorView = UIView()
        self.barSeparatorView.isUserInteractionEnabled = false
        self.backButton = MoreScreen2k17BarButton()
        self.titleButton = DialogScreen2k17TitleButton()
        self.avatarButton = DialogScreen2k17AvatarButton()
        self.menuView = TitleMenu2k17View(frame: CGRect())

        super.init(frame: CGRect())

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.titleButton.pressed = { [weak self] in
            self?.titlePressed?()
        }
        self.avatarButton.pressed = { [weak self] in
            self?.avatarPressed?()
        }
        self.replyPanel.cancelPressed = { [weak self] in
            self?.cancelReplyPressed?()
        }
        self.inputBar.heightChanged = { [weak self] in
            self?.inputBarHeightChanged()
        }
        self.menuView.itemSelected = { [weak self] id in
            self?.menuSelected?(id)
        }
        self.menuView.dimTapped = { [weak self] in
            self?.menuDismissRequested?()
        }
        self.replyKeyboardView.buttonPressed = { [weak self] button in
            self?.replyKeyboardButtonPressed?(button)
        }
        self.commandsView.commandPressed = { [weak self] command in
            self?.commandPressed?(command)
        }

        self.addSubview(self.listView)
        self.addSubview(self.inputBackgroundView)
        // A bot's panels in the keyboard's place, under the input bar's shadowless edge.
        self.addSubview(self.replyKeyboardView)
        self.addSubview(self.commandsView)
        self.addSubview(self.inputBar)
        // The title's menu over the list and the input bar, under the bar it slides out from under and the bar's
        // hairline, which stays over the panel's first pixel as in the reference.
        self.addSubview(self.menuView)
        self.addSubview(self.barSeparatorView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, then the avatar, as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleButton)
        self.barView.addSubview(self.avatarButton)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(presentationData: PresentationData, strings: DialogScreen2k17Strings) {
        self.presentationData = presentationData
        self.strings = strings
        self.listView.updatePresentationData(presentationData)
        self.updateColors()
        self.menuView.update(items: self.menuItems, presentationData: presentationData)
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
    }

    /// `showsMuted`: a muted group's speaker after its title.
    func updateBar(peer: EnginePeer, name: String, status: String, showsDevice: Bool, showsMuted: Bool) {
        self.peer = peer
        let colors = moreScreen2k17Colors(theme: self.presentationData.theme)
        let barColors = dialogScreen2k17BarColors(theme: self.presentationData.theme)
        self.titleButton.update(name: name, status: status, showsDevice: showsDevice, showsMuted: showsMuted, nameColor: colors.barForeground, statusColor: barColors.status, deviceColor: barColors.device, hint: self.strings.titleHint, mutedAccessibility: self.strings.mutedAccessibility)
        self.avatarButton.update(context: self.context, theme: self.presentationData.theme, peer: peer, accessibilityLabel: self.avatarAccessibilityLabel)
        if let currentLayout = self.currentLayout {
            self.layoutBar(layout: currentLayout)
        }
    }

    /// The input bar was set up again (its colours, words): its background follows.
    func inputBarUpdated() {
        self.inputBackgroundView.backgroundColor = self.inputBar.backgroundColor ?? postComments2k17Colors(theme: self.presentationData.theme).barBackground
        if let currentLayout = self.currentLayout {
            self.layoutInput(layout: currentLayout, transition: .immediate)
        }
    }

    /// The panel of the message answered over the field; nil takes it away.
    func setReplyPanel(_ model: DialogScreen2k17ReplyModel?) {
        if let model {
            self.replyPanel.update(model: model, colors: postComments2k17Colors(theme: self.presentationData.theme), cancelAccessibilityLabel: self.strings.cancelReply)
            if !self.showsReplyPanel {
                self.showsReplyPanel = true
                self.inputBar.setAccessory(self.replyPanel, height: Tokens2k17.DialogBar.ReplyPanel.height)
            }
        } else if self.showsReplyPanel {
            self.showsReplyPanel = false
            self.inputBar.setAccessory(nil, height: 0.0)
        }
    }

    /// A bot's reply keyboard or its commands in the system keyboard's place, or neither; it slides in and out with the
    /// input bar over it.
    func setBottomPanel(_ panel: DialogScreen2k17BottomPanel, replyKeyboard: Dialog2k17ReplyKeyboard?, commands: [BotCommand], colors: Tokens2k17.DialogBots.Colors, isDark: Bool, animated: Bool) {
        if let replyKeyboard, panel == .replyKeyboard {
            self.replyKeyboardView.update(keyboard: replyKeyboard, colors: colors, isDark: isDark)
            self.replyKeyboardRowCount = replyKeyboard.rows.filter({ !$0.buttons.isEmpty }).count
        }
        if panel == .commands {
            self.commandsView.update(commands: commands, colors: colors, isDark: isDark)
            self.commandCount = commands.count
        }
        self.bottomPanel = panel
        if let currentLayout = self.currentLayout {
            self.layoutInput(layout: currentLayout, transition: animated ? .animated(duration: Tokens2k17.DialogBots.ReplyKeyboard.animationDuration, curve: .easeInOut) : .immediate)
        }
    }

    /// The input bar grew or shrank (its text, the reply panel): the list's end follows.
    private func inputBarHeightChanged() {
        if let currentLayout = self.currentLayout {
            self.layoutInput(layout: currentLayout, transition: .animated(duration: 0.2, curve: .easeInOut))
        }
    }

    // MARK: The title's menu

    /// The title's menu opens under the bar with `items`, or takes them while it is open; or it closes (`items` are not
    /// used then: the rows stay on the panel while it goes).
    func setMenu(isOpen: Bool, items: [TitleMenu2k17Item]) {
        self.titleButton.isOpen = isOpen
        if isOpen {
            self.menuItems = items
            self.menuView.update(items: items, presentationData: self.presentationData)
        }
        self.menuView.setOpen(isOpen, animated: true, completion: nil)
    }

    /// The menu over the whole screen, its panel from the bar's bottom edge.
    private func layoutMenu(layout: ContainerViewLayout) {
        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        self.menuView.frame = CGRect(origin: CGPoint(), size: layout.size)
        self.menuView.updateLayout(size: layout.size, top: barHeight, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
    }

    // MARK: Layout

    func update(layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        self.currentLayout = layout
        let size = layout.size

        self.layoutBar(layout: layout)
        // The list under everything, the whole screen: its content scrolls under the bar and the input bar, clear of
        // them by its insets.
        let listFrame = CGRect(origin: CGPoint(), size: size)
        if self.listView.frame != listFrame {
            transition.updateFrame(view: self.listView, frame: listFrame)
        }
        self.layoutInput(layout: layout, transition: transition)
        self.layoutMenu(layout: layout)
    }

    /// The bar, the status bar's area above it in the bar's colour: the back chevron, the name and status centred right
    /// of the middle as the reference's, the avatar at the right, the hairline under it.
    private func layoutBar(layout: ContainerViewLayout) {
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right
        let tokens = Tokens2k17.DialogBar.self

        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)
        self.barSeparatorView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: UIScreenPixel)

        // The back chevron, its tap target centred on it, where the other 2к17 screens have it.
        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // The avatar, clear of a status island beside the bar (iPhone Duo); its tap target around it.
        let avatarCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - tokens.avatarRightInset - tokens.avatarSize / 2.0
        let avatarCenterY = statusBarHeight + tokens.avatarCenterY
        let avatarTapSize = tokens.avatarTapSize
        self.avatarButton.frame = CGRect(x: moreScreen2k17Round(avatarCenterX - avatarTapSize / 2.0), y: moreScreen2k17Round(avatarCenterY - avatarTapSize / 2.0), width: avatarTapSize, height: avatarTapSize)
        let avatarMinX = avatarCenterX - tokens.avatarSize / 2.0

        // The name and the status, centred on the screen between the back button and the avatar: a long name (a
        // person's, a group's, a channel's, a topic's) is cut short as far from the middle on both sides, clear of the
        // back button and groupTitleAvatarSpacing before the avatar, so that it stays centred.
        let titleMinX = backFrame.maxX + tokens.titleSideSpacing
        let titleMaxX = avatarMinX - tokens.titleSideSpacing
        let available = max(0.0, titleMaxX - titleMinX)
        let centerX = (leftInset + size.width - rightInset) / 2.0 + tokens.titleCenterOffset
        let halfWidth = min(centerX - titleMinX, avatarMinX - tokens.groupTitleAvatarSpacing - centerX)
        self.titleButton.nameLineMaxWidth = max(0.0, halfWidth * 2.0)
        let titleWidth = min(self.titleButton.contentWidth, available)
        var titleX = centerX - titleWidth / 2.0
        titleX = min(titleX, titleMaxX - titleWidth)
        titleX = max(titleX, titleMinX)
        self.titleButton.frame = CGRect(x: moreScreen2k17Round(titleX), y: statusBarHeight, width: titleWidth, height: Tokens2k17.More.barHeight)
    }

    /// The input bar at the bottom: on the keyboard while it is up, else over the home indicator's area (its colour under
    /// it), spanning the bottom edge's strip; the list's bottom inset follows it (the list keeps its newest rows above
    /// it, so the keyboard pushes them up).
    private func layoutInput(layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        let size = layout.size
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let keyboardHeight = layout.inputHeight ?? 0.0
        // A bot's panel in the keyboard's place while the system keyboard is down: the input bar over it.
        var botPanelHeight: CGFloat = 0.0
        if keyboardHeight <= 0.0 {
            let maxHeight = floorToScreenPixels(size.height * Tokens2k17.DialogBots.ReplyKeyboard.maxHeightFraction)
            switch self.bottomPanel {
            case .none:
                break
            case .replyKeyboard:
                botPanelHeight = Dialog2k17ReplyKeyboardView.height(rowCount: self.replyKeyboardRowCount, maxHeight: maxHeight)
            case .commands:
                botPanelHeight = Dialog2k17BotCommandsView.height(count: self.commandCount, maxHeight: maxHeight)
            }
        }
        let panelBottom = size.height - max(bottomInset + botPanelHeight, keyboardHeight)
        let shownPanel: UIView? = botPanelHeight > 0.0 ? (self.bottomPanel == .commands ? self.commandsView : self.replyKeyboardView) : nil
        for view in [self.replyKeyboardView, self.commandsView] as [UIView] {
            if view === shownPanel {
                let frame = CGRect(x: 0.0, y: panelBottom, width: size.width, height: size.height - panelBottom)
                if view.isHidden {
                    // Comes up from under the screen's bottom edge, at its full size.
                    view.isHidden = false
                    view.frame = CGRect(origin: CGPoint(x: 0.0, y: size.height), size: frame.size)
                }
                transition.updateFrame(view: view, frame: frame)
            } else if !view.isHidden {
                // Goes down under the screen's bottom edge, then hides.
                transition.updateFrame(view: view, frame: CGRect(origin: CGPoint(x: 0.0, y: size.height), size: view.frame.size), completion: { [weak self, weak view] _ in
                    guard let self, let view, view.frame.minY >= self.bounds.height else {
                        return
                    }
                    view.isHidden = true
                })
            }
        }
        self.replyKeyboardView.bottomInset = bottomInset
        self.replyKeyboardView.sideInsets = (layout.safeInsets.left, layout.safeInsets.right)
        self.commandsView.bottomInset = bottomInset
        self.commandsView.sideInsets = (layout.safeInsets.left, layout.safeInsets.right)

        let sideInsets = layout.bottomEdgeSideInsets()
        let barWidth = max(0.0, size.width - sideInsets.left - sideInsets.right)
        let inputHeight = self.inputBar.height(width: barWidth)
        let panelTop = panelBottom - inputHeight
        transition.updateFrame(view: self.inputBar, frame: CGRect(x: sideInsets.left, y: panelTop, width: barWidth, height: inputHeight))
        transition.updateFrame(view: self.inputBackgroundView, frame: CGRect(x: 0.0, y: panelTop, width: size.width, height: max(0.0, size.height - panelTop)))

        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        self.listView.setInsets(top: barHeight, bottom: max(0.0, size.height - panelTop), transition: transition)
    }

    /// Colours, texts and glyphs for the current presentation data.
    private func updateColors() {
        let theme = self.presentationData.theme
        let colors = moreScreen2k17Colors(theme: theme)
        let barColors = dialogScreen2k17BarColors(theme: theme)
        self.barView.backgroundColor = colors.barBackground
        self.barSeparatorView.backgroundColor = barColors.separator
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.strings.back)
        self.inputBackgroundView.backgroundColor = self.inputBar.backgroundColor ?? postComments2k17Colors(theme: theme).barBackground
        if let peer = self.peer {
            self.avatarButton.update(context: self.context, theme: theme, peer: peer, accessibilityLabel: self.avatarAccessibilityLabel)
        }
    }

    /// What VoiceOver says for the avatar: the person's profile, the group's settings, the channel's info.
    private var avatarAccessibilityLabel: String {
        if self.avatarOpensChannel {
            return self.strings.channelInfo
        }
        return self.isGroup ? self.strings.groupSettings : self.strings.profileAccessibility
    }
}

// MARK: - The bar's parts

/// The name with the chevron after it (a muted group's speaker between them), the status under it (and the phone after
/// the status); each line centred in the button. A tap opens or closes the menu; it dims while pressed, as the bar's
/// buttons.
private final class DialogScreen2k17TitleButton: UIControl {
    private let nameLabel: UILabel
    private let mutedView: UIImageView
    private let chevronView: UIImageView
    private let statusLabel: UILabel
    private let deviceView: UIImageView
    private var chevronColor: UIColor?
    private var deviceColor: UIColor?
    private var nameWidth: CGFloat = 0.0
    private var statusWidth: CGFloat = 0.0
    private var showsDevice = false
    private var showsMuted = false

    /// The widest the name's line (the name, the speaker, the chevron) may be, the name cut short to fit: a group's
    /// title stops short of the avatar. No limit by default.
    var nameLineMaxWidth: CGFloat = .greatestFiniteMagnitude {
        didSet {
            if self.nameLineMaxWidth != oldValue {
                self.setNeedsLayout()
            }
        }
    }

    var pressed: (() -> Void)?

    /// The menu is open: the chevron points up.
    var isOpen: Bool = false {
        didSet {
            if self.isOpen != oldValue {
                UIView.animate(withDuration: Tokens2k17.TitleMenu.animationDuration, animations: {
                    self.chevronView.transform = self.isOpen ? CGAffineTransform(rotationAngle: CGFloat.pi) : CGAffineTransform.identity
                })
                self.accessibilityTraits = self.isOpen ? [.button, .selected] : .button
            }
        }
    }

    override init(frame: CGRect) {
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.DialogBar.titleFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false
        self.mutedView = UIImageView()
        self.mutedView.isUserInteractionEnabled = false
        self.mutedView.isHidden = true
        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false
        self.statusLabel = UILabel()
        self.statusLabel.font = Tokens2k17.DialogBar.statusFont
        self.statusLabel.numberOfLines = 1
        self.statusLabel.lineBreakMode = .byTruncatingTail
        self.statusLabel.isUserInteractionEnabled = false
        self.deviceView = UIImageView()
        self.deviceView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the title's area gets touches, not only the letters.
        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.nameLabel)
        self.addSubview(self.mutedView)
        self.addSubview(self.chevronView)
        self.addSubview(self.statusLabel)
        self.addSubview(self.deviceView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(name: String, status: String, showsDevice: Bool, showsMuted: Bool, nameColor: UIColor, statusColor: UIColor, deviceColor: UIColor, hint: String, mutedAccessibility: String) {
        self.nameLabel.text = name
        self.nameLabel.textColor = nameColor
        self.statusLabel.text = status
        self.statusLabel.textColor = statusColor
        if self.chevronColor != nameColor {
            self.chevronColor = nameColor
            self.chevronView.image = dialogScreen2k17TitleChevron(color: nameColor)
        }
        if self.deviceColor != deviceColor {
            self.deviceColor = deviceColor
            self.deviceView.image = ProfileIcon2k17.device.image(color: deviceColor)
            self.mutedView.image = MessagesIcon2k17.mute.image(color: deviceColor)
        }
        self.showsDevice = showsDevice
        self.deviceView.isHidden = !showsDevice
        self.showsMuted = showsMuted
        self.mutedView.isHidden = !showsMuted
        self.nameWidth = ceil((name as NSString).size(withAttributes: [.font: Tokens2k17.DialogBar.titleFont]).width)
        self.statusWidth = ceil((status as NSString).size(withAttributes: [.font: Tokens2k17.DialogBar.statusFont]).width)
        self.accessibilityLabel = name
        self.accessibilityValue = showsMuted ? (status.isEmpty ? mutedAccessibility : "\(status), \(mutedAccessibility)") : status
        self.accessibilityHint = hint
        self.setNeedsLayout()
    }

    /// The name's line: the name, then the chevron (a muted group's speaker before it).
    private var chevronSpace: CGFloat {
        let tokens = Tokens2k17.DialogBar.self
        if self.showsMuted {
            return tokens.mutedGlyphSpacing + MessagesIcon2k17.mute.size.width + tokens.mutedGlyphChevronSpacing + tokens.titleChevronSize.width
        }
        return tokens.titleChevronSpacing + tokens.titleChevronSize.width
    }

    /// The status's line: the status, then the phone.
    private var deviceSpace: CGFloat {
        return self.showsDevice ? Tokens2k17.DialogBar.deviceSpacing + ProfileIcon2k17.device.size.width : 0.0
    }

    /// The wider of the two lines.
    var contentWidth: CGFloat {
        return max(min(self.nameWidth + self.chevronSpace, self.nameLineMaxWidth), self.statusWidth + self.deviceSpace)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBar.self
        let width = self.bounds.width

        // The name's line, centred; the name cut short to leave the chevron (and the speaker) room.
        let nameWidth = min(self.nameWidth, max(0.0, min(width, self.nameLineMaxWidth) - self.chevronSpace))
        let nameX = floorToScreenPixels((width - nameWidth - self.chevronSpace) / 2.0)
        self.nameLabel.frame = moreScreen2k17TextFrame(font: tokens.titleFont, x: nameX, baseline: tokens.titleBaseline, maxX: nameX + nameWidth)
        var chevronX = nameX + nameWidth + tokens.titleChevronSpacing
        if self.showsMuted {
            let mutedSize = MessagesIcon2k17.mute.size
            let mutedX = nameX + nameWidth + tokens.mutedGlyphSpacing
            self.mutedView.frame = CGRect(x: mutedX, y: tokens.mutedGlyphTop, width: mutedSize.width, height: mutedSize.height)
            chevronX = mutedX + mutedSize.width + tokens.mutedGlyphChevronSpacing
        }
        // The chevron is turned about its centre: its frame is set through bounds and centre, the transform kept.
        let chevronSize = tokens.titleChevronSize
        self.chevronView.bounds = CGRect(origin: CGPoint(), size: chevronSize)
        self.chevronView.center = CGPoint(x: chevronX + chevronSize.width / 2.0, y: tokens.titleChevronTop + chevronSize.height / 2.0)

        // The status's line, centred; the status cut short to leave the phone room.
        let statusWidth = min(self.statusWidth, max(0.0, width - self.deviceSpace))
        let statusX = floorToScreenPixels((width - statusWidth - self.deviceSpace) / 2.0)
        self.statusLabel.frame = moreScreen2k17TextFrame(font: tokens.statusFont, x: statusX, baseline: tokens.statusBaseline, maxX: statusX + statusWidth)
        let deviceSize = ProfileIcon2k17.device.size
        self.deviceView.frame = CGRect(x: statusX + statusWidth + tokens.deviceSpacing, y: tokens.deviceTop, width: deviceSize.width, height: deviceSize.height)
    }
}

/// The person's or the group's avatar on the bar: Telegram's AvatarNode (the initials on their colour, or the small
/// photo), a circle centred in the button. It dims while pressed.
private final class DialogScreen2k17AvatarButton: UIControl {
    private let avatarNode: AvatarNode
    /// What the avatar shows now: it is set again only when either changes.
    private var currentPeer: EnginePeer?
    private var currentTheme: PresentationTheme?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: Tokens2k17.DialogBar.avatarFontSize))
        self.avatarNode.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the tap target gets touches.
        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.avatarNode.view)

        self.isAccessibilityElement = true
        self.accessibilityTraits = [.button, .image]
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer, accessibilityLabel: String) {
        self.accessibilityLabel = accessibilityLabel
        if self.currentPeer == peer && self.currentTheme === theme {
            return
        }
        self.currentPeer = peer
        self.currentTheme = theme
        let avatarSize = Tokens2k17.DialogBar.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let avatarSize = Tokens2k17.DialogBar.avatarSize
        let size = self.bounds.size
        self.avatarNode.frame = CGRect(x: floorToScreenPixels((size.width - avatarSize) / 2.0), y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)
    }
}

/// The panel over the input bar's field while a message is answered: the blue line, the author's name and one line of
/// the message, the cross that cancels the reply. The input bar places it (setAccessory) and paints under it.
private final class DialogScreen2k17ReplyPanelView: UIView {
    private let lineView: UIView
    private let nameLabel: UILabel
    private let textLabel: UILabel
    private let cancelButton: MoreScreen2k17BarButton

    var cancelPressed: (() -> Void)?

    override init(frame: CGRect) {
        let tokens = Tokens2k17.DialogBar.ReplyPanel.self
        self.lineView = UIView()
        self.lineView.isUserInteractionEnabled = false
        self.lineView.layer.cornerRadius = tokens.lineWidth / 2.0
        self.nameLabel = UILabel()
        self.nameLabel.font = tokens.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.textLabel = UILabel()
        self.textLabel.font = tokens.textFont
        self.textLabel.numberOfLines = 1
        self.textLabel.lineBreakMode = .byTruncatingTail
        self.cancelButton = MoreScreen2k17BarButton()

        super.init(frame: frame)

        self.addSubview(self.lineView)
        self.addSubview(self.nameLabel)
        self.addSubview(self.textLabel)
        self.addSubview(self.cancelButton)

        self.cancelButton.pressed = { [weak self] in
            self?.cancelPressed?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(model: DialogScreen2k17ReplyModel, colors: Tokens2k17.PostComments.Colors, cancelAccessibilityLabel: String) {
        self.lineView.backgroundColor = colors.barAccent
        self.nameLabel.text = model.name
        self.nameLabel.textColor = colors.barAccent
        // The text on one line, its line breaks as spaces.
        self.textLabel.text = model.text.replacingOccurrences(of: "\n", with: " ")
        self.textLabel.textColor = model.isMedia ? colors.barSecondaryText : colors.fieldText
        self.cancelButton.update(image: PostCommentsIcon2k17.cancel.image(color: colors.cancelGlyph), accessibilityLabel: cancelAccessibilityLabel)
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.DialogBar.ReplyPanel.self
        let size = self.bounds.size
        self.lineView.frame = CGRect(x: tokens.lineLeft, y: tokens.lineTop, width: tokens.lineWidth, height: tokens.lineBottom - tokens.lineTop)
        let cancelFrame = CGRect(x: size.width - tokens.cancelTapSize, y: floorToScreenPixels((size.height - tokens.cancelTapSize) / 2.0), width: tokens.cancelTapSize, height: tokens.cancelTapSize)
        self.cancelButton.frame = cancelFrame
        let textMaxX = max(tokens.textLeft, cancelFrame.minX)
        self.nameLabel.frame = moreScreen2k17TextFrame(font: tokens.nameFont, x: tokens.textLeft, baseline: tokens.nameBaseline, maxX: textMaxX)
        self.textLabel.frame = moreScreen2k17TextFrame(font: tokens.textFont, x: tokens.textLeft, baseline: tokens.textBaseline, maxX: textMaxX)
    }
}
