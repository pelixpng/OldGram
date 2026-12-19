import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import GalleryUI
import InstantPageUI
import ChatListUI
import PeerAvatarGalleryUI
import SettingsUI
import ChatPresentationInterfaceState
import AttachmentUI
import ForumCreateTopicScreen
import LegacyInstantVideoController
import StoryContainerScreen
import MediaEditorScreen
import ChatControllerInteraction
import SavedMessagesScreen
import WallpaperGalleryScreen
import ChatMessageNotificationItem
import FaceScanScreen
// OldGram: the design system's own screens of chats (2к17's dialog) and of a forum's topics.
import OldGramDesignSystemCore

// OldGram: `oldGramAllowsDesignSystem` false opens Telegram's chat (or its list of a forum's topics) even where the design
// system has a screen of its own for it (`oldGramOpenChatScreen`, `oldGramOpenForumScreen`): that screen's way to
// Telegram's (`oldGramChatScreen`'s `openTelegramChat` and `openTelegramForum`).
public func navigateToChatControllerImpl(_ params: NavigateToChatControllerParams, oldGramAllowsDesignSystem: Bool = true) {
    if case let .peer(peer) = params.chatLocation {
        let _ = params.context.engine.peers.ensurePeerIsLocallyAvailable(peer: peer).startStandalone()
    }
    
    var requiresAgeVerification: Signal<Bool, NoError> = .single(false)
    if !params.skipAgeVerification, case let .peer(peer) = params.chatLocation {
        requiresAgeVerification = requireAgeVerification(context: params.context, peer: peer)
    }
    
    var viewForumAsMessages: Signal<Bool, NoError> = .single(false)
    if case let .peer(peer) = params.chatLocation, case let .channel(channel) = peer, channel.flags.contains(.isMonoforum) {
        if let linkedMonoforumId = channel.linkedMonoforumId {
            viewForumAsMessages = params.context.engine.data.get(
                TelegramEngine.EngineData.Item.Peer.Peer(id: linkedMonoforumId)
            )
            |> map { peer -> Bool in
                guard case let .channel(channel) = peer else {
                    return false
                }
                return channel.adminRights == nil
            }
        } else {
            viewForumAsMessages = .single(false)
        }
    } else if case let .peer(peer) = params.chatLocation, case let .channel(channel) = peer, channel.flags.contains(.isForum) {
        if channel.flags.contains(.displayForumAsTabs) {
            viewForumAsMessages = .single(true)
        } else {
            viewForumAsMessages = params.context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.CachedData(id: peer.id))
            |> take(1)
            |> map { cachedPeerData in
                if let cachedData = cachedPeerData as? CachedChannelData, case let .known(viewForumAsMessages) = cachedData.viewForumAsMessages, viewForumAsMessages {
                    return true
                } else {
                    return false
                }
            }
        }
    } else if case let .peer(peer) = params.chatLocation, peer.id == params.context.account.peerId {
        viewForumAsMessages = params.context.engine.data.get(
            TelegramEngine.EngineData.Item.Peer.DisplaySavedChatsAsTopics()
        )
        |> map { value in
            return !value
        }
    }
    
    let _ = combineLatest(
        queue: Queue.mainQueue(),
        viewForumAsMessages |> take(1),
        requiresAgeVerification
    ).start(next: { viewForumAsMessages, requiresAgeVerification in
        if requiresAgeVerification, let parentController = params.navigationController.viewControllers.last as? ViewController {
            presentAgeVerification(context: params.context, parentController: parentController, completion: {
                // OldGram: the open after the check is the same open, to the design system's screen or Telegram's chat.
                navigateToChatControllerImpl(params.withSkipAgeVerification(true), oldGramAllowsDesignSystem: oldGramAllowsDesignSystem)
            })
            return
        }
        
        // OldGram: an ordinary open of a forum is the design system's own list of its topics where it has one (2к17's,
        // `oldGramOpenForumScreen`), however Telegram would show it (its list of the topics, the forum's messages); an
        // open of the forum at a message, the system's screen of that message's topic at it.
        if oldGramAllowsDesignSystem && oldGramOpenForumScreen(params) {
            return
        }
        
        if case let .peer(peer) = params.chatLocation, case let .channel(channel) = peer, channel.flags.contains(.isForum), !viewForumAsMessages {
            for controller in params.navigationController.viewControllers.reversed() {
                var chatListController: ChatListController?
                if let controller = controller as? ChatListController {
                    chatListController = controller
                } else if let controller = controller as? TabBarController {
                    chatListController = controller.currentController as? ChatListController
                }
                
                if let chatListController = chatListController {
                    var matches = false
                    if case let .forum(peerId) = chatListController.location, peer.id == peerId {
                        matches = true
                    } else if case let .savedMessagesChats(peerId) = chatListController.location, peer.id == peerId {
                        matches = true
                    } else if case let .forum(peerId) = chatListController.effectiveLocation, peer.id == peerId {
                        matches = true
                    }
                    
                    if matches {
                        let _ = params.navigationController.popToViewController(controller, animated: params.animated)
                        if let activateMessageSearch = params.activateMessageSearch {
                            chatListController.activateSearch(query: activateMessageSearch.1)
                        }
                        return
                    }
                }
            }
            
            let chatListLocation: ChatListControllerLocation
            if case let .peer(peer) = params.chatLocation, case let .channel(channel) = peer, channel.flags.contains(.isMonoforum) {
                chatListLocation = .savedMessagesChats(peerId: peer.id)
            } else {
                chatListLocation = .forum(peerId: peer.id)
            }
            
            let controller = params.context.sharedContext.makeChatListController(context: params.context, location: chatListLocation, controlsHistoryPreload: false, hideNetworkActivityStatus: false, previewing: false, enableDebugActions: false, isSideList: false)
            
            let activateMessageSearch = params.activateMessageSearch
            let chatListCompletion = params.chatListCompletion
            params.navigationController.pushViewController(controller, completion: { [weak controller] in
                guard let controller else {
                    return
                }
                if let activateMessageSearch {
                    controller.activateSearch(query: activateMessageSearch.1)
                }
                
                chatListCompletion(controller)
            })
            
            return
        }
        
        // With the chat side list, Saved Messages opens its own chat and lists its sub-chats in the side list.
        let opensSavedMessagesAsChat = params.context.usesChatSideList && params.navigationController.traitCollection.horizontalSizeClass != .regular
        if !params.forceOpenChat, !viewForumAsMessages, !opensSavedMessagesAsChat, params.subject == nil, case let .peer(peer) = params.chatLocation, peer.id == params.context.account.peerId, params.context.sharedContext.peerHasInfoController(peer) {
            // Decided here, at once: the profile opens instead of the chat. The push follows its local data.
            let context = params.context
            let navigationController = params.navigationController
            let animated = params.animated
            Task { @MainActor [weak navigationController] in
                context.sharedContext.pushPeerInfoController(context: context, peer: peer, push: { controller in
                    navigationController?.pushViewController(controller, animated: animated, completion: {
                    })
                })
            }
            return
        }
        
        // OldGram: an ordinary open of a one-to-one chat with a person or a bot, of a group chat, of a channel, of a
        // forum's topic or of a channel's direct messages as a subscriber sees them (`viewForumAsMessages`: Telegram's
        // chat shows them as one chat to whoever is not the channel's admin), or one at a message of it that the screen
        // agrees to show, is the design system's own screen where it has one (2к17's dialog; a channel's page, the wall;
        // `oldGramOpenChatScreen`). Telegram's chat is then neither looked for nor made; the chat's in-app notifications
        // are removed below all the same.
        let oldGramOpenedChatScreen = oldGramAllowsDesignSystem && oldGramOpenChatScreen(params, monoforumAsChat: viewForumAsMessages)
        var found = false
        var isFirst = true
        if params.useExisting && !oldGramOpenedChatScreen {
            for controller in params.navigationController.viewControllers.reversed() {
                guard let controller = controller as? ChatControllerImpl else {
                    isFirst = false
                    continue
                }
                
                var canMatchThread = controller.chatLocation.threadId == params.chatLocation.asChatLocation.threadId
                var switchToThread = false
                if !canMatchThread && controller.chatLocation.peerId == params.chatLocation.asChatLocation.peerId && controller.subject == nil {
                    canMatchThread = true
                    switchToThread = true
                }
                if case .replyThread = params.chatLocation {
                    if case let .replyThread(replyThread) = params.chatLocation, (replyThread.isForumPost || replyThread.isMonoforumPost) {
                    } else {
                        canMatchThread = false
                        switchToThread = false
                    }
                }
                
                if controller.chatLocation.peerId == params.chatLocation.asChatLocation.peerId && canMatchThread && (controller.subject != .scheduledMessages || controller.subject == params.subject) {
                    if let updateTextInputState = params.updateTextInputState {
                        controller.updateTextInputState(updateTextInputState)
                    }
                    var popAndComplete = true
                    var switchToThreadHandled = false
                    if let subject = params.subject, case let .message(messageSubject, highlight, timecode, setupReply, _) = subject {
                        if case let .id(messageId) = messageSubject {
                            let navigationController = params.navigationController
                            let animated = params.animated
                            let navigateToMessageParams = NavigateToMessageParams(timestamp: timecode, quote: (highlight?.quote).flatMap { quote in NavigateToMessageParams.Quote(string: quote.string, offset: quote.offset) }, subject: highlight?.subject, setupReply: setupReply)
                            let navigateInCurrentThread: () -> Void = { [weak navigationController, weak controller] in
                                guard let controller else {
                                    return
                                }
                                controller.navigateToMessage(messageLocation: .id(messageId, navigateToMessageParams), animated: isFirst || params.forceAnimatedScroll, completion: { [weak navigationController, weak controller] in
                                    if let navigationController = navigationController, let controller = controller {
                                        let _ = navigationController.popToViewController(controller, animated: animated)
                                        params.completion(controller)
                                    }
                                }, customPresentProgress: { [weak navigationController] c, a in
                                    (navigationController?.viewControllers.last as? ViewController)?.present(c, in: .window(.root), with: a)
                                })
                            }

                            if switchToThread {
                                // The message lives in a different thread of the same peer (a link to topic A tapped
                                // inside topic B). Switch the reused controller to the target thread FIRST and seed the
                                // new history node with the message subject, so the thread opens directly at the
                                // message. Searching in the current thread first, as this path used to, could not find
                                // the message, and the fallback that followed either opened the forum's topic list
                                // (pre-12.8.1) or bounced through several navigate → switch → navigate round trips.
                                //
                                // `updateChatLocationThread` calls `completion` from every early return as well, without
                                // applying the subject; the thread id comparison tells the two outcomes apart. Note that
                                // on success `params.completion` fires once the new content is ready to display, which
                                // is earlier than the old path (after the scroll landed); nothing depends on the message
                                // already being on screen at that point.
                                switchToThreadHandled = true
                                let targetThreadId = params.chatLocation.threadId
                                // A nil direction swaps the history node with no animation at all; the old
                                // navigate-then-switch order at least had the follow-up scroll to show motion.
                                let animationDirection = controller.chatLocationThreadSwitchDirection(to: targetThreadId)
                                controller.updateChatLocationThread(threadId: targetThreadId, animationDirection: animationDirection, subject: subject, completion: { [weak navigationController, weak controller] in
                                    guard let controller else {
                                        return
                                    }
                                    if controller.chatLocation.threadId == targetThreadId {
                                        if let navigationController {
                                            let _ = navigationController.popToViewController(controller, animated: animated)
                                        }
                                        params.completion(controller)
                                    } else {
                                        navigateInCurrentThread()
                                    }
                                })
                            } else {
                                navigateInCurrentThread()
                            }
                        }
                        popAndComplete = false
                    } else if params.scrollToEndIfExists && isFirst {
                        controller.scrollToEndOfHistory()
                    } else if let search = params.activateMessageSearch {
                        controller.activateSearch(domain: search.0, query: search.1)
                    } else if let reportReason = params.reportReason {
                        controller.beginReportSelection(reason: reportReason)
                    }
                    
                    // The switch swaps the history node in asynchronously: until then the thread being left is still
                    // the one on screen, so `params.completion` (which may let it read, see `ApplicationChatReadHold`)
                    // waits for it, as on the message subject path above.
                    var completeAfterThreadSwitch = false
                    if switchToThread && !switchToThreadHandled {
                        completeAfterThreadSwitch = popAndComplete
                        controller.updateChatLocationThread(threadId: params.chatLocation.threadId, animationDirection: nil, completion: completeAfterThreadSwitch ? { [weak controller] in
                            if let controller {
                                params.completion(controller)
                            }
                        } : nil)
                    }
                    
                    if popAndComplete {
                        if let _ = params.navigationController.viewControllers.last as? AttachmentController, let controller = params.navigationController.viewControllers[params.navigationController.viewControllers.count - 2] as? ChatControllerImpl, controller.chatLocation == params.chatLocation.asChatLocation {
                            
                        } else {
                            let _ = params.navigationController.popToViewController(controller, animated: params.animated)
                        }
                        if !completeAfterThreadSwitch {
                            params.completion(controller)
                        }
                    }
                    
                    controller.purposefulAction = params.purposefulAction
                    // Entering the chat by any way but a recommendation ends the visit it had.
                    controller.feedRecommendationVisit = params.feedRecommendationVisit
                    if let activateInput = params.activateInput {
                        if case let .replyThread(replyThread) = params.chatLocation, (replyThread.isForumPost || replyThread.isMonoforumPost) {
                        } else {
                            controller.activateInput(type: activateInput)
                        }
                    }
                    if params.changeColors {
                        controller.presentThemeSelection()
                    }
                    if let botStart = params.botStart {
                        controller.startBot(botStart.payload)
                    }
                    if let attachBotStart = params.attachBotStart {
                        controller.presentAttachmentBot(botId: attachBotStart.botId, payload: attachBotStart.payload, justInstalled: attachBotStart.justInstalled)
                    }
                    if let botAppStart = params.botAppStart, case let .peer(peer) = params.chatLocation {
                        controller.presentBotApp(botApp: botAppStart.botApp, botPeer: peer, payload: botAppStart.payload, mode: botAppStart.mode)
                    }
                    params.setupController(controller)
                    found = true
                    break
                }
                isFirst = false
            }
        }
        // OldGram: not when the design system's screen has opened (above).
        if !found && !oldGramOpenedChatScreen {
            let controller: ChatControllerImpl
            if let chatController = params.chatController as? ChatControllerImpl {
                controller = chatController
                if let botStart = params.botStart {
                    controller.updateChatPresentationInterfaceState(interactive: false, { state -> ChatPresentationInterfaceState in
                        return state.updatedBotStartPayload(botStart.payload)
                    })
                }
                if let attachBotStart = params.attachBotStart {
                    controller.presentAttachmentBot(botId: attachBotStart.botId, payload: attachBotStart.payload, justInstalled: attachBotStart.justInstalled)
                }
                if let botAppStart = params.botAppStart, case let .peer(peer) = params.chatLocation {
                    Queue.mainQueue().after(0.1) {
                        controller.presentBotApp(botApp: botAppStart.botApp, botPeer: peer, payload: botAppStart.payload, mode: botAppStart.mode)
                    }
                }
                
                if controller.chatLocation.peerId == params.chatLocation.asChatLocation.peerId && controller.chatLocation.threadId == params.chatLocation.asChatLocation.threadId && (controller.subject != .scheduledMessages || controller.subject == params.subject) {
                    if let updateTextInputState = params.updateTextInputState {
                        controller.updateTextInputState(updateTextInputState)
                    }
                }
            } else {
                controller = ChatControllerImpl(context: params.context, chatLocation: params.chatLocation.asChatLocation, chatLocationContextHolder: params.chatLocationContextHolder, subject: params.subject, botStart: params.botStart, attachBotStart: params.attachBotStart, botAppStart: params.botAppStart, peekData: params.peekData, chatListFilter: params.chatListFilter, chatNavigationStack: params.chatNavigationStack, customChatNavigationStack: params.customChatNavigationStack, showsUnreadChatsBackBadge: params.showsUnreadChatsBackBadge, initialTextInputState: params.updateTextInputState)
                
                if let botAppStart = params.botAppStart, case let .peer(peer) = params.chatLocation {
                    Queue.mainQueue().after(0.1) {
                        controller.presentBotApp(botApp: botAppStart.botApp, botPeer: peer, payload: botAppStart.payload, mode: botAppStart.mode)
                    }
                }
            }
            
            controller.purposefulAction = params.purposefulAction
            controller.feedRecommendationVisit = params.feedRecommendationVisit
            if let search = params.activateMessageSearch {
                controller.activateSearch(domain: search.0, query: search.1)
            }
            let resolvedKeepStack: Bool
            switch params.keepStack {
            case .default:
                if params.navigationController.viewControllers.contains(where: { $0 is StoryContainerScreen }) {
                    resolvedKeepStack = true
                } else {
                    resolvedKeepStack = params.context.sharedContext.immediateExperimentalUISettings.keepChatNavigationStack
                }
            case .always:
                resolvedKeepStack = true
            case .never:
                resolvedKeepStack = false
            }
            if resolvedKeepStack {
                if let pushController = params.pushController {
                    pushController(controller, params.animated, {
                        params.completion(controller)
                    })
                } else {
                    params.navigationController.pushViewController(controller, animated: params.animated, completion: {
                        params.completion(controller)
                    })
                }
            } else {
                // OldGram: `oldGramPushChatScreen` repeats this for the design system's screen of a chat: keep the two
                // alike.
                // OldGram: the root's Settings stay when pushed on its stack (2к17's More pushes them): the chat goes over
                // them, and back from it returns to them, as to Telegram's settings tab. As a tab (2к14, Telegram's tabs)
                // they are never in the stack and the filter is as before.
                let settingsController = (params.navigationController as? TelegramRootControllerInterface)?.getSettingsController()
                // OldGram: the design system's own settings under them (2к17's reference-style list) stay as they do.
                let settingsHomeController = (params.navigationController as? TelegramRootController)?.oldGramSettingsHomeController
                let viewControllers = params.navigationController.viewControllers.filter({ controller in
                    if controller is ForumCreateTopicScreen {
                        return false
                    }
                    if controller === settingsController {
                        return true
                    }
                    if let settingsHomeController, controller === settingsHomeController {
                        return true
                    }
                    if controller is ChatListController {
                        if let parentGroupId = params.parentGroupId {
                            return parentGroupId != .root
                        } else {
                            return true
                        }
                    } else if controller is TabBarController {
                        return true
                    } else {
                        return false
                    }
                })
                if viewControllers.isEmpty {
                    params.navigationController.replaceAllButRootController(controller, animated: params.animated, animationOptions: params.options, completion: {
                        params.completion(controller)
                    })
                } else {
                    if params.useBackAnimation {
                        params.navigationController.viewControllers = [controller] + params.navigationController.viewControllers
                        params.navigationController.replaceControllers(controllers: viewControllers + [controller], animated: params.animated, options: params.options, completion: {
                            params.completion(controller)
                        })
                    } else {
                        params.navigationController.replaceControllersAndPush(controllers: viewControllers, controller: controller, animated: params.animated, options: params.options, completion: {
                            params.completion(controller)
                        })
                    }
                }
            }
            if let activateInput = params.activateInput {
                controller.activateInput(type: activateInput)
            }
            if params.changeColors {
                Queue.mainQueue().after(0.1) {
                    controller.presentThemeSelection()
                }
            }
        }
        
        params.navigationController.currentWindow?.forEachController { controller in
            if let controller = controller as? NotificationContainerController {
                controller.removeItems { item in
                    if let item = item as? ChatMessageNotificationItem {
                        for message in item.messages {
                            switch params.chatLocation {
                            case let .peer(peer):
                                if message.id.peerId == peer.id {
                                    return true
                                }
                            case let .replyThread(replyThreadMessage):
                                if message.id.peerId == replyThreadMessage.peerId {
                                    return true
                                }
                            }
                        }
                    }
                    return false
                }
            }
        }
    })
}

/// OldGram: whether `params` asks for nothing but the chat (or the forum) itself, which the design system's own screens
/// show: Telegram's chat stays for a message to show or to reply to, scheduled or pinned messages (`subject`), a bot,
/// attachment bot or bot app start, a search, a report, a peek, a chat controller given or a way to push it
/// (`chatController`, `pushController`), the colours, text for the input field (`updateTextInputState`) and
/// `forceOpenChat`. With `showingMessage`, a message of the chat to show (`oldGramShownMessageId`) may be the subject too:
/// the design system's screen is then asked whether it shows it (`OldGramChatScreen.oldGramShowMessage`).
private func oldGramIsOrdinaryOpen(_ params: NavigateToChatControllerParams, showingMessage: Bool = false) -> Bool {
    let subjectIsOrdinary = params.subject == nil || (showingMessage && oldGramShownMessageId(params) != nil)
    return subjectIsOrdinary && params.botStart == nil && params.attachBotStart == nil && params.botAppStart == nil && params.activateMessageSearch == nil && params.reportReason == nil && params.peekData == nil && params.chatController == nil && params.pushController == nil && !params.changeColors && params.updateTextInputState == nil && !params.forceOpenChat
}

/// OldGram: the message `params` asks to be shown in its chat, when that is all its `subject` asks: `.message` of a
/// message id (not a time) of the chat opened (for a topic's `.replyThread`, the app takes it to be the topic's), with no
/// video time to play it from (`timecode`) and no reply to set up (`setupReply`), which stay Telegram's. Its highlight (a
/// quote, a poll's option: the design system's screen marks the whole message) and its cached anchor (how Telegram's
/// chat shows the stored message before its surroundings) are Telegram's ways of showing it and do not count. Nil for any
/// other open: the gallery's «Показать в чате», a link to a post, a search result, a notification of a reply are such
/// opens.
private func oldGramShownMessageId(_ params: NavigateToChatControllerParams) -> EngineMessage.Id? {
    guard let subject = params.subject, case let .message(messageSubject, _, timecode, setupReply, _) = subject, case let .id(messageId) = messageSubject, timecode == nil, !setupReply, messageId.peerId == params.chatLocation.peerId else {
        return nil
    }
    return messageId
}

/// OldGram: the design system's screen of `peerId`'s chat (of its topic `threadId`, or of the whole chat for nil) on
/// the stack, the top one first, when the open may go back to one (`useExisting`).
private func oldGramExistingChatScreen(_ params: NavigateToChatControllerParams, peerId: EnginePeer.Id, threadId: Int64?) -> (controller: UIViewController, screen: OldGramChatScreen)? {
    guard params.useExisting else {
        return nil
    }
    for controller in params.navigationController.viewControllers.reversed() {
        if let screen = controller as? OldGramChatScreen, screen.oldGramChatPeerId == peerId, screen.oldGramChatThreadId == threadId {
            return (controller, screen)
        }
    }
    return nil
}

/// OldGram: goes back to the design system's screen `existing` (on the stack) for the open, which first asks it to show
/// `messageId` when one is given; false, with nothing done, when it does not show that message.
private func oldGramReturnToChatScreen(_ existing: (controller: UIViewController, screen: OldGramChatScreen), messageId: EngineMessage.Id?, params: NavigateToChatControllerParams) -> Bool {
    if let messageId, !existing.screen.oldGramShowMessage(messageId) {
        return false
    }
    let _ = params.navigationController.popToViewController(existing.controller, animated: params.animated)
    return true
}

/// OldGram: pushes the design system's new screen `controller` for the open (`oldGramPushChatScreen`), once it agrees
/// to show `messageId` when one is given; false, with nothing pushed, when it does not show that message.
private func oldGramPushNewChatScreen(_ controller: ViewController, messageId: EngineMessage.Id?, params: NavigateToChatControllerParams) -> Bool {
    if let messageId {
        guard let screen = controller as? OldGramChatScreen, screen.oldGramShowMessage(messageId) else {
            return false
        }
    }
    oldGramPushChatScreen(controller, params: params)
    return true
}

/// OldGram: a forum (a supergroup with topics, not a channel's direct messages): its ordinary open is the design system's
/// list of its topics (`oldGramOpenForumScreen`), a topic's the system's chat screen with the topic's id.
private func oldGramIsForum(_ peer: EnginePeer) -> Bool {
    if case let .channel(channel) = peer, case .group = channel.info, channel.flags.contains(.isForum), !channel.flags.contains(.isMonoforum) {
        return true
    }
    return false
}

/// OldGram: opens the design system's own list of a forum's topics (`oldGramChatScreen`, 2к17's ForumTopics2k17Screen)
/// for an ordinary open of the forum (`oldGramIsOrdinaryOpen`), however Telegram would show it (its list of the topics,
/// the forum's messages, its tabs), and tells whether it did; false leaves the open to Telegram. As Telegram's list of a
/// forum, the system's list of the forum already on the stack is gone back to; otherwise a new one is pushed over the
/// stack, as Telegram pushes its list. `chatListCompletion` and `completion` take Telegram's list or chat and are not
/// called. An open of the forum at one of its messages goes to that message's topic (`oldGramOpenForumMessage`).
private func oldGramOpenForumScreen(_ params: NavigateToChatControllerParams) -> Bool {
    guard case let .peer(peer) = params.chatLocation, oldGramIsForum(peer), oldGramChatScreenEntry(context: params.context, peer: peer) != nil else {
        return false
    }
    if !oldGramIsOrdinaryOpen(params) {
        return oldGramOpenForumMessage(params, forum: peer)
    }
    for controller in params.navigationController.viewControllers.reversed() {
        if let screen = controller as? OldGramChatScreen, screen.oldGramChatPeerId == peer.id, screen.oldGramChatThreadId == nil {
            let _ = params.navigationController.popToViewController(controller, animated: params.animated)
            return true
        }
    }
    guard let controller = oldGramChatScreen(context: params.context, peer: peer) else {
        return false
    }
    params.navigationController.pushViewController(controller, animated: params.animated)
    return true
}

/// OldGram: an open of the forum `peer` at one of its messages and nothing else (`oldGramShownMessageId`: the gallery's
/// «Показать в чате» of a topic's photo, a search result), which Telegram's forum would open as its list of the topics:
/// the design system's screen of the message's topic at that message (`oldGramShowTopicScreen`), and tells whether it
/// takes the open. The message's topic is read first (the open has only the message's id): until then nothing shows; a
/// message not stored, or a screen that does not show it, opens as Telegram opens it.
private func oldGramOpenForumMessage(_ params: NavigateToChatControllerParams, forum peer: EnginePeer) -> Bool {
    guard oldGramIsOrdinaryOpen(params, showingMessage: true), let messageId = oldGramShownMessageId(params) else {
        return false
    }
    let _ = (params.context.engine.data.get(TelegramEngine.EngineData.Item.Messages.Message(id: messageId))
    |> deliverOnMainQueue).startStandalone(next: { message in
        if let threadId = message?.threadId, oldGramShowTopicScreen(params, peer: peer, threadId: threadId, messageId: messageId) {
            return
        }
        navigateToChatControllerImpl(params, oldGramAllowsDesignSystem: false)
    })
    return true
}

/// OldGram: the design system's screen of the forum `peer`'s topic `threadId` for the open, at `messageId` when one is
/// given: the one on the stack gone back to (`useExisting`), else a new one pushed as Telegram's chat would be. False,
/// with nothing done, when the system has none for it or it does not show the message.
private func oldGramShowTopicScreen(_ params: NavigateToChatControllerParams, peer: EnginePeer, threadId: Int64, messageId: EngineMessage.Id?) -> Bool {
    if let existing = oldGramExistingChatScreen(params, peerId: peer.id, threadId: threadId) {
        return oldGramReturnToChatScreen(existing, messageId: messageId, params: params)
    }
    guard oldGramIsForum(peer), let controller = oldGramChatScreen(context: params.context, peer: peer, threadId: threadId) else {
        return false
    }
    return oldGramPushNewChatScreen(controller, messageId: messageId, params: params)
}

/// OldGram: opens the design system's own screen of a chat (`oldGramChatScreen`: 2к17's dialog, a broadcast channel's
/// page) for an ordinary open (`oldGramIsOrdinaryOpen`) of a chat with a person, a group or a channel, or of a forum's
/// topic (a `.replyThread` of a forum post: a notification's, a link's, a tap in a list of topics), and tells whether it
/// did; false leaves the open to Telegram's chat. A forum itself is `oldGramOpenForumScreen`'s.
///
/// As with Telegram's chat, the screen of the chat (or of the topic) already on the stack is gone back to
/// (`useExisting`); otherwise a new one is pushed as Telegram's chat would be (`oldGramPushChatScreen`). A topic's forum
/// is read first (the open has only its id): until then nothing shows, and a peer that turns out not to be a forum the
/// system shows (or not to be known) opens Telegram's chat of the topic. `completion` and `setupController` take
/// Telegram's chat and are not called; `activateInput` and `scrollToEndIfExists` are not passed on (the screen opens at
/// the first unread message or at the newest).
///
/// An open at a message of the chat (of the topic) and nothing else (`oldGramShownMessageId`) goes to the screen too,
/// which is asked first to show the message (`OldGramChatScreen.oldGramShowMessage`); if it says no, Telegram's chat
/// opens at the message as before.
///
/// `monoforumAsChat`: a channel's direct messages (a monoforum) open as one chat, as Telegram's chat opens them for a
/// subscriber (not the channel's admin, who gets the list of the users' threads, which stays Telegram's).
private func oldGramOpenChatScreen(_ params: NavigateToChatControllerParams, monoforumAsChat: Bool = false) -> Bool {
    guard oldGramIsOrdinaryOpen(params, showingMessage: true) else {
        return false
    }
    let messageId = oldGramShownMessageId(params)
    switch params.chatLocation {
    case let .peer(peer):
        guard !oldGramIsForum(peer), oldGramChatScreenEntry(context: params.context, peer: peer, monoforumAsChat: monoforumAsChat) != nil else {
            return false
        }
        if let existing = oldGramExistingChatScreen(params, peerId: peer.id, threadId: nil) {
            return oldGramReturnToChatScreen(existing, messageId: messageId, params: params)
        }
        guard let controller = oldGramChatScreen(context: params.context, peer: peer, monoforumAsChat: monoforumAsChat) else {
            return false
        }
        return oldGramPushNewChatScreen(controller, messageId: messageId, params: params)
    case let .replyThread(replyThread):
        guard replyThread.isForumPost, !replyThread.isMonoforumPost, !replyThread.isChannelPost, oldGramChatScreenDesignSystem(context: params.context) != nil else {
            return false
        }
        let peerId = replyThread.peerId
        let threadId = replyThread.threadId
        if let existing = oldGramExistingChatScreen(params, peerId: peerId, threadId: threadId) {
            return oldGramReturnToChatScreen(existing, messageId: messageId, params: params)
        }
        let context = params.context
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
        |> deliverOnMainQueue).startStandalone(next: { peer in
            if let peer, oldGramIsForum(peer), let controller = oldGramChatScreen(context: context, peer: peer, threadId: threadId), oldGramPushNewChatScreen(controller, messageId: messageId, params: params) {
                return
            }
            navigateToChatControllerImpl(params, oldGramAllowsDesignSystem: false)
        })
        return true
    }
}

/// OldGram: pushes the design system's screen of a chat as `navigateToChatControllerImpl` pushes Telegram's chat: over
/// the stack when it is kept (`keepStack`), else in place of what is pushed over the tabs, the chat list and the
/// settings, as below Telegram's chat (`parentGroupId`, `useBackAnimation`, `options`). Keep it alike with that code.
private func oldGramPushChatScreen(_ controller: ViewController, params: NavigateToChatControllerParams) {
    let navigationController = params.navigationController
    let resolvedKeepStack: Bool
    switch params.keepStack {
    case .default:
        if navigationController.viewControllers.contains(where: { $0 is StoryContainerScreen }) {
            resolvedKeepStack = true
        } else {
            resolvedKeepStack = params.context.sharedContext.immediateExperimentalUISettings.keepChatNavigationStack
        }
    case .always:
        resolvedKeepStack = true
    case .never:
        resolvedKeepStack = false
    }
    if resolvedKeepStack {
        navigationController.pushViewController(controller, animated: params.animated, completion: {})
        return
    }
    let settingsController = (navigationController as? TelegramRootControllerInterface)?.getSettingsController()
    let settingsHomeController = (navigationController as? TelegramRootController)?.oldGramSettingsHomeController
    let viewControllers = navigationController.viewControllers.filter({ controller in
        if controller === settingsController {
            return true
        }
        if let settingsHomeController, controller === settingsHomeController {
            return true
        }
        if controller is ChatListController {
            if let parentGroupId = params.parentGroupId {
                return parentGroupId != .root
            } else {
                return true
            }
        } else if controller is TabBarController {
            return true
        } else {
            return false
        }
    })
    if viewControllers.isEmpty {
        navigationController.replaceAllButRootController(controller, animated: params.animated, animationOptions: params.options)
    } else if params.useBackAnimation {
        navigationController.viewControllers = [controller] + navigationController.viewControllers
        navigationController.replaceControllers(controllers: viewControllers + [controller], animated: params.animated, options: params.options)
    } else {
        navigationController.replaceControllersAndPush(controllers: viewControllers, controller: controller, animated: params.animated, options: params.options)
    }
}

/// OldGram: the design system that may show its own screens of chats, or nil for Telegram's: none before a system is
/// chosen (`SharedAccountContextImpl.oldGramDesignSystem`), nor for a support account.
private func oldGramChatScreenDesignSystem(context: AccountContext) -> OldGramDesignSystemEntry? {
    guard let designSystem = (context.sharedContext as? SharedAccountContextImpl)?.oldGramDesignSystem, !context.account.isSupportUser else {
        return nil
    }
    return oldGramDesignSystemEntry(designSystem)
}

/// OldGram: the design system whose own screen of a chat with `peer` may open in place of Telegram's chat
/// (`OldGramDesignSystemEntry.makeChat`, or `makeForum` for a forum), or nil for Telegram's chat. For a person or a bot:
/// not a bot with topics (its chat has a forum's tabs), the account itself (Saved Messages), the service
/// notifications, Replies, Verification Codes, anonymous saved messages or a deleted account, as for the system's page
/// of a person (`SharedAccountContextImpl.oldGramPeerProfile`); a secret chat is not a user peer. For a group or a
/// channel: `oldGramChatScreenAdmitsGroupOrChannel` (a channel's direct messages with `monoforumAsChat`).
private func oldGramChatScreenEntry(context: AccountContext, peer: EnginePeer, monoforumAsChat: Bool = false) -> OldGramDesignSystemEntry? {
    guard let entry = oldGramChatScreenDesignSystem(context: context) else {
        return nil
    }
    switch peer {
    case let .user(user):
        // OldGram: bots too (the dialog draws their keyboards and commands), but not a bot with topics.
        if let botInfo = user.botInfo, botInfo.flags.contains(.hasForum) {
            return nil
        }
        guard peer.id != context.account.peerId, !peer.id.isTelegramNotifications, !peer.id.isRepliesOrVerificationCodes, !peer.id.isAnonymousSavedMessages, !peer.isDeleted else {
            return nil
        }
    case .legacyGroup, .channel:
        guard oldGramChatScreenAdmitsGroupOrChannel(peer, monoforumAsChat: monoforumAsChat) else {
            return nil
        }
    default:
        return nil
    }
    return entry
}

/// OldGram: a group or a channel the design system's screens show: a basic group that was not upgraded to a supergroup
/// (Telegram's chat of the old group leads to the new one), the account in it or not any more (left, removed); a
/// supergroup, the account in it, removed from it or not in it (a public group seen from a link, which the screen
/// offers to join), a forum among them (its list of topics, its topics); a broadcast channel, followed or not. A
/// channel's direct messages (a monoforum) only with `monoforumAsChat` (a subscriber's open of them as one chat); an
/// admin's list of their threads stays Telegram's.
private func oldGramChatScreenAdmitsGroupOrChannel(_ peer: EnginePeer, monoforumAsChat: Bool = false) -> Bool {
    switch peer {
    case let .legacyGroup(group):
        return group.migrationReference == nil
    case let .channel(channel):
        if channel.flags.contains(.isMonoforum) {
            return monoforumAsChat
        }
        return true
    default:
        return false
    }
}

/// OldGram: the design system's own screen of `peer`'s chat (`oldGramChatScreenEntry`), or nil for Telegram's: a forum's
/// list of its topics (`makeForum`) for a forum without `threadId`, the system's page of a broadcast channel
/// (`oldGramChannelPageScreen`), the system's chat screen (2к17's dialog, `makeChat`) for a person, a group, or a forum's
/// topic `threadId`. What the screen does not do itself opens Telegram's own chat (`openTelegramChat`: the topic's chat
/// for a topic) or list of the topics (`openTelegramForum`), pushed over the screen, a new one, with the text given in
/// its input field and the keyboard up, without asking the design system again. `monoforumAsChat`: a channel's direct
/// messages opened by a subscriber (`oldGramOpenChatScreen`).
func oldGramChatScreen(context: AccountContext, peer: EnginePeer, threadId: Int64? = nil, monoforumAsChat: Bool = false) -> ViewController? {
    guard let entry = oldGramChatScreenEntry(context: context, peer: peer, monoforumAsChat: monoforumAsChat) else {
        return nil
    }
    // OldGram: a broadcast channel's chat is the system's page of the channel where it has one (2к17's wall).
    if threadId == nil, let page = oldGramChannelPageScreen(context: context, peer: peer) {
        return page
    }
    if let threadId {
        guard oldGramIsForum(peer) else {
            return nil
        }
        return entry.makeChat(context: context, peer: peer, threadId: threadId, openTelegramChat: { navigationController, inputText in
            oldGramOpenTelegramForumThread(context: context, peerId: peer.id, threadId: threadId, navigationController: navigationController, inputText: inputText)
        })
    }
    if oldGramIsForum(peer) {
        return entry.makeForum(context: context, peer: peer, openTelegramForum: { navigationController in
            navigateToChatControllerImpl(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always, useExisting: false), oldGramAllowsDesignSystem: false)
        })
    }
    return entry.makeChat(context: context, peer: peer, threadId: nil, openTelegramChat: { navigationController, inputText in
        navigateToChatControllerImpl(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), updateTextInputState: oldGramInputState(inputText), activateInput: .text, keepStack: .always, useExisting: false, showsUnreadChatsBackBadge: false), oldGramAllowsDesignSystem: false)
    })
}

/// OldGram: the design system's own page of the broadcast channel `peer` (2к17's wall, ChannelScreen2k17), which stands
/// for the channel's chat as the user asked: the same page the profile route opens (`SharedAccountContextImpl
/// .oldGramPeerProfile` in the generic mode: `OldGramDesignSystemEntry.makePeerProfile`, with Telegram's profile behind
/// it, which `makeChat` has no way to give), conforming to `OldGramChatScreen` so that it is found on the stack and asked
/// to show a post. Pushed where the chat would be (`.default`, not the profile's `.modalInLargeLayout`). Nil for any
/// other peer, or a system without such a page (its `makeChat` is asked then). The hook runs on the main thread.
private func oldGramChannelPageScreen(context: AccountContext, peer: EnginePeer) -> ViewController? {
    guard case let .channel(channel) = peer, case .broadcast = channel.info, !channel.flags.contains(.isMonoforum), let sharedContext = context.sharedContext as? SharedAccountContextImpl else {
        return nil
    }
    let page = MainActor.assumeIsolated {
        return sharedContext.oldGramPeerProfile(context: context, peer: peer, mode: .generic)
    }
    guard let page, page is OldGramChatScreen else {
        return nil
    }
    page.navigationPresentation = .default
    return page
}

/// OldGram: the input field's state with `inputText`, or nil for none.
private func oldGramInputState(_ inputText: String?) -> ChatTextInputState? {
    guard let inputText, !inputText.isEmpty else {
        return nil
    }
    return ChatTextInputState(inputText: NSAttributedString(string: inputText))
}

/// OldGram: Telegram's own chat of the forum topic `threadId` (a topic's way to Telegram's chat from the design system's
/// screen of it), pushed on `navigationController` once the topic's info is read, as `navigateToForumThreadImpl` opens a
/// topic, but without asking the design system: a new one, with `inputText` in its input field and the keyboard up.
private func oldGramOpenTelegramForumThread(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64, navigationController: NavigationController, inputText: String?) {
    let inputState = oldGramInputState(inputText)
    let _ = (fetchAndPreloadReplyThreadInfo(context: context, subject: .groupMessage(EngineMessage.Id(peerId: peerId, namespace: Namespaces.Message.Cloud, id: Int32(clamping: threadId))), atMessageId: nil, preload: false)
    |> deliverOnMainQueue).startStandalone(next: { [weak navigationController] result in
        guard let navigationController else {
            return
        }
        navigateToChatControllerImpl(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .replyThread(result.message), chatLocationContextHolder: result.contextHolder, updateTextInputState: inputState, activateInput: .text, keepStack: .always, useExisting: false, showsUnreadChatsBackBadge: false), oldGramAllowsDesignSystem: false)
    })
}

private func findOpaqueLayer(rootLayer: CALayer, layer: CALayer) -> Bool {
    if layer.isHidden || layer.opacity < 0.8 {
        return false
    }
    
    if !layer.isHidden, let backgroundColor = layer.backgroundColor, backgroundColor.alpha > 0.8 {
        let coveringRect = layer.convert(layer.bounds, to: rootLayer)
        let intersection = coveringRect.intersection(rootLayer.bounds)
        let intersectionArea = intersection.width * intersection.height
        let rootArea = rootLayer.bounds.width * rootLayer.bounds.height
        if !rootArea.isZero && intersectionArea / rootArea > 0.8 {
            return true
        }
    }
    
    if let sublayers = layer.sublayers {
        for sublayer in sublayers {
            if findOpaqueLayer(rootLayer: rootLayer, layer: sublayer) {
                return true
            }
        }
    }
    return false
}

public func isInlineControllerForChatNotificationOverlayPresentation(_ controller: ViewController) -> Bool {
    if controller is InstantPageController || controller is MediaEditorScreen || controller is CameraScreen {
        return true
    }
    return false
}

public func isOverlayControllerForChatNotificationOverlayPresentation(_ controller: ContainableController) -> Bool {
    if controller is GalleryController || controller is AvatarGalleryController || controller is WallpaperGalleryController || controller is InstantPageGalleryController || controller is InstantVideoController || controller is NavigationController {
        return true
    }
    
    if controller.isViewLoaded {
        if let backgroundColor = controller.view.backgroundColor, !backgroundColor.isEqual(UIColor.clear) {
            return true
        }
        
        if findOpaqueLayer(rootLayer: controller.view.layer, layer: controller.view.layer) {
            return true
        }
    }
    
    return false
}

public func navigateToForumThreadImpl(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64, messageId: EngineMessage.Id?, navigationController: NavigationController, activateInput: ChatControllerActivateInput?, scrollToEndIfExists: Bool, keepStack: NavigateToChatKeepStack, animated: Bool) -> Signal<Never, NoError> {
    Logger.shared.log("ReplyThreadOpen", "forum open start peer=\(peerId.id._internalGetInt64Value()) thread=\(threadId) message=\(String(describing: messageId))")
    return fetchAndPreloadReplyThreadInfo(context: context, subject: .groupMessage(EngineMessage.Id(peerId: peerId, namespace: Namespaces.Message.Cloud, id: Int32(clamping: threadId))), atMessageId: messageId, preload: false)
    |> deliverOnMainQueue
    |> beforeNext { [weak context, weak navigationController] result in
        guard let context = context, let navigationController = navigationController else {
            return
        }
        
        var actualActivateInput: ChatControllerActivateInput? = result.isEmpty ? .text : nil
        if let activateInput = activateInput {
            actualActivateInput = activateInput
        }
        
        Logger.shared.log("ReplyThreadOpen", "forum push thread=\(threadId)")
        context.sharedContext.navigateToChatController(
            NavigateToChatControllerParams(
                navigationController: navigationController,
                context: context,
                chatLocation: .replyThread(result.message),
                chatLocationContextHolder: result.contextHolder,
                subject: messageId.flatMap { .message(id: .id($0), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false) },
                activateInput: actualActivateInput,
                keepStack: keepStack,
                scrollToEndIfExists: scrollToEndIfExists,
                animated: !scrollToEndIfExists && animated
            )
        )
    }
    |> ignoreValues
    |> `catch` { _ -> Signal<Never, NoError> in
        return .complete()
    }
}

public func chatControllerForForumThreadImpl(context: AccountContext, peerId: EnginePeer.Id, threadId: Int64, initialTextInputState: ChatTextInputState? = nil) -> Signal<ChatController, NoError> {
    return context.engine.data.get(
        TelegramEngine.EngineData.Item.Peer.Peer(id: peerId)
    )
    |> deliverOnMainQueue
    |> mapToSignal { peer -> Signal<ChatController, NoError> in
        guard let peer else {
            return .complete()
        }
        
        if case let .channel(channel) = peer, channel.flags.contains(.isMonoforum) {
            return .single(ChatControllerImpl(
                context: context,
                chatLocation: .replyThread(message: ChatReplyThreadMessage(
                    peerId: peer.id,
                    threadId: threadId,
                    channelMessageId: nil,
                    isChannelPost: false,
                    isForumPost: true,
                    isMonoforumPost: channel.flags.contains(.isMonoforum),
                    maxMessage: nil,
                    maxReadIncomingMessageId: nil,
                    maxReadOutgoingMessageId: nil,
                    unreadCount: 0,
                    initialFilledHoles: IndexSet(),
                    initialAnchor: .automatic,
                    isNotAvailable: false
                )),
                chatLocationContextHolder: Atomic(value: nil),
                initialTextInputState: initialTextInputState
            ))
        } else {
            return fetchAndPreloadReplyThreadInfo(context: context, subject: .groupMessage(EngineMessage.Id(peerId: peerId, namespace: Namespaces.Message.Cloud, id: Int32(clamping: threadId))), atMessageId: nil, preload: false)
            |> deliverOnMainQueue
            |> `catch` { _ -> Signal<ReplyThreadInfo, NoError> in
                return .complete()
            }
            |> map { result in
                return ChatControllerImpl(
                    context: context,
                    chatLocation: .replyThread(message: result.message),
                    chatLocationContextHolder: result.contextHolder,
                    initialTextInputState: initialTextInputState
                )
            }
        }
    }
}

public func navigateToForumChannelImpl(context: AccountContext, peerId: EnginePeer.Id, navigationController: NavigationController) {
    let controller = context.sharedContext.makeChatListController(context: context, location: .forum(peerId: peerId), controlsHistoryPreload: false, hideNetworkActivityStatus: false, previewing: false, enableDebugActions: false, isSideList: false)
    controller.navigationPresentation = .master
    navigationController.pushViewController(controller)
}
