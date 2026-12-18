import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the 2к17 Groups screen (Группы), which the More tab's Groups row pushes (MoreScreen2k17): the account's
// Telegram channels and groups as the reference's 2017 list of communities showed them. The More tab's blue bar with
// the back chevron and the centred title (the reference's dropdown chevron and globe are left out); under it Friends'
// grey band with the search field (FriendsSearchBand2k17View); then the list (GroupsList2k17View); at the bottom
// Friends' toolbar with "N подписок | M в управлении" (FriendsSegmentedControl2k17): the broadcast channels the account
// is in, and the channels and groups it created or administers (GroupsCommunities2k17). The search filters the selected
// segment's list as it is typed, and while it holds text a second section, «Глобальный поиск», lists the public
// channels and groups Telegram's server finds (GroupsGlobalSearch2k17). A row opens the channel or group over this
// screen, which stays on the stack under it. The reference had the toolbar above its tab bar; this screen is pushed
// over the tabs, so the toolbar is at the bottom of the screen, as Friends'. Metrics and colours are in
// Tokens2k17.Groups (the chrome's in Tokens2k17.Friends), the texts in GroupsScreen2k17Strings.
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

/// The screen's content: the bar, the search band under it, the list, and the toolbar at the bottom. Laid out across
/// the full width; the content keeps within the safe insets.
private final class GroupsScreen2k17ContentView: UIView {
    private let communities: GroupsCommunities2k17
    private let globalSearch: GroupsGlobalSearch2k17
    private var presentationData: PresentationData
    private var strings: GroupsScreen2k17Strings
    private var colors: Tokens2k17.Groups.Colors
    private var currentLayout: ContainerViewLayout?

    /// The search's words; none while nothing (or only spaces) is typed.
    private var queryWords: [String] = []
    /// Whether the second segment is selected: the communities the account manages, rather than its subscriptions.
    private var showsManaged = false
    /// The sections listed.
    private var sections: [GroupsSection2k17] = []

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let searchBandView: FriendsSearchBand2k17View
    private let listView: GroupsList2k17View
    private let toolbarView: UIView
    private let toolbarSeparatorView: UIView
    private let segmentedControl: FriendsSegmentedControl2k17

    init(context: AccountContext, presentationData: PresentationData, communities: GroupsCommunities2k17, globalSearch: GroupsGlobalSearch2k17, backPressed: @escaping () -> Void, rowSelected: @escaping (GroupsCommunity2k17, Bool) -> Void) {
        self.communities = communities
        self.globalSearch = globalSearch
        self.presentationData = presentationData
        self.strings = GroupsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = groupsScreen2k17Colors(theme: presentationData.theme)

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.backButton.pressed = backPressed

        self.searchBandView = FriendsSearchBand2k17View(frame: CGRect())

        self.listView = GroupsList2k17View(context: context, theme: presentationData.theme, colors: self.colors, strings: self.strings)
        self.listView.rowSelected = rowSelected

        self.toolbarView = UIView()
        self.toolbarSeparatorView = UIView()
        self.toolbarSeparatorView.isUserInteractionEnabled = false
        self.segmentedControl = FriendsSegmentedControl2k17(selectedIndex: 0)

        super.init(frame: CGRect())

        // VoiceOver reads the bar (the back button, the title), the search field, the list, then the toolbar.
        self.addSubview(self.barView)
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.addSubview(self.searchBandView)
        self.addSubview(self.listView)
        self.addSubview(self.toolbarView)
        self.toolbarView.addSubview(self.toolbarSeparatorView)
        self.toolbarView.addSubview(self.segmentedControl)

        self.searchBandView.queryChanged = { [weak self] query in
            self?.queryChanged(query)
        }
        self.segmentedControl.selectionChanged = { [weak self] index in
            guard let self else {
                return
            }
            self.showsManaged = index == 1
            self.updateSections(scrollToTop: true)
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
        // The counts' and the empty text's language.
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

    /// The sections for the lists, the segment and the search, shown in the list; `scrollToTop` as what is searched or
    /// listed changes.
    func updateSections(scrollToTop: Bool) {
        let lists = self.communities.lists
        let communities = (self.showsManaged ? lists?.managed : lists?.subscriptions) ?? []
        var sections: [GroupsSection2k17] = []
        let matching = communities.filter { community in
            return groupsScreen2k17Matches(community, queryWords: self.queryWords)
        }
        if !matching.isEmpty {
            sections.append(GroupsSection2k17(kind: .account, communities: matching))
        }
        if !self.queryWords.isEmpty {
            // The server's finds, but those in either of the account's lists, which the first section shows for their
            // segment.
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

    /// The segments' counts, and the text of an empty list: no subscriptions, nothing managed, nothing found. None
    /// until both lists are known in full, nor while the server has yet to answer a search.
    private func updateStatus() {
        let lists = self.communities.lists
        self.segmentedControl.update(titles: [self.strings.subscriptionsCount(lists?.subscriptions.count ?? 0), self.strings.managedCount(lists?.managed.count ?? 0)], colors: self.colors.friends)

        var emptyText: String?
        if self.sections.isEmpty && self.communities.isLoaded {
            if !self.queryWords.isEmpty {
                if !self.globalSearch.isSearching {
                    emptyText = self.strings.nothingFound
                }
            } else if self.showsManaged {
                emptyText = self.strings.noManaged
            } else {
                emptyText = self.strings.noSubscriptions
            }
        }
        self.listView.update(emptyText: emptyText)
    }

    /// Colours, texts and images for the current presentation data.
    private func updateContent() {
        let colors = self.colors.friends
        self.barView.backgroundColor = colors.barBackground
        self.titleLabel.textColor = colors.barForeground
        self.titleLabel.text = self.strings.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.strings.back)
        self.searchBandView.update(strings: self.strings.searchBand, colors: colors, isDark: self.presentationData.theme.overallDarkAppearance)
        self.toolbarView.backgroundColor = colors.toolbarBackground
        self.toolbarSeparatorView.backgroundColor = colors.separator
    }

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

        // The title, centred on the screen; it keeps as far from the right safe edge (and a status island beside the
        // bar, iPhone Duo) as the back button's right edge is from the left one, as on the birthdays list.
        let titleMinX = backFrame.maxX
        let titleMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset)
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The search band under the bar; its resting field reaches further right than Friends', there being no section
        // index.
        let bandFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: Tokens2k17.Friends.searchBandHeight)
        self.searchBandView.frame = bandFrame
        self.searchBandView.updateLayout(leftInset: leftInset, rightInset: rightInset, fieldRightInset: Tokens2k17.Groups.searchFieldRightInset)

        // The toolbar at the bottom, the home indicator's area under it in its colour; the control within the bottom
        // edge's side insets.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let toolbarHeight = Tokens2k17.Friends.toolbarHeight
        let toolbarY = max(bandFrame.maxY, size.height - bottomInset - toolbarHeight)
        self.toolbarView.frame = CGRect(x: 0.0, y: toolbarY, width: size.width, height: max(0.0, size.height - toolbarY))
        self.toolbarSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        let sideInsets = layout.bottomEdgeSideInsets()
        let controlX = sideInsets.left + Tokens2k17.Friends.segmentedSideInset
        let controlHeight = Tokens2k17.Friends.segmentedHeight
        self.segmentedControl.frame = CGRect(x: controlX, y: floorToScreenPixels((toolbarHeight - controlHeight) / 2.0), width: max(0.0, size.width - sideInsets.right - Tokens2k17.Friends.segmentedSideInset - controlX), height: controlHeight)

        // The list between the band and the toolbar; its end scrolls clear of the keyboard, which covers the toolbar.
        let listFrame = CGRect(x: 0.0, y: bandFrame.maxY, width: size.width, height: max(0.0, toolbarY - bandFrame.maxY))
        self.listView.frame = listFrame
        let keyboardTop = size.height - (layout.inputHeight ?? 0.0)
        let keyboardInset = max(0.0, listFrame.maxY - keyboardTop)
        self.listView.update(size: listFrame.size, leftInset: leftInset, rightInset: rightInset, bottomInset: keyboardInset)
    }
}
