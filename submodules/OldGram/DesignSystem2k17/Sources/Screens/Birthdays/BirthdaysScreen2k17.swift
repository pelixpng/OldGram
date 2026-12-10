import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData

// OldGram: the list of all the contacts' birthdays, which "show all" of the 2к17 More tab's birthdays block pushes
// (MoreScreen2k17): the More tab's blue bar with the title and a back chevron, and on the grouped background one block
// with a row for each birthday, the nearest first (ContactBirthdays2k17, shared with the tab). A row opens the chat with
// the contact; going back from the chat comes back here. Metrics and colours are in Tokens2k17.More and
// Tokens2k17.More.Birthdays.
final class BirthdaysScreen2k17: ViewController {
    private let context: AccountContext
    private let birthdays: ContactBirthdays2k17

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    /// The birthdays to list, the nearest first.
    private var entries: [ContactBirthday2k17] = []
    private var entriesDisposable: Disposable?

    private var contentView: BirthdaysScreen2k17ContentView?

    /// `birthdays` is the More tab's, which this list shows in full.
    init(context: AccountContext, birthdays: ContactBirthdays2k17) {
        self.context = context
        self.birthdays = birthdays
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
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
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = moreScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData)
            }
        })
        self.entriesDisposable = (birthdays.entries
        |> deliverOnMainQueue).start(next: { [weak self] entries in
            guard let self else {
                return
            }
            self.entries = entries
            self.contentView?.update(entries: entries)
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.entriesDisposable?.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = moreScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = BirthdaysScreen2k17ContentView(context: self.context, presentationData: self.presentationData, entries: self.entries, backPressed: { [weak self] in
            self?.dismiss()
        }, rowPressed: { [weak self] peer in
            self?.openChat(peer: peer)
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

        // As the list is pushed, or the chat over it is popped: the contacts' cached birthdays are read again and the
        // days counted from today again.
        self.birthdays.reload()
    }

    /// A row: the chat with the contact, pushed over this list, which stays on the stack under it.
    private func openChat(peer: EnginePeer) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        self.context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: self.context, chatLocation: .peer(peer), keepStack: .always))
    }
}

/// The list's content: the bar over the list, which scrolls below it. Laid out across the full width; the rows'
/// content keeps within the safe insets.
private final class BirthdaysScreen2k17ContentView: UIView {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: MoreScreen2k17Strings
    private var colors: Tokens2k17.More.Colors
    /// The birthdays' dates in the app's language.
    private var dateFormatter: DateFormatter
    private var entries: [ContactBirthday2k17]
    private var currentLayout: ContainerViewLayout?

    private let rowPressed: (EnginePeer) -> Void

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let scrollView: MoreScreen2k17ScrollView
    private let blockView: MoreScreen2k17BlockView
    /// A row for each entry, in their order. Every one is made up front, so that VoiceOver reaches every birthday: an
    /// account knows few (the server's are yesterday's to tomorrow's, the cached ones only the contacts whose full info
    /// was loaded).
    private var rowViews: [BirthdayRow2k17View] = []

    init(context: AccountContext, presentationData: PresentationData, entries: [ContactBirthday2k17], backPressed: @escaping () -> Void, rowPressed: @escaping (EnginePeer) -> Void) {
        self.context = context
        self.presentationData = presentationData
        self.strings = MoreScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.dateFormatter = contactBirthday2k17DateFormatter(languageCode: presentationData.strings.baseLanguageCode)
        self.entries = entries
        self.rowPressed = rowPressed

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.backButton.pressed = backPressed

        self.scrollView = MoreScreen2k17ScrollView()
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsHorizontalScrollIndicator = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.scrollView.scrollsToTop = false

        self.blockView = MoreScreen2k17BlockView(rowViews: [])

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.scrollView.addSubview(self.blockView)

        self.updateContent()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = MoreScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.dateFormatter = contactBirthday2k17DateFormatter(languageCode: presentationData.strings.baseLanguageCode)
        self.updateContent()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(entries: [ContactBirthday2k17]) {
        self.entries = entries
        self.updateRows()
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
        self.titleLabel.text = self.strings.birthdays
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.strings.back)
        // The list's own background, the screen's: a drag that starts below the block scrolls the list too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.scrollView.backgroundColor = colors.background
        self.scrollView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black

        self.blockView.update(colors: colors)
        self.updateRows()
    }

    /// A row for each entry: rows are added or removed to match their number, then each shows its entry.
    private func updateRows() {
        while self.rowViews.count < self.entries.count {
            let rowView = BirthdayRow2k17View()
            rowView.pressed = self.rowPressed
            self.blockView.addRowView(rowView)
            self.rowViews.append(rowView)
        }
        while self.rowViews.count > self.entries.count {
            self.rowViews.removeLast().removeFromSuperview()
        }
        for (rowView, entry) in zip(self.rowViews, self.entries) {
            let name = entry.peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
            let date = contactBirthday2k17DateText(entry, strings: self.strings, formatter: self.dateFormatter)
            rowView.update(context: self.context, theme: self.presentationData.theme, peer: entry.peer, name: name, date: date, colors: self.colors)
        }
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

        // The back chevron, its tap target centred on it.
        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // The title, centred on the screen; it keeps as far from the right safe edge (and a status island beside the
        // bar, iPhone Duo) as the back button's right edge is from the left one.
        let titleMinX = backFrame.maxX
        let titleMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset)
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The list, below the bar, clear of the home indicator (and of a tab bar, if one is under it).
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.scrollView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.scrollView.contentInset != contentInset {
            self.scrollView.contentInset = contentInset
        }
        self.scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        var contentHeight = Tokens2k17.More.blockGap

        // One block with a row for each birthday; none while no birthday is known.
        if self.rowViews.isEmpty {
            self.blockView.isHidden = true
        } else {
            self.blockView.isHidden = false
            let rowHeight = Tokens2k17.More.Birthdays.rowHeight
            let blockHeight = rowHeight * CGFloat(self.rowViews.count)
            self.blockView.frame = CGRect(x: 0.0, y: contentHeight, width: size.width, height: blockHeight)
            self.blockView.updateLayout()
            for (index, rowView) in self.rowViews.enumerated() {
                rowView.frame = CGRect(x: 0.0, y: rowHeight * CGFloat(index), width: size.width, height: rowHeight)
                // The block's own bottom hairline, across its full width, is along the last row's bottom edge.
                rowView.updateLayout(leftInset: leftInset, rightInset: rightInset, hasSeparator: index != self.rowViews.count - 1)
            }
            contentHeight += blockHeight + Tokens2k17.More.blockGap
        }

        self.scrollView.updateContentSize(CGSize(width: size.width, height: contentHeight))
    }
}
