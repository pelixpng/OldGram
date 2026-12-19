import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the 2к17 «Общие группы»: the groups the account and a person (or a bot) are both in, which the counter
// «общие группы» of the person's page pushes (ProfileScreen2k17) in place of Telegram's profile tab. More's blue bar
// with the back chevron and the centred title (MediaLists2k17BarView, as the other pushed 2к17 screens), then the 2к17
// Groups screen's list (GroupsList2k17View: the round avatar, the name, the grey second line «Открытая группа»,
// hairlines) down to the screen's bottom. The groups are Telegram's groups in common (CommonGroups2k17Data), read to the
// end; a row opens the group over this screen (the app's chat hook opens it as the 2к17 dialog, a forum as its topics),
// which stays on the stack under it. While the server's first page is awaited, a spinner (and after
// Tokens2k17.CommonGroups.loadTimeout without an answer, a line saying so); with none, «Нет общих групп». Metrics and
// colours are the Groups screen's (Tokens2k17.Groups), the texts CommonGroups2k17Strings'.
final class CommonGroups2k17Screen: ViewController {
    private let context: AccountContext
    private let data: CommonGroups2k17Data

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    /// The first page is awaited this long before the screen says it did not load.
    private var loadTimer: SwiftSignalKit.Timer?
    private var loadTimedOut = false

    private var contentView: CommonGroups2k17ContentView?

    /// The groups in common with `peer`.
    init(context: AccountContext, peer: EnginePeer) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.data = CommonGroups2k17Data(context: context, peerId: peer.id)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.data.updated = { [weak self] in
            self?.updateContent()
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
                self.updateContent()
            }
        })

        let loadTimer = SwiftSignalKit.Timer(timeout: Tokens2k17.CommonGroups.loadTimeout, repeat: false, completion: { [weak self] in
            guard let self else {
                return
            }
            self.loadTimer = nil
            self.loadTimedOut = true
            self.updateContent()
        }, queue: Queue.mainQueue())
        self.loadTimer = loadTimer
        loadTimer.start()
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.loadTimer?.invalidate()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = groupsScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = CommonGroups2k17ContentView(context: self.context, presentationData: self.presentationData, backPressed: { [weak self] in
            self?.dismiss()
        }, rowSelected: { [weak self] community in
            self?.openChat(peer: community.peer)
        })
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView
        self.updateContent()

        super.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    private func updateContent() {
        let state = self.data.state
        if !state.isLoading {
            self.loadTimer?.invalidate()
            self.loadTimer = nil
        }
        self.contentView?.update(state: state, loadTimedOut: self.loadTimedOut)
    }

    /// A group, pushed over this screen, which stays on the stack under it (the navigation's default would rebuild the
    /// stack around the chat lists and take this screen off). Telegram's chat opening decides the rest (the app's hook
    /// opens a group as the 2к17 dialog, a forum as its topics).
    private func openChat(peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), keepStack: .always))
    }
}

/// The screen under the controller: the bar, and the list from under it to the screen's bottom, with the spinner while
/// the first page is awaited.
private final class CommonGroups2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: CommonGroups2k17Strings
    private var colors: Tokens2k17.Groups.Colors
    private var currentLayout: ContainerViewLayout?
    private var state = CommonGroups2k17State()
    private var loadTimedOut = false

    private let barView: MediaLists2k17BarView
    private let listView: GroupsList2k17View
    private let spinner: UIActivityIndicatorView

    init(context: AccountContext, presentationData: PresentationData, backPressed: @escaping () -> Void, rowSelected: @escaping (GroupsCommunity2k17) -> Void) {
        self.presentationData = presentationData
        self.strings = CommonGroups2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = groupsScreen2k17Colors(theme: presentationData.theme)

        self.barView = MediaLists2k17BarView()
        self.barView.backPressed = backPressed

        self.listView = GroupsList2k17View(context: context, theme: presentationData.theme, colors: self.colors, strings: self.strings.groups)
        self.listView.rowSelected = { community, _ in
            rowSelected(community)
        }

        self.spinner = UIActivityIndicatorView(style: .medium)
        self.spinner.hidesWhenStopped = true
        self.spinner.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.listView)
        self.addSubview(self.spinner)
        self.addSubview(self.barView)

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = CommonGroups2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = groupsScreen2k17Colors(theme: presentationData.theme)
        self.listView.update(theme: presentationData.theme, colors: self.colors, strings: self.strings.groups)
        self.updateColors()
        self.updateStatus()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(state: CommonGroups2k17State, loadTimedOut: Bool) {
        self.state = state
        self.loadTimedOut = loadTimedOut
        self.listView.update(sections: state.groups.isEmpty ? [] : [GroupsSection2k17(kind: .account, communities: state.groups)])
        self.updateStatus()
    }

    func scrollToTop() {
        self.listView.scrollToTop(animated: true)
    }

    /// The spinner while the first page is awaited (until it is given up on), then «Нет общих групп» for an empty list.
    private func updateStatus() {
        var emptyText: String?
        if self.state.groups.isEmpty {
            if !self.state.isLoading {
                emptyText = self.strings.empty
            } else if self.loadTimedOut {
                emptyText = self.strings.loadFailed
            }
        }
        self.listView.update(emptyText: emptyText)
        if self.state.isLoading && self.state.groups.isEmpty && !self.loadTimedOut {
            self.spinner.startAnimating()
        } else {
            self.spinner.stopAnimating()
        }
    }

    private func updateColors() {
        let colors = self.colors.friends
        self.barView.update(title: self.strings.title, backLabel: self.strings.back, colors: colors, showsSeparator: true)
        self.spinner.color = colors.emptyText
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let barHeight = MediaLists2k17BarView.height(layout: layout)
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)
        self.barView.updateLayout(layout: layout)

        // The list from the bar to the screen's bottom; its end scrolls clear of the home indicator's area.
        let listFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        self.listView.frame = listFrame
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.listView.update(size: listFrame.size, leftInset: layout.safeInsets.left, rightInset: layout.safeInsets.right, bottomInset: bottomInset)

        // The spinner in the middle of the list's visible part.
        let visibleHeight = max(0.0, listFrame.height - bottomInset)
        self.spinner.center = CGPoint(x: floorToScreenPixels(size.width / 2.0), y: floorToScreenPixels(listFrame.minY + visibleHeight / 2.0))
    }
}
