import Foundation
import UIKit
import Display
import AccountContext
import TelegramPresentationData

// OldGram: the content of the 2к17 Messages tab (MessagesScreen2k17), laid out across the full width with its content
// within the safe insets: the More tab's blue bar with the title and the compose glyph, Friends' grey band with the search
// field (FriendsSearchBand2k17View, its resting field reaching 8 pt from the right edge, the list having no section index),
// a hairline under the band over the dialogs, then two lists in the same place (MessagesList2k17View): the dialogs, and
// the search's sections while the field holds more than spaces. The search list starts at its top whenever the query
// changes. A tap on the selected tab's item ends the search, as Cancel does, and scrolls the dialogs to their top. The
// lists' ends scroll clear of the tab bar or of the keyboard, whichever covers more.
// OldGram: the title is «Сообщения ⌄» (MessagesTitleButton2k17): it opens the menu under the bar (MessagesMenu2k17View)
// with the switches for chat folders and channels; while the folders are on, their tabs (MessagesFoldersStrip2k17) are
// between the band and the lists. While the archive is shown in the dialogs' place the title is «Архив ⌄».
final class MessagesScreen2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: MessagesScreen2k17Strings
    private var colors: Tokens2k17.Messages.Colors
    private var currentLayout: ContainerViewLayout?
    /// The last states shown, shown again with the new texts when the language changes (their empty texts).
    private var feedState: MessagesFeedState2k17
    private var searchState: MessagesSearchState2k17
    /// The archive's chats are shown in the dialogs' list: the title says «Архив», an empty list «В архиве нет диалогов».
    private var showsArchive: Bool = false
    /// The band's text, trimmed of spaces and line breaks: what is searched; "" while nothing is.
    private(set) var searchQuery: String = ""
    /// The band's text changed (trimmed): the screen updates the search with it.
    private let queryChanged: (String) -> Void

    private let dialogsList: MessagesList2k17View
    private let searchList: MessagesList2k17View
    private let barView: UIView
    private let titleButton: MessagesTitleButton2k17
    private let composeButton: MoreScreen2k17BarButton
    /// The folder tabs, while the menu's "Папки" is on (`folders` not nil).
    private let foldersStrip: MessagesFoldersStrip2k17
    private var folders: [MessagesFolder2k17]?
    private var selectedFolderIndex: Int = 0
    /// The title's menu while it is open (or closing).
    private var menuView: MessagesMenu2k17View?
    private var menuStrings: MessagesMenu2k17Strings
    private let menuListSelected: (Bool) -> Void
    private let menuFoldersChanged: (Bool) -> Void
    private let menuChannelsChanged: (Bool) -> Void
    private let editFoldersPressed: () -> Void
    private let menuDismissRequested: () -> Void
    private let searchBand: FriendsSearchBand2k17View
    private let bandSeparatorView: UIView

    init(context: AccountContext, presentationData: PresentationData, feedState: MessagesFeedState2k17, searchState: MessagesSearchState2k17, composePressed: @escaping () -> Void, titlePressed: @escaping () -> Void, menuListSelected: @escaping (Bool) -> Void, menuFoldersChanged: @escaping (Bool) -> Void, menuChannelsChanged: @escaping (Bool) -> Void, editFoldersPressed: @escaping () -> Void, menuDismissRequested: @escaping () -> Void, folderSelected: @escaping (Int) -> Void, queryChanged: @escaping (String) -> Void, rowAction: @escaping (MessagesRowAction2k17, MessagesRow2k17) -> Void, dialogsNearEnd: @escaping () -> Void, searchNearEnd: @escaping () -> Void) {
        self.presentationData = presentationData
        let strings = MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.strings = strings
        let colors = messagesScreen2k17Colors(theme: presentationData.theme)
        self.colors = colors
        self.feedState = feedState
        self.searchState = searchState
        self.queryChanged = queryChanged
        self.menuStrings = MessagesMenu2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.menuListSelected = menuListSelected
        self.menuFoldersChanged = menuFoldersChanged
        self.menuChannelsChanged = menuChannelsChanged
        self.editFoldersPressed = editFoldersPressed
        self.menuDismissRequested = menuDismissRequested

        // The dialogs, with their swipe actions; the search's rows have none, and its list is shown only while there is
        // something to search.
        let dialogsList = MessagesList2k17View(context: context, theme: presentationData.theme, colors: colors, strings: strings, allowsSwipeActions: true)
        dialogsList.nearEnd = dialogsNearEnd
        let searchList = MessagesList2k17View(context: context, theme: presentationData.theme, colors: colors, strings: strings, allowsSwipeActions: false)
        searchList.nearEnd = searchNearEnd
        searchList.isHidden = true
        for list in [dialogsList, searchList] {
            list.rowAction = rowAction
        }
        self.dialogsList = dialogsList
        self.searchList = searchList

        self.barView = UIView()

        self.titleButton = MessagesTitleButton2k17(frame: CGRect())
        self.titleButton.pressed = titlePressed

        self.foldersStrip = MessagesFoldersStrip2k17(frame: CGRect())
        self.foldersStrip.isHidden = true
        self.foldersStrip.folderSelected = folderSelected
        self.foldersStrip.createPressed = editFoldersPressed

        self.composeButton = MoreScreen2k17BarButton(frame: CGRect())
        self.composeButton.pressed = composePressed

        self.searchBand = FriendsSearchBand2k17View(frame: CGRect())

        // The hairline under the band, between it and the list; it takes no touches.
        self.bandSeparatorView = UIView()
        self.bandSeparatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.dialogsList)
        self.addSubview(self.searchList)
        self.addSubview(self.foldersStrip)
        self.addSubview(self.barView)
        self.barView.addSubview(self.titleButton)
        self.barView.addSubview(self.composeButton)
        self.addSubview(self.searchBand)
        self.addSubview(self.bandSeparatorView)

        self.searchBand.queryChanged = { [weak self] query in
            self?.bandQueryChanged(query)
        }

        self.updateContent()
        self.showFeedState()
        self.showSearchState()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = MessagesScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.menuStrings = MessagesMenu2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = messagesScreen2k17Colors(theme: presentationData.theme)
        self.updateContent()
        self.dialogsList.update(theme: presentationData.theme, colors: self.colors, strings: self.strings)
        self.searchList.update(theme: presentationData.theme, colors: self.colors, strings: self.strings)
        // The empty lists' texts in the new language.
        self.showFeedState()
        self.showSearchState()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    /// OldGram: the folder tabs (nil: none, the menu's "Папки" being off), `selectedIndex` the one shown.
    func update(folders: [MessagesFolder2k17]?, selectedIndex: Int) {
        let wasShown = self.folders != nil
        self.folders = folders
        self.selectedFolderIndex = selectedIndex
        self.foldersStrip.isHidden = folders == nil || self.searchList.isHidden == false
        self.updateFoldersStrip()
        if (folders != nil) != wasShown, let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
        if folders != nil {
            self.foldersStrip.scrollToSelected(animated: wasShown)
        }
    }

    /// OldGram: the list shown changes (the archive's chats or the dialogs): the title names it, and the list shows
    /// `feedState` from its top.
    func update(showsArchive: Bool, feedState: MessagesFeedState2k17) {
        self.showsArchive = showsArchive
        self.feedState = feedState
        self.updateContent()
        self.showFeedState(fromTop: true)
        if let currentLayout = self.currentLayout {
            // The title's width changed.
            self.update(layout: currentLayout)
        }
    }

    /// OldGram: the title's menu opens under the bar, with the list shown checked and the switches as they are, or
    /// closes.
    func setMenu(isOpen: Bool, showsArchive: Bool, showsFolders: Bool, showsChannels: Bool) {
        self.titleButton.isOpen = isOpen
        if isOpen {
            let menuView: MessagesMenu2k17View
            let isNew: Bool
            if let current = self.menuView {
                menuView = current
                isNew = false
            } else {
                menuView = MessagesMenu2k17View(frame: CGRect())
                menuView.listSelected = self.menuListSelected
                menuView.foldersChanged = self.menuFoldersChanged
                menuView.channelsChanged = self.menuChannelsChanged
                menuView.editFoldersPressed = self.editFoldersPressed
                menuView.dismissRequested = self.menuDismissRequested
                // Over everything: the search band is above the bar (it moves up over it while searching), so a menu
                // under the bar was under the band too, which hid its first row. The menu itself takes no touches on
                // the bar's title, which closes it, and clips its panel at the bar's bottom edge, so that the panel still
                // comes out from under the bar; a tap on the rest of the bar closes it.
                self.insertSubview(menuView, aboveSubview: self.bandSeparatorView)
                self.menuView = menuView
                isNew = true
                // The keyboard goes: the menu covers the field.
                self.searchBand.endSearchEditing()
            }
            menuView.update(strings: self.menuStrings, colors: moreScreen2k17Colors(theme: self.presentationData.theme), accent: messagesMenu2k17Accent(theme: self.presentationData.theme), isDark: self.presentationData.theme.overallDarkAppearance, showsArchive: showsArchive, showsFolders: showsFolders, showsChannels: showsChannels)
            if let currentLayout = self.currentLayout {
                self.layoutMenu(menuView, layout: currentLayout)
            }
            if isNew {
                menuView.animateIn()
            }
        } else if let menuView = self.menuView {
            self.menuView = nil
            menuView.animateOut(completion: { [weak menuView] in
                menuView?.removeFromSuperview()
            })
        }
    }

    private func layoutMenu(_ menuView: MessagesMenu2k17View, layout: ContainerViewLayout) {
        let barHeight = (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
        menuView.frame = CGRect(origin: CGPoint(), size: layout.size)
        // The menu covers the whole view from its origin: the title's frame in the bar is its frame in the menu.
        let titleFrame = self.barView.convert(self.titleButton.frame, to: self)
        menuView.updateLayout(size: layout.size, top: barHeight, titleFrame: titleFrame, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right)
    }

    private func updateFoldersStrip() {
        guard let folders = self.folders else {
            return
        }
        let colors = self.colors
        self.foldersStrip.update(folders: folders, selectedIndex: self.selectedFolderIndex, strings: self.menuStrings, colors: moreScreen2k17Colors(theme: self.presentationData.theme), accent: messagesMenu2k17Accent(theme: self.presentationData.theme), counterColors: (unmuted: colors.counter, muted: colors.mutedCounter, text: colors.counterText))
    }

    /// The dialogs: a spinner in the middle while the first ones load, one under the rows while more do, and
    /// «У Вас пока нет диалогов» once the list has come with none.
    func update(feedState: MessagesFeedState2k17) {
        self.feedState = feedState
        self.showFeedState()
    }

    /// The search's sections: a spinner while nothing is found yet and the messages are being searched, one under the
    /// rows while more messages load, and «Ничего не найдено» once everything has come with nothing.
    func update(searchState: MessagesSearchState2k17) {
        self.searchState = searchState
        self.showSearchState()
    }

    /// A tap on the selected tab's item, or on the status bar: a search ends as Cancel would end it, and the dialogs
    /// scroll to their top.
    func scrollToTop() {
        if self.searchBand.isActive {
            self.searchBand.cancelSearch()
        }
        self.dialogsList.scrollToTop(animated: true)
    }

    /// The root's search: the field with `query` in it and the keyboard up. The view must be in a window.
    func beginSearch(query: String) {
        self.searchBand.beginSearch(query: query)
    }

    /// The keyboard goes; the text, and the search it shows, stay.
    func endSearchEditing() {
        self.searchBand.endSearchEditing()
    }

    /// `fromTop`: another list (the archive's or the dialogs') replaces the one shown, from its top.
    private func showFeedState(fromTop: Bool = false) {
        let state = self.feedState
        let emptyText = self.showsArchive ? self.strings.archiveEmpty : self.strings.noChats
        self.dialogsList.update(sections: [MessagesListSection2k17(title: nil, rows: state.rows)], isLoading: state.isLoading, isLoadingMore: state.isLoadingMore, emptyText: (!state.isLoading && state.rows.isEmpty) ? emptyText : nil, fromTop: fromTop)
    }

    private func showSearchState() {
        let state = self.searchState
        let isEmpty = !state.query.isEmpty && !state.isLoading && !state.isLoadingMore && state.sections.isEmpty
        self.searchList.update(sections: state.sections, isLoading: state.isLoading, isLoadingMore: state.isLoadingMore, emptyText: isEmpty ? self.strings.nothingFound : nil)
    }

    /// The band's text changed: the search list replaces the dialogs while the text is more than spaces, from its top
    /// for each new query, and the screen searches it ("" ends the search).
    private func bandQueryChanged(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSearching = !trimmed.isEmpty
        self.searchList.isHidden = !isSearching
        self.dialogsList.isHidden = isSearching
        // OldGram: the folder tabs are the dialogs': the search's sections go across all chats.
        let stripWasHidden = self.foldersStrip.isHidden
        self.foldersStrip.isHidden = self.folders == nil || isSearching
        if stripWasHidden != self.foldersStrip.isHidden, let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
        // The search's sections have Friends' headers, with a hairline along their tops, and the one at the list's top
        // stays there as the list scrolls: with the band's own hairline right above it the line would be doubled.
        self.bandSeparatorView.isHidden = isSearching
        if trimmed == self.searchQuery {
            return
        }
        self.searchQuery = trimmed
        self.searchList.scrollToTop(animated: false)
        self.queryChanged(trimmed)
    }

    /// Colours, texts and images for the current presentation data.
    private func updateContent() {
        let colors = self.colors
        // The screen's own background, behind the lists: a layer that renders nothing gets no real touches (root
        // CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.backgroundColor = colors.background
        self.barView.backgroundColor = colors.barBackground
        self.titleButton.update(title: self.showsArchive ? self.strings.archive : self.strings.title, color: colors.barForeground, hint: self.menuStrings.titleHint)
        self.updateFoldersStrip()
        self.composeButton.update(image: MessagesIcon2k17.compose.image(color: colors.barForeground), accessibilityLabel: self.strings.compose)
        // The band's texts («Поиск», «Отмена») are Friends'; its colours Friends' with the bar's hairline along its top.
        self.searchBand.update(strings: FriendsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode), colors: colors.searchBand, isDark: self.presentationData.theme.overallDarkAppearance)
        self.bandSeparatorView.backgroundColor = colors.separator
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

        // The compose glyph, clear of a status island beside the bar (iPhone Duo) as the navigation bar's buttons are.
        let composeCenterX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.Messages.composeCenterRightInset
        let composeCenterY = statusBarHeight + Tokens2k17.Messages.composeCenterY
        let composeTapSize = Tokens2k17.Messages.composeTapSize
        let composeFrame = CGRect(x: moreScreen2k17Round(composeCenterX - composeTapSize / 2.0), y: moreScreen2k17Round(composeCenterY - composeTapSize / 2.0), width: composeTapSize, height: composeTapSize)
        self.composeButton.frame = composeFrame

        // The title with its chevron, centred on the screen; it keeps as far from the left safe edge as the compose
        // glyph is from the right one. Its button is the bar's height under the status bar.
        let titleMinX = leftInset + (size.width - rightInset - composeFrame.minX)
        let titleMaxX = composeFrame.minX
        let titleWidth = min(self.titleButton.contentWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleButton.frame = CGRect(x: titleX, y: statusBarHeight, width: titleWidth, height: Tokens2k17.More.barHeight)

        // The search band under the bar, the bar's hairline along its top; the field reaches further right than
        // Friends', the list having no section index.
        let bandFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: Tokens2k17.Friends.searchBandHeight)
        self.searchBand.frame = bandFrame
        self.searchBand.updateLayout(leftInset: leftInset, rightInset: rightInset, fieldRightInset: Tokens2k17.Messages.searchFieldRightInset)
        self.bandSeparatorView.frame = CGRect(x: 0.0, y: bandFrame.maxY - UIScreenPixel, width: size.width, height: UIScreenPixel)

        // OldGram: the folder tabs under the band, while they are shown (their hairline under them, over the band's).
        var listTop = bandFrame.maxY
        if !self.foldersStrip.isHidden {
            let stripFrame = CGRect(x: 0.0, y: bandFrame.maxY, width: size.width, height: Tokens2k17.Messages.Folders.stripHeight)
            self.foldersStrip.frame = stripFrame
            self.foldersStrip.updateLayout(size: stripFrame.size, leftInset: leftInset, rightInset: rightInset)
            listTop = stripFrame.maxY
        }

        // The lists under the band, to the bottom of the screen, scrolling under the tab bar; their ends scroll clear of
        // it, or of the keyboard while it covers more.
        let listFrame = CGRect(x: 0.0, y: listTop, width: size.width, height: max(0.0, size.height - listTop))
        let keyboardTop = size.height - (layout.inputHeight ?? 0.0)
        let keyboardInset = max(0.0, listFrame.maxY - keyboardTop)
        let bottomInset = max(max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom), keyboardInset)
        for list in [self.dialogsList, self.searchList] {
            list.frame = listFrame
            list.update(size: listFrame.size, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)
        }

        if let menuView = self.menuView {
            self.layoutMenu(menuView, layout: layout)
        }
    }
}

/// OldGram: the menu's switches and the selected folder tab: the tab bar's selected blue.
func messagesMenu2k17Accent(theme: PresentationTheme) -> UIColor {
    return theme.overallDarkAppearance ? Tokens2k17.TabBar.night.selectedIcon : Tokens2k17.TabBar.day.selectedIcon
}
