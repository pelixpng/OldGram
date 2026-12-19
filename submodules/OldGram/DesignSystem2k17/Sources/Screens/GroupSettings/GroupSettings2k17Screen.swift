import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import PeerAvatarGalleryUI
import PresentationDataUtils

// OldGram: the reference app's «Беседа» screen of 2018 for a basic group or a supergroup (a forum too), which the 2к17
// dialog's title menu («Настройки беседы») and its group avatar open, and the forum topic list's menu: More's blue bar
// with «Беседа», back and «Править» (only for an account that may rename the group or remove someone), the group's
// photo (Telegram's photo gallery), its name, «Звук» (the group muted or not), «Не беспокоить» (muted for a while),
// «Показать вложения» (ChatAttachments2k17Screen), «УЧАСТНИКИ N» with «Добавить участника» (Telegram's contact picker
// for adding members, as its group info opens it) and the members (a tap opens the member's page, the 2к17 one for a
// person), for the creator and the admins «Управление беседой» (ours, not the reference's: Telegram's group info with
// its admin tools), and a red «Покинуть беседу» (asked first; the group is left and the Messages tab shown). Edit mode, as the
// reference's: the name becomes a field (saved with «Готово»), the photo opens Telegram's photo setup (on Telegram's
// group info, the only place it is reachable from), the members the account may remove get the red delete control
// (asked first), and the status lines say who invited whom. What the account may not do is not shown. The data is
// GroupSettings2k17Data, the content GroupSettings2k17ContentView, the texts GroupSettings2k17Strings, the measures
// Tokens2k17.GroupSettings.
final class GroupSettings2k17Screen: ViewController {
    private let context: AccountContext
    /// The group as the screen was opened with it; the data's peer once it is read.
    private let initialPeer: EnginePeer
    private let data: GroupSettings2k17Data

    private var presentationData: PresentationData
    private var strings: GroupSettings2k17Strings
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?
    private var state: GroupSettings2k17State
    private var isEditingMode = false
    /// A new name being saved: shown until the group has it (or the save fails).
    private var pendingTitle: String?

    private var contentView: GroupSettings2k17ContentView?

    private let titleDisposable = MetaDisposable()
    private let removeDisposable = MetaDisposable()
    private let selectAddMemberDisposable = MetaDisposable()
    private let addMemberDisposable = MetaDisposable()
    /// Redraws the statuses and the mute's end as time passes, while the screen is shown.
    private var refreshTimer: SwiftSignalKit.Timer?

    init(context: AccountContext, peer: EnginePeer) {
        self.context = context
        self.initialPeer = peer
        self.data = GroupSettings2k17Data(context: context, peerId: peer.id)
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.strings = GroupSettings2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        var state = GroupSettings2k17State()
        state.peer = peer
        self.state = state

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder || previous.dateTimeFormat != presentationData.dateTimeFormat {
                self.strings = GroupSettings2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = moreScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData)
            }
        })

        self.stateDisposable = (self.data.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.stateUpdated(state)
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
        self.titleDisposable.dispose()
        self.removeDisposable.dispose()
        self.selectAddMemberDisposable.dispose()
        self.addMemberDisposable.dispose()
        self.refreshTimer?.invalidate()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = moreScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = GroupSettings2k17ContentView(context: self.context, presentationData: self.presentationData, model: self.contentModel)
        contentView.backPressed = { [weak self] in
            self?.contentView?.unfocusName()
            self?.dismiss()
        }
        contentView.editPressed = { [weak self] in
            self?.editPressed()
        }
        contentView.photoPressed = { [weak self] in
            self?.photoPressed()
        }
        contentView.nameRowPressed = { [weak self] in
            self?.setEditing(true, focusName: true)
        }
        contentView.nameReturnPressed = { [weak self] in
            self?.editPressed()
        }
        contentView.soundChanged = { [weak self] isOn in
            self?.soundChanged(isOn)
        }
        contentView.doNotDisturbPressed = { [weak self] in
            self?.openDoNotDisturb()
        }
        contentView.attachmentsPressed = { [weak self] in
            self?.openAttachments()
        }
        contentView.addMemberPressed = { [weak self] in
            self?.addMember()
        }
        contentView.memberPressed = { [weak self] member in
            self?.openMember(member)
        }
        contentView.removeMemberPressed = { [weak self] member in
            self?.askToRemove(member)
        }
        contentView.managePressed = { [weak self] in
            self?.openTelegramGroupInfo()
        }
        contentView.leavePressed = { [weak self] in
            self?.askToLeave()
        }
        contentView.loadMoreMembers = { [weak self] in
            self?.data.loadMoreMembers()
        }
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // The statuses («online», «заходил(а) …») and a mute's end follow the clock while the screen is shown.
        self.refreshTimer?.invalidate()
        let timer = SwiftSignalKit.Timer(timeout: 30.0, repeat: true, completion: { [weak self] in
            guard let self else {
                return
            }
            self.data.refresh()
            self.contentView?.refreshTimes()
        }, queue: Queue.mainQueue())
        self.refreshTimer = timer
        timer.start()
        self.data.refresh()
        self.contentView?.refreshTimes()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        self.refreshTimer?.invalidate()
        self.refreshTimer = nil
    }

    // MARK: - State

    /// The group as last read (the one opened with until then).
    private var peer: EnginePeer {
        return self.state.peer ?? self.initialPeer
    }

    private var contentModel: GroupSettings2k17ContentModel {
        return GroupSettings2k17ContentModel(state: self.state, isEditing: self.isEditingMode, pendingTitle: self.pendingTitle)
    }

    private func stateUpdated(_ state: GroupSettings2k17State) {
        var state = state
        // Nothing read yet keeps the group the screen was opened with.
        if state.peer == nil {
            state.peer = self.initialPeer
        }
        self.state = state
        if let pendingTitle = self.pendingTitle, let peer = state.peer, groupSettings2k17Title(peer) == pendingTitle {
            self.pendingTitle = nil
        }
        // Edit mode ends when there is nothing left to edit (the account lost its rights or left).
        if self.isEditingMode && !state.canEdit {
            self.isEditingMode = false
            self.contentView?.unfocusName()
            self.contentView?.update(model: self.contentModel, animated: true)
            return
        }
        self.contentView?.update(model: self.contentModel, animated: false)
    }

    // MARK: - Edit mode

    /// «Править» starts edit mode, «Готово» saves the name and ends it.
    private func editPressed() {
        if self.isEditingMode {
            self.saveName()
            self.setEditing(false)
        } else {
            self.setEditing(true)
        }
    }

    private func setEditing(_ isEditing: Bool, focusName: Bool = false) {
        if self.isEditingMode != isEditing {
            if isEditing && !self.state.canEdit {
                return
            }
            self.isEditingMode = isEditing
            if !isEditing {
                self.contentView?.unfocusName()
            }
            self.contentView?.update(model: self.contentModel, animated: true)
        }
        if focusName && isEditing && self.state.canChangeInfo {
            self.contentView?.focusName()
        }
    }

    /// The name typed in edit mode, saved when it is another (Telegram's updatePeerTitle); a failure says so and the old
    /// name comes back.
    private func saveName() {
        guard self.state.canChangeInfo, let contentView = self.contentView, let peer = self.state.peer else {
            return
        }
        let title = contentView.nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty || title == groupSettings2k17Title(peer) {
            return
        }
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.pendingTitle = title
        self.titleDisposable.set((self.data.updateTitle(title)
        |> deliverOnMainQueue).start(error: { [weak self] _ in
            guard let self else {
                return
            }
            self.pendingTitle = nil
            self.contentView?.update(model: self.contentModel, animated: false)
            self.presentAlert(self.strings.nameFailed)
        }, completed: { [weak self] in
            // The group normally has its new name by now; whatever the server made of it is shown a moment later.
            Queue.mainQueue().after(1.0, {
                guard let self, self.pendingTitle == title else {
                    return
                }
                self.pendingTitle = nil
                self.contentView?.update(model: self.contentModel, animated: false)
            })
        }))
        self.contentView?.update(model: self.contentModel, animated: false)
    }

    // MARK: - The photo

    /// Outside edit mode Telegram's gallery of the group's photos (if it has any); in edit mode, for an account that may
    /// change the photo, Telegram's photo setup.
    private func photoPressed() {
        if self.isEditingMode && self.state.canChangeInfo {
            self.openPhotoSetup()
        } else {
            self.openAvatarGallery()
        }
    }

    /// Telegram's gallery of the group's photos, faded in, as the 2к17 pages open it.
    private func openAvatarGallery() {
        let peer = self.peer
        if peer.largeProfileImage == nil {
            return
        }
        let gallery = AvatarGalleryController(context: self.context, peer: peer, remoteEntries: nil, replaceRootController: { _, _ in
        })
        self.present(gallery, in: .window(.root), with: AvatarGalleryControllerPresentationArguments(transitionArguments: { _ in
            return nil
        }))
    }

    /// Telegram's photo setup for the group (its picker, editor and upload): it is reachable only from Telegram's group
    /// info, which is pushed for it, as the person page's «ФОТО» did with Telegram's profile; back from it comes here.
    /// Edit mode ends first, the name typed saved.
    private func openPhotoSetup() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.saveName()
        self.setEditing(false)
        let context = self.context
        let peer = self.peer
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                guard let self else {
                    return
                }
                self.push(controller)
                Queue.mainQueue().justDispatch {
                    (controller as? PeerInfoScreen)?.openAvatarSetup(completedWithUploadingImage: { _, _ in
                        return nil
                    })
                }
            })
        }
    }

    // MARK: - Notifications

    /// «Звук»: on unmutes the group, off mutes it for good.
    private func soundChanged(_ isOn: Bool) {
        if self.presentAccountFrozenInfoIfNeeded() {
            // The switch goes back to the group's setting.
            self.contentView?.update(model: self.contentModel, animated: false)
            return
        }
        self.data.setMuted(!isOn)
    }

    /// «Не беспокоить»: the group muted for an hour, 8 hours or 2 days (Telegram's mute menu's times), or for good; its
    /// notifications on again while it is muted.
    private func openDoNotDisturb() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        let strings = self.strings
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        var items: [ActionSheetItem] = []
        let options: [(String, Int32)] = [
            (strings.muteForHour, 60 * 60),
            (strings.muteForEightHours, 8 * 60 * 60),
            (strings.muteForTwoDays, 2 * 24 * 60 * 60),
            (strings.muteForever, Int32.max)
        ]
        for (title, seconds) in options {
            items.append(ActionSheetButtonItem(title: title, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.data.mute(for: seconds)
            }))
        }
        if self.state.isMuted {
            items.append(ActionSheetButtonItem(title: strings.unmute, color: .accent, action: { [weak self, weak actionSheet] in
                actionSheet?.dismissAnimated()
                self?.data.setMuted(false)
            }))
        }
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: items),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    // MARK: - Attachments and members

    /// «Показать вложения»: the group's attachments, the 2к17 screen.
    private func openAttachments() {
        self.contentView?.unfocusName()
        self.push(ChatAttachments2k17Screen(context: self.context, peer: self.peer))
    }

    /// «Добавить участника»: Telegram's contact picker for adding members, as its group info opens it (it adds them and
    /// says so; a supergroup's list here follows through the members manager, a basic group's through its full info).
    private func addMember() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.contentView?.unfocusName()
        self.context.sharedContext.openAddPeerMembers(context: self.context, updatedPresentationData: nil, parentController: self, groupPeer: self.peer, selectAddMemberDisposable: self.selectAddMemberDisposable, addMemberDisposable: self.addMemberDisposable)
    }

    /// A member's page: the 2к17 page of a person, which the app opens for Telegram's profile of them (a bot's profile is
    /// Telegram's).
    private func openMember(_ member: GroupSettings2k17Member) {
        let context = self.context
        let peer = member.peer
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                self?.push(controller)
            })
        }
    }

    /// «Управление беседой» (the creator's and the admins'): Telegram's own group info, where the admin tools are
    /// (permissions, administrators, invite links, the group's type…), which the 2к17 dialog's avatar and title menu no
    /// longer lead to. The profile route keeps Telegram's info for a group (only a person's and a broadcast channel's
    /// pages are the design system's), so it is pushed as Telegram pushes it; back from it comes here.
    private func openTelegramGroupInfo() {
        self.contentView?.unfocusName()
        let context = self.context
        let peer = self.peer
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                self?.push(controller)
            })
        }
    }

    /// The red delete control: asked first, then the member is removed (a failure says so).
    private func askToRemove(_ member: GroupSettings2k17Member) {
        let name = member.peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
        self.presentConfirmation(text: self.strings.removeMemberConfirmation(name), actionTitle: self.strings.removeMemberAction, action: { [weak self] in
            guard let self else {
                return
            }
            if self.presentAccountFrozenInfoIfNeeded() {
                return
            }
            self.removeDisposable.set((self.data.removeMember(member.peer.id)
            |> deliverOnMainQueue).start(error: { [weak self] _ in
                guard let self else {
                    return
                }
                self.presentAlert(self.strings.removeMemberFailed)
            }))
        })
    }

    /// «Покинуть беседу»: asked first; the group is left and the Messages tab shown, as Telegram's group info goes back to
    /// its chat list.
    private func askToLeave() {
        self.contentView?.unfocusName()
        let title = groupSettings2k17Title(self.peer)
        self.presentConfirmation(text: self.strings.leaveConfirmation(title: title), actionTitle: self.strings.leave, action: { [weak self] in
            guard let self else {
                return
            }
            if self.presentAccountFrozenInfoIfNeeded() {
                return
            }
            self.data.leave()
            self.popToMessages()
        })
    }

    /// Back to the tabs, the Messages tab selected (2к17's stands in for Telegram's chat list).
    private func popToMessages() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        if let tabBarController = navigationController.viewControllers.first as? TabBarController, let index = tabBarController.controllers.firstIndex(where: { $0 is MessagesScreen2k17 }) {
            tabBarController.selectedIndex = index
        }
        navigationController.popToRoot(animated: true)
    }

    // MARK: - Sheets and alerts

    /// A frozen account gets Telegram's explanation instead of a change, as the 2к17 dialog does.
    private func presentAccountFrozenInfoIfNeeded() -> Bool {
        if self.context.isFrozen {
            self.contentView?.unfocusName()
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

    /// A sheet asking before a destructive action: `text`, then `actionTitle` in red, then Cancel.
    private func presentConfirmation(text: String, actionTitle: String, action: @escaping () -> Void) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: text, parseMarkdown: false),
                ActionSheetButtonItem(title: actionTitle, color: .destructive, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    action()
                })
            ]),
            self.cancelGroup(actionSheet: actionSheet)
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Telegram's alert with `text` and OK.
    private func presentAlert(_ text: String) {
        let presentationData = self.presentationData
        self.present(textAlertController(context: self.context, title: nil, text: text, actions: [TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})]), in: .window(.root))
    }
}

/// The group's own title (not a display name built from anything else).
func groupSettings2k17Title(_ peer: EnginePeer) -> String {
    switch peer {
    case let .legacyGroup(group):
        return group.title
    case let .channel(channel):
        return channel.title
    default:
        return peer.compactDisplayTitle
    }
}
