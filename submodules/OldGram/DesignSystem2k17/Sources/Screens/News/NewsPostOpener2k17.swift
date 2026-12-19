import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import UndoUI
import OverlayStatusController
import PresentationDataUtils

// OldGram: what a post card of the 2к17 feed opens (NewsPostCard2k17View's actions), on the stack of the screen showing
// the card: Telegram's screens for what 2к17 does not draw itself. The channel or a person a post names opens its 2к17
// page (a broadcast channel's ChannelScreen2k17, a person's ProfileScreen2k17, which the app opens in place of Telegram's
// profile), any other chat its chat; the post in its channel (a document, a poll, «Перейти в канал») is the chat at the
// post; a photo or a video is Telegram's media viewer, paging through the channel's media; a link goes through
// Telegram's resolver (its alert before a link that shows other text, a mention's peer, a hashtag's search); the link
// preview opens its page or Instant View; the comments open the reference's «Запись» (PostScreen2k17); share and «•••»
// are Telegram's share sheet and the reference's post sheet. This is NewsScreen2k17's code once more as a helper, for the
// channel page (ChannelScreen2k17); NewsScreen2k17 and PostScreen2k17 still keep their own copies.

/// Whether `peer` opens its 2к17 page (pushPeerInfoController): a person, or a broadcast channel that is not a channel's
/// direct messages (a monoforum); anything else (a group, a monoforum) opens its chat.
func newsPost2k17OpensPage(_ peer: EnginePeer) -> Bool {
    switch peer {
    case .user:
        return true
    case let .channel(channel):
        if case .broadcast = channel.info, !channel.flags.contains(.isMonoforum) {
            return true
        }
        return false
    default:
        return false
    }
}

/// Opens what a post card asks for, on the stack of `controller`. Main thread only.
final class NewsPostOpener2k17 {
    /// How long a wait goes on before Telegram's spinner covers the screen.
    private static let progressDelay: Double = 0.25

    private let context: AccountContext
    /// The screen showing the cards: what opens is pushed on its navigation controller or presented over it.
    weak var controller: ViewController?
    /// The card media's node for Telegram's gallery (the list's mediaTransition(messageId:)).
    var mediaTransition: ((EngineMessage.Id) -> NewsPostMediaTransition2k17?)?

    /// A post's link being made.
    private let linkDisposable = MetaDisposable()
    /// A link being resolved and opened.
    private let urlDisposable = MetaDisposable()
    /// A mentioned peer being read.
    private let peerDisposable = MetaDisposable()

    init(context: AccountContext) {
        self.context = context
    }

    deinit {
        self.linkDisposable.dispose()
        self.urlDisposable.dispose()
        self.peerDisposable.dispose()
    }

    private var navigationController: NavigationController? {
        return self.controller?.navigationController as? NavigationController
    }

    private var presentationData: PresentationData {
        return self.context.sharedContext.currentPresentationData.with { $0 }
    }

    private var strings: NewsScreen2k17Strings {
        return NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
    }

    /// Gives up a mention or a link still resolving: nothing opens.
    func cancel() {
        self.peerDisposable.set(nil)
        self.urlDisposable.set(nil)
    }

    // MARK: - Peers and chats

    /// A peer a post names (its channel, a mention, a forward's author): a person's or a broadcast channel's 2к17 page,
    /// which the app opens for Telegram's profile of them; a group's chat.
    func openPeer(_ peer: EnginePeer) {
        guard let controller = self.controller, let navigationController = self.navigationController else {
            return
        }
        let context = self.context
        if newsPost2k17OpensPage(peer) {
            Task { @MainActor [weak controller] in
                guard let controller else {
                    return
                }
                context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: controller, push: { [weak controller] pushed in
                    (controller?.navigationController as? NavigationController)?.pushViewController(pushed)
                })
            }
        } else {
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
        }
    }

    /// The post in its channel («Перейти в канал», a document, a poll): the channel's 2к17 dialog at the post, which the
    /// app opens for such an open (its hook), else Telegram's chat at it, showing the stored post at once while its
    /// surroundings load (`cachedAnchor`), as Telegram's News opens a post.
    func openInChannel(_ post: NewsFeedPost2k17) {
        self.openMessage(peer: post.channel, messageId: post.messages.first?.id ?? post.id)
    }

    /// `peer`'s chat at `messageId`, highlighted: the 2к17 dialog where the app shows it there, else Telegram's chat
    /// (`cachedAnchor` is its way to show the stored message first; the app's hook does not mind it).
    private func openMessage(peer: EnginePeer, messageId: EngineMessage.Id) {
        guard let navigationController = self.navigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), subject: .message(id: .id(messageId), highlight: ChatControllerSubject.MessageHighlight(quote: nil), timecode: nil, setupReply: false, cachedAnchor: true), keepStack: .always, showsUnreadChatsBackBadge: false))
    }

    /// A repost's header: the original's author, as the reference's repost header opens its community: a broadcast
    /// channel's or a person's 2к17 page, a group's chat (the 2к17 dialog); the author is read by the original message's
    /// chat when the forward names only that. Nothing for a hidden author.
    func openForwardSource(_ post: NewsFeedPost2k17) {
        guard let message = post.messages.first, let forwardInfo = message.forwardInfo else {
            return
        }
        let source = (forwardInfo.source ?? forwardInfo.author).map { EnginePeer($0) }
        if let sourceMessageId = forwardInfo.sourceMessageId, sourceMessageId.namespace == Namespaces.Message.Cloud {
            if let source, source.id == sourceMessageId.peerId {
                self.openPeer(source)
                return
            }
            self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: sourceMessageId.peerId))
            |> deliverOnMainQueue).start(next: { [weak self] peer in
                guard let self, let peer else {
                    return
                }
                self.openPeer(peer)
            }))
            return
        }
        if let source {
            self.openPeer(source)
        }
    }

    /// A peer a resolved link opens, the way the link asks (its chat, at a message, its profile, a bot's start), as
    /// Telegram's chat opens one.
    private func openResolvedPeer(_ peer: EnginePeer, navigation: ChatControllerInteractionNavigateToPeer) {
        guard let navigationController = self.navigationController else {
            return
        }
        let context = self.context
        switch navigation {
        case .default:
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
        case let .chat(_, subject, peekData):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), subject: subject, keepStack: .always, peekData: peekData))
        case .info:
            if peer.restrictionText(platform: "ios", contentSettings: context.currentContentSettings.with { $0 }) == nil, let controller = self.controller {
                Task { @MainActor [weak controller] in
                    guard let controller else {
                        return
                    }
                    context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: controller, push: { [weak controller] pushed in
                        (controller?.navigationController as? NavigationController)?.pushViewController(pushed)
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

    // MARK: - Links

    /// A link in a post's text.
    func openLink(_ link: NewsPostLink2k17, post: NewsFeedPost2k17) {
        switch link {
        case let .url(url, concealed):
            self.openUrl(url, concealed: concealed)
        case let .peerMention(peerId):
            self.peerDisposable.set((self.context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
            |> deliverOnMainQueue).start(next: { [weak self] peer in
                guard let self, let peer else {
                    return
                }
                self.openPeer(peer)
            }))
        case let .mention(mention):
            self.openMention(mention)
        case let .hashtag(hashtag):
            // Telegram's search of the hashtag, the channel's posts first, as a hashtag tapped in the channel opens it.
            self.controller?.push(self.context.sharedContext.makeHashtagSearchController(context: self.context, peer: post.channel, query: hashtag, stories: false, forceDark: false))
        case .botCommand:
            // A command means nothing outside a chat with the bot: a channel post's does nothing, as in the channel.
            break
        }
    }

    /// A link's target through Telegram's resolver: an alert first for a link whose text shows something else
    /// (`concealed`), its spinner while it resolves, then whatever the link is (a site, a chat, a post, a sticker set).
    private func openUrl(_ url: String, concealed: Bool) {
        let context = self.context
        self.urlDisposable.set(context.sharedContext.openUserGeneratedUrl(context: context, peerId: nil, url: url, webpage: nil, concealed: concealed, forceConcealed: false, skipUrlAuth: false, skipConcealedAlert: false, forceDark: false, present: { [weak self] controller in
            self?.controller?.present(controller, in: .window(.root))
        }, openResolved: { [weak self] resolved in
            self?.openResolved(resolved)
        }, progress: nil, alertDisplayUpdated: nil, concealedAlertOption: nil))
    }

    private func openResolved(_ resolved: ResolvedUrl) {
        let context = self.context
        context.sharedContext.openResolvedUrl(resolved, context: context, urlContext: .generic, navigationController: self.navigationController, forceExternal: false, forceUpdate: false, openPeer: { [weak self] peer, navigation in
            self?.openResolvedPeer(peer, navigation: navigation)
        }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak self] controller, arguments in
            self?.controller?.present(controller, in: .window(.root), with: arguments)
        }, dismissInput: {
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
                self.controller?.present(textAlertController(context: self.context, title: nil, text: presentationData.strings.Resolve_ErrorNotFound, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
            }
        }))
    }

    // MARK: - Media

    /// A photo or video of a post: Telegram's media viewer at it, flying out of the card's picture and back into it (the
    /// picture hidden meanwhile), paging through the channel's media as a chat's viewer does. False if Telegram has no
    /// viewer for it. `reverseGalleryOrder`: the next page is the older media, as in Telegram's media grid (newest first),
    /// for the «Фотографии» screen's grid (PhotoAlbum2k17Screen); a chat's order otherwise.
    @discardableResult func openMedia(message: EngineMessage, reverseGalleryOrder: Bool = false) -> Bool {
        guard let navigationController = self.navigationController else {
            return false
        }
        return self.context.sharedContext.openChatMessage(OpenChatMessageParams(context: self.context, chatLocation: .peer(id: message.id.peerId), chatFilterTag: nil, chatLocationContextHolder: nil, message: message._asMessage(), standalone: false, reverseMessageGalleryOrder: reverseGalleryOrder, navigationController: navigationController, dismissInput: {
        }, present: { [weak self] controller, arguments, _ in
            self?.controller?.present(controller, in: .window(.root), with: arguments)
        }, transitionNode: { [weak self] messageId, _, _ in
            guard let transition = self?.mediaTransition?(messageId) else {
                return nil
            }
            return (transition.node, transition.rect, transition.snapshot)
        }, addToTransitionSurface: { [weak self] view in
            self?.controller?.view.addSubview(view)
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
    func openWebpage(_ post: NewsFeedPost2k17) {
        for message in post.messages {
            guard let webpage = message.media.first(where: { $0 is TelegramMediaWebpage }) as? TelegramMediaWebpage, case let .Loaded(content) = webpage.content else {
                continue
            }
            if content.instantPage != nil, let controller = self.context.sharedContext.makeInstantPageController(context: self.context, message: message, sourcePeerType: nil) {
                self.controller?.push(controller)
                return
            }
            if content.file == nil, content.image == nil || content.isMediaLargeByDefault != false, let embedUrl = content.embedUrl, !embedUrl.isEmpty, self.openMedia(message: message) {
                return
            }
            self.openUrl(content.url, concealed: false)
            return
        }
    }

    // MARK: - The footer and the menu

    /// The post's comments: the reference's «Запись» screen (PostScreen2k17), pushed at once with the post on top while
    /// its comment thread is read, scrolled to the newest comments with the field focused, as the reference opened it
    /// from the comments button.
    func openComments(_ post: NewsFeedPost2k17) {
        self.controller?.push(PostScreen2k17(context: self.context, post: post, focusComments: true))
    }

    /// Telegram's share sheet with the post's messages (an album's all), as the media viewer forwards them.
    func sharePost(_ post: NewsFeedPost2k17) {
        let shareController = self.context.sharedContext.makeShareScreen(context: self.context, params: ShareControllerParams(
            subject: .messages(post.messages.map { $0._asMessage() }),
            externalShare: true
        ))
        self.controller?.present(shareController, in: .window(.root))
    }

    /// A post's "•••", as the reference's sheet without what Telegram has no use for («Пожаловаться», «Это не
    /// интересно», «Скрыть новости источника»): «Скопировать ссылку», «Перейти в канал», «Отмена».
    func openPostMenu(_ post: NewsFeedPost2k17) {
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.copyLink, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.copyLink(post)
                }),
                ActionSheetButtonItem(title: strings.goToChannel, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.openInChannel(post)
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.controller?.present(actionSheet, in: .window(.root))
    }

    /// The post's link, copied, with a toast: t.me/<username>/<id> for a public channel at once, otherwise the link
    /// Telegram makes for it (a private channel's t.me/c/… one, for its members).
    private func copyLink(_ post: NewsFeedPost2k17) {
        guard let messageId = post.messages.first?.id else {
            return
        }
        if let addressName = post.channel.addressName, !addressName.isEmpty {
            self.linkCopied("https://t.me/\(addressName)/\(messageId.id)")
            return
        }
        self.linkDisposable.set((self.context.engine.messages.exportMessageLink(peerId: messageId.peerId, messageId: messageId)
        |> deliverOnMainQueue).start(next: { [weak self] link in
            guard let self, let link else {
                return
            }
            self.linkCopied(link)
        }))
    }

    private func linkCopied(_ link: String) {
        UIPasteboard.general.string = link
        let presentationData = self.presentationData
        self.controller?.present(UndoOverlayController(presentationData: presentationData, content: .linkCopied(title: nil, text: self.strings.linkCopied), elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }

    /// Telegram's spinner over the screen, shown only once a wait has lasted NewsPostOpener2k17.progressDelay; disposing
    /// of the result takes it away. Its cancel button calls `cancelled`.
    private func startDelayedProgress(cancelled: @escaping () -> Void) -> Disposable {
        let presentationData = self.presentationData
        return (Signal<Never, NoError> { [weak self] _ in
            let controller = OverlayStatusController(theme: presentationData.theme, type: .loading(cancelled: cancelled))
            self?.controller?.present(controller, in: .window(.root))
            return ActionDisposable { [weak controller] in
                Queue.mainQueue().async {
                    controller?.dismiss()
                }
            }
        }
        |> runOn(Queue.mainQueue())
        |> delay(NewsPostOpener2k17.progressDelay, queue: Queue.mainQueue())).start()
    }
}
