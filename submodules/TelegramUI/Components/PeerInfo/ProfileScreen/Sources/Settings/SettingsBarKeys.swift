import Foundation
import UIKit
import Display
import ContextUI
import TelegramPresentationData
import PeerInfoPaneNode
import ProfileModel

/// The Settings bar's keys (today's `peerInfoNavigationButtonSets` with `isSettings`): QR on the left, Search and Edit on
/// the right; Cancel and Done while editing. Search is drawn by the one icon slot, as on profile v2 (`ProfileBarKeys`).
final class SettingsBarKeys {
    private weak var controller: ViewController?
    private let iconButton = ProfileNavigationIconButton()
    private lazy var items = PeerInfoNavigationItems(slotNode: self.iconButton)
    private var didApply = false
    private var appliedIsEditing: Bool?
    // OldGram: whether the keys applied are pushed Settings' (`update(isPushed:)`); `SettingsScreen.previousItem` reads
    // it to lay the page out again only when that changes.
    private(set) var appliedIsPushed: Bool?
    private var appliedTheme: PresentationTheme?
    private var appliedStrings: PresentationStrings?
    private var iconColor: UIColor?
    private var cachedResources: (theme: PresentationTheme, strings: PresentationStrings, resources: PeerInfoNavigationItemResources)?

    var perform: ((PeerInfoHeaderNavigationButtonKey, UIView?) -> Void)?

    /// The slot is the row's rightmost key: a search's glass close comes in at its place.
    var slotIsRightmost: Bool {
        return self.items.appliedSlotIsRightmost
    }

    /// The slot's icon gives way to the search's close and comes back after it.
    func setSlotIconHiddenBySearch(_ hidden: Bool) {
        self.iconButton.setIconHiddenBySearch(hidden, animated: true)
    }

    /// The collapsed title's room between the bar's keys: QR on the left, the text Edit key (wider than an icon key) and
    /// Search on the right. On iPhone Duo the bar's column takes QR and Search; `trailingInset` keeps the right keys
    /// clear of a status island beside the bar (`navigationBarTrailingButtonsInset`). The bar's own metrics: its text
    /// key's 17 pt medium text (`NavigationButtonComponent`).
    /// OldGram: `isPushed` (`SettingsScreen.oldGramIsPushed`, 2к17's More pushes Settings): the bar's back button on the
    /// left, QR beside Search and Edit on the right.
    static func titleRoomInsets(strings: PresentationStrings, iconsInSideColumn: Bool, trailingInset: CGFloat, isPushed: Bool) -> ProfileTitleRoomInsets {
        let editText = NSAttributedString(string: strings.Common_Edit, font: Font.medium(17.0), textColor: .black)
        let textWidth = ceil(editText.boundingRect(with: CGSize(width: 1000.0, height: 100.0), options: .usesLineFragmentOrigin, context: nil).width)
        let left = profileBarKeysExtent(widths: profileBarRowKeyWidths([.icon], iconsInSideColumn: iconsInSideColumn))
        // OldGram: pushed, QR's icon key joins the right side.
        let rightKeys: [ProfileBarKey] = isPushed ? [.text(textWidth: textWidth), .icon, .icon] : [.text(textWidth: textWidth), .icon]
        let right = profileBarKeysExtent(widths: profileBarRowKeyWidths(rightKeys, iconsInSideColumn: iconsInSideColumn), trailingInset: trailingInset)
        return profileTitleRoomInsets(leftKeysExtent: left, rightKeysExtent: right)
    }

    init(controller: ViewController) {
        self.controller = controller
        self.items.performAction = { [weak self] key in
            self?.perform?(key, self?.view(for: key))
        }
        self.iconButton.action = { [weak self] source, _ in
            guard let self, let key = self.items.appliedSlotKey else {
                return
            }
            self.perform?(key, source.view)
        }
    }

    /// OldGram: `isPushed` (`SettingsScreen.oldGramIsPushed`, 2к17's More pushes Settings): the left is left to the bar's
    /// own back button, which a left key would replace, and QR goes before Search and Edit. Edit mode's keys stay.
    func update(isEditing: Bool, isPushed: Bool, presentationData: PresentationData, buttonColor: UIColor?, animated: Bool) {
        guard let controller = self.controller else {
            return
        }
        // Applied again on a mode, theme or language change (the keys' titles: Edit, Cancel, Done).
        // OldGram: and when Settings is pushed or no longer is.
        if self.appliedIsEditing == isEditing && self.appliedIsPushed == isPushed && self.appliedTheme === presentationData.theme && self.appliedStrings === presentationData.strings {
            if let buttonColor {
                self.updateIconColor(buttonColor)
            }
            return
        }
        self.appliedIsEditing = isEditing
        self.appliedIsPushed = isPushed
        self.appliedTheme = presentationData.theme
        self.appliedStrings = presentationData.strings
        var flags = PeerInfoNavigationFlags()
        flags.isSettings = true
        flags.isEditing = isEditing
        var set = peerInfoNavigationButtonSets(flags).normal
        // OldGram: pushed, QR moves from the left to the right (see above).
        if isPushed, let qrCodeIndex = set.left.firstIndex(of: .qrCode) {
            set.left.remove(at: qrCodeIndex)
            set.right.insert(.qrCode, at: 0)
        }
        if let slotKey = set.slotKey {
            self.iconButton.update(key: slotKey, strings: presentationData.strings)
            if let buttonColor {
                self.updateIconColor(buttonColor)
            }
        }
        self.items.apply(set, resources: self.resources(presentationData: presentationData), to: controller.navigationItem, animated: self.didApply && animated)
        self.didApply = true
    }

    func updateButtonColor(_ color: UIColor, transition: ContainedViewLayoutTransition = .immediate) {
        if self.items.appliedSlotKey != nil {
            self.updateIconColor(color, transition: transition)
        }
    }

    private func updateIconColor(_ color: UIColor, transition: ContainedViewLayoutTransition = .immediate) {
        if self.iconColor != color {
            self.iconColor = color
            self.iconButton.updateContentsColor(color, transition: transition)
        }
    }

    /// A key's view, for a menu's or a search's source.
    func view(for key: PeerInfoHeaderNavigationButtonKey) -> UIView? {
        if peerInfoNavigationKeyUsesSlot(key) {
            return self.items.appliedSlotKey == key ? self.iconButton.view : nil
        }
        guard let item = self.items.existingItem(for: key) else {
            return nil
        }
        return self.controller?.navigationBar?.rightButtonView(for: item)
    }

    private func resources(presentationData: PresentationData) -> PeerInfoNavigationItemResources {
        let theme = presentationData.theme
        let strings = presentationData.strings
        if let cached = self.cachedResources, cached.theme === theme, cached.strings === strings {
            return cached.resources
        }
        let resources = PeerInfoNavigationItemResources(
            edit: strings.Common_Edit,
            cancel: strings.Common_Cancel,
            done: strings.Common_Done,
            qrCodeImage: PresentationResourcesRootController.navigationQrCodeIcon(theme),
            qrCodeLabel: strings.PeerInfo_QRCode_Title,
            postStoryImage: PresentationResourcesRootController.navigationPostStoryIcon(theme),
            postStoryLabel: strings.Story_Privacy_PostStory,
            standaloneSearchImage: PresentationResourcesRootController.navigationCompactSearchWhiteIcon(theme),
            searchWithTagsImage: PresentationResourcesRootController.navigationCompactTagsSearchWhiteIcon(theme),
            searchLabel: strings.Common_Search,
            moreLabel: strings.Common_More
        )
        self.cachedResources = (theme, strings, resources)
        return resources
    }
}
