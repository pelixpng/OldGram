import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the 2к17 Groups screen (Группы), which the More tab's Groups row pushes (MoreScreen2k17): the account's
// Telegram channels as the reference's list of communities showed them. The More tab's blue bar with the back chevron
// and, as the reference's, the title with its dropdown chevron, «Группы ⌄» (MessagesTitleButton2k17, as the News and
// Messages titles): a tap on it opens the reference's title menu under the bar (TitleMenu2k17View) with «Группы» (two
// people) and «Управление» (a gear), the list shown checked, and the title names the list shown. «Группы» are the
// broadcast channels the account is in, «Управление» the broadcast channels it created or administers
// (GroupsCommunities2k17; its groups are in neither). The reference's globe right of the title (its community search) is
// left out: the search band searches globally too. Under the bar Friends' grey band with the search field
// (FriendsSearchBand2k17View), then the list (GroupsList2k17View) down to the screen's bottom: the reference has no
// toolbar. The search filters the shown list as it is typed, and while it holds text a second section, «Глобальный
// поиск», lists the public channels and groups Telegram's server finds (GroupsGlobalSearch2k17). A row opens the channel
// or group over this screen, which stays on the stack under it. Metrics and colours are in Tokens2k17.Groups (the
// chrome's in Tokens2k17.Friends, the title's in Tokens2k17.More and Tokens2k17.Messages.Menu, the menu's in
// Tokens2k17.TitleMenu), the texts in GroupsScreen2k17Strings.
final class GroupsScreen2k17: ViewController {
    private let context: AccountContext
    private let communities: GroupsCommunities2k17
    private let globalSearch: GroupsGlobalSearch2k17

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    /// Makes a global search's result known locally before its chat opens.
    private let openGlobalDisposable = MetaDisposable()

    private var contentView: GroupsScreen2k17ContentView?

    init(context: AccountContext) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.communities = GroupsCommunities2k17(context: context)
        self.globalSearch = GroupsGlobalSearch2k17(context: context)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.communities.updated = { [weak self] in
            self?.contentView?.updateSections(scrollToTop: false)
        }
        self.globalSearch.updated = { [weak self] in
            self?.contentView?.updateSections(scrollToTop: false)
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = groupsScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData)
            }
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.openGlobalDisposable.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = groupsScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = GroupsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, communities: self.communities, globalSearch: self.globalSearch, backPressed: { [weak self] in
            self?.dismiss()
        }, rowSelected: { [weak self] community, isGlobal in
            self?.open(community: community, isGlobal: isGlobal)
        })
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

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // The search's keyboard goes with the screen; the text stays for its return.
        self.contentView?.endSearchEditing()
    }

    /// A row: the channel or group, pushed over this screen, which stays on the stack under it (the navigation's
    /// default would rebuild the stack around the chat lists and take this screen off). Telegram's chat opening decides
    /// the rest: a forum's topics or its messages, a channel's direct messages, the age check. A global search's result
    /// is made known locally first, as Telegram's search does before it opens one.
    private func open(community: GroupsCommunity2k17, isGlobal: Bool) {
        self.contentView?.endSearchEditing()
        if !isGlobal {
            self.openChat(peer: community.peer)
            return
        }
        self.openGlobalDisposable.set((self.context.engine.peers.ensurePeerIsLocallyAvailable(peer: community.peer)
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            self?.openChat(peer: peer)
        }))
    }

    private func openChat(peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), keepStack: .always))
    }
}

/// The Groups screen's colours for `theme`: night for a dark theme, day otherwise.
func groupsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Groups.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Groups.night : Tokens2k17.Groups.day
}

/// The lists the title's menu switches between: the broadcast channels the account is in («Группы», shown first) and
/// those it manages («Управление»). The raw value is the menu row's id.
private enum GroupsScreen2k17List: String {
    case subscriptions
    case managed
}

/// The screen's content: the bar with the title, the search band under it, the list down to the screen's bottom, and
/// the title's menu over the band and the list. Laid out across the full width; the content keeps within the safe
/// insets.
private final class GroupsScreen2k17ContentView: UIView {
    private let communities: GroupsCommunities2k17
    private let globalSearch: GroupsGlobalSearch2k17
    private var presentationData: PresentationData
    private var strings: GroupsScreen2k17Strings
    private var colors: Tokens2k17.Groups.Colors
    private var currentLayout: ContainerViewLayout?

    /// The search's words; none while nothing (or only spaces) is typed.
    private var queryWords: [String] = []
    /// The list shown, which the title names: the account's subscriptions at first, as the reference opened.
    private var shownList: GroupsScreen2k17List = .subscriptions
    /// The sections listed.
    private var sections: [GroupsSection2k17] = []

    private let barView: UIView
    private let backButton: MoreScreen2k17BarButton
    private let titleButton: MessagesTitleButton2k17
    private let searchBandView: FriendsSearchBand2k17View
    private let listView: GroupsList2k17View
    /// The title's menu, hidden while closed.
    private let menuView: TitleMenu2k17View

    init(context: AccountContext, presentationData: PresentationData, communities: GroupsCommunities2k17, globalSearch: GroupsGlobalSearch2k17, backPressed: @escaping () -> Void, rowSelected: @escaping (GroupsCommunity2k17, Bool) -> Void) {
        self.communities = communities
        self.globalSearch = globalSearch
        self.presentationData = presentationData
        self.strings = GroupsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = groupsScreen2k17Colors(theme: presentationData.theme)

        self.barView = UIView()

        self.backButton = MoreScreen2k17BarButton()
        self.backButton.pressed = backPressed

        self.titleButton = MessagesTitleButton2k17(frame: CGRect())

        self.searchBandView = FriendsSearchBand2k17View(frame: CGRect())

        self.listView = GroupsList2k17View(context: context, theme: presentationData.theme, colors: self.colors, strings: self.strings)
        self.listView.rowSelected = rowSelected

        self.menuView = TitleMenu2k17View(frame: CGRect())

        super.init(frame: CGRect())

        // The search band and the list; over them the title's menu, under the bar it slides out from under (it takes
        // no touches above the bar's bottom edge, so the title closes it again and the back button works).
        self.addSubview(self.searchBandView)
        self.addSubview(self.listView)
        self.addSubview(self.menuView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button, then the title.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleButton)

        self.titleButton.pressed = { [weak self] in
            guard let self else {
                return
            }
            self.setMenuOpen(!self.menuView.isOpen)
        }
        self.menuView.itemSelected = { [weak self] id in
            self?.menuItemSelected(id)
        }
        self.menuView.dimTapped = { [weak self] in
            self?.setMenuOpen(false)
        }
        self.searchBandView.queryChanged = { [weak self] query in
            self?.queryChanged(query)
        }

        self.updateContent()
        self.updateSections(scrollToTop: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = GroupsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = groupsScreen2k17Colors(theme: presentationData.theme)
        self.updateContent()
        self.listView.update(theme: presentationData.theme, colors: self.colors, strings: self.strings)
        // The empty text's language.
        self.updateStatus()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func scrollToTop() {
        self.listView.scrollToTop(animated: true)
    }

    func endSearchEditing() {
        self.searchBandView.endSearchEditing()
    }

    private func queryChanged(_ query: String) {
        let queryWords = friendsScreen2k17SearchWords(query)
        let wordsChanged = self.queryWords != queryWords
        self.queryWords = queryWords
        // The server is asked only for a query with words in it, as the account's lists are filtered by them. A new
        // search shows its state through `updated` (the sections for the words just set).
        self.globalSearch.update(query: queryWords.isEmpty ? "" : query)
        if wordsChanged {
            self.updateSections(scrollToTop: true)
        }
    }

    // MARK: The title's menu

    /// The title's menu opens under the bar (its rows are kept current by updateContent), or closes. The search's
    /// keyboard goes first: the menu dims the field.
    private func setMenuOpen(_ isOpen: Bool) {
        if isOpen {
            self.endSearchEditing()
        }
        self.titleButton.isOpen = isOpen
        self.menuView.setOpen(isOpen, animated: true, completion: nil)
    }

    /// «Группы» and «Управление», the list shown checked.
    private func menuItems() -> [TitleMenu2k17Item] {
        return [
            TitleMenu2k17Item(id: GroupsScreen2k17List.subscriptions.rawValue, title: self.strings.subscriptions, icon: .people, isChecked: self.shownList == .subscriptions),
            TitleMenu2k17Item(id: GroupsScreen2k17List.managed.rawValue, title: self.strings.managed, icon: .gear, isChecked: self.shownList == .managed)
        ]
    }

    /// A row of the menu: its list is shown (from its top, the search kept) and named by the title, the checkmark
    /// moving to it as the menu closes.
    private func menuItemSelected(_ id: String) {
        guard let list = GroupsScreen2k17List(rawValue: id) else {
            return
        }
        if list != self.shownList {
            self.shownList = list
            // The title and the menu's checkmark.
            self.updateContent()
            if let currentLayout = self.currentLayout {
                self.update(layout: currentLayout)
            }
            self.updateSections(scrollToTop: true)
        }
        self.setMenuOpen(false)
    }

    // MARK: Content

    /// The sections for the lists, the list shown and the search, shown in the list; `scrollToTop` as what is searched
    /// or listed changes.
    func updateSections(scrollToTop: Bool) {
        let lists = self.communities.lists
        let communities: [GroupsCommunity2k17]
        switch self.shownList {
        case .subscriptions:
            communities = lists?.subscriptions ?? []
        case .managed:
            communities = lists?.managed ?? []
        }
        var sections: [GroupsSection2k17] = []
        let matching = communities.filter { community in
            return groupsScreen2k17Matches(community, queryWords: self.queryWords)
        }
        if !matching.isEmpty {
            sections.append(GroupsSection2k17(kind: .account, communities: matching))
        }
        if !self.queryWords.isEmpty {
            // The server's finds, but those in either of the account's lists, which the first section shows for their
            // list.
            var listedIds = Set<EnginePeer.Id>()
            for community in (lists?.subscriptions ?? []) + (lists?.managed ?? []) {
                listedIds.insert(community.peer.id)
            }
            let global = self.globalSearch.results.filter { community in
                return !listedIds.contains(community.peer.id)
            }
            if !global.isEmpty {
                sections.append(GroupsSection2k17(kind: .global, communities: global))
            }
        }
        self.sections = sections
        self.listView.update(sections: sections)
        if scrollToTop {
            self.listView.scrollToTop(animated: false)
        }
        self.updateStatus()
    }

    /// The text of an empty list: no subscriptions, nothing managed, nothing found. None until both lists are known in
    /// full, nor while the server has yet to answer a search.
    private func updateStatus() {
        var emptyText: String?
        if self.sections.isEmpty && self.communities.isLoaded {
            if !self.queryWords.isEmpty {
                if !self.globalSearch.isSearching {
                    emptyText = self.strings.nothingFound
                }
            } else {
                switch self.shownList {
                case .subscriptions:
                    emptyText = self.strings.noSubscriptions
                case .managed:
                    emptyText = self.strings.noManaged
                }
            }
        }
        self.listView.update(emptyText: emptyText)
    }

    /// Colours, texts and images for the current presentation data and the list shown.
    private func updateContent() {
        let colors = self.colors.friends
        self.barView.backgroundColor = colors.barBackground
        let title: String
        switch self.shownList {
        case .subscriptions:
            title = self.strings.subscriptions
        case .managed:
            title = self.strings.managed
        }
        self.titleButton.update(title: title, color: colors.barForeground, hint: self.strings.titleHint)
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.strings.back)
        self.searchBandView.update(strings: self.strings.searchBand, colors: colors, isDark: self.presentationData.theme.overallDarkAppearance)
        // The menu's rows in the new language and colours, open or not.
        self.menuView.update(items: self.menuItems(), presentationData: self.presentationData)
    }

    // MARK: Layout

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        // The bar, the status bar's area above it in the bar's colour: the More tab's.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        // The back chevron, its tap target centred on it, as on the birthdays list.
        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // The title with its chevron; it keeps as far from the right safe edge (and a status island beside the bar,
        // iPhone Duo) as the back button's right edge is from the left one, as on the birthdays list. As the
        // reference's (and News'), the title alone is centred on the screen, the chevron after it; its button is the
        // bar's height under the status bar.
        let titleMinX = backFrame.maxX
        let titleMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset)
        let chevronWidth = Tokens2k17.Messages.Menu.titleChevronSpacing + Tokens2k17.Messages.Menu.titleChevronSize.width
        let titleButtonWidth = min(self.titleButton.contentWidth, max(0.0, titleMaxX - titleMinX))
        let titleWidth = max(0.0, titleButtonWidth - chevronWidth)
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX - chevronWidth)
        self.titleButton.frame = CGRect(x: titleX, y: statusBarHeight, width: titleButtonWidth, height: Tokens2k17.More.barHeight)

        // The search band under the bar; its resting field reaches further right than Friends', there being no section
        // index.
        let bandFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: Tokens2k17.Friends.searchBandHeight)
        self.searchBandView.frame = bandFrame
        self.searchBandView.updateLayout(leftInset: leftInset, rightInset: rightInset, fieldRightInset: Tokens2k17.Groups.searchFieldRightInset)

        // The list from the band to the screen's bottom; its end scrolls clear of the home indicator's area, or of the
        // keyboard while it is up.
        let listFrame = CGRect(x: 0.0, y: bandFrame.maxY, width: size.width, height: max(0.0, size.height - bandFrame.maxY))
        self.listView.frame = listFrame
        let safeBottom = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let keyboardTop = size.height - (layout.inputHeight ?? 0.0)
        let keyboardInset = max(0.0, listFrame.maxY - keyboardTop)
        self.listView.update(size: listFrame.size, leftInset: leftInset, rightInset: rightInset, bottomInset: max(safeBottom, keyboardInset))

        // The title's menu over the whole screen, its panel from the bar's bottom edge.
        self.menuView.frame = CGRect(origin: CGPoint(), size: size)
        self.menuView.updateLayout(size: size, top: barHeight, leftInset: leftInset, rightInset: rightInset)
    }
}
