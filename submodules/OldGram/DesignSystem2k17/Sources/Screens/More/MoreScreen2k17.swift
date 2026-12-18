import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import AvatarNode
import LocalizedPeerData
import UIKitRuntimeUtils

// OldGram: the 2к17 More tab (Ещё), behind the bar's menu icon. It is the screen the 2017 app showed before its settings:
// a blue bar with the title and a gear, the account's profile row, then the sections (Friends, Groups, Photos, Music,
// Videos, Bookmarks, Documents; 2017's Games is left out) on a grouped background, and under them the contacts' nearest
// birthdays (ContactBirthdays2k17), if any is known. The profile row opens the account's own page (the reference-style
// one, ProfileScreen2k17, which the app opens for Telegram's "My Profile"), the Friends row the friends list
// (FriendsScreen2k17), the Groups row the channels and groups (GroupsScreen2k17); the other section rows are only
// drawn: they do nothing. A birthday row opens the chat with the contact, and "show all" the list of all the birthdays
// (BirthdaysScreen2k17). The gear opens the settings, pushed on the stack this tab is on, since 2к17 has them behind
// the gear rather than as a tab (OldGramRootTabs.settingsHostIndex): the reference-style list (SettingsScreen2k17),
// with Telegram's screens behind its rows. Telegram's settings stay alive behind the tab, which shows their badge.
// Metrics and colours are in Tokens2k17.More, the glyphs in MoreIcon2k17.
public final class MoreScreen2k17: ViewController {
    private let context: AccountContext
    // OldGram: the gear pushes the reference-style settings now, Telegram's are behind their rows; this tab keeps only
    // their badge.
    /// The settings the gear pushes (SettingsScreen2k17's main list).
    private let settingsHomeController: ViewController
    /// The settings' tab bar item, whose badge this tab shows.
    private let settingsTabBarItem: UITabBarItem
    private var settingsBadgeListenerKey: Int?

    private var presentationData: PresentationData
    /// The account's own peer: the profile row's avatar and name, and the page it opens.
    private var peer: EnginePeer?
    private var presentationDataDisposable: Disposable?
    private var peerDisposable: Disposable?
    /// The contacts' birthdays, under the sections and in the list of all of them.
    private let birthdays: ContactBirthdays2k17
    /// The birthdays to show, the nearest first.
    private var birthdayEntries: [ContactBirthday2k17] = []
    private var birthdaysDisposable: Disposable?

    private var contentView: MoreScreen2k17ContentView?

    /// `settingsController` is Telegram's settings screen, which the root keeps alive behind this tab; this tab shows
    /// its tab bar item's badge.
    public convenience init(context: AccountContext, settingsController: ViewController) {
        self.init(context: context, settingsController: settingsController, settingsHomeController: SettingsScreen2k17(context: context, page: .main), birthdays: ContactBirthdays2k17(context: context))
    }

    /// The same, with the settings the gear pushes and the contacts' birthdays given: the settings the root shows too
    /// (OldGramRootTabs.settingsHomeController), the birthdays another tab shares (the Notifications tab's), so that a
    /// read made as either tab appears serves both.
    init(context: AccountContext, settingsController: ViewController, settingsHomeController: ViewController, birthdays: ContactBirthdays2k17) {
        self.context = context
        self.settingsHomeController = settingsHomeController
        self.settingsTabBarItem = settingsController.tabBarItem
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.birthdays = birthdays

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White
        // The tab bar controller is ready only once every tab's item has an image. TabBar2k17 draws its own icons;
        // this one is for Telegram's bar.
        self.tabBarItem.image = TabBar2k17Icon.menu.image(color: UIColor.black).withRenderingMode(.alwaysTemplate)
        self.tabBarItem.title = MoreScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).title

        // The settings' badge (a warning, the other accounts' unread count) shows on this tab, the settings being
        // behind its gear.
        self.tabBarItem.badgeValue = self.settingsTabBarItem.badgeValue
        self.tabBarItem.accessibilityValue = self.settingsTabBarItem.accessibilityValue
        self.settingsBadgeListenerKey = UITabBarItem_addSetBadgeListener(self.settingsTabBarItem, { [weak self] value in
            guard let self else {
                return
            }
            self.tabBarItem.badgeValue = value
            // The settings set the badge's description for VoiceOver right after the badge, in the same turn of the
            // main queue.
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }
                self.tabBarItem.accessibilityValue = self.settingsTabBarItem.accessibilityValue
            }
        })

        // A tap on the selected tab's item.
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
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder {
                self.presentationDataUpdated()
            }
        })
        self.peerDisposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self else {
                return
            }
            self.peer = peer
            self.contentView?.update(peer: peer)
        })
        self.birthdaysDisposable = (self.birthdays.entries
        |> deliverOnMainQueue).start(next: { [weak self] entries in
            guard let self else {
                return
            }
            self.birthdayEntries = entries
            self.contentView?.update(birthdays: entries)
        })
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.peerDisposable?.dispose()
        self.birthdaysDisposable?.dispose()
        if let settingsBadgeListenerKey = self.settingsBadgeListenerKey {
            self.settingsTabBarItem.removeSetBadgeListener(settingsBadgeListenerKey)
        }
    }

    override public func displayNodeDidLoad() {
        self.displayNode.backgroundColor = moreScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = MoreScreen2k17ContentView(context: self.context, presentationData: self.presentationData, peer: self.peer, birthdays: self.birthdayEntries, gearPressed: { [weak self] in
            self?.openSettings()
        }, profilePressed: { [weak self] in
            self?.openProfile()
        }, birthdayPressed: { [weak self] peer in
            self?.openChat(peer: peer)
        }, showAllBirthdaysPressed: { [weak self] in
            self?.openAllBirthdays()
        }, friendsPressed: { [weak self] in
            self?.openFriends()
        }, groupsPressed: { [weak self] in
            self?.openGroups()
        })
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

        super.displayNodeDidLoad()
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // As the tab is selected, or the screens over it are popped: the contacts' cached birthdays are read (the first
        // time on the tab's first appearance) and the days counted from today again.
        self.birthdays.reload()
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the tab bar the theme's status bar (TelegramRootController),
        // dark by day, whatever the tab: this tab's bar is blue by day too, so while it is the current tab (on screen or
        // under the settings pushed over it) the white one goes back on the tab bar. The root's subscription to the
        // presentation data is older than this one, so it has run by now.
        self.setStatusBarStyle(.White, animated: false)
        let title = MoreScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).title
        if self.tabBarItem.title != title {
            self.tabBarItem.title = title
        }
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = moreScreen2k17Colors(theme: self.presentationData.theme).background
        }
        self.contentView?.update(presentationData: self.presentationData)
    }

    /// The gear: the settings (the reference-style list) pushed on the stack this tab is on; while they are on it
    /// already, the screens over them are popped.
    private func openSettings() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        if navigationController.viewControllers.contains(where: { $0 === self.settingsHomeController }) {
            let _ = navigationController.popToViewController(self.settingsHomeController, animated: true)
        } else {
            navigationController.pushViewController(self.settingsHomeController)
        }
    }

    /// The profile row: the account's own page, pushed on the stack this tab is on. It opens as Telegram's "My Profile"
    /// (`.myProfile`), which the app opens as the reference-style page (ProfileScreen2k17) while 2к17 is on, so that
    /// the page gets its way to Telegram's profile. Nothing happens before the account's peer is read.
    private func openProfile() {
        guard let peer = self.peer else {
            return
        }
        let context = self.context
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .myProfile, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                (self?.navigationController as? NavigationController)?.pushViewController(controller)
            })
        }
    }

    /// A birthday row: the chat with the contact, on the stack this tab is on.
    private func openChat(peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer)))
    }

    /// "Show all": the list of all the birthdays, pushed on the stack this tab is on.
    private func openAllBirthdays() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        navigationController.pushViewController(BirthdaysScreen2k17(context: self.context, birthdays: self.birthdays))
    }

    /// The Friends row: the list of the contacts (FriendsScreen2k17), pushed on the stack this tab is on.
    private func openFriends() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        navigationController.pushViewController(FriendsScreen2k17(context: self.context))
    }

    /// The Groups row: the account's channels and groups (GroupsScreen2k17), pushed on the stack this tab is on.
    private func openGroups() {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        navigationController.pushViewController(GroupsScreen2k17(context: self.context))
    }
}

/// The More screen's colours for `theme`: night for a dark theme, day otherwise.
func moreScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.More.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.More.night : Tokens2k17.More.day
}

/// `value` rounded to the nearest screen pixel.
func moreScreen2k17Round(_ value: CGFloat) -> CGFloat {
    return floorToScreenPixels(value + UIScreenPixel / 2.0)
}

/// The frame of a one-line label in `font` whose baseline is at `baseline`, from `x` to `maxX`. The label centres its
/// line vertically in the frame, whose height is the line's rounded up.
func moreScreen2k17TextFrame(font: UIFont, x: CGFloat, baseline: CGFloat, maxX: CGFloat) -> CGRect {
    let height = ceil(font.lineHeight)
    let y = moreScreen2k17Round(baseline - font.ascender - (height - font.lineHeight) / 2.0)
    return CGRect(x: x, y: y, width: max(0.0, maxX - x), height: height)
}

/// The chevron's frame in a row `rowWidth` wide and `rowHeight` tall whose content ends `rightInset` before its right
/// edge (the safe inset). The settings' rows (SettingsScreen2k17) put theirs here too.
func moreScreen2k17ChevronFrame(rowWidth: CGFloat, rowHeight: CGFloat, rightInset: CGFloat) -> CGRect {
    let size = Tokens2k17.More.chevronSize
    let apex = Tokens2k17.More.chevronApex
    let apexX = rowWidth - rightInset - Tokens2k17.More.chevronApexRightInset
    let apexY = rowHeight / 2.0 + Tokens2k17.More.chevronCenterYOffset
    return CGRect(x: moreScreen2k17Round(apexX - apex.x), y: moreScreen2k17Round(apexY - apex.y), width: size.width, height: size.height)
}

/// The section rows, top to bottom.
private enum MoreScreen2k17Section: CaseIterable {
    case friends
    case groups
    case photos
    case music
    case videos
    case bookmarks
    case documents

    var icon: MoreIcon2k17 {
        switch self {
        case .friends:
            return .friends
        case .groups:
            return .groups
        case .photos:
            return .photos
        case .music:
            return .music
        case .videos:
            return .videos
        case .bookmarks:
            return .bookmarks
        case .documents:
            return .documents
        }
    }

    func title(strings: MoreScreen2k17Strings) -> String {
        switch self {
        case .friends:
            return strings.friends
        case .groups:
            return strings.groups
        case .photos:
            return strings.photos
        case .music:
            return strings.music
        case .videos:
            return strings.videos
        case .bookmarks:
            return strings.bookmarks
        case .documents:
            return strings.documents
        }
    }
}

/// The screen's content: the bar over the list, which scrolls below it. Laid out across the full width; the rows'
/// content keeps within the safe insets.
private final class MoreScreen2k17ContentView: UIView {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: MoreScreen2k17Strings
    private var colors: Tokens2k17.More.Colors
    private var peer: EnginePeer?
    /// The contacts' birthdays, the nearest first; the block shows the first Tokens2k17.More.Birthdays.maxRows.
    private var birthdays: [ContactBirthday2k17]
    /// The birthdays' dates in the app's language.
    private var birthdayDateFormatter: DateFormatter
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let titleLabel: UILabel
    private let gearButton: MoreScreen2k17BarButton
    private let scrollView: MoreScreen2k17ScrollView
    private let profileBlockView: MoreScreen2k17BlockView
    private let profileRowView: MoreScreen2k17ProfileRowView
    private let sectionsBlockView: MoreScreen2k17BlockView
    private let sectionRowViews: [MoreScreen2k17SectionRowView]
    // The birthdays block under the sections: its header, "show all", and the rows.
    private let birthdaysBlockView: MoreScreen2k17BlockView
    private let birthdaysHeaderLabel: UILabel
    private let showAllBirthdaysButton: MoreScreen2k17LinkButton
    private let birthdayRowViews: [BirthdayRow2k17View]

    init(context: AccountContext, presentationData: PresentationData, peer: EnginePeer?, birthdays: [ContactBirthday2k17], gearPressed: @escaping () -> Void, profilePressed: @escaping () -> Void, birthdayPressed: @escaping (EnginePeer) -> Void, showAllBirthdaysPressed: @escaping () -> Void, friendsPressed: @escaping () -> Void, groupsPressed: @escaping () -> Void) {
        self.context = context
        self.presentationData = presentationData
        self.strings = MoreScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.peer = peer
        self.birthdays = birthdays
        self.birthdayDateFormatter = contactBirthday2k17DateFormatter(languageCode: presentationData.strings.baseLanguageCode)

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.gearButton = MoreScreen2k17BarButton()
        self.gearButton.pressed = gearPressed

        self.scrollView = MoreScreen2k17ScrollView()
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.scrollView.scrollsToTop = false

        let profileRowView = MoreScreen2k17ProfileRowView(pressed: profilePressed)
        self.profileRowView = profileRowView
        self.profileBlockView = MoreScreen2k17BlockView(rowViews: [profileRowView])

        // Only the Friends and Groups rows do something yet.
        let sectionRowViews = MoreScreen2k17Section.allCases.map { section -> MoreScreen2k17SectionRowView in
            switch section {
            case .friends:
                return MoreScreen2k17SectionRowView(section: section, pressed: friendsPressed)
            case .groups:
                return MoreScreen2k17SectionRowView(section: section, pressed: groupsPressed)
            case .photos, .music, .videos, .bookmarks, .documents:
                return MoreScreen2k17SectionRowView(section: section, pressed: nil)
            }
        }
        self.sectionRowViews = sectionRowViews
        self.sectionsBlockView = MoreScreen2k17BlockView(rowViews: sectionRowViews)

        // The birthdays block. VoiceOver reads its header, then "show all", then the rows.
        self.birthdaysHeaderLabel = UILabel()
        self.birthdaysHeaderLabel.font = Tokens2k17.More.Birthdays.headerFont
        self.birthdaysHeaderLabel.numberOfLines = 1
        self.birthdaysHeaderLabel.lineBreakMode = .byTruncatingTail
        self.birthdaysHeaderLabel.accessibilityTraits = .header

        self.showAllBirthdaysButton = MoreScreen2k17LinkButton()
        self.showAllBirthdaysButton.pressed = showAllBirthdaysPressed

        let birthdayRowViews = (0 ..< Tokens2k17.More.Birthdays.maxRows).map { _ -> BirthdayRow2k17View in
            let rowView = BirthdayRow2k17View()
            rowView.pressed = birthdayPressed
            return rowView
        }
        self.birthdayRowViews = birthdayRowViews
        let birthdaysBlockView = MoreScreen2k17BlockView(rowViews: [self.birthdaysHeaderLabel, self.showAllBirthdaysButton])
        for rowView in birthdayRowViews {
            birthdaysBlockView.addRowView(rowView)
        }
        self.birthdaysBlockView = birthdaysBlockView

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.addSubview(self.barView)
        self.barView.addSubview(self.titleLabel)
        self.barView.addSubview(self.gearButton)
        self.scrollView.addSubview(self.profileBlockView)
        self.scrollView.addSubview(self.sectionsBlockView)
        self.scrollView.addSubview(self.birthdaysBlockView)

        self.updateContent()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = MoreScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.birthdayDateFormatter = contactBirthday2k17DateFormatter(languageCode: presentationData.strings.baseLanguageCode)
        self.updateContent()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(peer: EnginePeer?) {
        self.peer = peer
        self.updateProfile()
    }

    /// The contacts' birthdays, the nearest first. The block shows the first few, and is hidden while there is none.
    func update(birthdays: [ContactBirthday2k17]) {
        self.birthdays = birthdays
        self.updateBirthdays()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func scrollToTop() {
        self.scrollView.setContentOffset(CGPoint(), animated: true)
    }

    /// Colours, texts and images for the current presentation data.
    private func updateContent() {
        let colors = self.colors
        self.barView.backgroundColor = colors.barBackground
        self.titleLabel.textColor = colors.barForeground
        self.titleLabel.text = self.strings.title
        self.gearButton.update(image: MoreIcon2k17.gear.image(color: colors.barForeground), accessibilityLabel: self.strings.settings)
        // The list's own background, the screen's: a drag that starts in a gap between the blocks scrolls the list
        // too, since a layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch
        // delivery").
        self.scrollView.backgroundColor = colors.background
        self.scrollView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black

        self.profileBlockView.update(colors: colors)
        self.sectionsBlockView.update(colors: colors)
        self.updateProfile()
        for rowView in self.sectionRowViews {
            // No section has a count yet.
            rowView.update(title: rowView.section.title(strings: self.strings), badge: nil, colors: colors)
        }

        // The birthdays block.
        self.birthdaysBlockView.update(colors: colors)
        self.birthdaysHeaderLabel.textColor = colors.primaryText
        self.birthdaysHeaderLabel.text = self.strings.birthdays
        self.showAllBirthdaysButton.update(title: self.strings.showAll, color: colors.link)
        self.updateBirthdays()
    }

    private func updateProfile() {
        let name = self.peer?.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder) ?? ""
        self.profileRowView.update(context: self.context, theme: self.presentationData.theme, peer: self.peer, name: name, subtitle: self.strings.goToProfile, colors: self.colors)
    }

    /// The birthday rows for the first birthdays, "show all" while there are more; the block itself is laid out (or
    /// hidden) by update(layout:).
    private func updateBirthdays() {
        for (index, rowView) in self.birthdayRowViews.enumerated() {
            if index < self.birthdays.count {
                let entry = self.birthdays[index]
                let name = entry.peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
                let date = contactBirthday2k17DateText(entry, strings: self.strings, formatter: self.birthdayDateFormatter)
                rowView.update(context: self.context, theme: self.presentationData.theme, peer: entry.peer, name: name, date: date, colors: self.colors)
                rowView.isHidden = false
            } else {
                rowView.isHidden = true
            }
        }
        self.showAllBirthdaysButton.isHidden = self.birthdays.count <= Tokens2k17.More.Birthdays.maxRows
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        // The bar, the status bar's area above it in the bar's colour.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        // The gear, clear of a status island beside the bar (iPhone Duo) as the navigation bar's buttons are.
        let gearCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.More.gearCenterRightInset
        let gearCenterY = statusBarHeight + Tokens2k17.More.gearCenterY
        let gearTapSize = Tokens2k17.More.gearTapSize
        let gearFrame = CGRect(x: moreScreen2k17Round(gearCenterX - gearTapSize / 2.0), y: moreScreen2k17Round(gearCenterY - gearTapSize / 2.0), width: gearTapSize, height: gearTapSize)
        self.gearButton.frame = gearFrame

        // The title, centred on the screen; it keeps as far from the left safe edge as the gear is from the right one.
        let titleMinX = leftInset + (size.width - rightInset - gearFrame.minX)
        let titleMaxX = gearFrame.minX
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The list, below the bar, scrolling under the tab bar.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.scrollView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.scrollView.contentInset != contentInset {
            self.scrollView.contentInset = contentInset
        }
        self.scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        var contentHeight = Tokens2k17.More.blockGap

        let profileRowHeight = Tokens2k17.More.profileRowHeight
        self.profileBlockView.frame = CGRect(x: 0.0, y: contentHeight, width: size.width, height: profileRowHeight)
        self.profileBlockView.updateLayout()
        self.profileRowView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: profileRowHeight)
        self.profileRowView.updateLayout(leftInset: leftInset, rightInset: rightInset)
        contentHeight += profileRowHeight + Tokens2k17.More.blockGap

        let rowHeight = Tokens2k17.More.rowHeight
        self.sectionsBlockView.frame = CGRect(x: 0.0, y: contentHeight, width: size.width, height: rowHeight * CGFloat(self.sectionRowViews.count))
        self.sectionsBlockView.updateLayout()
        for (index, rowView) in self.sectionRowViews.enumerated() {
            rowView.frame = CGRect(x: 0.0, y: rowHeight * CGFloat(index), width: size.width, height: rowHeight)
            // The block's own bottom hairline, across its full width, is along the last row's bottom edge.
            rowView.updateLayout(leftInset: leftInset, rightInset: rightInset, hasSeparator: index != self.sectionRowViews.count - 1)
        }
        contentHeight += rowHeight * CGFloat(self.sectionRowViews.count) + Tokens2k17.More.blockGap

        // The contacts' nearest birthdays under the sections: the header with "show all" in its right end, then a row
        // for each. The block is hidden while no birthday is known.
        let birthdayRowCount = min(self.birthdays.count, Tokens2k17.More.Birthdays.maxRows)
        if birthdayRowCount == 0 {
            self.birthdaysBlockView.isHidden = true
        } else {
            self.birthdaysBlockView.isHidden = false
            let headerHeight = Tokens2k17.More.Birthdays.headerHeight
            let birthdayRowHeight = Tokens2k17.More.Birthdays.rowHeight
            let blockHeight = headerHeight + birthdayRowHeight * CGFloat(birthdayRowCount)
            self.birthdaysBlockView.frame = CGRect(x: 0.0, y: contentHeight, width: size.width, height: blockHeight)
            self.birthdaysBlockView.updateLayout()

            // "Show all" keeps its width; the header is cut short before it if they do not fit side by side.
            var headerMaxX = size.width - rightInset - Tokens2k17.More.Birthdays.linkRightInset
            if !self.showAllBirthdaysButton.isHidden {
                let linkWidth = self.showAllBirthdaysButton.titleWidth()
                let linkX = headerMaxX - linkWidth
                let linkTapX = linkX - Tokens2k17.More.Birthdays.linkTapLeftOutset
                self.showAllBirthdaysButton.frame = CGRect(x: linkTapX, y: 0.0, width: max(0.0, size.width - linkTapX), height: headerHeight)
                self.showAllBirthdaysButton.updateLayout(titleX: linkX - linkTapX, titleWidth: linkWidth)
                headerMaxX = linkX - Tokens2k17.More.Birthdays.headerTrailingSpacing
            }
            self.birthdaysHeaderLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.Birthdays.headerFont, x: leftInset + Tokens2k17.More.Birthdays.headerLeft, baseline: Tokens2k17.More.Birthdays.headerBaseline, maxX: headerMaxX)

            for (index, rowView) in self.birthdayRowViews.enumerated() {
                rowView.frame = CGRect(x: 0.0, y: headerHeight + birthdayRowHeight * CGFloat(index), width: size.width, height: birthdayRowHeight)
                // No hairline between the header and the first row; the block's own bottom hairline is along the last
                // row's bottom edge.
                rowView.updateLayout(leftInset: leftInset, rightInset: rightInset, hasSeparator: index != birthdayRowCount - 1)
            }
            contentHeight += blockHeight + Tokens2k17.More.blockGap
        }

        self.scrollView.updateContentSize(CGSize(width: size.width, height: contentHeight))
    }
}

/// A button on the bar: the More tab's gear (Telegram's settings), the back chevron of the birthdays list
/// (BirthdaysScreen2k17), the Friends screen's back chevron and "+" (FriendsScreen2k17), the Groups screen's back chevron
/// (GroupsScreen2k17). Its glyph is centred in it, and dimmed while it is pressed, as the bar buttons of the time were.
final class MoreScreen2k17BarButton: UIControl {
    private let iconView: UIImageView

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the tap target gets touches and not only the gear's pixels: a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
        })?.cgImage

        self.addSubview(self.iconView)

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
            // The glyph dims at once and comes back when the finger lifts.
            if self.isHighlighted {
                self.iconView.layer.removeAllAnimations()
                self.iconView.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.iconView.alpha = 1.0
                })
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // The glyph is centred in the tap target, at its own size: the gear's 22 pt square, the back chevron's 14 x 22 pt,
        // the "+"'s 19.5 pt square.
        let iconSize = self.iconView.image?.size ?? CGSize()
        self.iconView.frame = CGRect(x: floorToScreenPixels((self.bounds.width - iconSize.width) / 2.0), y: floorToScreenPixels((self.bounds.height - iconSize.height) / 2.0), width: iconSize.width, height: iconSize.height)
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(image: UIImage, accessibilityLabel: String) {
        self.iconView.image = image
        self.accessibilityLabel = accessibilityLabel
        // The glyph's frame follows its size.
        self.setNeedsLayout()
    }
}

/// The list under the bar of the More tab and of the birthdays list (BirthdaysScreen2k17). A drag that starts on a row
/// that can be tapped (a birthday row) scrolls the list too: the row's touch is cancelled, whereas a plain UIScrollView
/// leaves controls their touches.
final class MoreScreen2k17ScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }

    /// Sets the content's size, its frame and insets being set already. A UIScrollView keeps its offset when its content
    /// gets shorter: scrolled to the end, the list would stay past its new end, grey below the last block until touched
    /// (a birthday less after a contact was deleted, or after midnight). It is put back at its end then, unless a finger
    /// or a fling is moving it.
    func updateContentSize(_ contentSize: CGSize) {
        if self.contentSize == contentSize {
            return
        }
        self.contentSize = contentSize
        if self.isTracking || self.isDecelerating {
            return
        }
        let maxOffsetY = max(-self.adjustedContentInset.top, contentSize.height + self.adjustedContentInset.bottom - self.bounds.height)
        if self.contentOffset.y > maxOffsetY {
            self.contentOffset = CGPoint(x: self.contentOffset.x, y: maxOffsetY)
        }
    }
}

/// A link in a block's header (the birthdays block's "show all"): the text, dimmed while pressed. Its tap target is
/// wider than the text (the frame its owner gives it); the text is laid out by updateLayout(titleX:titleWidth:).
private final class MoreScreen2k17LinkButton: UIControl {
    private let titleLabel: UILabel

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.Birthdays.linkFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the tap target gets touches and not only the text's pixels: a layer
        // that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
        })?.cgImage

        self.addSubview(self.titleLabel)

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
            // The text dims at once and comes back when the finger lifts, as the gear does.
            if self.isHighlighted {
                self.titleLabel.layer.removeAllAnimations()
                self.titleLabel.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.titleLabel.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, color: UIColor) {
        self.titleLabel.text = title
        self.titleLabel.textColor = color
        self.accessibilityLabel = title
    }

    /// The text's width, rounded up.
    func titleWidth() -> CGFloat {
        return ceil(self.titleLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
    }

    /// Lays the text out `titleX` from the button's left edge, `titleWidth` wide, on the header's baseline (the button
    /// spans the header's height from its top).
    func updateLayout(titleX: CGFloat, titleWidth: CGFloat) {
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.Birthdays.linkFont, x: titleX, baseline: Tokens2k17.More.Birthdays.headerBaseline, maxX: titleX + titleWidth)
    }
}

/// A block of rows on the grouped background: the rows' background, with hairlines along its top and bottom edges,
/// just inside them, as the screenshot has them: the grey gap between two blocks' hairlines is all of
/// Tokens2k17.More.blockGap, and the first row's hairline is as far from the block's top hairline as the rows' are from
/// each other.
final class MoreScreen2k17BlockView: UIView {
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    /// `rowViews` are laid out by their owner; the hairlines stay above them.
    init(rowViews: [UIView]) {
        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        for rowView in rowViews {
            self.addSubview(rowView)
        }
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Adds a row after the others (the birthdays list's rows, which come and go), under the hairlines.
    func addRowView(_ rowView: UIView) {
        self.insertSubview(rowView, belowSubview: self.topSeparatorView)
    }

    func update(colors: Tokens2k17.More.Colors) {
        self.backgroundColor = colors.itemBackground
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
    }

    /// The hairlines, for the block's current bounds: along its top edge and along its bottom edge, inside it.
    func updateLayout() {
        let size = self.bounds.size
        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

/// The account's row: its avatar and name, "go to profile" under the name, and the chevron. It opens the account's own
/// page, and is grey while pressed, as the section rows with an action are.
private final class MoreScreen2k17ProfileRowView: UIControl {
    /// The row's action: the account's own page.
    private let pressed: () -> Void

    private let avatarNode: AvatarNode
    private let nameLabel: UILabel
    private let subtitleLabel: UILabel
    private let chevronView: UIImageView

    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.More.Colors?

    init(pressed: @escaping () -> Void) {
        self.pressed = pressed

        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 20.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.More.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail

        self.subtitleLabel = UILabel()
        self.subtitleLabel.font = Tokens2k17.More.subtitleFont
        self.subtitleLabel.numberOfLines = 1
        self.subtitleLabel.lineBreakMode = .byTruncatingTail

        self.chevronView = UIImageView()

        super.init(frame: CGRect())

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.nameLabel)
        self.addSubview(self.subtitleLabel)
        self.addSubview(self.chevronView)

        // It draws its own background (the block's colour), so that all of it gets touches: a layer that renders nothing
        // gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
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
            // Grey at once under the finger; the grey fades when it lifts, as on the section rows.
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    /// The block's colour, grey while pressed.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.itemBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    @objc private func touchUpInside() {
        self.pressed()
    }

    func update(context: AccountContext, theme: PresentationTheme, peer: EnginePeer?, name: String, subtitle: String, colors: Tokens2k17.More.Colors) {
        self.colors = colors

        let avatarSize = Tokens2k17.More.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))

        self.nameLabel.text = name
        self.nameLabel.textColor = colors.primaryText
        self.subtitleLabel.text = subtitle
        self.subtitleLabel.textColor = colors.secondaryText
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.updateBackground(animated: false)

        self.accessibilityLabel = name
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size

        let avatarSize = Tokens2k17.More.avatarSize
        self.avatarNode.frame = CGRect(x: leftInset + Tokens2k17.More.avatarLeft, y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)

        let chevronFrame = moreScreen2k17ChevronFrame(rowWidth: size.width, rowHeight: size.height, rightInset: rightInset)
        self.chevronView.frame = chevronFrame

        let textX = leftInset + Tokens2k17.More.profileTextLeft
        let textMaxX = chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.nameFont, x: textX, baseline: Tokens2k17.More.nameBaseline, maxX: textMaxX)
        self.subtitleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.subtitleFont, x: textX, baseline: Tokens2k17.More.subtitleBaseline, maxX: textMaxX)
    }
}

/// A section row: the glyph, the title, the count badge if it has one, and the chevron, with the hairline between it and
/// the next row. A row with an action (Friends, Groups) is grey while pressed, as the table cells of the time were; the
/// others do nothing yet and are not highlighted when touched.
private final class MoreScreen2k17SectionRowView: UIControl {
    let section: MoreScreen2k17Section
    /// The row's action; nil for a row that does nothing.
    private let pressed: (() -> Void)?

    private let iconView: UIImageView
    private let titleLabel: UILabel
    private let badgeView: MoreScreen2k17BadgeView
    private let chevronView: UIImageView
    private let separatorView: UIView

    /// The count on the badge; no badge while it is nil or empty.
    private var badge: String?
    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.More.Colors?

    init(section: MoreScreen2k17Section, pressed: (() -> Void)?) {
        self.section = section
        self.pressed = pressed

        self.iconView = UIImageView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.rowTitleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail

        self.badgeView = MoreScreen2k17BadgeView()
        self.badgeView.isHidden = true

        self.chevronView = UIImageView()

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.iconView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.badgeView)
        self.addSubview(self.chevronView)
        self.addSubview(self.separatorView)

        self.isAccessibilityElement = true
        if pressed != nil {
            // It draws its own background (the block's colour), so that all of it gets touches: a layer that renders
            // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
            self.accessibilityTraits = .button
            self.isExclusiveTouch = true
            self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
        } else {
            // It renders nothing and takes no touches: a touch on it is the block's, and scrolls the list.
            self.isUserInteractionEnabled = false
            self.accessibilityTraits = [.button, .notEnabled]
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // Grey at once under the finger; the grey fades when it lifts.
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    /// A row with an action: the block's colour, grey while pressed. A row without one stays clear.
    private func updateBackground(animated: Bool) {
        guard self.pressed != nil, let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.itemBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, badge: String?, colors: Tokens2k17.More.Colors) {
        self.badge = badge
        self.colors = colors

        self.iconView.image = self.section.icon.image(color: colors.icon)
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.primaryText
        self.badgeView.update(colors: colors)
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.separatorView.backgroundColor = colors.separator
        self.updateBackground(animated: false)

        self.accessibilityLabel = title
        self.accessibilityValue = badge
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the
    /// hairline under it runs to its right edge.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat, hasSeparator: Bool) {
        let size = self.bounds.size

        let iconSize = Tokens2k17.More.iconSize
        self.iconView.frame = CGRect(x: leftInset + Tokens2k17.More.iconLeft, y: floorToScreenPixels((size.height - iconSize) / 2.0), width: iconSize, height: iconSize)

        let chevronFrame = moreScreen2k17ChevronFrame(rowWidth: size.width, rowHeight: size.height, rightInset: rightInset)
        self.chevronView.frame = chevronFrame

        var titleMaxX = chevronFrame.minX
        if let badge = self.badge, !badge.isEmpty {
            let badgeSize = self.badgeView.update(text: badge)
            let badgeFrame = CGRect(
                x: moreScreen2k17Round(size.width - rightInset - Tokens2k17.More.badgeRightInset - badgeSize.width),
                y: moreScreen2k17Round(size.height / 2.0 + Tokens2k17.More.badgeCenterYOffset - badgeSize.height / 2.0),
                width: badgeSize.width,
                height: badgeSize.height
            )
            self.badgeView.frame = badgeFrame
            self.badgeView.isHidden = false
            titleMaxX = badgeFrame.minX
        } else {
            self.badgeView.isHidden = true
        }

        let titleX = leftInset + Tokens2k17.More.rowTitleLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.rowTitleFont, x: titleX, baseline: Tokens2k17.More.rowTitleBaseline, maxX: titleMaxX - Tokens2k17.More.titleTrailingSpacing)

        let separatorX = leftInset + Tokens2k17.More.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        self.separatorView.isHidden = !hasSeparator
    }
}

/// A section's count: a grey circle for one character, a capsule for more.
private final class MoreScreen2k17BadgeView: UIView {
    private let label: UILabel

    init() {
        self.label = UILabel()
        self.label.font = Tokens2k17.More.badgeFont
        self.label.textAlignment = .center
        self.label.numberOfLines = 1

        super.init(frame: CGRect())

        self.isUserInteractionEnabled = false
        self.layer.cornerRadius = Tokens2k17.More.badgeHeight / 2.0
        self.addSubview(self.label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(colors: Tokens2k17.More.Colors) {
        self.backgroundColor = colors.badge
        self.label.textColor = colors.badgeText
    }

    /// Shows `text` and returns the badge's size for it.
    func update(text: String) -> CGSize {
        let font = Tokens2k17.More.badgeFont
        let height = Tokens2k17.More.badgeHeight
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        let width = max(height, textWidth + Tokens2k17.More.badgeHorizontalPadding * 2.0)

        self.label.text = text
        self.label.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)

        return CGSize(width: width, height: height)
    }
}
