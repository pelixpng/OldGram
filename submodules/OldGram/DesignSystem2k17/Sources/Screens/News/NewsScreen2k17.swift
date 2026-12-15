import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import StoryContainerScreen

// OldGram: the 2к17 News tab (Новости), as the reference's 2017 news screen started: More's blue bar with the title and the story
// camera on the left, then on the grey background the white block of stories (NewsStoriesView2k17): the camera's circle
// ("История") and the stories of the account and of the people and channels it follows (NewsStories2k17), an unseen one
// ringed in blue. The reference's "Запись" and "Эфир" block above the stories and the title's menu are left out; the feed under the
// stories is not written yet, so the grey goes on to the tab bar. The camera (in the bar or in the row) opens Telegram's
// story camera; a column opens Telegram's story viewer at that peer's stories, which goes on to the next peers in the
// row's order. Metrics and colours are in Tokens2k17.News, the glyph in NewsIcon2k17.
public final class NewsScreen2k17: ViewController {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?
    private let stories: NewsStories2k17
    /// The story viewer's loading, until it is pushed.
    private let storyOpenDisposable = MetaDisposable()

    private var contentView: NewsScreen2k17ContentView?

    public init(context: AccountContext) {
        self.context = context
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.stories = NewsStories2k17(context: context)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White
        // The tab bar controller is ready only once every tab's item has an image. TabBar2k17 draws its own icons;
        // this one is for Telegram's bar.
        self.tabBarItem.image = TabBar2k17Icon.news.image(color: UIColor.black).withRenderingMode(.alwaysTemplate)
        self.tabBarItem.title = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).title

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
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                self.presentationDataUpdated()
            }
        })
        self.stories.updated = { [weak self] in
            guard let self else {
                return
            }
            self.contentView?.update(stories: self.stories.stories ?? [])
        }
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.storyOpenDisposable.dispose()
    }

    override public func displayNodeDidLoad() {
        self.displayNode.backgroundColor = newsScreen2k17Colors(theme: self.presentationData.theme).more.background

        let contentView = NewsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, stories: self.stories.stories ?? [], cameraPressed: { [weak self] fromRow in
            self?.openCamera(fromRow: fromRow)
        }, storyPressed: { [weak self] story in
            self?.openStories(peerId: story.peer.id)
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

    private func presentationDataUpdated() {
        // OldGram: on a theme change Telegram's root gives the tab bar the theme's status bar (TelegramRootController),
        // dark by day, whatever the tab: this tab's bar is blue by day too, so while it is the current tab the white one
        // goes back on the tab bar (MoreScreen2k17 does the same).
        self.setStatusBarStyle(.White, animated: false)
        let title = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).title
        if self.tabBarItem.title != title {
            self.tabBarItem.title = title
        }
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = newsScreen2k17Colors(theme: self.presentationData.theme).more.background
        }
        self.contentView?.update(presentationData: self.presentationData)
    }

    /// The story camera, as Telegram's chat list opens it (ChatListController.openStoryCamera): a frozen account gets
    /// Telegram's explanation instead; at the story limit, without Premium where Telegram wants it, or during a call, a
    /// sheet says why it does not open. `fromRow`: the row's circle rather than the bar's button, which the camera grows
    /// out of.
    private func openCamera(fromRow: Bool) {
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return
        }
        let strings = NewsScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
        let limit = Int(self.context.userLimits.maxExpiringStoriesCount)
        if self.stories.accountStoryCount >= limit {
            self.presentNotice(strings.storyLimit(limit), strings: strings)
            return
        }
        let _ = (self.context.engine.data.get(TelegramEngine.EngineData.Item.Configuration.App())
        |> deliverOnMainQueue).start(next: { [weak self] appConfiguration in
            guard let self else {
                return
            }
            switch StoriesConfiguration.with(appConfiguration: appConfiguration).posting {
            case .disabled:
                return
            case .premium:
                if !self.context.isPremium {
                    self.presentNotice(strings.premiumOnly, strings: strings)
                    return
                }
            case .enabled:
                break
            }
            if let callManager = self.context.sharedContext.callManager, callManager.hasActiveCall || callManager.hasActiveGroupCall {
                self.presentNotice(strings.duringCall, strings: strings)
                return
            }
            guard let rootController = self.navigationController as? TelegramRootControllerInterface else {
                return
            }
            var transitionIn: StoryCameraTransitionIn?
            if let sourceView = self.contentView?.cameraSourceView(fromRow: fromRow) {
                transitionIn = StoryCameraTransitionIn(sourceView: sourceView, sourceRect: sourceView.bounds, sourceCornerRadius: sourceView.bounds.height * 0.5, useFillAnimation: false)
            }
            let coordinator = rootController.openStoryCamera(mode: .photo, customTarget: nil, resumeLiveStream: false, transitionIn: transitionIn, transitionedIn: {}, transitionOut: { _, _ in
                return nil
            })
            coordinator?.animateIn()
        })
    }

    /// Why the camera does not open, on a sheet with OK.
    private func presentNotice(_ text: String, strings: NewsScreen2k17Strings) {
        let actionSheet = ActionSheetController(presentationData: self.presentationData)
        actionSheet.setItemGroups([
            ActionSheetItemGroup(items: [
                ActionSheetTextItem(title: text, parseMarkdown: false)
            ]),
            ActionSheetItemGroup(items: [
                ActionSheetButtonItem(title: strings.ok, color: .accent, font: .bold, action: { [weak actionSheet] in
                    actionSheet?.dismissAnimated()
                })
            ])
        ])
        self.present(actionSheet, in: .window(.root))
    }

    /// Telegram's story viewer at `peerId`'s stories; it goes on to the next peers in the row's order. It grows out of
    /// the column's avatar and goes back into it (the row scrolled so that it is on screen).
    private func openStories(peerId: EnginePeer.Id) {
        StoryContainerScreen.openPeerStoriesCustom(
            context: self.context,
            peerId: peerId,
            isHidden: false,
            initialOrder: self.stories.order,
            singlePeer: false,
            parentController: self,
            transitionIn: { [weak self] in
                guard let self, let avatarView = self.contentView?.storyAvatarView(peerId: peerId, scrollIntoView: false) else {
                    return nil
                }
                return StoryContainerScreen.TransitionIn(sourceView: avatarView, sourceRect: avatarView.bounds, sourceCornerRadius: avatarView.bounds.height * 0.5, sourceIsAvatar: true)
            },
            transitionOut: { [weak self] peerId in
                guard let self, let avatarView = self.contentView?.storyAvatarView(peerId: peerId, scrollIntoView: true) else {
                    return nil
                }
                return StoryContainerScreen.TransitionOut(destinationView: avatarView, transitionView: nil, destinationRect: avatarView.bounds, destinationCornerRadius: avatarView.bounds.height * 0.5, destinationIsAvatar: true, completed: {})
            },
            setFocusedItem: { _ in
            },
            setProgress: { [weak self] signal in
                // The viewer is pushed once its first story has loaded: the signal does that, so it is started here.
                self?.storyOpenDisposable.set(signal.start())
            }
        )
    }
}

/// The News screen's colours for `theme`: night for a dark theme, day otherwise.
func newsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.News.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.News.night : Tokens2k17.News.day
}

/// The screen under the root's tab bar: the bar, and the scrolling content with the stories block.
private final class NewsScreen2k17ContentView: UIView {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var colors: Tokens2k17.News.Colors
    private var strings: NewsScreen2k17Strings
    private var stories: [NewsStory2k17]

    private let barView: UIView
    private let titleLabel: UILabel
    private let cameraButton: MoreScreen2k17BarButton
    private let scrollView: MoreScreen2k17ScrollView
    private let storiesView: NewsStoriesView2k17
    private let storiesBlockView: MoreScreen2k17BlockView

    private var currentLayout: ContainerViewLayout?

    init(context: AccountContext, presentationData: PresentationData, stories: [NewsStory2k17], cameraPressed: @escaping (Bool) -> Void, storyPressed: @escaping (NewsStory2k17) -> Void) {
        self.context = context
        self.presentationData = presentationData
        self.colors = newsScreen2k17Colors(theme: presentationData.theme)
        self.strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.stories = stories

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.cameraButton = MoreScreen2k17BarButton()
        self.cameraButton.pressed = {
            cameraPressed(false)
        }

        self.scrollView = MoreScreen2k17ScrollView()
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsHorizontalScrollIndicator = false

        self.storiesView = NewsStoriesView2k17()
        self.storiesView.cameraPressed = {
            cameraPressed(true)
        }
        self.storiesView.storyPressed = storyPressed
        self.storiesBlockView = MoreScreen2k17BlockView(rowViews: [self.storiesView])

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.scrollView.addSubview(self.storiesBlockView)
        self.addSubview(self.barView)
        self.barView.addSubview(self.titleLabel)
        self.barView.addSubview(self.cameraButton)

        self.updateContent()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.colors = newsScreen2k17Colors(theme: presentationData.theme)
        self.strings = NewsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.updateContent()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(stories: [NewsStory2k17]) {
        self.stories = stories
        self.storiesView.update(context: self.context, theme: self.presentationData.theme, colors: self.colors, strings: self.strings, stories: stories)
    }

    func scrollToTop() {
        self.scrollView.setContentOffset(CGPoint(), animated: true)
    }

    /// Where the story camera grows out of: the row's circle, or the bar's button.
    func cameraSourceView(fromRow: Bool) -> UIView? {
        return fromRow ? self.storiesView.cameraView : self.cameraButton
    }

    func storyAvatarView(peerId: EnginePeer.Id, scrollIntoView: Bool) -> UIView? {
        return self.storiesView.avatarView(peerId: peerId, scrollIntoView: scrollIntoView)
    }

    /// Colours, texts and images for the current presentation data.
    private func updateContent() {
        let colors = self.colors
        self.barView.backgroundColor = colors.more.barBackground
        self.titleLabel.textColor = colors.more.barForeground
        self.titleLabel.text = self.strings.title
        self.cameraButton.update(image: NewsIcon2k17.camera(size: Tokens2k17.News.barCameraSize, color: colors.cameraGlyph), accessibilityLabel: self.strings.camera)
        // The content's own background, the screen's grey: a drag that starts under the stories scrolls it too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.scrollView.backgroundColor = colors.more.background
        self.storiesBlockView.update(colors: colors.more)
        self.storiesView.update(context: self.context, theme: self.presentationData.theme, colors: colors, strings: self.strings, stories: self.stories)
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

        // The camera, where More has its gear, on the left.
        let tapSize = Tokens2k17.More.gearTapSize
        let cameraCenterX = leftInset + Tokens2k17.News.cameraCenterLeftInset
        let cameraCenterY = statusBarHeight + Tokens2k17.More.gearCenterY
        let cameraFrame = CGRect(x: moreScreen2k17Round(cameraCenterX - tapSize / 2.0), y: moreScreen2k17Round(cameraCenterY - tapSize / 2.0), width: tapSize, height: tapSize)
        self.cameraButton.frame = cameraFrame

        // The title, centred on the screen; it keeps as far from the right safe edge as the camera is from the left one.
        let titleMinX = cameraFrame.maxX
        let titleMaxX = size.width - rightInset - (cameraFrame.maxX - leftInset)
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The content, below the bar, scrolling under the tab bar.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        self.scrollView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.scrollView.contentInset != contentInset {
            self.scrollView.contentInset = contentInset
        }
        self.scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        // The stories block, right under the bar, the full width.
        let blockHeight = Tokens2k17.News.storiesBlockHeight
        self.storiesBlockView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: blockHeight)
        self.storiesBlockView.updateLayout()
        self.storiesView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: blockHeight)
        self.storiesView.updateLayout(size: CGSize(width: size.width, height: blockHeight), leftInset: leftInset, rightInset: rightInset)

        let contentSize = CGSize(width: size.width, height: blockHeight + Tokens2k17.News.blockGap)
        if self.scrollView.contentSize != contentSize {
            self.scrollView.contentSize = contentSize
        }
    }
}
