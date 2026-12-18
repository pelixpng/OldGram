import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import UndoUI

// OldGram: the details screen of a channel's 2к17 page, which the header's (i) pushes (ChannelScreen2k17): the
// reference app's GroupInfoController of March 2018 (the reference notes, §8, 10-info). Under More's blue bar (the back
// chevron and the channel's title; the reference's "•••" is left out, the page has that menu) the header's top part
// again (ChannelHeaderTop2k17View: avatar on the right, name and category on the left, without the (i)) on the grey,
// then UIKit's grouped table of the time in the reference's colours: «Описание» (the channel's description), the
// username rows («@name», the "@" where the reference had its logo before the short name), and an admin's
// «Пригласительная ссылка». Only what Telegram knows is shown: a row without a value is left out, and a block without
// rows. A long press on a row copies its value, with Telegram's toast. The screen follows the page's data
// (ChannelData2k17), so that it changes with the page. It is the person's details screen (ProfileDetailsScreen2k17) for
// a channel: the same table, rows and bar, copied here rather than shared, with the community's two-line rows
// (Tokens2k17.Channel.Details: a 16 pt value in a 61 pt row) and the reference's 12 pt of grey between the header and
// the first block.
final class ChannelDetailsScreen2k17: ViewController {
    private let context: AccountContext
    private let data: ChannelData2k17

    private var presentationData: PresentationData
    private var strings: ChannelScreen2k17Strings
    private var state: ChannelPage2k17State
    private var presentationDataDisposable: Disposable?
    private var stateDisposable: Disposable?

    private var contentView: ChannelDetailsScreen2k17ContentView?

    /// `data` is the page's (ChannelScreen2k17's), whose state this screen shows.
    init(context: AccountContext, data: ChannelData2k17) {
        self.context = context
        self.data = data
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = ChannelScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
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
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder {
                self.strings = ChannelScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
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
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.stateDisposable?.dispose()
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = profileDetailsScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = ChannelDetailsScreen2k17ContentView(context: self.context, presentationData: self.presentationData, strings: self.strings, content: self.makeContent(), backPressed: { [weak self] in
            self?.dismiss()
        }, copyRequested: { [weak self] row in
            self?.copyToPasteboard(row: row)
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

    /// A row's value in the pasteboard, and Telegram's toast saying so (its link toast for a link).
    private func copyToPasteboard(row: ChannelDetails2k17Row) {
        guard let copiedText = row.copiedText else {
            return
        }
        UIPasteboard.general.string = row.value
        let content: UndoOverlayContent = row.isLink ? .linkCopied(title: nil, text: copiedText) : .copy(text: copiedText)
        self.present(UndoOverlayController(presentationData: self.presentationData, content: content, elevatedLayout: false, animateInAsReplacement: false, action: { _ in
            return false
        }), in: .current)
    }

    // MARK: - The content

    /// What the screen shows for the current state: nothing under the bar until the channel is known.
    private func makeContent() -> ChannelDetails2k17Content {
        let state = self.state
        let strings = self.strings
        let telegramStrings = self.presentationData.strings
        guard let peer = state.peer else {
            return ChannelDetails2k17Content(title: "", header: nil, sections: [])
        }

        let isPublic = !(peer.addressName ?? "").isEmpty
        let header = ChannelHeaderTop2k17Model(
            peer: peer,
            name: peer.displayTitle(strings: telegramStrings, displayOrder: self.presentationData.nameDisplayOrder),
            category: isPublic ? strings.publicChannel : strings.privateChannel,
            isVerified: peer.isVerified
        )

        var sections: [ChannelDetails2k17Section] = []

        // «Описание»: the description, in a block of its own, as the reference's.
        if let about = state.about, !about.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sections.append(ChannelDetails2k17Section(rows: [
                ChannelDetails2k17Row(kind: .info(title: strings.detailsDescription), value: about, copiedText: telegramStrings.Conversation_TextCopied, isLink: false)
            ]))
        }

        // The usernames, the primary one first, each «@name» after the "@" where the reference had its logo before the
        // short name («club178»): its link is t.me/<name>.
        let usernameRows = state.usernames.filter({ !$0.isEmpty }).map { username in
            return ChannelDetails2k17Row(kind: .contact(icon: .at), value: "@" + username, copiedText: telegramStrings.Conversation_UsernameCopied, isLink: false)
        }
        if !usernameRows.isEmpty {
            sections.append(ChannelDetails2k17Section(rows: usernameRows))
        }

        // An admin's invite link (managed in Telegram's profile: «Профиль Telegram»).
        if state.isAdmin, let inviteLink = state.inviteLink, !inviteLink.isEmpty {
            sections.append(ChannelDetails2k17Section(rows: [
                ChannelDetails2k17Row(kind: .info(title: strings.detailsInviteLink), value: inviteLink, copiedText: telegramStrings.Conversation_LinkCopied, isLink: true)
            ]))
        }

        return ChannelDetails2k17Content(title: peer.compactDisplayTitle, header: header, sections: sections)
    }
}

/// A row of the details screen.
private struct ChannelDetails2k17Row {
    enum Kind {
        /// A two-line row: the grey title over the value («Описание», «Пригласительная ссылка»).
        case info(title: String)
        /// A one-line row: the glyph, then the value (a username).
        case contact(icon: ProfileIcon2k17)
    }

    let kind: Kind
    let value: String
    /// The toast's text after a long press copied the value; nil when the row is not copied.
    let copiedText: String?
    /// The value is a link: Telegram's link toast.
    let isLink: Bool
}

/// A block of rows.
private struct ChannelDetails2k17Section {
    let rows: [ChannelDetails2k17Row]
}

/// What the screen shows.
private struct ChannelDetails2k17Content {
    /// The bar's title: the channel's title.
    let title: String
    /// Nil until the channel is known.
    let header: ChannelHeaderTop2k17Model?
    let sections: [ChannelDetails2k17Section]
}

/// The screen's content: the bar over the list, which scrolls below it (the header with it). Laid out across the full
/// width; the rows' content keeps within the safe insets.
private final class ChannelDetailsScreen2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var strings: ChannelScreen2k17Strings
    /// The page's colours: the bar's (More's), the header's and the pressed row's.
    private var colors: Tokens2k17.Profile.Colors
    private var detailsColors: Tokens2k17.Profile.Details.Colors
    private var content: ChannelDetails2k17Content
    private var currentLayout: ContainerViewLayout?

    private let copyRequested: (ChannelDetails2k17Row) -> Void

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let scrollView: MoreScreen2k17ScrollView
    private let headerView: ChannelHeaderTop2k17View
    private var sectionViews: [ChannelDetailsSection2k17View] = []

    init(context: AccountContext, presentationData: PresentationData, strings: ChannelScreen2k17Strings, content: ChannelDetails2k17Content, backPressed: @escaping () -> Void, copyRequested: @escaping (ChannelDetails2k17Row) -> Void) {
        self.presentationData = presentationData
        self.strings = strings
        self.colors = profileScreen2k17Colors(theme: presentationData.theme)
        self.detailsColors = profileDetailsScreen2k17Colors(theme: presentationData.theme)
        self.content = content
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

        self.headerView = ChannelHeaderTop2k17View(context: context)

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

    func update(presentationData: PresentationData, strings: ChannelScreen2k17Strings) {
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

    func update(content: ChannelDetails2k17Content) {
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
            let sectionView = ChannelDetailsSection2k17View()
            sectionView.rowLongPressed = { [weak self] row in
                guard let self else {
                    return
                }
                self.copyRequested(row)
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

        // The header on the grey (the reference's ProfileView, 97 tall, in the 113 above the table's first section).
        let headerHeight = Tokens2k17.Profile.Details.headerHeight
        if let header = self.content.header {
            self.headerView.isHidden = false
            self.headerView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: headerHeight)
            self.headerView.update(model: header, showsInfoButton: false, colors: self.colors, theme: self.presentationData.theme, leftInset: leftInset, rightInset: rightInset)
        } else {
            self.headerView.isHidden = true
        }
        var contentHeight = headerHeight

        // Each block blockGap under the one above it, the first too (the reference: the header's 113, a 12 pt section
        // header, the «Описание» block at 125).
        for (index, sectionView) in self.sectionViews.enumerated() {
            let section = self.content.sections[index]
            let gap = Tokens2k17.Profile.Details.blockGap
            let blockHeight = ChannelDetailsSection2k17View.blockHeight(section: section, width: size.width, leftInset: leftInset, rightInset: rightInset)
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

/// A section: the grey above its block and the white block of rows, with hairlines along the block's top and bottom
/// edges, inside it.
private final class ChannelDetailsSection2k17View: UIView {
    private let blockView: UIView
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView
    private var rowViews: [ChannelDetailsRow2k17View] = []

    /// A long press on a row (to copy it).
    var rowLongPressed: ((ChannelDetails2k17Row) -> Void)?

    override init(frame: CGRect) {
        self.blockView = UIView()

        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Only the rows take touches: a touch on the grey is the list's, and scrolls it.
        self.addSubview(self.blockView)
        self.blockView.addSubview(self.topSeparatorView)
        self.blockView.addSubview(self.bottomSeparatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The block's height: its rows'.
    static func blockHeight(section: ChannelDetails2k17Section, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        var height: CGFloat = 0.0
        for row in section.rows {
            height += ChannelDetailsRow2k17View.height(row: row, width: width, leftInset: leftInset, rightInset: rightInset)
        }
        return height
    }

    func update(section: ChannelDetails2k17Section, colors: Tokens2k17.Profile.Details.Colors, highlightedColor: UIColor, copyActionTitle: String) {
        while self.rowViews.count < section.rows.count {
            let rowView = ChannelDetailsRow2k17View()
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

        self.blockView.backgroundColor = colors.blockBackground
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
    }

    /// Lays the section out in its current bounds, the block `gapAbove` under its top; its content keeps `leftInset`
    /// and `rightInset` from its edges.
    func updateLayout(gapAbove: CGFloat, leftInset: CGFloat, rightInset: CGFloat) {
        let width = self.bounds.width
        let blockHeight = max(0.0, self.bounds.height - gapAbove)

        self.blockView.frame = CGRect(x: 0.0, y: gapAbove, width: width, height: blockHeight)
        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: blockHeight - UIScreenPixel, width: width, height: UIScreenPixel)

        var y: CGFloat = 0.0
        for (index, rowView) in self.rowViews.enumerated() {
            guard let row = rowView.row else {
                continue
            }
            let height = ChannelDetailsRow2k17View.height(row: row, width: width, leftInset: leftInset, rightInset: rightInset)
            rowView.frame = CGRect(x: 0.0, y: y, width: width, height: height)
            // The block's own bottom hairline, across its full width, is along the last row's bottom edge.
            rowView.updateLayout(leftInset: leftInset, rightInset: rightInset, hasSeparator: index != self.rowViews.count - 1)
            y += height
        }
    }
}

/// A row: the grey title over the value («Описание»), or the glyph and the value (a username). The hairline under it
/// runs from its text's left edge to the row's right edge. A long press copies the value (the row is grey while the
/// finger stays); a tap does nothing, as on the reference's screen.
private final class ChannelDetailsRow2k17View: UIView {
    private let titleLabel: UILabel
    private let valueLabel: UILabel
    /// The contact's glyph.
    private let iconView: UIImageView
    private let separatorView: UIView
    private let longPressRecognizer: UILongPressGestureRecognizer

    /// The row shown; nil before the first update.
    private(set) var row: ChannelDetails2k17Row?
    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.Profile.Details.Colors?
    private var highlightedColor: UIColor?
    /// A long press is on the row: it stays grey until the finger lifts.
    private var isLongPressing = false

    var longPressed: ((ChannelDetails2k17Row) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Details.infoTitleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.valueLabel = UILabel()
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
        self.accessibilityTraits = .staticText

        self.longPressRecognizer.addTarget(self, action: #selector(self.longPressGesture(_:)))
        self.addGestureRecognizer(self.longPressRecognizer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The block's colour, grey while long-pressed (the page's pressed row).
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors, let highlightedColor = self.highlightedColor else {
            return
        }
        let color = self.isLongPressing ? highlightedColor : colors.blockBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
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

    /// The row's height for a list `width` wide: a two-line row grows by the lines its value wraps onto (a long
    /// description).
    static func height(row: ChannelDetails2k17Row, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        switch row.kind {
        case .info:
            let font = Tokens2k17.Channel.Details.infoValueFont
            let valueHeight = ChannelDetailsRow2k17View.infoValueHeight(value: row.value, width: ChannelDetailsRow2k17View.infoTextWidth(width: width, leftInset: leftInset, rightInset: rightInset))
            return Tokens2k17.Channel.Details.infoRowHeight + max(0.0, valueHeight - ceil(font.lineHeight))
        case .contact:
            return Tokens2k17.Profile.Details.contactRowHeight
        }
    }

    /// A two-line row's text width: from textLeft to as far from the right edge.
    private static func infoTextWidth(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        return max(1.0, width - leftInset - rightInset - Tokens2k17.Profile.Details.textLeft * 2.0)
    }

    /// The value's height in a two-line row, all its lines, rounded up; one line's at least.
    private static func infoValueHeight(value: String, width: CGFloat) -> CGFloat {
        let font = Tokens2k17.Channel.Details.infoValueFont
        let rect = (value as NSString).boundingRect(with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], attributes: [.font: font], context: nil)
        return max(ceil(font.lineHeight), ceil(rect.height))
    }

    func update(row: ChannelDetails2k17Row, colors: Tokens2k17.Profile.Details.Colors, highlightedColor: UIColor, copyActionTitle: String) {
        self.row = row
        self.colors = colors
        self.highlightedColor = highlightedColor

        switch row.kind {
        case let .info(title):
            self.titleLabel.isHidden = false
            self.titleLabel.text = title
            self.titleLabel.textColor = colors.title
            self.valueLabel.text = row.value
            self.valueLabel.font = Tokens2k17.Channel.Details.infoValueFont
            self.valueLabel.textColor = colors.value
            // A long description wraps; the row grows with it.
            self.valueLabel.numberOfLines = 0
            self.valueLabel.lineBreakMode = .byWordWrapping
            self.iconView.isHidden = true
            self.iconView.image = nil
            self.accessibilityLabel = title
            self.accessibilityValue = row.value
        case let .contact(icon):
            self.titleLabel.isHidden = true
            self.titleLabel.text = nil
            self.valueLabel.text = row.value
            self.valueLabel.font = Tokens2k17.Profile.Details.infoValueFont
            self.valueLabel.textColor = colors.value
            self.valueLabel.numberOfLines = 1
            self.valueLabel.lineBreakMode = .byTruncatingTail
            self.iconView.isHidden = false
            self.iconView.image = icon.image(color: colors.glyph)
            self.accessibilityLabel = row.value
            self.accessibilityValue = nil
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
        self.setNeedsLayout()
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
            let textWidth = ChannelDetailsRow2k17View.infoTextWidth(width: size.width, leftInset: leftInset, rightInset: rightInset)
            self.titleLabel.frame = moreScreen2k17TextFrame(font: details.infoTitleFont, x: textX, baseline: details.infoTitleBaseline, maxX: textX + textWidth)
            // The value's first line on its baseline, the others under it.
            let valueFont = Tokens2k17.Channel.Details.infoValueFont
            let valueLineFrame = moreScreen2k17TextFrame(font: valueFont, x: textX, baseline: Tokens2k17.Channel.Details.infoValueBaseline, maxX: textX + textWidth)
            let valueHeight = ChannelDetailsRow2k17View.infoValueHeight(value: row.value, width: textWidth)
            self.valueLabel.frame = CGRect(x: textX, y: valueLineFrame.minY, width: textWidth, height: valueHeight)
            separatorX = textX
        case .contact:
            let glyphSize = ProfileIcon2k17.squareSize
            self.iconView.frame = CGRect(x: leftInset + details.contactGlyphLeft, y: floorToScreenPixels((size.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
            // The value (Regular 17, as the person's) stops as far from the right edge as a two-line row's text.
            let textX = leftInset + details.contactTextLeft
            self.valueLabel.frame = moreScreen2k17TextFrame(font: details.infoValueFont, x: textX, baseline: details.contactTextBaseline, maxX: size.width - rightInset - details.textLeft)
            separatorX = leftInset + details.contactSeparatorLeft
        }

        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        self.separatorView.isHidden = !hasSeparator
    }
}
