import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import WebUI
import AttachmentUI
import UndoUI
import PhotoResources

// OldGram: the mini apps that ask to be in the settings (attach menu bots with `showInSettings`), which «Основные» lists
// as Telegram's settings list them, each with its icon (`settingsScreen2k17MiniAppIcon`), opened as Telegram's settings
// open them (PeerInfoScreenNode.openBotApp): a mini app minimized at the bottom of the screen is brought back; one not yet
// added (or with a disclaimer) first asks for Telegram's terms, then the app opens full size over the settings, and a
// link in it opens as a link in a chat does.

/// `bot`'s icon for its row in «Основные», as Telegram's settings load it (the app's iOS settings icon, fetched), drawn
/// at the row's picture size; nil while it loads, and for an app without one.
func settingsScreen2k17MiniAppIcon(context: AccountContext, bot: AttachMenuBot) -> Signal<UIImage?, NoError> {
    guard let peer = PeerReference(bot.peer), let icon = bot.icons[.iOSSettingsStatic] else {
        return .single(nil)
    }
    let fileReference: FileMediaReference = .attachBot(peer: peer, media: icon)
    let _ = freeMediaFileInteractiveFetched(account: context.account, userLocation: .other, fileReference: fileReference).startStandalone()
    return instantPageImageFile(account: context.account, userLocation: .other, fileReference: fileReference, fetched: true)
    |> map { generator -> UIImage? in
        let size = CGSize(width: Tokens2k17.Settings.imageSize, height: Tokens2k17.Settings.imageSize)
        let drawingContext = generator(TransformImageArguments(corners: ImageCorners(), imageSize: size, boundingSize: size, intrinsicInsets: UIEdgeInsets()))
        return drawingContext?.generateImage()
    }
}

/// Opens `bot`'s mini app over `controller` (a 2к17 settings screen).
func settingsScreen2k17OpenMiniApp(context: AccountContext, bot: AttachMenuBot, controller: ViewController) {
    if let navigationController = controller.navigationController as? NavigationController, let minimizedContainer = navigationController.minimizedContainer {
        for minimizedController in minimizedContainer.controllers {
            if let minimizedController = minimizedController as? AttachmentController, let webAppController = minimizedController.mainController as? WebAppController, webAppController.botId == bot.peer.id && webAppController.source == .settings {
                navigationController.maximizeViewController(minimizedController, animated: true)
                return
            }
        }
    }

    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let proceed: (Bool) -> Void = { [weak controller] installed in
        guard let controller else {
            return
        }
        let params = WebAppParameters(source: .settings, peerId: context.account.peerId, botId: bot.peer.id, botName: bot.peer.compactDisplayTitle, botVerified: bot.peer.isVerified, botAddress: bot.peer.addressName ?? "", appName: "", url: nil, queryId: nil, payload: nil, buttonText: nil, keepAliveSignal: nil, forceHasSettings: bot.flags.contains(.hasSettings), fullSize: true)

        var openUrlImpl: ((String, Bool, Bool, @escaping () -> Void) -> Void)?
        var presentImpl: ((ViewController, Any?) -> Void)?

        let webAppController = standaloneWebAppController(context: context, params: params, threadId: nil, openUrl: { url, concealed, forceUpdate, commit in
            openUrlImpl?(url, concealed, forceUpdate, commit)
        }, requestSwitchInline: { _, _, _ in
        }, getNavigationController: { [weak controller] in
            return (controller?.navigationController as? NavigationController) ?? context.sharedContext.mainWindow?.viewController as? NavigationController
        })
        webAppController.navigationPresentation = .flatModal
        controller.push(webAppController)

        openUrlImpl = { [weak controller, weak webAppController] url, concealed, forceUpdate, commit in
            let _ = context.sharedContext.openUserGeneratedUrl(context: context, peerId: context.account.peerId, url: url, webpage: nil, concealed: concealed, forceConcealed: false, skipUrlAuth: false, skipConcealedAlert: false, forceDark: false, present: { [weak controller] c in
                controller?.present(c, in: .window(.root))
            }, openResolved: { [weak controller, weak webAppController] result in
                let navigationController = (controller?.navigationController as? NavigationController) ?? (webAppController?.navigationController as? NavigationController)
                context.sharedContext.openResolvedUrl(result, context: context, urlContext: .generic, navigationController: navigationController, forceExternal: false, forceUpdate: forceUpdate, openPeer: { peer, navigation in
                    if let navigationController {
                        settingsScreen2k17OpenPeer(context: context, peerId: peer.id, navigation: navigation, navigationController: navigationController)
                    }
                    commit()
                }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: { _, _, _ in
                }, present: { c, a in
                    presentImpl?(c, a)
                }, dismissInput: {
                    context.sharedContext.mainWindow?.viewController?.view.endEditing(false)
                }, contentContext: nil, progress: nil, completion: nil)
            }, progress: nil, alertDisplayUpdated: nil, concealedAlertOption: nil)
        }
        presentImpl = { [weak webAppController] c, a in
            webAppController?.present(c, in: .window(.root), with: a)
        }

        if installed {
            Queue.mainQueue().after(0.3, { [weak webAppController] in
                let text: String
                if bot.flags.contains(.showInSettings) {
                    text = presentationData.strings.WebApp_ShortcutsSettingsAdded(bot.peer.compactDisplayTitle).string
                } else {
                    text = presentationData.strings.WebApp_ShortcutsAdded(bot.peer.compactDisplayTitle).string
                }
                webAppController?.present(UndoOverlayController(presentationData: presentationData, content: .succeed(text: text, timeout: 5.0, customUndoText: nil), elevatedLayout: false, position: .top, action: { _ in return false }), in: .current)
            })
        }
    }

    if bot.flags.contains(.notActivated) || bot.flags.contains(.showInSettingsDisclaimer) {
        let alertController = webAppTermsAlertController(context: context, updatedPresentationData: nil, completion: { allowWrite in
            let showInstalledTooltip = !bot.flags.contains(.showInSettingsDisclaimer)
            if bot.flags.contains(.showInSettingsDisclaimer) {
                let _ = context.engine.messages.acceptAttachMenuBotDisclaimer(botId: bot.peer.id).startStandalone()
            }
            if bot.flags.contains(.notActivated) {
                let _ = (context.engine.messages.addBotToAttachMenu(botId: bot.peer.id, allowWrite: allowWrite)
                |> deliverOnMainQueue).startStandalone(error: { _ in
                }, completed: {
                    proceed(showInstalledTooltip)
                })
            } else {
                proceed(false)
            }
        })
        controller.present(alertController, in: .window(.root))
    } else {
        proceed(false)
    }
}

/// A peer a mini app's link leads to, as Telegram's settings open it (PeerInfoScreenImpl.openPeer): its chat, its
/// profile, or its bot started.
private func settingsScreen2k17OpenPeer(context: AccountContext, peerId: EnginePeer.Id, navigation: ChatControllerInteractionNavigateToPeer, navigationController: NavigationController) {
    let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: peerId))
    |> deliverOnMainQueue).startStandalone(next: { peer in
        guard let peer else {
            return
        }
        switch navigation {
        case .default:
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
        case let .chat(_, subject, peekData):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), subject: subject, keepStack: .always, peekData: peekData))
        case .info:
            if peer.restrictionText(platform: "ios", contentSettings: context.currentContentSettings.with { $0 }) == nil {
                Task { @MainActor in
                    context.sharedContext.pushPeerInfoController(context: context, peer: peer, push: { infoController in
                        navigationController.pushViewController(infoController)
                    })
                }
            }
        case let .withBotStartPayload(startPayload):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), botStart: startPayload))
        case let .withAttachBot(attachBotStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), attachBotStart: attachBotStart))
        case let .withBotApp(botAppStart):
            context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), botAppStart: botAppStart))
        }
    })
}
