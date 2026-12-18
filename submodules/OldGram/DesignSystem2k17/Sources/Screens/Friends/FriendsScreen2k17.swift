import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramUIPreferences

// OldGram: the 2к17 Friends screen (Друзья), which the More tab's Friends row pushes (MoreScreen2k17): the account's
// Telegram contacts as the reference's 2017 friends list showed them. The More tab's blue bar with a back chevron, the
// title and a "+" (Telegram's new contact screen; the reference's QR code glyph is left out, Telegram having no route
// to its scanner from here); under it a grey band with the search field (FriendsSearchBand2k17View); then the list
// (FriendsList2k17View): the contacts the user marked as important, then a section per letter, with the section index
// on the right; at the bottom a toolbar with "N друзей | M онлайн" (FriendsSegmentedControl2k17), the second segment
// listing only the contacts online. A row opens the contact's page, as the reference's friends list opened the friend's
// (Telegram's profile, which the app opens as the reference's page, ProfileScreen2k17, while 2к17 is on); its long
// press (an action sheet) or its swipe adds it to the important ones or takes it off. The data are
// FriendsContacts2k17's and FriendsImportantContacts2k17's. The reference had the toolbar above its tab bar; this
// screen is pushed over the tabs, so the toolbar is at the bottom of the screen. Metrics and colours are in
// Tokens2k17.Friends, the glyphs in FriendsIcon2k17, the texts in FriendsScreen2k17Strings.
final class FriendsScreen2k17: ViewController {
    private let context: AccountContext
    private let contacts: FriendsContacts2k17
    private let important: FriendsImportantContacts2k17

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    private var foregroundObserver: NSObjectProtocol?

    private var contentView: FriendsScreen2k17ContentView?

    init(context: AccountContext) {
        self.context = context
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.contacts = FriendsContacts2k17(context: context, sortOrder: presentationData.nameSortOrder)
        self.important = FriendsImportantContacts2k17(context: context)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.contacts.updated = { [weak self] contactsChanged in
            self?.contentView?.updateContacts(contactsChanged: contactsChanged)
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.nameSortOrder != presentationData.nameSortOrder {
                // The list is shown again as the contacts are sorted again.
                self.contacts.update(sortOrder: presentationData.nameSortOrder)
            }
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = friendsScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData)
            }
        })

        // Back in the foreground: the contacts whose online time passed while the app was suspended (when the timer does
        // not fire) are taken off.
        self.foregroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.contacts.updateOnline()
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        if let foregroundObserver = self.foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
        }
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = friendsScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = FriendsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, contacts: self.contacts, important: self.important, backPressed: { [weak self] in
            self?.dismiss()
        }, addPressed: { [weak self] in
            self?.openAddContact()
        }, rowSelected: { [weak self] contact in
            self?.openProfile(contact: contact)
        }, rowLongPressed: { [weak self] contact in
            self?.openImportantMenu(contact: contact)
        }, importantToggled: { [weak self] contact in
            guard let self else {
                return
            }
            self.setImportant(!self.important.ids.contains(contact.idValue), contact: contact)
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // As the screen is pushed, or the page over it is popped: the contacts whose online time passed are taken off.
        self.contacts.updateOnline()
        self.refreshPresences()
    }

    /// Asks the server for the contacts' statuses (contacts.getStatuses) as the screen appears, at most every 30 seconds:
    /// Telegram asks only as it starts and after a sync (at most every 2 minutes), so who is online, and the statuses a
    /// change of the account's own last-seen privacy reveals, would otherwise show late. The list follows by itself
    /// (FriendsContacts2k17 watches the presences).
    private func refreshPresences() {
        let now = CFAbsoluteTimeGetCurrent()
        if let lastPresencesRefresh = friendsScreen2k17LastPresencesRefresh, now < lastPresencesRefresh + 30.0 {
            return
        }
        friendsScreen2k17LastPresencesRefresh = now
        // Not cancelled with the screen: the statuses it brings serve the rest of the app too.
        let _ = self.context.engine.contacts.refreshContactPresences().start()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // The search's keyboard goes with the screen; the text stays for its return.
        self.contentView?.endSearchEditing()
    }

    /// The "+": Telegram's new contact screen, pushed over this one; once the contact is saved, its profile is pushed.
    private func openAddContact() {
        self.contentView?.endSearchEditing()
        self.context.sharedContext.openAddContact(context: self.context, peer: nil, firstName: "", lastName: "", phoneNumber: "", label: defaultContactLabel, present: { [weak self] controller, arguments in
            self?.present(controller, in: .window(.root), with: arguments)
        }, pushController: { [weak self] controller in
            (self?.navigationController as? NavigationController)?.pushViewController(controller)
        }, completed: {})
    }

    /// A row: the contact's page, pushed over this list, which stays on the stack under it. It opens as Telegram's
    /// profile of a person (`.generic`), which the app opens as the reference's page (ProfileScreen2k17) while 2к17 is
    /// on, so that the page gets its way to Telegram's profile.
    private func openProfile(contact: FriendsContact2k17) {
        self.contentView?.endSearchEditing()
        let context = self.context
        let peer = contact.peer
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .generic, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                (self?.navigationController as? NavigationController)?.pushViewController(controller)
            })
        }
    }

    /// A row's long press: Telegram's action sheet with the contact's name, "Добавить в важные" or "Убрать из важных",
    /// and Cancel. An action sheet rather than UIKit's context menu: it is presented in the app's own window as
    /// Telegram's menus are, over the keyboard's window too (the keyboard is put away first all the same).
    private func openImportantMenu(contact: FriendsContact2k17) {
        self.contentView?.endSearchEditing()
        let strings = FriendsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let isImportant = self.important.ids.contains(contact.idValue)
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: contact.displayName, parseMarkdown: false),
                ActionSheetButtonItem(title: isImportant ? strings.removeFromImportant : strings.addToImportant, color: .accent, action: { [weak self, weak actionSheet] in
                    actionSheet?.dismissAnimated()
                    self?.setImportant(!isImportant, contact: contact)
                })
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.cancel, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Marks `contact` as important or takes the mark off; the list shows it at once.
    private func setImportant(_ isImportant: Bool, contact: FriendsContact2k17) {
        self.important.setImportant(isImportant, id: contact.idValue)
        self.contentView?.updateImportant()
    }
}

/// The Friends screen's colours for `theme`: night for a dark theme, day otherwise.
func friendsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Friends.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Friends.night : Tokens2k17.Friends.day
}

/// The screen's content: the bar, the search band under it, the list, and the toolbar at the bottom. Laid out across the
/// full width; the content keeps within the safe insets.
private final class FriendsScreen2k17ContentView: UIView {
    private let contacts: FriendsContacts2k17
    private let important: FriendsImportantContacts2k17
    private var presentationData: PresentationData
    private var strings: FriendsScreen2k17Strings
    private var colors: Tokens2k17.Friends.Colors
    private var currentLayout: ContainerViewLayout?

    /// The search's words; none while nothing (or only spaces) is typed.
    private var queryWords: [String] = []
    /// Whether the second segment is selected: only the contacts online are listed.
    private var showsOnlineOnly = false
    /// The sections listed.
    private var sections: [FriendsSection2k17] = []

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let addButton: MoreScreen2k17BarButton
    private let searchBandView: FriendsSearchBand2k17View
    private let listView: FriendsList2k17View
    private let toolbarView: UIView
    private let toolbarSeparatorView: UIView
    private let segmentedControl: FriendsSegmentedControl2k17

    init(context: AccountContext, presentationData: PresentationData, contacts: FriendsContacts2k17, important: FriendsImportantContacts2k17, backPressed: @escaping () -> Void, addPressed: @escaping () -> Void, rowSelected: @escaping (FriendsContact2k17) -> Void, rowLongPressed: @escaping (FriendsContact2k17) -> Void, importantToggled: @escaping (FriendsContact2k17) -> Void) {
        self.contacts = contacts
        self.important = important
        self.presentationData = presentationData
        self.strings = FriendsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = friendsScreen2k17Colors(theme: presentationData.theme)

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.backButton.pressed = backPressed

        self.addButton = MoreScreen2k17BarButton()
        self.addButton.pressed = addPressed

        self.searchBandView = FriendsSearchBand2k17View(frame: CGRect())

        self.listView = FriendsList2k17View(context: context, theme: presentationData.theme, colors: self.colors, strings: self.strings)
        self.listView.rowSelected = rowSelected
        self.listView.rowLongPressed = rowLongPressed
        self.listView.importantToggled = importantToggled

        self.toolbarView = UIView()
        self.toolbarSeparatorView = UIView()
        self.toolbarSeparatorView.isUserInteractionEnabled = false
        self.segmentedControl = FriendsSegmentedControl2k17(selectedIndex: 0)

        super.init(frame: CGRect())

        // VoiceOver reads the bar (the back button, the title, the "+"), the search field, the list, then the toolbar.
        self.addSubview(self.barView)
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.barView.addSubview(self.addButton)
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
            self.showsOnlineOnly = index == 1
            self.updateSections(forceReload: false, scrollToTop: true)
        }

        self.updateContent()
        self.updateSections(forceReload: true, scrollToTop: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = FriendsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = friendsScreen2k17Colors(theme: presentationData.theme)
        self.updateContent()
        self.listView.update(theme: presentationData.theme, colors: self.colors, strings: self.strings)
        // The counts' and the empty text's language.
        self.updateStatus()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    /// The contacts changed (`contactsChanged`), or only who of them is online.
    func updateContacts(contactsChanged: Bool) {
        if contactsChanged || self.showsOnlineOnly {
            self.updateSections(forceReload: contactsChanged, scrollToTop: false)
        } else {
            // Every contact is listed as before: only the counts and what VoiceOver says for the rows on screen change.
            self.listView.update(sections: self.sections, importantIds: self.important.ids, onlineIds: self.contacts.onlineIds, forceReload: false)
            self.updateStatus()
        }
    }

    /// The important contacts changed.
    func updateImportant() {
        self.updateSections(forceReload: true, scrollToTop: false)
    }

    func scrollToTop() {
        self.listView.scrollToTop(animated: true)
    }

    func endSearchEditing() {
        self.searchBandView.endSearchEditing()
    }

    private func queryChanged(_ query: String) {
        let queryWords = friendsScreen2k17SearchWords(query)
        if self.queryWords == queryWords {
            return
        }
        self.queryWords = queryWords
        self.updateSections(forceReload: false, scrollToTop: true)
    }

    /// The sections for the contacts, the search and the segment, shown in the list; `scrollToTop` as what is searched
    /// or listed changes.
    private func updateSections(forceReload: Bool, scrollToTop: Bool) {
        let onlineIds = self.contacts.onlineIds
        let sections = friendsScreen2k17Sections(contacts: self.contacts.contacts ?? [], importantIds: self.important.ids, onlineIds: self.showsOnlineOnly ? onlineIds : nil, queryWords: self.queryWords)
        self.sections = sections
        self.listView.update(sections: sections, importantIds: self.important.ids, onlineIds: onlineIds, forceReload: forceReload)
        if scrollToTop {
            self.listView.scrollToTop(animated: false)
        }
        self.updateStatus()
    }

    /// The segments' counts, and the text of an empty list: no contacts at all, nothing found, nobody online. None while
    /// the contacts are not loaded yet.
    private func updateStatus() {
        let contacts = self.contacts.contacts
        self.segmentedControl.update(titles: [self.strings.friendsCount(contacts?.count ?? 0), self.strings.onlineCount(self.contacts.onlineIds.count)], colors: self.colors)

        var emptyText: String?
        if let contacts, self.sections.isEmpty {
            if contacts.isEmpty {
                emptyText = self.strings.noFriends
            } else if !self.queryWords.isEmpty {
                emptyText = self.strings.nothingFound
            } else if self.showsOnlineOnly {
                emptyText = self.strings.noneOnline
            }
        }
        self.listView.update(emptyText: emptyText)
    }

    /// Colours, texts and images for the current presentation data.
    private func updateContent() {
        let colors = self.colors
        self.barView.backgroundColor = colors.barBackground
        self.titleLabel.textColor = colors.barForeground
        self.titleLabel.text = self.strings.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.strings.back)
        self.addButton.update(image: FriendsIcon2k17.add.image(color: colors.barForeground), accessibilityLabel: self.strings.addContact)
        self.searchBandView.update(strings: self.strings, colors: colors, isDark: self.presentationData.theme.overallDarkAppearance)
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

        // The "+", clear of a status island beside the bar (iPhone Duo) as the navigation bar's buttons are.
        let addCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.Friends.addCenterRightInset
        let addCenterY = statusBarHeight + Tokens2k17.Friends.addCenterY
        let addTapSize = Tokens2k17.Friends.addTapSize
        let addFrame = CGRect(x: moreScreen2k17Round(addCenterX - addTapSize / 2.0), y: moreScreen2k17Round(addCenterY - addTapSize / 2.0), width: addTapSize, height: addTapSize)
        self.addButton.frame = addFrame

        // The title, centred on the screen between the two buttons.
        let titleMinX = backFrame.maxX
        let titleMaxX = addFrame.minX
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The search band under the bar.
        let bandFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: Tokens2k17.Friends.searchBandHeight)
        self.searchBandView.frame = bandFrame
        self.searchBandView.updateLayout(leftInset: leftInset, rightInset: rightInset)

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

/// When the Friends screen last asked for the contacts' statuses (FriendsScreen2k17.refreshPresences), for every screen
/// of the app's run. Main thread only.
private var friendsScreen2k17LastPresencesRefresh: CFAbsoluteTime?
