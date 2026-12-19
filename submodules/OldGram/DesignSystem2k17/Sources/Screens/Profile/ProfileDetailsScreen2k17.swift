import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramStringFormatting
import LocalizedPeerData
import PhoneNumberFormat
import UndoUI

// OldGram: the details screen of a person's 2к17 page, which the header's (i) pushes (ProfileScreen2k17): the
// reference app's «Подробная информация» of March 2018. Under More's blue bar (the back chevron and the person's first
// name; the reference's "•••" is left out, the page has that menu) the header's top part again
// (ProfileHeaderTop2k17View: avatar, name, status, details line, without the (i)) on the grey, then UIKit's grouped
// table of the time in the reference's colours: «Статус» (the bio), «День рождения» and «Телефон», the «КОНТАКТЫ» block
// (the business address, the username) and the gifts' header ("5 подарков"), which opens Telegram's gifts. Only what
// Telegram knows is shown: a row without a value is left out, and a block without rows. A long press on a row copies
// its value, with Telegram's toast. The screen follows the page's data (ProfileData2k17), so that it changes with the
// page. A bot's has «бот» (or its users) under its name and «Описание» (its short description, else its description)
// where a person's has «Статус». Metrics and colours are Tokens2k17.Profile.Details' (the header's Tokens2k17.Profile.Header's, the bar's
// Tokens2k17.More's).
final class ProfileDetailsScreen2k17: ViewController {
    private let context: AccountContext
    private let data: ProfileData2k17
    private let openGifts: () -> Void

    private var presentationData: PresentationData
    private var strings: ProfileScreen2k17Strings
    /// The status's "заходил(а) 13 дек в 19:08".
    private var dateFormatter: NotificationsDateFormatter2k17
    private var state: ProfilePage2k17State
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?
    /// Writes the status again from time to time: "online" ends, "сегодня" becomes "вчера" without any new data.
    private var statusTimer: SwiftSignalKit.Timer?

    private var contentView: ProfileDetailsScreen2k17ContentView?

    /// `data` is the page's (ProfileScreen2k17's), whose state this screen shows; `openGifts` opens the person's gifts,
    /// as the page's gifts counter does.
    init(context: AccountContext, data: ProfileData2k17, openGifts: @escaping () -> Void) {
        self.context = context
        self.data = data
        self.openGifts = openGifts
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
        self.state = data.currentState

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
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder || previous.dateTimeFormat != presentationData.dateTimeFormat {
                self.strings = ProfileScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                self.dateFormatter = NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat)
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = profileDetailsScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData, strings: self.strings)
                self.updateContent()
            }
        })
        self.stateDisposable = (data.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            self.state = state
            self.updateContent()
        })

        let statusTimer = SwiftSignalKit.Timer(timeout: profileDetailsScreen2k17StatusInterval, repeat: true, completion: { [weak self] in
            self?.updateContent()
        }, queue: Queue.mainQueue())
        self.statusTimer = statusTimer
        statusTimer.start()
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
        self.statusTimer?.invalidate()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = profileDetailsScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = ProfileDetailsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, content: self.makeContent(), backPressed: { [weak self] in
            self?.dismiss()
        }, giftsPressed: { [weak self] in
            self?.openGifts()
        }, copyRequested: { [weak self] value, copiedText in
            self?.copyToPasteboard(value: value, copiedText: copiedText)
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

    private func updateContent() {
        guard let contentView = self.contentView else {
            return
        }
        contentView.update(content: self.makeContent())
    }

    /// A row's value in the pasteboard, and Telegram's toast saying so.
    private func copyToPasteboard(value: String, copiedText: String) {
        UIPasteboard.general.string = value
        self.present(UndoOverlayController(presentationData: self.presentationData, content: .copy(text: copiedText), elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }

    // MARK: - The content

    /// What the screen shows for the current state: nothing under the bar until the person is known.
    private func makeContent() -> ProfileDetails2k17Content {
        let state = self.state
        let strings = self.strings
        let telegramStrings = self.presentationData.strings
        guard let peer = state.peer else {
            return ProfileDetails2k17Content(title: "", header: nil, sections: [])
        }

        let now = Int32(Date().timeIntervalSince1970)
        var username: String?
        if let addressName = peer.addressName, !addressName.isEmpty {
            username = addressName
        }
        let bot = profileScreen2k17Bot(peer)
        let header = ProfileHeaderTop2k17Model(
            peer: peer,
            name: peer.displayTitle(strings: telegramStrings, displayOrder: self.presentationData.nameDisplayOrder),
            status: bot.map { strings.botStatus(subscriberCount: $0.subscriberCount) } ?? strings.status(presence: state.presence, isMyProfile: self.data.isMyProfile, dateFormatter: self.dateFormatter, now: now),
            showsDevice: bot == nil && self.showsDevice(presence: state.presence, now: now),
            details: strings.details(birthday: state.birthday, businessAddress: state.businessAddress, username: username)
        )

        var sections: [ProfileDetails2k17Section] = []

        // «Статус»: the bio, in a block of its own, as the reference's status. A bot's «Описание»: its short
        // description (Telegram's profile shows it), else what its empty chat says about it.
        if bot != nil {
            if let description = state.about ?? state.botDescription {
                sections.append(ProfileDetails2k17Section(title: nil, rows: [
                    ProfileDetails2k17Row(kind: .info(title: strings.detailsDescription), value: description, copiedText: telegramStrings.Conversation_TextCopied)
                ]))
            }
        } else if let about = state.about, !about.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sections.append(ProfileDetails2k17Section(title: nil, rows: [
                ProfileDetails2k17Row(kind: .info(title: strings.detailsStatus), value: about, copiedText: telegramStrings.Conversation_TextCopied)
            ]))
        }

        // The personal block, where the reference had «День рождения» and «Место работы»: the birthday and the phone
        // number.
        var personalRows: [ProfileDetails2k17Row] = []
        if let birthday = state.birthday {
            personalRows.append(ProfileDetails2k17Row(kind: .info(title: strings.detailsBirthday), value: strings.birthday(birthday), copiedText: telegramStrings.Conversation_TextCopied))
        }
        if case let .user(user) = peer, let phone = user.phone, !phone.isEmpty {
            personalRows.append(ProfileDetails2k17Row(kind: .info(title: strings.detailsPhone), value: formatPhoneNumber(context: self.context, number: phone), copiedText: telegramStrings.Conversation_PhoneCopied))
        }
        if !personalRows.isEmpty {
            sections.append(ProfileDetails2k17Section(title: nil, rows: personalRows))
        }

        // «КОНТАКТЫ»: the house before the city (a business account's address, the only one Telegram knows of), the "@"
        // before the username, where the reference had its own logo before the short name.
        var contactRows: [ProfileDetails2k17Row] = []
        if let businessAddress = state.businessAddress, !businessAddress.isEmpty {
            contactRows.append(ProfileDetails2k17Row(kind: .contact(icon: .house), value: businessAddress, copiedText: telegramStrings.Conversation_TextCopied))
        }
        if let username {
            contactRows.append(ProfileDetails2k17Row(kind: .contact(icon: .at), value: "@" + username, copiedText: telegramStrings.Conversation_UsernameCopied))
        }
        if !contactRows.isEmpty {
            sections.append(ProfileDetails2k17Section(title: strings.detailsContacts, rows: contactRows))
        }

        // The gifts' header alone: Telegram's gifts are not pictures this screen could draw as the reference's emoji.
        if let giftsCount = state.giftsCount, giftsCount > 0 {
            sections.append(ProfileDetails2k17Section(title: nil, rows: [
                ProfileDetails2k17Row(kind: .gifts, value: strings.giftsTitle(count: Int(giftsCount)), copiedText: nil)
            ]))
        }

        return ProfileDetails2k17Content(title: peer.compactDisplayTitle, header: header, sections: sections)
    }

    /// The phone after the status, which the reference drew for someone using its phone app: Telegram does not say
    /// which device a person uses, so it is drawn with a status of a known time (the account's own "online", someone
    /// online now or last seen at a time), not with the vague ones ("недавно", "давно").
    private func showsDevice(presence: EnginePeer.Presence?, now: Int32) -> Bool {
        if self.data.isMyProfile {
            return true
        }
        guard let presence else {
            return false
        }
        switch relativeUserPresenceStatus(presence, relativeTo: now) {
        case .online, .lastSeen:
            return true
        case .recently, .lastWeek, .lastMonth, .offline:
            return false
        }
    }
}

/// How often the status is written again, in seconds: as often as the page does it.
private let profileDetailsScreen2k17StatusInterval: Double = 30.0

/// The gifts block's height with its header alone (the reference's block, Tokens2k17.Profile.Details.giftsHeight, has a
/// row of gifts under it): as far below the chevron's centre as the block's top is above it, so that the chevron is
/// centred in it and the title is where the reference has it.
private let profileDetailsScreen2k17GiftsHeaderHeight: CGFloat = Tokens2k17.Profile.Details.giftsChevronCenterY * 2.0

/// A row of the details screen.
private struct ProfileDetails2k17Row {
    enum Kind {
        /// A two-line row: the grey title over the value («Статус», «День рождения», «Телефон»).
        case info(title: String)
        /// A one-line row of «КОНТАКТЫ»: the glyph, then the value.
        case contact(icon: ProfileIcon2k17)
        /// The gifts' header: the grey title ("5 подарков", the value) and the chevron; a tap opens the gifts.
        case gifts
    }

    let kind: Kind
    let value: String
    /// The toast's text after a long press copied the value; nil when the row is not copied (the gifts' header).
    let copiedText: String?
}

/// A block of rows, with a title over it on the grey («КОНТАКТЫ»).
private struct ProfileDetails2k17Section {
    /// In capitals already.
    let title: String?
    let rows: [ProfileDetails2k17Row]
}

/// What the screen shows.
private struct ProfileDetails2k17Content {
    /// The bar's title: the person's first name.
    let title: String
    /// Nil until the person is known.
    let header: ProfileHeaderTop2k17Model?
    let sections: [ProfileDetails2k17Section]
}

/// The screen's content: the bar over the list, which scrolls below it (the header with it). Laid out across the full
/// width; the rows' content keeps within the safe insets.
private final class ProfileDetailsScreen2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: ProfileScreen2k17Strings
    /// The page's colours: the bar's (More's), the header's and the pressed row's.
    private var colors: Tokens2k17.Profile.Colors
    private var detailsColors: Tokens2k17.Profile.Details.Colors
    private var content: ProfileDetails2k17Content
    private var currentLayout: ContainerViewLayout?

    private let giftsPressed: () -> Void
    private let copyRequested: (String, String) -> Void

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let scrollView: MoreScreen2k17ScrollView
    private let headerView: ProfileHeaderTop2k17View
    private var sectionViews: [ProfileDetailsSection2k17View] = []

    init(context: AccountContext, presentationData: PresentationData, strings: ProfileScreen2k17Strings, content: ProfileDetails2k17Content, backPressed: @escaping () -> Void, giftsPressed: @escaping () -> Void, copyRequested: @escaping (String, String) -> Void) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.detailsColors = profileDetailsScreen2k17Colors(theme: presentationData.theme)
        self.content = content
        self.giftsPressed = giftsPressed
        self.copyRequested = copyRequested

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

        self.headerView = ProfileHeaderTop2k17View(context: context)

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.scrollView.addSubview(self.headerView)

        self.updateSections()
        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData, strings: ProfileScreen2k17Strings) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.detailsColors = profileDetailsScreen2k17Colors(theme: presentationData.theme)
        self.updateColors()
        self.updateSections()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(content: ProfileDetails2k17Content) {
        self.content = content
        self.titleLabel.text = content.title
        self.updateSections()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func scrollToTop() {
        self.scrollView.setContentOffset(CGPoint(), animated: true)
    }

    /// A section view for each section: they are reused in their order, added or removed to match the sections' number,
    /// and each shows its section.
    private func updateSections() {
        while self.sectionViews.count < self.content.sections.count {
            let sectionView = ProfileDetailsSection2k17View()
            sectionView.rowPressed = { [weak self] row in
                guard let self else {
                    return
                }
                if case .gifts = row.kind {
                    self.giftsPressed()
                }
            }
            sectionView.rowLongPressed = { [weak self] row in
                guard let self, let copiedText = row.copiedText else {
                    return
                }
                self.copyRequested(row.value, copiedText)
            }
            self.scrollView.addSubview(sectionView)
            self.sectionViews.append(sectionView)
        }
        while self.sectionViews.count > self.content.sections.count {
            self.sectionViews.removeLast().removeFromSuperview()
        }
        let copyActionTitle = self.presentationData.strings.Conversation_ContextMenuCopy
        for (sectionView, section) in zip(self.sectionViews, self.content.sections) {
            sectionView.update(section: section, colors: self.detailsColors, highlightedColor: self.colors.itemHighlightedBackground, copyActionTitle: copyActionTitle)
        }
    }

    /// Colours, texts and images for the current presentation data.
    private func updateColors() {
        let barColors = self.colors.more
        self.barView.backgroundColor = barColors.barBackground
        self.titleLabel.textColor = barColors.barForeground
        self.titleLabel.text = self.content.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: barColors.barForeground), accessibilityLabel: self.strings.back)
        // The list's own background, the screen's grey (under the header too): a drag that starts between the blocks
        // scrolls the list too, since a layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27
        // windows and touch delivery").
        self.scrollView.backgroundColor = self.detailsColors.background
        self.scrollView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
    }

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        // The bar, the status bar's area above it in the bar's colour: the More tab's, as on the page.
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

        // The header on the grey, the first block's top hairline right under it.
        let headerHeight = Tokens2k17.Profile.Details.headerHeight
        if let header = self.content.header {
            self.headerView.isHidden = false
            self.headerView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: headerHeight)
            self.headerView.update(model: header, showsInfoButton: false, colors: self.colors, theme: self.presentationData.theme, leftInset: leftInset, rightInset: rightInset)
        } else {
            self.headerView.isHidden = true
        }
        var contentHeight = headerHeight

        for (index, sectionView) in self.sectionViews.enumerated() {
            let section = self.content.sections[index]
            let gap = ProfileDetailsSection2k17View.gapAbove(section: section, isFirst: index == 0)
            let blockHeight = ProfileDetailsSection2k17View.blockHeight(section: section, width: size.width, leftInset: leftInset, rightInset: rightInset)
            sectionView.frame = CGRect(x: 0.0, y: contentHeight, width: size.width, height: gap + blockHeight)
            sectionView.updateLayout(gapAbove: gap, leftInset: leftInset, rightInset: rightInset)
            contentHeight += gap + blockHeight
        }
        // The grouped table's space under its last block.
        if !self.sectionViews.isEmpty {
            contentHeight += Tokens2k17.Profile.Details.blockGap
        }

        self.scrollView.updateContentSize(CGSize(width: size.width, height: contentHeight))
    }
}

/// A section: the grey above its block (with the section's title in it, if any) and the white block of rows, with
/// hairlines along the block's top and bottom edges, inside it.
private final class ProfileDetailsSection2k17View: UIView {
    private let titleLabel: UILabel
    private let blockView: UIView
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView
    private var rowViews: [ProfileDetailsRow2k17View] = []
    private var section: ProfileDetails2k17Section?

    /// A tap on a row, and a long press on one (to copy it).
    var rowPressed: ((ProfileDetails2k17Row) -> Void)?
    var rowLongPressed: ((ProfileDetails2k17Row) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Details.sectionTitleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header
        // Only the rows take touches: a touch on the grey is the list's, and scrolls it.
        self.titleLabel.isUserInteractionEnabled = false

        self.blockView = UIView()

        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.blockView)
        self.blockView.addSubview(self.topSeparatorView)
        self.blockView.addSubview(self.bottomSeparatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The grey above the block: none for the first block, whose top hairline is the header's bottom; the titled gap over
    /// a block with a title; the gap between two blocks otherwise.
    static func gapAbove(section: ProfileDetails2k17Section, isFirst: Bool) -> CGFloat {
        if section.title != nil {
            return Tokens2k17.Profile.Details.titledGap
        }
        return isFirst ? 0.0 : Tokens2k17.Profile.Details.blockGap
    }

    /// The block's height: its rows'.
    static func blockHeight(section: ProfileDetails2k17Section, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        var height: CGFloat = 0.0
        for row in section.rows {
            height += ProfileDetailsRow2k17View.height(row: row, width: width, leftInset: leftInset, rightInset: rightInset)
        }
        return height
    }

    func update(section: ProfileDetails2k17Section, colors: Tokens2k17.Profile.Details.Colors, highlightedColor: UIColor, copyActionTitle: String) {
        self.section = section

        while self.rowViews.count < section.rows.count {
            let rowView = ProfileDetailsRow2k17View()
            rowView.pressed = { [weak self] row in
                self?.rowPressed?(row)
            }
            rowView.longPressed = { [weak self] row in
                self?.rowLongPressed?(row)
            }
            // Under the block's hairlines.
            self.blockView.insertSubview(rowView, belowSubview: self.topSeparatorView)
            self.rowViews.append(rowView)
        }
        while self.rowViews.count > section.rows.count {
            self.rowViews.removeLast().removeFromSuperview()
        }
        for (rowView, row) in zip(self.rowViews, section.rows) {
            rowView.update(row: row, colors: colors, highlightedColor: highlightedColor, copyActionTitle: copyActionTitle)
        }

        self.titleLabel.text = section.title
        self.titleLabel.textColor = colors.sectionTitle
        self.titleLabel.isHidden = section.title == nil
        self.blockView.backgroundColor = colors.blockBackground
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
    }

    /// Lays the section out in its current bounds, the block `gapAbove` under its top; its content keeps `leftInset`
    /// and `rightInset` from its edges.
    func updateLayout(gapAbove: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        let width = self.bounds.width
        let blockHeight = max(0.0, self.bounds.height - gapAbove)

        if !self.titleLabel.isHidden {
            let titleLeft = Tokens2k17.Profile.Details.sectionTitleLeft
            self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Details.sectionTitleFont, x: leftInset + titleLeft, baseline: gapAbove - Tokens2k17.Profile.Details.sectionTitleAboveBlock, maxX: width - rightInset - titleLeft)
        }

        self.blockView.frame = CGRect(x: 0.0, y: gapAbove, width: width, height: blockHeight)
        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: blockHeight - UIScreenPixel, width: width, height: UIScreenPixel)

        var y: CGFloat = 0.0
        for (index, rowView) in self.rowViews.enumerated() {
            guard let row = rowView.row else {
                continue
            }
            let height = ProfileDetailsRow2k17View.height(row: row, width: width, leftInset: leftInset, rightInset: rightInset)
            rowView.frame = CGRect(x: 0.0, y: y, width: width, height: height)
            // The block's own bottom hairline, across its full width, is along the last row's bottom edge.
            rowView.updateLayout(leftInset: leftInset, rightInset: rightInset, hasSeparator: index != self.rowViews.count - 1)
            y += height
        }
    }
}

/// A row: the grey title over the value («Статус»), the glyph and the value («КОНТАКТЫ»), or the gifts' grey title and
/// chevron. The hairline under it runs from its text's left edge to the row's right edge. A long press copies the value
/// (the row is grey while the finger stays); the gifts' header is grey while pressed and opens the gifts on a tap.
private final class ProfileDetailsRow2k17View: UIControl {
    private let titleLabel: UILabel
    private let valueLabel: UILabel
    /// The contact's glyph, or the gifts' chevron.
    private let iconView: UIImageView
    private let separatorView: UIView
    private let longPressRecognizer: UILongPressGestureRecognizer

    /// The row shown; nil before the first update.
    private(set) var row: ProfileDetails2k17Row?
    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.Profile.Details.Colors?
    private var highlightedColor: UIColor?
    /// A long press is on the row: it stays grey until the finger lifts.
    private var isLongPressing = false

    var pressed: ((ProfileDetails2k17Row) -> Void)?
    var longPressed: ((ProfileDetails2k17Row) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.valueLabel = UILabel()
        self.valueLabel.font = Tokens2k17.Profile.Details.infoValueFont
        self.valueLabel.isUserInteractionEnabled = false

        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        self.longPressRecognizer = UILongPressGestureRecognizer(target: nil, action: nil)

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.valueLabel)
        self.addSubview(self.iconView)
        self.addSubview(self.separatorView)

        // It draws its own background (the block's colour), so that all of it gets touches: a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.isAccessibilityElement = true
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)

        self.longPressRecognizer.addTarget(self, action: #selector(self.longPressGesture(_:)))
        self.addGestureRecognizer(self.longPressRecognizer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A row that does something on a tap: the gifts' header.
    private var isTappable: Bool {
        if let row = self.row, case .gifts = row.kind {
            return true
        }
        return false
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // Only a row that does something on a tap is grey under the finger: grey at once, the grey fades when it
            // lifts.
            if self.isTappable {
                self.updateBackground(animated: !self.isHighlighted)
            }
        }
    }

    /// The block's colour, grey while pressed or long-pressed.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors, let highlightedColor = self.highlightedColor else {
            return
        }
        let isGrey = (self.isHighlighted && self.isTappable) || self.isLongPressing
        let color = isGrey ? highlightedColor : colors.blockBackground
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
        if let row = self.row, self.isTappable {
            self.pressed?(row)
        }
    }

    @objc private func longPressGesture(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            self.isLongPressing = true
            self.updateBackground(animated: false)
            if let row = self.row {
                self.longPressed?(row)
            }
        case .ended, .cancelled, .failed:
            if self.isLongPressing {
                self.isLongPressing = false
                self.updateBackground(animated: true)
            }
        default:
            break
        }
    }

    /// The row's height for a list `width` wide: a two-line row grows by the lines its value wraps onto (a long bio).
    static func height(row: ProfileDetails2k17Row, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        switch row.kind {
        case .info:
            let font = Tokens2k17.Profile.Details.infoValueFont
            let valueHeight = ProfileDetailsRow2k17View.infoValueHeight(value: row.value, width: ProfileDetailsRow2k17View.infoTextWidth(width: width, leftInset: leftInset, rightInset: rightInset))
            return Tokens2k17.Profile.Details.infoRowHeight + max(0.0, valueHeight - ceil(font.lineHeight))
        case .contact:
            return Tokens2k17.Profile.Details.contactRowHeight
        case .gifts:
            return profileDetailsScreen2k17GiftsHeaderHeight
        }
    }

    /// A two-line row's text width: from textLeft to as far from the right edge.
    private static func infoTextWidth(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        return max(1.0, width - leftInset - rightInset - Tokens2k17.Profile.Details.textLeft * 2.0)
    }

    /// The value's height in a two-line row, all its lines, rounded up; one line's at least.
    private static func infoValueHeight(value: String, width: CGFloat) -> CGFloat {
        let font = Tokens2k17.Profile.Details.infoValueFont
        let rect = (value as NSString).boundingRect(with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], attributes: [.font: font], context: nil)
        return max(ceil(font.lineHeight), ceil(rect.height))
    }

    func update(row: ProfileDetails2k17Row, colors: Tokens2k17.Profile.Details.Colors, highlightedColor: UIColor, copyActionTitle: String) {
        self.row = row
        self.colors = colors
        self.highlightedColor = highlightedColor

        switch row.kind {
        case let .info(title):
            self.titleLabel.isHidden = false
            self.titleLabel.text = title
            self.titleLabel.font = Tokens2k17.Profile.Details.infoTitleFont
            self.titleLabel.textColor = colors.title
            self.valueLabel.isHidden = false
            self.valueLabel.text = row.value
            self.valueLabel.textColor = colors.value
            // A long bio wraps; the row grows with it.
            self.valueLabel.numberOfLines = 0
            self.valueLabel.lineBreakMode = .byWordWrapping
            self.iconView.isHidden = true
            self.iconView.image = nil
            self.accessibilityLabel = title
            self.accessibilityValue = row.value
            self.accessibilityTraits = .staticText
        case let .contact(icon):
            self.titleLabel.isHidden = true
            self.titleLabel.text = nil
            self.valueLabel.isHidden = false
            self.valueLabel.text = row.value
            self.valueLabel.textColor = colors.value
            self.valueLabel.numberOfLines = 1
            self.valueLabel.lineBreakMode = .byTruncatingTail
            self.iconView.isHidden = false
            self.iconView.image = icon.image(color: colors.glyph)
            self.accessibilityLabel = row.value
            self.accessibilityValue = nil
            self.accessibilityTraits = .staticText
        case .gifts:
            self.titleLabel.isHidden = false
            self.titleLabel.text = row.value
            self.titleLabel.font = Tokens2k17.Profile.Details.giftsTitleFont
            self.titleLabel.textColor = colors.giftsTitle
            self.valueLabel.isHidden = true
            self.valueLabel.text = nil
            self.iconView.isHidden = false
            self.iconView.image = MoreIcon2k17.chevron.image(color: colors.giftsChevron)
            self.accessibilityLabel = row.value
            self.accessibilityValue = nil
            self.accessibilityTraits = .button
        }

        // A long press copies the value; VoiceOver offers the same as an action.
        let copies = row.copiedText != nil
        self.longPressRecognizer.isEnabled = copies
        if copies {
            self.accessibilityCustomActions = [UIAccessibilityCustomAction(name: copyActionTitle, actionHandler: { [weak self] _ in
                guard let self, let row = self.row else {
                    return false
                }
                self.longPressed?(row)
                return true
            })]
        } else {
            self.accessibilityCustomActions = nil
        }

        self.separatorView.backgroundColor = colors.separator
        self.updateBackground(animated: false)
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the hairline
    /// under it runs to its right edge.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat, hasSeparator: Bool) {
        guard let row = self.row else {
            return
        }
        let size = self.bounds.size
        let details = Tokens2k17.Profile.Details.self

        let separatorX: CGFloat
        switch row.kind {
        case .info:
            let textX = leftInset + details.textLeft
            let textWidth = ProfileDetailsRow2k17View.infoTextWidth(width: size.width, leftInset: leftInset, rightInset: rightInset)
            self.titleLabel.frame = moreScreen2k17TextFrame(font: details.infoTitleFont, x: textX, baseline: details.infoTitleBaseline, maxX: textX + textWidth)
            // The value's first line on its baseline, the others under it.
            let valueLineFrame = moreScreen2k17TextFrame(font: details.infoValueFont, x: textX, baseline: details.infoValueBaseline, maxX: textX + textWidth)
            let valueHeight = ProfileDetailsRow2k17View.infoValueHeight(value: row.value, width: textWidth)
            self.valueLabel.frame = CGRect(x: textX, y: valueLineFrame.minY, width: textWidth, height: valueHeight)
            separatorX = textX
        case .contact:
            let glyphSize = ProfileIcon2k17.squareSize
            self.iconView.frame = CGRect(x: leftInset + details.contactGlyphLeft, y: floorToScreenPixels((size.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
            // The value (Regular 17, as a two-line row's) stops as far from the right edge as a two-line row's text.
            let textX = leftInset + details.contactTextLeft
            self.valueLabel.frame = moreScreen2k17TextFrame(font: details.infoValueFont, x: textX, baseline: details.contactTextBaseline, maxX: size.width - rightInset - details.textLeft)
            separatorX = leftInset + details.contactSeparatorLeft
        case .gifts:
            // More's chevron, its apex where the reference has the header's.
            let chevronSize = Tokens2k17.More.chevronSize
            let chevronApex = Tokens2k17.More.chevronApex
            let apexX = size.width - rightInset - details.giftsChevronApexRightInset
            let chevronFrame = CGRect(x: moreScreen2k17Round(apexX - chevronApex.x), y: moreScreen2k17Round(details.giftsChevronCenterY - chevronApex.y), width: chevronSize.width, height: chevronSize.height)
            self.iconView.frame = chevronFrame
            let textX = leftInset + details.giftsTitleLeft
            self.titleLabel.frame = moreScreen2k17TextFrame(font: details.giftsTitleFont, x: textX, baseline: details.giftsTitleBaseline, maxX: chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing)
            separatorX = textX
        }

        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        self.separatorView.isHidden = !hasSeparator
    }
}
