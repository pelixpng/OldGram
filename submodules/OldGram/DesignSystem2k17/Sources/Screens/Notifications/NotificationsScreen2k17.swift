import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData

// OldGram: the 2к17 Notifications tab (Уведомления), behind the bar's bell, as the reference's screen of 2017: the blue bar with a
// segmented control in its middle, "Уведомления | Комментарии" (the reference's gear on the bar's right is left out, and so is
// anything on its left), and under it one list per segment, white rows on white with hairlines between them:
// - Уведомления (selected at first): the contacts' birthdays today, then tomorrow, then the reactions to the account's
//   stories, newest first (NotificationsEvents2k17), each a row with a badge at the avatar's corner (a gift, a heart)
//   and, for a story, its preview on the right. A birthday opens the chat with the contact; a reaction, the story in
//   Telegram's story viewer (or the chat with the person who reacted, if the story cannot be opened).
// - Комментарии: the replies to the account's comments, the messages of Telegram's Replies chat, newest first
//   (RepliesFeed2k17): who replied, the comment they answered in quotation marks, their words (or what their media
//   is), and a photo's or video's preview. A reply opens its comment thread at it, as the Replies chat does.
// Each list keeps its own scroll position when the other segment is shown. The data are loaded again as the tab
// appears and as the app comes back to the foreground with the tab on screen; nothing here marks anything read. A tap on
// the selected tab's item (or on the status bar) scrolls the list shown to its top. Metrics and colours are in
// Tokens2k17.Notifications, the badges and the control's pieces in NotificationsIcon2k17, the texts in
// NotificationsScreen2k17Strings and NotificationsDateFormatter2k17.
public final class NotificationsScreen2k17: ViewController {
    private let context: AccountContext
    private let events: NotificationsEvents2k17
    private let replies: RepliesFeed2k17
    private let opener: NotificationsOpener2k17
    private let thumbnails: NotificationsThumbnails2k17

    private var presentationData: PresentationData
    private var eventsState = NotificationsEventsState2k17(events: [], isLoading: true)
    private var repliesState = RepliesFeedState2k17(replies: [], isLoading: true, canLoadMore: false, isLoadingMore: false)
    private var pendingTarget: NotificationsTarget2k17?
    private var presentationDataDisposable: Disposable?
    private var eventsDisposable: Disposable?
    private var repliesDisposable: Disposable?
    private var pendingTargetDisposable: Disposable?
    private var foregroundObserver: NSObjectProtocol?
    private var significantTimeChangeObserver: NSObjectProtocol?
    /// Whether the tab is on screen (between its appearance and its disappearance).
    private var isOnScreen = false

    private var contentView: NotificationsScreen2k17ContentView?

    /// `birthdays` is the contacts' birthdays, which the More tab may share (MoreScreen2k17).
    init(context: AccountContext, birthdays: ContactBirthdays2k17) {
        self.context = context
        self.events = NotificationsEvents2k17(context: context, birthdays: birthdays)
        self.replies = RepliesFeed2k17(context: context)
        self.opener = NotificationsOpener2k17(context: context)
        self.thumbnails = NotificationsThumbnails2k17(context: context)
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White
        // The tab bar controller is ready only once every tab's item has an image. TabBar2k17 draws its own icons;
        // this one is for Telegram's bar.
        self.tabBarItem.image = TabBar2k17Icon.notifications.image(color: UIColor.black).withRenderingMode(.alwaysTemplate)
        self.updateTabBarItemTitle()

        // A tap on the selected tab's item, or on the status bar.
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
                self.presentationDataUpdated()
            }
        })
        self.eventsDisposable = (self.events.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.eventsState = state
            self.contentView?.update(eventsState: state)
        })
        self.repliesDisposable = (self.replies.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.repliesState = state
            self.contentView?.update(repliesState: state)
        })
        self.pendingTargetDisposable = (self.opener.pendingTarget
        |> deliverOnMainQueue).start(next: { [weak self] target in
            guard let self else {
                return
            }
            self.pendingTarget = target
            self.contentView?.update(pendingTarget: target)
        })

        // Back in the foreground with the tab on screen: the data are loaded again (the reactions at most every
        // StoryReactions2k17.minimumReloadInterval) and the dates counted from now.
        self.foregroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main, using: { [weak self] _ in
            guard let self, self.isOnScreen else {
                return
            }
            self.reload()
        })
        // A new day: "сегодня" and "вчера" move on, even with the tab left on screen past midnight.
        self.significantTimeChangeObserver = NotificationCenter.default.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.contentView?.updateDates()
        })
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.eventsDisposable?.dispose()
        self.repliesDisposable?.dispose()
        self.pendingTargetDisposable?.dispose()
        if let foregroundObserver = self.foregroundObserver {
            NotificationCenter.default.removeObserver(foregroundObserver)
        }
        if let significantTimeChangeObserver = self.significantTimeChangeObserver {
            NotificationCenter.default.removeObserver(significantTimeChangeObserver)
        }
    }

    override public func displayNodeDidLoad() {
        self.displayNode.backgroundColor = notificationsScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = NotificationsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, thumbnails: self.thumbnails, eventsState: self.eventsState, repliesState: self.repliesState, pendingTarget: self.pendingTarget, rowSelected: { [weak self] row in
            self?.open(row: row)
        }, repliesNearEnd: { [weak self] in
            self?.loadMoreReplies()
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

        self.isOnScreen = true
        // As the tab is selected, or the screens over it are popped.
        self.reload()
    }

    override public func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        self.isOnScreen = false
        // An opening that still waits for the server is given up: its screen would come over another tab.
        self.opener.cancel()
    }

    /// Loads the birthdays, the reactions and the replies again (each as often as it allows), and counts the dates
    /// from now.
    private func reload() {
        self.events.reload()
        self.replies.reload()
        self.contentView?.updateDates()
    }

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the tab bar the theme's status bar (TelegramRootController),
        // dark by day, whatever the tab: this tab's bar is blue by day too, so while it is the current tab the white one
        // goes back on the tab bar, as the More tab does. The root's subscription to the presentation data is older than
        // this one, so it has run by now.
        self.setStatusBarStyle(.White, animated: false)
        self.updateTabBarItemTitle()
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = notificationsScreen2k17Colors(theme: self.presentationData.theme).background
        }
        self.contentView?.update(presentationData: self.presentationData)
    }

    /// The tab's name, which is what VoiceOver says for it.
    private func updateTabBarItemTitle() {
        let title = TabBar2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).name(of: .notifications)
        if self.tabBarItem.title != title {
            self.tabBarItem.title = title
        }
    }

    /// A row: what it opens, on the stack this tab is on (NotificationsOpener2k17 ignores it while another opening is
    /// under way).
    private func open(row: NotificationsRow2k17) {
        self.opener.open(row.target, from: self)
    }

    /// The replies' list nears its end: older replies, if there are any.
    private func loadMoreReplies() {
        if self.repliesState.canLoadMore {
            self.replies.loadMore()
        }
    }
}

/// The Notifications screen's colours for `theme`: night for a dark theme, day otherwise.
func notificationsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Notifications.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Notifications.night : Tokens2k17.Notifications.day
}

/// The segments, left to right.
private enum NotificationsScreen2k17Segment: Int {
    case notifications = 0
    case comments = 1
}

/// The screen's content: the bar with the segmented control over the two lists, of which the selected segment's is
/// shown. Laid out across the full width; the rows' content keeps within the safe insets.
private final class NotificationsScreen2k17ContentView: UIView {
    private var strings: NotificationsScreen2k17Strings
    private var dateFormatter: NotificationsDateFormatter2k17
    private var colors: Tokens2k17.Notifications.Colors
    private var eventsState: NotificationsEventsState2k17
    private var repliesState: RepliesFeedState2k17
    private var selectedSegment: NotificationsScreen2k17Segment = .notifications
    /// The last layout, laid out again when the titles change (the control's width follows them).
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let barSeparatorView: UIView
    private let segmentedControl: NotificationsSegmentedControl2k17
    private let eventsListView: NotificationsList2k17View
    private let repliesListView: NotificationsList2k17View

    init(context: AccountContext, presentationData: PresentationData, thumbnails: NotificationsThumbnails2k17, eventsState: NotificationsEventsState2k17, repliesState: RepliesFeedState2k17, pendingTarget: NotificationsTarget2k17?, rowSelected: @escaping (NotificationsRow2k17) -> Void, repliesNearEnd: @escaping () -> Void) {
        self.strings = NotificationsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
        self.colors = notificationsScreen2k17Colors(theme: presentationData.theme)
        self.eventsState = eventsState
        self.repliesState = repliesState

        self.barView = UIView()
        self.barSeparatorView = UIView()
        self.barSeparatorView.isUserInteractionEnabled = false

        self.segmentedControl = NotificationsSegmentedControl2k17(segmentCount: 2, selectedIndex: NotificationsScreen2k17Segment.notifications.rawValue)

        self.eventsListView = NotificationsList2k17View(context: context, thumbnails: thumbnails, theme: presentationData.theme, colors: self.colors)
        self.eventsListView.rowSelected = rowSelected
        self.repliesListView = NotificationsList2k17View(context: context, thumbnails: thumbnails, theme: presentationData.theme, colors: self.colors)
        self.repliesListView.rowSelected = rowSelected
        self.repliesListView.nearEnd = repliesNearEnd

        super.init(frame: CGRect())

        self.segmentedControl.selectionChanged = { [weak self] index in
            self?.selectSegment(index)
        }

        // The lists under the bar; VoiceOver reads the bar's segments first.
        self.addSubview(self.eventsListView)
        self.addSubview(self.repliesListView)
        self.addSubview(self.barView)
        self.barView.addSubview(self.barSeparatorView)
        self.barView.addSubview(self.segmentedControl)

        self.updateContent()
        self.updateSegmentVisibility()
        self.eventsListView.update(pendingTarget: pendingTarget)
        self.repliesListView.update(pendingTarget: pendingTarget)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.strings = NotificationsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
        self.colors = notificationsScreen2k17Colors(theme: presentationData.theme)
        self.eventsListView.update(theme: presentationData.theme, colors: self.colors)
        self.repliesListView.update(theme: presentationData.theme, colors: self.colors)
        self.updateContent()
        // This view has no layoutSubviews: the segments' titles (and so the control's width) are laid out again here.
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(eventsState: NotificationsEventsState2k17) {
        self.eventsState = eventsState
        self.updateEventRows()
    }

    func update(repliesState: RepliesFeedState2k17) {
        self.repliesState = repliesState
        self.updateReplyRows()
    }

    func update(pendingTarget: NotificationsTarget2k17?) {
        self.eventsListView.update(pendingTarget: pendingTarget)
        self.repliesListView.update(pendingTarget: pendingTarget)
    }

    /// The date lines counted from now ("сегодня", "вчера" move on with the days).
    func updateDates() {
        self.updateEventRows()
        self.updateReplyRows()
    }

    /// Scrolls the list shown to its top.
    func scrollToTop() {
        switch self.selectedSegment {
        case .notifications:
            self.eventsListView.scrollToTop()
        case .comments:
            self.repliesListView.scrollToTop()
        }
    }

    /// Colours and texts for the current presentation data, and the rows in them.
    private func updateContent() {
        self.barView.backgroundColor = self.colors.barBackground
        if let barSeparator = self.colors.barSeparator {
            self.barSeparatorView.backgroundColor = barSeparator
            self.barSeparatorView.isHidden = false
        } else {
            self.barSeparatorView.isHidden = true
        }
        self.segmentedControl.update(titles: [self.strings.notifications, self.strings.comments], colors: self.colors)
        self.updateEventRows()
        self.updateReplyRows()
    }

    private func selectSegment(_ index: Int) {
        guard let segment = NotificationsScreen2k17Segment(rawValue: index), segment != self.selectedSegment else {
            return
        }
        self.selectedSegment = segment
        self.updateSegmentVisibility()
        // VoiceOver: the list under the bar is another one now.
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// Shows the selected segment's list; the other keeps its rows and its scroll position, hidden.
    private func updateSegmentVisibility() {
        self.eventsListView.isHidden = self.selectedSegment != .notifications
        self.repliesListView.isHidden = self.selectedSegment != .comments
    }

    /// The Notifications segment's rows: a birthday's text and date are its day's, a reaction's date its view's.
    private func updateEventRows() {
        let now = Date()
        let rows = self.eventsState.events.map { event -> NotificationsRow2k17 in
            let badge: NotificationsBadge2k17
            let action: String
            let date: String
            switch event.kind {
            case let .birthday(daysUntil):
                badge = .birthday
                action = daysUntil <= 0 ? self.strings.birthdayToday : self.strings.birthdayTomorrow
                date = self.dateFormatter.birthdayString(daysUntil: daysUntil)
            case let .storyReaction(_, timestamp):
                badge = .like
                action = self.strings.likedStory
                date = self.dateFormatter.string(timestamp: timestamp, now: now)
            }
            return NotificationsRow2k17(id: .event(event.id), peer: event.peer, badge: badge, name: event.name, action: action, quote: nil, text: nil, textIsMediaDescription: false, date: date, thumbnail: event.thumbnail, target: event.target)
        }
        self.eventsListView.update(rows: rows, isLoading: self.eventsState.isLoading, isLoadingMore: false, emptyText: self.strings.noNotifications)
    }

    /// The Comments segment's rows: "<name> replied to your comment «…»", then the reply's words.
    private func updateReplyRows() {
        let now = Date()
        let rows = self.repliesState.replies.map { reply -> NotificationsRow2k17 in
            return NotificationsRow2k17(
                id: .reply(reply.id),
                peer: reply.author,
                badge: nil,
                name: reply.authorName,
                action: self.strings.repliedToComment,
                quote: reply.commentText.map { NotificationsQuote2k17(text: $0, opening: self.strings.quoteOpening, closing: self.strings.quoteClosing) },
                text: notificationsScreen2k17ReplyText(reply.text),
                textIsMediaDescription: reply.isMediaDescription,
                date: self.dateFormatter.string(timestamp: reply.timestamp, now: now),
                thumbnail: reply.thumbnail,
                target: reply.target
            )
        }
        self.repliesListView.update(rows: rows, isLoading: self.repliesState.isLoading, isLoadingMore: self.repliesState.isLoadingMore, emptyText: self.strings.noReplies)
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
        self.barSeparatorView.frame = CGRect(x: 0.0, y: barHeight - UIScreenPixel, width: size.width, height: UIScreenPixel)

        // The segmented control, centred on the screen in the bar's middle, kept clear of the safe insets and of a status
        // island beside the bar (iPhone Duo) as the navigation bar's title is.
        let controlSize = self.segmentedControl.preferredSize()
        let controlX = horizontallyCenteredOrigin(width: controlSize.width, containerWidth: size.width, minX: leftInset, maxX: size.width - rightInset - layout.navigationBarTrailingButtonsInset)
        let controlY = moreScreen2k17Round(statusBarHeight + Tokens2k17.Notifications.segmentedCenterY - controlSize.height / 2.0)
        self.segmentedControl.frame = CGRect(x: controlX, y: controlY, width: controlSize.width, height: controlSize.height)

        // The lists, below the bar, scrolling under the tab bar.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let listFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        for listView in [self.eventsListView, self.repliesListView] {
            listView.frame = listFrame
            listView.update(size: listFrame.size, leftInset: leftInset, rightInset: rightInset, bottomInset: bottomInset)
        }
    }
}

/// A reply's words for its row: without empty lines, which would only take the few lines it has.
private func notificationsScreen2k17ReplyText(_ text: String) -> String {
    let lines = text.components(separatedBy: "\n").filter { line in
        return !line.trimmingCharacters(in: .whitespaces).isEmpty
    }
    return lines.joined(separator: "\n")
}
