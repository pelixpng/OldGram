import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import AvatarNode
import AnimatedStickerNode
import TelegramAnimatedStickerNode
import GiftViewScreen

// OldGram: a person's gifts on the 2к17 page (ProfileScreen2k17), as the 2018 reference app's «Подарки Глеба» showed
// them: More's bar with «Подарки» and the first name in the genitive («Мои подарки» on the account's own page), then on
// the page's grey a white «Отправить подарок» block (another person's gifts only: Telegram's gift screen for them) and
// each gift as a white card: the sender's avatar, name and date (a tap opens the sender's page), the gift in the middle
// and its message centred under it. A tap on the card opens Telegram's screen of the gift (its details, and for the
// account's own gifts what can be done with them). The gifts are Telegram's received gifts of the person
// (ProfileGiftsContext), newest first, read in pages as the list scrolls; a gift is its animated sticker (a unique
// gift's model), played once as it appears, where the reference had a still picture. Metrics are in
// Tokens2k17.Profile.Gifts, colours the page's.

final class ProfileGiftsScreen2k17: ViewController {
    private let context: AccountContext
    private let peer: EnginePeer
    private let isMyProfile: Bool
    private let sendGift: (() -> Void)?
    private let giftsContext: ProfileGiftsContext

    private var presentationData: PresentationData
    private var strings: ProfileScreen2k17Strings
    private var dateFormatter: NotificationsDateFormatter2k17
    private var giftsState: ProfileGiftsContext.State?
    private var presentationDataDisposable: Disposable?
    private var giftsDisposable: Disposable?

    private var contentView: ProfileGiftsScreen2k17ContentView?

    /// `sendGift` opens Telegram's gift screen for the person (the page's «ПОДАРОК»); nil on the account's own page, which
    /// has no «Отправить подарок».
    init(context: AccountContext, peer: EnginePeer, isMyProfile: Bool, sendGift: (() -> Void)?) {
        self.context = context
        self.peer = peer
        self.isMyProfile = isMyProfile
        self.sendGift = sendGift
        self.giftsContext = ProfileGiftsContext(account: context.account, peerId: peer.id)
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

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
                self.strings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                self.dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = profileScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData, strings: self.strings, title: self.title(strings: self.strings))
                self.updateContent()
            }
        })

        self.giftsDisposable = (self.giftsContext.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            if self.giftsState == state {
                return
            }
            self.giftsState = state
            self.updateContent()
        })
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.giftsDisposable?.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = profileScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = ProfileGiftsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, title: self.title(strings: self.strings))
        contentView.backPressed = { [weak self] in
            self?.dismiss()
        }
        contentView.sendPressed = { [weak self] in
            self?.sendGift?()
        }
        contentView.giftPressed = { [weak self] gift in
            self?.openGift(gift)
        }
        contentView.senderPressed = { [weak self] peer in
            self?.openSender(peer)
        }
        contentView.nearEnd = { [weak self] in
            self?.loadMoreIfNeeded()
        }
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

    /// «Подарки Глеба», or «Мои подарки».
    private func title(strings: ProfileScreen2k17Strings) -> String {
        if self.isMyProfile {
            return strings.myGifts
        }
        if case let .user(user) = self.peer, let firstName = user.firstName, !firstName.isEmpty {
            return strings.gifts(ofFirstName: firstName)
        }
        // A channel's (or another community's) title is not a first name to put in the genitive: «Подарки канала».
        if case .channel = self.peer {
            return strings.channelGifts
        }
        return strings.gifts(ofFirstName: self.peer.compactDisplayTitle)
    }

    private func updateContent() {
        guard let contentView = self.contentView else {
            return
        }
        let strings = self.strings
        let gifts = self.giftsState?.filteredGifts ?? []
        let cards: [ProfileGiftCard2k17Model] = gifts.map { gift in
            let senderName: String
            if let fromPeer = gift.fromPeer {
                senderName = fromPeer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)
            } else {
                senderName = strings.unknownSender
            }
            return ProfileGiftCard2k17Model(gift: gift, senderName: senderName, date: self.dateFormatter.string(timestamp: gift.date), text: (gift.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        var isLoading = true
        if let state = self.giftsState, case .ready = state.dataState {
            isLoading = false
        }
        contentView.update(content: ProfileGiftsScreen2k17Content(showsSend: self.sendGift != nil, cards: cards, emptyText: !isLoading && cards.isEmpty ? strings.noGifts : nil))
    }

    /// The next page, when the list is near its end and there is one.
    private func loadMoreIfNeeded() {
        guard let state = self.giftsState, case let .ready(canLoadMore, _) = state.dataState, canLoadMore else {
            return
        }
        self.giftsContext.loadMore()
    }

    /// A card: Telegram's screen of the gift, which knows what its owner can do with it.
    private func openGift(_ gift: ProfileGiftsContext.State.StarGift) {
        let controller = GiftViewScreen(context: self.context, subject: .profileGift(self.peer.id, gift), profileGiftsContext: self.giftsContext)
        self.push(controller)
    }

    /// The sender's avatar or name: their page (the reference-style one, which the app opens for Telegram's profile of
    /// a person).
    private func openSender(_ peer: EnginePeer) {
        let context = self.context
        let mode: PeerInfoControllerMode = peer.id == context.account.peerId ? .myProfile : .generic
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: mode, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                self?.push(controller)
            })
        }
    }
}

/// A gift's card: the gift, and its texts already made.
private struct ProfileGiftCard2k17Model {
    let gift: ProfileGiftsContext.State.StarGift
    let senderName: String
    let date: String
    /// The gift's message, empty for none.
    let text: String

    /// The sticker the card shows: a gift's own, a unique gift's model.
    var file: TelegramMediaFile? {
        switch self.gift.gift {
        case let .generic(gift):
            return gift.file
        case let .unique(gift):
            for attribute in gift.attributes {
                if case let .model(_, file, _, _) = attribute {
                    return file
                }
            }
            return nil
        }
    }
}

private struct ProfileGiftsScreen2k17Content {
    let showsSend: Bool
    let cards: [ProfileGiftCard2k17Model]
    /// The line on the grey when the person has no gift; nil while they are read, or when there are some.
    let emptyText: String?
}

/// The screen: the bar and the list.
private final class ProfileGiftsScreen2k17ContentView: UIView, UITableViewDataSource, UITableViewDelegate {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: ProfileScreen2k17Strings
    private var colors: Tokens2k17.Profile.Colors
    private var title: String
    private var content = ProfileGiftsScreen2k17Content(showsSend: false, cards: [], emptyText: nil)
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let tableView: ProfileGiftsScreen2k17TableView
    private let emptyLabel: UILabel

    var backPressed: (() -> Void)?
    var sendPressed: (() -> Void)?
    var giftPressed: ((ProfileGiftsContext.State.StarGift) -> Void)?
    var senderPressed: ((EnginePeer) -> Void)?
    /// The list was scrolled to within two screens of its end.
    var nearEnd: (() -> Void)?

    init(context: AccountContext, presentationData: PresentationData, strings: ProfileScreen2k17Strings, title: String) {
        self.context = context
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.title = title

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()

        self.tableView = ProfileGiftsScreen2k17TableView(frame: CGRect(), style: .plain)
        self.tableView.separatorStyle = .none
        self.tableView.contentInsetAdjustmentBehavior = .never
        self.tableView.automaticallyAdjustsScrollIndicatorInsets = false
        self.tableView.alwaysBounceVertical = true
        self.tableView.estimatedRowHeight = 0.0
        self.tableView.estimatedSectionHeaderHeight = 0.0
        self.tableView.estimatedSectionFooterHeight = 0.0
        self.tableView.sectionHeaderTopPadding = 0.0
        self.tableView.delaysContentTouches = false
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.tableView.scrollsToTop = false
        self.tableView.register(ProfileGiftsSend2k17Cell.self, forCellReuseIdentifier: "send")
        self.tableView.register(ProfileGiftCard2k17Cell.self, forCellReuseIdentifier: "gift")

        self.emptyLabel = UILabel()
        self.emptyLabel.font = Tokens2k17.Profile.Wall.endFont
        self.emptyLabel.textAlignment = .center
        self.emptyLabel.numberOfLines = 1
        self.emptyLabel.isHidden = true

        super.init(frame: CGRect())

        self.tableView.dataSource = self
        self.tableView.delegate = self

        self.addSubview(self.tableView)
        self.tableView.addSubview(self.emptyLabel)
        self.addSubview(self.barView)
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }

        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData, strings: ProfileScreen2k17Strings, title: String) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.title = title
        self.updateColors()
        self.tableView.reloadData()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(content: ProfileGiftsScreen2k17Content) {
        self.content = content
        self.emptyLabel.text = content.emptyText
        self.emptyLabel.isHidden = content.emptyText == nil
        self.tableView.reloadData()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func scrollToTop() {
        self.tableView.setContentOffset(CGPoint(x: 0.0, y: -self.tableView.contentInset.top), animated: true)
    }

    private func updateColors() {
        let moreColors = moreScreen2k17Colors(theme: self.presentationData.theme)
        self.barView.backgroundColor = moreColors.barBackground
        self.titleLabel.textColor = moreColors.barForeground
        self.titleLabel.text = self.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: moreColors.barForeground), accessibilityLabel: self.strings.back)
        // The list's own background, so that a drag that starts between the blocks scrolls it too.
        self.tableView.backgroundColor = self.colors.background
        self.tableView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
        self.emptyLabel.textColor = self.colors.endText
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        // The bar, the status bar's area above it in the bar's colour: More's.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // The title, centred on the screen, as far from the right safe edge as the back button's right edge is from the
        // left one.
        let titleMinX = backFrame.maxX
        let titleMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset)
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The list, below the bar; the grey under the last block, and clear of the home indicator.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom)
        let tableFrame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        if self.tableView.frame != tableFrame {
            self.tableView.frame = tableFrame
            self.tableView.reloadData()
        }
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: Tokens2k17.Profile.Gifts.blockGap + bottomInset, right: 0.0)
        if self.tableView.contentInset != contentInset {
            self.tableView.contentInset = contentInset
        }
        self.tableView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        // No gift: the line in the middle of the grey under the send block, as the page writes "Нет записей".
        let emptyTop = self.content.showsSend ? Tokens2k17.Profile.Gifts.blockGap + Tokens2k17.Profile.Gifts.sendHeight : 0.0
        self.emptyLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Wall.endFont, x: leftInset, baseline: emptyTop + Tokens2k17.Profile.Wall.endBaseline, maxX: size.width - rightInset)
    }

    // MARK: - Table

    private var sendRowCount: Int {
        return self.content.showsSend ? 1 : 0
    }

    func numberOfSections(in tableView: UITableView) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.sendRowCount + self.content.cards.count
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        let layout = self.currentLayout
        let leftInset = layout?.safeInsets.left ?? 0.0
        let rightInset = layout?.safeInsets.right ?? 0.0
        if indexPath.row < self.sendRowCount {
            return Tokens2k17.Profile.Gifts.blockGap + Tokens2k17.Profile.Gifts.sendHeight
        }
        let card = self.content.cards[indexPath.row - self.sendRowCount]
        return Tokens2k17.Profile.Gifts.blockGap + ProfileGiftCard2k17View.height(text: card.text, width: tableView.bounds.width, leftInset: leftInset, rightInset: rightInset)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let layout = self.currentLayout
        let leftInset = layout?.safeInsets.left ?? 0.0
        let rightInset = layout?.safeInsets.right ?? 0.0
        if indexPath.row < self.sendRowCount {
            let cell = tableView.dequeueReusableCell(withIdentifier: "send", for: indexPath) as! ProfileGiftsSend2k17Cell
            cell.blockView.update(title: self.strings.sendGift, colors: self.colors)
            cell.blockView.pressed = { [weak self] in
                self?.sendPressed?()
            }
            return cell
        }
        let card = self.content.cards[indexPath.row - self.sendRowCount]
        let cell = tableView.dequeueReusableCell(withIdentifier: "gift", for: indexPath) as! ProfileGiftCard2k17Cell
        let cardView = cell.cardView(context: self.context)
        cardView.update(card: card, theme: self.presentationData.theme, colors: self.colors, leftInset: leftInset, rightInset: rightInset)
        cardView.pressed = { [weak self] in
            self?.giftPressed?(card.gift)
        }
        cardView.senderPressed = { [weak self] in
            if let fromPeer = card.gift.fromPeer {
                self?.senderPressed?(fromPeer)
            }
        }
        return cell
    }

    func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
        cell.backgroundColor = .clear
        cell.contentView.backgroundColor = .clear
    }

    func tableView(_ tableView: UITableView, shouldHighlightRowAt indexPath: IndexPath) -> Bool {
        return false
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let remaining = scrollView.contentSize.height - (scrollView.contentOffset.y + scrollView.bounds.height)
        if remaining < scrollView.bounds.height * 2.0 {
            // Not inside the table's own update: the next page's state reloads it.
            Queue.mainQueue().justDispatch { [weak self] in
                self?.nearEnd?()
            }
        }
    }
}

/// The list's table. A drag that starts on a card or on «Отправить подарок» (controls that fill their rows) scrolls the
/// table too: the control's touch is cancelled, whereas a plain UITableView leaves controls their touches, so that only a
/// drag starting in the grey gaps between the cards scrolled the list.
private final class ProfileGiftsScreen2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// The row of «Отправить подарок»: the grey gap above the white block.
private final class ProfileGiftsSend2k17Cell: UITableViewCell {
    let blockView = ProfileGiftsSend2k17View()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.backgroundColor = .clear
        self.contentView.addSubview(self.blockView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let gap = Tokens2k17.Profile.Gifts.blockGap
        self.blockView.frame = CGRect(x: 0.0, y: gap, width: self.contentView.bounds.width, height: max(0.0, self.contentView.bounds.height - gap))
    }
}

/// «Отправить подарок»: the gift glyph and the title in the reference's blue, centred in a white block with hairlines
/// along its top and bottom. Grey while pressed, as the table cells of the time were.
private final class ProfileGiftsSend2k17View: UIControl {
    private let iconView: UIImageView
    private let titleLabel: UILabel
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView
    private var colors: Tokens2k17.Profile.Colors?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Gifts.sendFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.isUserInteractionEnabled = false
        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.iconView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                self.updateBackground()
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, colors: Tokens2k17.Profile.Colors) {
        self.colors = colors
        self.iconView.image = ProfileIcon2k17.gift.image(color: colors.accent)
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.accent
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
        self.accessibilityLabel = title
        self.updateBackground()
        self.setNeedsLayout()
    }

    private func updateBackground() {
        guard let colors = self.colors else {
            return
        }
        self.backgroundColor = self.isHighlighted ? colors.itemHighlightedBackground : colors.blockBackground
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let glyphSize = Tokens2k17.Profile.Gifts.sendGlyphSize
        let spacing = Tokens2k17.Profile.Gifts.sendSpacing
        let font = Tokens2k17.Profile.Gifts.sendFont
        let maxTitleWidth = max(0.0, size.width - glyphSize - spacing - Tokens2k17.Profile.Gifts.textInset * 2.0)
        let titleWidth = min(ceil(((self.titleLabel.text ?? "") as NSString).size(withAttributes: [.font: font]).width), maxTitleWidth)
        let groupX = floorToScreenPixels((size.width - glyphSize - spacing - titleWidth) / 2.0)
        self.iconView.frame = CGRect(x: groupX, y: floorToScreenPixels((size.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
        // The title's middle on the block's: its baseline under the cap height's centre.
        let baseline = floorToScreenPixels(size.height / 2.0 + font.capHeight / 2.0)
        let titleX = groupX + glyphSize + spacing
        self.titleLabel.frame = moreScreen2k17TextFrame(font: font, x: titleX, baseline: baseline, maxX: titleX + titleWidth)

        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

/// A gift's row: the grey gap above the white card.
private final class ProfileGiftCard2k17Cell: UITableViewCell {
    private var card: ProfileGiftCard2k17View?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.selectionStyle = .none
        self.backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The cell's card, made the first time it is asked for.
    func cardView(context: AccountContext) -> ProfileGiftCard2k17View {
        if let card = self.card {
            return card
        }
        let card = ProfileGiftCard2k17View(context: context)
        self.contentView.addSubview(card)
        self.card = card
        return card
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let gap = Tokens2k17.Profile.Gifts.blockGap
        self.card?.frame = CGRect(x: 0.0, y: gap, width: self.contentView.bounds.width, height: max(0.0, self.contentView.bounds.height - gap))
    }
}

/// A gift's white card: the sender (avatar, name, date) on top, the gift in the middle, its message centred under it,
/// hairlines along its top and bottom. A tap on the sender opens their page, a tap elsewhere the gift.
private final class ProfileGiftCard2k17View: UIControl {
    private let context: AccountContext
    private let avatarNode: AvatarNode
    private let unknownAvatarView: UIView
    private let senderButton: ProfileGiftSender2k17Button
    private let nameLabel: UILabel
    private let dateLabel: UILabel
    private let stickerView: ProfileGiftSticker2k17View
    private let textLabel: UILabel
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    private var text = ""
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    var pressed: (() -> Void)?
    var senderPressed: (() -> Void)?

    init(context: AccountContext) {
        self.context = context

        // The placeholder's initials as a post's avatar has them.
        self.avatarNode = AvatarNode(font: avatarPlaceholderFont(size: 18.0))
        self.avatarNode.isUserInteractionEnabled = false

        self.unknownAvatarView = UIView()
        self.unknownAvatarView.isUserInteractionEnabled = false
        self.unknownAvatarView.clipsToBounds = true
        self.unknownAvatarView.layer.cornerRadius = Tokens2k17.Profile.Gifts.avatarSize / 2.0

        self.senderButton = ProfileGiftSender2k17Button()

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Profile.Post.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false

        self.dateLabel = UILabel()
        self.dateLabel.font = Tokens2k17.Profile.Post.dateFont
        self.dateLabel.numberOfLines = 1
        self.dateLabel.isUserInteractionEnabled = false

        self.stickerView = ProfileGiftSticker2k17View()
        self.stickerView.isUserInteractionEnabled = false

        self.textLabel = UILabel()
        self.textLabel.numberOfLines = 0
        self.textLabel.isUserInteractionEnabled = false

        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.stickerView)
        self.addSubview(self.textLabel)
        self.addSubview(self.senderButton)
        self.senderButton.addSubview(self.unknownAvatarView)
        self.senderButton.addSubview(self.avatarNode.view)
        self.senderButton.addSubview(self.nameLabel)
        self.senderButton.addSubview(self.dateLabel)
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button

        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
        self.senderButton.addTarget(self, action: #selector(self.senderTouchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    @objc private func senderTouchUpInside() {
        self.senderPressed?()
    }

    /// The message's text with the reference's 20 pt lines, centred.
    private static func attributedText(_ text: String, color: UIColor) -> NSAttributedString {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.minimumLineHeight = Tokens2k17.Profile.Gifts.textLineHeight
        paragraphStyle.maximumLineHeight = Tokens2k17.Profile.Gifts.textLineHeight
        paragraphStyle.lineBreakMode = .byWordWrapping
        return NSAttributedString(string: text, attributes: [.font: Tokens2k17.Profile.Gifts.textFont, .foregroundColor: color, .paragraphStyle: paragraphStyle])
    }

    /// The number of the message's lines at the card's width.
    private static func textLineCount(_ text: String, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> Int {
        if text.isEmpty {
            return 0
        }
        let textWidth = max(1.0, width - leftInset - rightInset - Tokens2k17.Profile.Gifts.textInset * 2.0)
        let bounds = ProfileGiftCard2k17View.attributedText(text, color: .black).boundingRect(with: CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil)
        return max(1, Int((bounds.height / Tokens2k17.Profile.Gifts.textLineHeight).rounded()))
    }

    /// The card's height, its hairlines in it.
    static func height(text: String, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        let tokens = Tokens2k17.Profile.Gifts.self
        let imageBottom = tokens.imageTop + tokens.imageSize
        let lineCount = ProfileGiftCard2k17View.textLineCount(text, width: width, leftInset: leftInset, rightInset: rightInset)
        if lineCount == 0 {
            return imageBottom + tokens.bottomInsetWithoutText
        }
        let lastBaseline = imageBottom + tokens.textFirstBaselineBelowImage + CGFloat(lineCount - 1) * tokens.textLineHeight
        return ceil(lastBaseline + tokens.bottomInset)
    }

    func update(card: ProfileGiftCard2k17Model, theme: PresentationTheme, colors: Tokens2k17.Profile.Colors, leftInset: CGFloat, rightInset: CGFloat) {
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.backgroundColor = colors.blockBackground
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator

        let avatarSize = Tokens2k17.Profile.Gifts.avatarSize
        if let fromPeer = card.gift.fromPeer {
            self.avatarNode.isHidden = false
            self.unknownAvatarView.isHidden = true
            self.avatarNode.setPeer(context: self.context, theme: theme, peer: fromPeer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
            self.senderButton.isUserInteractionEnabled = true
        } else {
            // No sender Telegram shows: a plain grey circle, and nothing to open.
            self.avatarNode.isHidden = true
            self.unknownAvatarView.isHidden = false
            self.unknownAvatarView.backgroundColor = colors.photoPlaceholder
            self.senderButton.isUserInteractionEnabled = false
        }
        self.nameLabel.text = card.senderName
        self.nameLabel.textColor = colors.postAuthor
        self.dateLabel.text = card.date
        self.dateLabel.textColor = colors.postDate

        self.stickerView.update(context: self.context, file: card.file, size: CGSize(width: Tokens2k17.Profile.Gifts.imageSize, height: Tokens2k17.Profile.Gifts.imageSize))

        self.text = card.text
        self.textLabel.attributedText = card.text.isEmpty ? nil : ProfileGiftCard2k17View.attributedText(card.text, color: colors.postText)
        self.textLabel.isHidden = card.text.isEmpty

        self.accessibilityLabel = card.text.isEmpty ? card.senderName : "\(card.senderName), \(card.text)"
        self.accessibilityValue = card.date
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let tokens = Tokens2k17.Profile.Gifts.self
        let size = self.bounds.size
        let leftInset = self.leftInset
        let rightInset = self.rightInset

        // The sender: from the left safe inset, the header's height (the avatar's bottom and its top gap under it).
        let headerHeight = tokens.avatarTop * 2.0 + tokens.avatarSize
        self.senderButton.frame = CGRect(x: leftInset, y: 0.0, width: max(0.0, size.width - leftInset - rightInset), height: headerHeight)
        let avatarFrame = CGRect(x: tokens.avatarLeft, y: tokens.avatarTop, width: tokens.avatarSize, height: tokens.avatarSize)
        self.avatarNode.frame = avatarFrame
        self.unknownAvatarView.frame = avatarFrame
        let textMaxX = max(tokens.headerTextLeft, size.width - leftInset - rightInset - tokens.headerTextRightInset)
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.nameFont, x: tokens.headerTextLeft, baseline: tokens.nameBaseline, maxX: textMaxX)
        self.dateLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Post.dateFont, x: tokens.headerTextLeft, baseline: tokens.dateBaseline, maxX: textMaxX)

        // The gift, centred between the safe insets.
        let centerX = leftInset + (size.width - leftInset - rightInset) / 2.0
        self.stickerView.frame = CGRect(x: floorToScreenPixels(centerX - tokens.imageSize / 2.0), y: tokens.imageTop, width: tokens.imageSize, height: tokens.imageSize)

        // The message: each 20 pt line box has its baseline at the line's height plus the font's descender (negative).
        if !self.text.isEmpty {
            let lineCount = ProfileGiftCard2k17View.textLineCount(self.text, width: size.width, leftInset: leftInset, rightInset: rightInset)
            let firstBaseline = tokens.imageTop + tokens.imageSize + tokens.textFirstBaselineBelowImage
            let labelTop = firstBaseline - (tokens.textLineHeight + tokens.textFont.descender)
            self.textLabel.frame = CGRect(x: leftInset + tokens.textInset, y: labelTop, width: max(0.0, size.width - leftInset - rightInset - tokens.textInset * 2.0), height: CGFloat(lineCount) * tokens.textLineHeight)
        }

        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

/// The card's sender part (avatar, name, date): it dims while pressed, as a post's author does, and all of it takes
/// touches (transparent contents: a layer that renders nothing gets no real touches, root CLAUDE.md).
private final class ProfileGiftSender2k17Button: UIControl {
    override init(frame: CGRect) {
        super.init(frame: frame)

        self.layer.contents = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
        })?.cgImage
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            if self.isHighlighted {
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }
}

/// A gift's animated sticker, played once as it comes on screen (again each time), then kept on its last frame. Its file
/// is fetched as Telegram's gift tiles fetch it.
private final class ProfileGiftSticker2k17View: UIView {
    private var animationNode: DefaultAnimatedStickerNodeImpl?
    private var fileId: Int64?
    private let fetchDisposable = MetaDisposable()

    deinit {
        self.fetchDisposable.dispose()
    }

    func update(context: AccountContext, file: TelegramMediaFile?, size: CGSize) {
        guard let file else {
            self.fileId = nil
            self.animationNode?.view.removeFromSuperview()
            self.animationNode = nil
            self.fetchDisposable.set(nil)
            return
        }
        if self.fileId == file.fileId.id, self.animationNode != nil {
            return
        }
        self.fileId = file.fileId.id
        self.animationNode?.view.removeFromSuperview()

        let animationNode = DefaultAnimatedStickerNodeImpl()
        animationNode.isUserInteractionEnabled = false
        let scale = UIScreenScale
        animationNode.setup(source: AnimatedStickerResourceSource(account: context.account, resource: file.resource, isVideo: file.isVideoSticker), width: Int(size.width * scale), height: Int(size.height * scale), playbackMode: .once, mode: .direct(cachePathPrefix: nil))
        self.addSubview(animationNode.view)
        self.animationNode = animationNode
        animationNode.visibility = self.window != nil
        self.fetchDisposable.set(freeMediaFileResourceInteractiveFetched(account: context.account, userLocation: .other, fileReference: .standalone(media: file), resource: file.resource).start())
        self.setNeedsLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        self.animationNode?.visibility = self.window != nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        if let animationNode = self.animationNode {
            animationNode.frame = self.bounds
            animationNode.updateLayout(size: self.bounds.size)
        }
    }
}
