import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: what a tap on a row of the 2к17 Notifications tab opens (NotificationsScreen2k17), and the opening itself,
// on the navigation stack the tab is on, as the More tab's birthday rows open chats (MoreScreen2k17):
// - a birthday: the chat with the contact;
// - a reaction to one of the account's stories: the story in Telegram's story viewer, through the route a story link
//   takes (ResolvedUrl.story). That route finds only a story in the account's story table, which listing the stories
//   (StoryReactions2k17) does not fill, so the story is fetched first (TelegramEngineMessages.getStory), which stores it;
//   if it is gone (deleted, or no answer in time), the chat with the person who reacted opens instead;
// - a reply: the comment thread at the reply, as Telegram's Replies chat opens it ("View Reply",
//   ChatControllerImpl.openMessageReplies), but in 2к17: the thread is fetched (fetchChannelReplyThreadMessage); when it
//   is a channel post's comments, the post is read (from the store, else from the server) and its 2к17 «Запись» screen
//   (PostScreen2k17) is pushed, scrolled to the reply and highlighting it. Telegram's own thread chat opens only when
//   the thread is no channel post's (a group's thread) or the post cannot be read, through the route a comment link
//   takes (ResolvedUrl.replyThreadMessage), which preloads it and reaches the same openMessageReplies. If the thread
//   cannot be fetched, or the reply names no thread, the discussion group opens at the reply, as Telegram's Replies
//   chat does then (ChatControllerImpl.navigateToMessage).

/// What a row opens.
enum NotificationsTarget2k17: Equatable {
    /// The chat with `peer`.
    case chat(EnginePeer)
    /// `peer`'s chat at `messageId`, highlighted.
    case chatMessage(peer: EnginePeer, messageId: EngineMessage.Id)
    /// The account's story `id` in Telegram's story viewer, or `fallbackPeer`'s chat (the person who reacted) if the
    /// story cannot be opened.
    case story(id: Int32, fallbackPeer: EnginePeer)
    /// The comment thread whose top message is `threadMessageId`, at the reply `messageId` (both in the discussion
    /// group): a channel post's 2к17 «Запись» screen, else Telegram's thread chat; `fallbackPeer`'s chat at
    /// `fallbackMessageId` if the thread cannot be fetched.
    case commentThread(threadMessageId: EngineMessage.Id, messageId: EngineMessage.Id, fallbackPeer: EnginePeer, fallbackMessageId: EngineMessage.Id)
}

/// Opens the rows' targets for one screen. Main thread only.
///
/// While an opening is under way (a fetch, then Telegram's preload of a comment thread, then the push), every other
/// tap is ignored, so that a double tap never opens a screen twice. `pendingTarget` says which row waits for the
/// server, for a spinner on it.
final class NotificationsOpener2k17 {
    /// How long a story's fetch may take before the reactor's chat opens instead (offline, requests wait rather than fail).
    private static let storyFetchTimeout: Double = 3.0
    /// How long a comment thread's fetch may take before the discussion group opens at the reply instead.
    private static let threadFetchTimeout: Double = 10.0
    /// How long reading a channel post (for its «Запись» screen) may take before Telegram's thread chat opens instead.
    private static let postFetchTimeout: Double = 10.0
    /// How long taps stay ignored after a screen was asked to open: the story viewer and a thread are pushed a moment
    /// later (after their first state, after the preload), and a second tap meanwhile would push a second one.
    private static let openingGuardDuration: Double = 0.6

    private let context: AccountContext
    private let fetchDisposable = MetaDisposable()
    /// Reading the channel post of a comment thread, once the thread is fetched.
    private let postDisposable = MetaDisposable()
    private let threadProgressDisposable = MetaDisposable()
    /// Counts the openings; what an older one left scheduled does nothing.
    private var openingId = 0
    /// The target being opened, until its screen is on show or it failed; nil when taps are taken.
    private var openingTarget: NotificationsTarget2k17?
    /// Whether the story or the comment thread being opened is still being fetched.
    private var isFetching = false
    /// Whether the channel post of the comment thread being opened is still being read.
    private var isFetchingPost = false
    /// Whether Telegram is preloading the comment thread being opened (its progress, which it reports after 0.1 s).
    private var isPreloadingThread = false
    private let pendingTargetPromise = ValuePromise<NotificationsTarget2k17?>(nil, ignoreRepeated: true)

    /// The target whose opening waits for the server (a story's or a thread's fetch, a thread's preload), nil when
    /// none: its row may show a spinner. Delivered on the main queue.
    var pendingTarget: Signal<NotificationsTarget2k17?, NoError> {
        return self.pendingTargetPromise.get()
    }

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        self.fetchDisposable.dispose()
        self.postDisposable.dispose()
        self.threadProgressDisposable.dispose()
    }

    /// Opens `target` on the navigation stack `controller` is on (`controller` presents the alerts and tooltips that
    /// Telegram's routes show). Ignored while another opening is under way.
    func open(_ target: NotificationsTarget2k17, from controller: ViewController) {
        guard self.openingTarget == nil, let navigationController = controller.navigationController as? NavigationController else {
            return
        }
        self.openingId += 1
        let openingId = self.openingId
        self.openingTarget = target

        switch target {
        case let .chat(peer):
            self.openChat(peer: peer, messageId: nil, navigationController: navigationController)
            self.guardOpening(openingId: openingId)
        case let .chatMessage(peer, messageId):
            self.openChat(peer: peer, messageId: messageId, navigationController: navigationController)
            self.guardOpening(openingId: openingId)
        case let .story(id, fallbackPeer):
            self.isFetching = true
            self.pendingTargetPromise.set(target)
            let accountPeerId = self.context.account.peerId
            self.fetchDisposable.set((self.context.engine.messages.getStory(peerId: accountPeerId, id: id)
            |> timeout(NotificationsOpener2k17.storyFetchTimeout, queue: Queue.mainQueue(), alternate: .single(nil))
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self, weak controller, weak navigationController] story in
                guard let self, self.openingId == openingId else {
                    return
                }
                self.isFetching = false
                self.pendingTargetPromise.set(nil)
                guard let controller, let navigationController else {
                    self.finishOpening(openingId: openingId)
                    return
                }
                if story != nil {
                    self.context.sharedContext.openResolvedUrl(.story(peerId: accountPeerId, id: id), context: self.context, urlContext: .generic, navigationController: navigationController, forceExternal: false, forceUpdate: false, openPeer: { _, _ in }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak controller] c, a in
                        controller?.present(c, in: .window(.root), with: a)
                    }, dismissInput: {}, contentContext: nil, progress: nil, completion: nil)
                } else {
                    self.openChat(peer: fallbackPeer, messageId: nil, navigationController: navigationController)
                }
                self.guardOpening(openingId: openingId)
            }, completed: { [weak self] in
                self?.fetchEndedWithNothing(openingId: openingId)
            }))
        case let .commentThread(threadMessageId, messageId, fallbackPeer, fallbackMessageId):
            self.isFetching = true
            self.pendingTargetPromise.set(target)
            self.fetchDisposable.set((self.context.engine.messages.fetchChannelReplyThreadMessage(messageId: threadMessageId, atMessageId: messageId.id)
            |> timeout(NotificationsOpener2k17.threadFetchTimeout, queue: Queue.mainQueue(), alternate: .fail(.generic))
            |> take(1)
            |> deliverOnMainQueue).start(next: { [weak self, weak controller, weak navigationController] thread in
                guard let self, self.openingId == openingId else {
                    return
                }
                self.isFetching = false
                guard let controller, let navigationController else {
                    self.pendingTargetPromise.set(nil)
                    self.finishOpening(openingId: openingId)
                    return
                }
                guard thread.isChannelPost, let channelMessageId = thread.channelMessageId else {
                    // A group's own thread: Telegram's thread chat.
                    self.openThreadInTelegram(thread, messageId: messageId, target: target, openingId: openingId, controller: controller, navigationController: navigationController)
                    return
                }
                // A channel post's comments: the post's «Запись» screen at the reply, once the post is read (the row's
                // spinner stays meanwhile).
                self.isFetchingPost = true
                self.postDisposable.set((notificationsOpener2k17Post(context: self.context, id: channelMessageId)
                |> timeout(NotificationsOpener2k17.postFetchTimeout, queue: Queue.mainQueue(), alternate: .single(nil))
                |> take(1)
                |> deliverOnMainQueue).start(next: { [weak self, weak controller, weak navigationController] post in
                    self?.postFetched(post, thread: thread, messageId: messageId, target: target, openingId: openingId, controller: controller, navigationController: navigationController)
                }, completed: { [weak self, weak controller, weak navigationController] in
                    // No answer (which the read is not known to end with): Telegram's thread chat.
                    guard let self, self.openingId == openingId, self.isFetchingPost else {
                        return
                    }
                    self.postFetched(nil, thread: thread, messageId: messageId, target: target, openingId: openingId, controller: controller, navigationController: navigationController)
                }))
            }, error: { [weak self, weak navigationController] _ in
                guard let self, self.openingId == openingId else {
                    return
                }
                self.isFetching = false
                self.pendingTargetPromise.set(nil)
                guard let navigationController else {
                    self.finishOpening(openingId: openingId)
                    return
                }
                self.openChat(peer: fallbackPeer, messageId: fallbackMessageId, navigationController: navigationController)
                self.guardOpening(openingId: openingId)
            }, completed: { [weak self] in
                self?.fetchEndedWithNothing(openingId: openingId)
            }))
        }
    }

    /// Gives up an opening that still waits for the server (its screen will not open) and takes taps again: for when
    /// the screen goes away. A screen that is already being opened still opens.
    func cancel() {
        self.fetchDisposable.set(nil)
        self.postDisposable.set(nil)
        self.threadProgressDisposable.set(nil)
        self.openingId += 1
        self.openingTarget = nil
        self.isFetching = false
        self.isFetchingPost = false
        self.isPreloadingThread = false
        self.pendingTargetPromise.set(nil)
    }

    /// The channel post of comment thread `thread` was read (`post`), or could not be (nil): its 2к17 «Запись» screen at
    /// the reply `messageId`, or Telegram's thread chat at it.
    private func postFetched(_ post: NewsFeedPost2k17?, thread: ChatReplyThreadMessage, messageId: EngineMessage.Id, target: NotificationsTarget2k17, openingId: Int, controller: ViewController?, navigationController: NavigationController?) {
        guard self.openingId == openingId, self.isFetchingPost else {
            return
        }
        self.isFetchingPost = false
        guard let controller, let navigationController else {
            self.finishOpening(openingId: openingId)
            return
        }
        guard let post else {
            self.openThreadInTelegram(thread, messageId: messageId, target: target, openingId: openingId, controller: controller, navigationController: navigationController)
            return
        }
        self.pendingTargetPromise.set(nil)
        controller.push(PostScreen2k17(context: self.context, post: post, focusComments: false, focusCommentId: messageId))
        self.guardOpening(openingId: openingId)
    }

    /// Telegram's own chat of comment thread `thread` at the reply `messageId`, highlighted, through the route a comment
    /// link takes: it preloads the thread (its progress keeps the row's spinner) and pushes the thread chat.
    private func openThreadInTelegram(_ thread: ChatReplyThreadMessage, messageId: EngineMessage.Id, target: NotificationsTarget2k17, openingId: Int, controller: ViewController, navigationController: NavigationController) {
        // Telegram's own progress of the preload that follows: it keeps the row's spinner, and the taps ignored, until
        // the thread is pushed (or its alert shown). It is reported only after 0.1 s, so a quick preload reports
        // nothing: then the guard below lets the taps in again.
        let progress = Promise<Bool>()
        self.threadProgressDisposable.set((progress.get()
        |> deliverOnMainQueue).start(next: { [weak self] isPreloading in
            guard let self, self.openingId == openingId else {
                return
            }
            self.isPreloadingThread = isPreloading
            if isPreloading {
                self.pendingTargetPromise.set(target)
            } else {
                self.finishOpening(openingId: openingId)
            }
        }))
        self.pendingTargetPromise.set(nil)
        self.context.sharedContext.openResolvedUrl(.replyThreadMessage(replyThreadMessage: thread, messageId: messageId), context: self.context, urlContext: .generic, navigationController: navigationController, forceExternal: false, forceUpdate: false, openPeer: { _, _ in }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak controller] c, a in
            controller?.present(c, in: .window(.root), with: a)
        }, dismissInput: {}, contentContext: nil, progress: progress, completion: nil)
        self.guardOpening(openingId: openingId)
    }

    /// A fetch of opening `openingId` that ended without an answer (which neither fetch is known to do; the taps must
    /// not stay ignored if one does): nothing opens.
    private func fetchEndedWithNothing(openingId: Int) {
        guard self.openingId == openingId, self.isFetching else {
            return
        }
        self.finishOpening(openingId: openingId)
    }

    /// `peer`'s chat, at `messageId` if one is given (highlighted, the stack under it kept, as Telegram opens a reply in
    /// its group), on `navigationController`.
    private func openChat(peer: EnginePeer, messageId: EngineMessage.Id?, navigationController: NavigationController) {
        if let messageId {
            self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), subject: .message(id: .id(messageId), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false), keepStack: .always))
        } else {
            self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer)))
        }
    }

    /// Takes taps again a moment after a screen was asked to open, unless Telegram reports that it is still preloading
    /// a comment thread (its report then ends the opening).
    private func guardOpening(openingId: Int) {
        Queue.mainQueue().after(NotificationsOpener2k17.openingGuardDuration, { [weak self] in
            guard let self, self.openingId == openingId, !self.isPreloadingThread else {
                return
            }
            self.finishOpening(openingId: openingId)
        })
    }

    /// Ends opening `openingId`, if it is the current one: taps are taken again.
    private func finishOpening(openingId: Int) {
        guard self.openingId == openingId else {
            return
        }
        self.openingTarget = nil
        self.isFetching = false
        self.isFetchingPost = false
        self.isPreloadingThread = false
        self.pendingTargetPromise.set(nil)
    }
}

/// The channel post with the message `id` as the 2к17 «Запись» screen takes it: its every message (an album's) from the
/// store, oldest first, with its channel, as the channel page reads a post it jumps to; read from the server first when
/// the device does not have it (its album is then what the store has of it). Nil when it cannot be read (deleted, a
/// private channel, the channel not stored). One value.
private func notificationsOpener2k17Post(context: AccountContext, id: EngineMessage.Id) -> Signal<NewsFeedPost2k17?, NoError> {
    let engine = context.engine
    let stored: Signal<[EngineMessage], NoError> = engine.data.get(TelegramEngine.EngineData.Item.Messages.MessageGroup(id: id))
    |> map { group -> [EngineMessage] in
        guard group.contains(where: { $0.id == id }) else {
            return []
        }
        return group.sorted(by: { $0.index < $1.index })
    }
    let messages: Signal<[EngineMessage], NoError> = stored
    |> mapToSignal { messages -> Signal<[EngineMessage], NoError> in
        if !messages.isEmpty {
            return .single(messages)
        }
        return engine.messages.getMessagesLoadIfNecessary([id])
        |> `catch` { _ -> Signal<GetMessagesResult, NoError> in
            return .single(.result([]))
        }
        |> mapToSignal { result -> Signal<[EngineMessage], NoError> in
            guard case let .result(loaded) = result else {
                // Still loading: the result follows.
                return .complete()
            }
            let found = loaded.filter({ $0.id == id }).map({ EngineMessage($0) })
            if found.isEmpty {
                return .single([])
            }
            return stored
            |> map { group -> [EngineMessage] in
                return group.isEmpty ? found : group
            }
        }
        |> take(1)
    }
    return messages
    |> mapToSignal { messages -> Signal<NewsFeedPost2k17?, NoError> in
        guard let newest = messages.last else {
            return .single(nil)
        }
        return engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: id.peerId))
        |> map { channel -> NewsFeedPost2k17? in
            guard let channel else {
                return nil
            }
            // The post screen reads the channel's reactions itself (its thread watches the post).
            return NewsFeedPost2k17(key: newest.index, messages: messages, channel: channel, allowedReactions: nil, maxReactionCount: nil)
        }
    }
}
