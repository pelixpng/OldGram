import Foundation
import UIKit
import Display
import TelegramPresentationData

// OldGram: the 2к17 settings' list (SettingsScreen2k17): the More tab's blue bar with a back chevron and the centred
// title, and under it, on the grouped background, blocks of rows. The main list («Настройки») is More's in every measure
// (a glyph, the title at 54 pt, 16 pt between the blocks); the lists it opens are UIKit's grouped tables of iOS 11 in
// the reference's colours (no glyphs, the title at 15 pt, grey headers in capitals and grey footers, UIKit's spacing;
// a row may have a picture before its title, as in the reference's «Уведомления», or a switch instead of the chevron,
// as in «Основные»).
// Every row but a switch row does something when tapped: it is grey while pressed. Metrics and colours are
// Tokens2k17.More's and Tokens2k17.Settings'.

/// The look of a settings list's rows and spacing.
enum SettingsList2k17Style {
    /// The main list: More's rows with a glyph, More's gaps; no headers or footers.
    case main
    /// The lists the main one opens: UIKit's grouped table of the time.
    case grouped
}

/// A row of a settings list.
struct SettingsList2k17Row {
    enum Kind {
        /// The title, a grey value after it if any, and the chevron.
        case disclosure
        /// The title alone, centred and red (the reference's «Выйти»).
        case destructive
        /// A choice in a picker («Оформление»): the title, and the checkmark on the right when it is the one picked.
        case checkmark(isSelected: Bool)
        /// A setting that is on or off: the title and UIKit's switch of the time on the right. `updated` gets the
        /// switch's new value when the user flips it; the row itself is not tapped, as UIKit's switch cells were not.
        case toggle(isOn: Bool, updated: (Bool) -> Void)
    }

    /// The glyph before the title, in the main list.
    let icon: SettingsIcon2k17?
    /// The picture before the title, in the other lists (an app icon in «Иконка приложения»).
    let image: UIImage?
    let title: String
    /// The grey text before the chevron («@username», the language).
    let value: String?
    let kind: Kind
    /// What a tap does; nothing for a switch row, whose switch reports to its kind's `updated`.
    let action: () -> Void

    init(icon: SettingsIcon2k17? = nil, image: UIImage? = nil, title: String, value: String? = nil, kind: Kind = .disclosure, action: @escaping () -> Void = {}) {
        self.icon = icon
        self.image = image
        self.title = title
        self.value = value
        self.kind = kind
        self.action = action
    }
}

/// A block of rows, with a header over it and a footer under it in the grouped lists.
struct SettingsList2k17Section {
    /// Shown in capitals.
    let header: String?
    let footer: String?
    let rows: [SettingsList2k17Row]

    init(header: String? = nil, footer: String? = nil, rows: [SettingsList2k17Row]) {
        self.header = header
        self.footer = footer
        self.rows = rows
    }
}

/// «О приложении»'s top, over the blocks: the app's icon and the version.
struct SettingsList2k17About {
    let icon: UIImage?
    let version: String
}

/// What a settings list shows.
struct SettingsList2k17Content {
    let style: SettingsList2k17Style
    let about: SettingsList2k17About?
    let sections: [SettingsList2k17Section]
}

/// The settings' colours for `theme`: night for a dark theme, day otherwise.
func settingsScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Settings.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Settings.night : Tokens2k17.Settings.day
}

/// A settings screen's content: the bar over the list, which scrolls below it. Laid out across the full width; the rows'
/// content keeps within the safe insets.
final class SettingsScreen2k17ContentView: UIView {
    private var presentationData: PresentationData
    private var colors: Tokens2k17.More.Colors
    private var settingsColors: Tokens2k17.Settings.Colors
    private var title: String
    private var backTitle: String
    private var content: SettingsList2k17Content
    private var currentLayout: ContainerViewLayout?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let scrollView: MoreScreen2k17ScrollView
    private let aboutIconView: UIImageView
    private let aboutVersionLabel: UILabel
    private var sectionViews: [SettingsSection2k17View] = []

    init(presentationData: PresentationData, title: String, backTitle: String, content: SettingsList2k17Content, backPressed: @escaping () -> Void) {
        self.presentationData = presentationData
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.settingsColors = settingsScreen2k17Colors(theme: presentationData.theme)
        self.title = title
        self.backTitle = backTitle
        self.content = content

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

        self.aboutIconView = UIImageView()
        self.aboutIconView.isUserInteractionEnabled = false
        self.aboutIconView.clipsToBounds = true
        self.aboutIconView.layer.cornerRadius = Tokens2k17.Settings.aboutIconCornerRadius
        self.aboutIconView.layer.cornerCurve = .continuous

        self.aboutVersionLabel = UILabel()
        self.aboutVersionLabel.font = Tokens2k17.Settings.aboutVersionFont
        self.aboutVersionLabel.numberOfLines = 1
        self.aboutVersionLabel.textAlignment = .center

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.scrollView.addSubview(self.aboutIconView)
        self.scrollView.addSubview(self.aboutVersionLabel)

        self.updateSections()
        self.updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(presentationData: PresentationData, title: String, backTitle: String) {
        self.presentationData = presentationData
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.settingsColors = settingsScreen2k17Colors(theme: presentationData.theme)
        self.title = title
        self.backTitle = backTitle
        self.updateColors()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    func update(content: SettingsList2k17Content) {
        self.content = content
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
            let sectionView = SettingsSection2k17View()
            self.scrollView.addSubview(sectionView)
            self.sectionViews.append(sectionView)
        }
        while self.sectionViews.count > self.content.sections.count {
            self.sectionViews.removeLast().removeFromSuperview()
        }
        for (sectionView, section) in zip(self.sectionViews, self.content.sections) {
            sectionView.update(section: section, style: self.content.style, colors: self.colors, settingsColors: self.settingsColors)
        }

        self.aboutIconView.image = self.content.about?.icon
        self.aboutIconView.isHidden = self.content.about?.icon == nil
        self.aboutVersionLabel.text = self.content.about?.version
        self.aboutVersionLabel.isHidden = self.content.about == nil
    }

    /// Colours, texts and images for the current presentation data.
    private func updateColors() {
        let colors = self.colors
        self.barView.backgroundColor = colors.barBackground
        self.titleLabel.textColor = colors.barForeground
        self.titleLabel.text = self.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: self.backTitle)
        // The list's own background, the screen's: a drag that starts between the blocks scrolls the list too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.scrollView.backgroundColor = colors.background
        self.scrollView.indicatorStyle = self.presentationData.theme.overallDarkAppearance ? .white : .black
        self.aboutVersionLabel.textColor = self.settingsColors.versionText

        for (sectionView, section) in zip(self.sectionViews, self.content.sections) {
            sectionView.update(section: section, style: self.content.style, colors: colors, settingsColors: self.settingsColors)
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

        // The back chevron, its tap target centred on it, where the birthdays list has it (BirthdaysScreen2k17).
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

        let style = self.content.style
        var contentHeight: CGFloat = 0.0

        // «О приложении»'s icon and version, centred between the safe insets; the first block's top is then where
        // Tokens2k17.Settings.aboutBlockTop puts it.
        if self.content.about != nil {
            let iconSize = Tokens2k17.Settings.aboutIconSize
            let centerX = leftInset + (size.width - leftInset - rightInset) / 2.0
            self.aboutIconView.frame = CGRect(x: moreScreen2k17Round(centerX - iconSize / 2.0), y: Tokens2k17.Settings.aboutIconTop, width: iconSize, height: iconSize)
            self.aboutVersionLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Settings.aboutVersionFont, x: leftInset + Tokens2k17.Settings.footerLeft, baseline: Tokens2k17.Settings.aboutVersionBaseline, maxX: size.width - rightInset - Tokens2k17.Settings.footerRight)
            let firstHeaderHeight = self.content.sections.first.map { section in
                return SettingsSection2k17View.headerHeight(section: section, style: style)
            } ?? 0.0
            contentHeight = Tokens2k17.Settings.aboutBlockTop - firstHeaderHeight
        } else if style == .grouped {
            contentHeight = Tokens2k17.Settings.topInset
        }

        for sectionView in self.sectionViews {
            let height = sectionView.height(style: style, width: size.width, leftInset: leftInset, rightInset: rightInset)
            sectionView.frame = CGRect(x: 0.0, y: contentHeight, width: size.width, height: height)
            sectionView.updateLayout(style: style, leftInset: leftInset, rightInset: rightInset)
            contentHeight += height
        }
        // The main list ends with a gap under its last block, as More does.
        if style == .main {
            contentHeight += Tokens2k17.More.blockGap
        }

        self.scrollView.updateContentSize(CGSize(width: size.width, height: contentHeight))
    }
}

/// A section: in the main list the gap above the block and the block; in the grouped lists the header's space with its
/// title, the block, and the footer's space with its text.
private final class SettingsSection2k17View: UIView {
    private let headerLabel: UILabel
    private let blockView: MoreScreen2k17BlockView
    private let footerLabel: UILabel
    private var rowViews: [SettingsRow2k17View] = []
    private var section: SettingsList2k17Section?

    init() {
        self.headerLabel = UILabel()
        self.headerLabel.font = Tokens2k17.Settings.headerFont
        self.headerLabel.numberOfLines = 1
        self.headerLabel.lineBreakMode = .byTruncatingTail
        self.headerLabel.accessibilityTraits = .header

        self.blockView = MoreScreen2k17BlockView(rowViews: [])

        self.footerLabel = UILabel()
        self.footerLabel.font = Tokens2k17.Settings.footerFont
        self.footerLabel.numberOfLines = 0

        super.init(frame: CGRect())

        // Only the rows take touches: a touch elsewhere is the list's, and scrolls it.
        self.headerLabel.isUserInteractionEnabled = false
        self.footerLabel.isUserInteractionEnabled = false

        self.addSubview(self.headerLabel)
        self.addSubview(self.blockView)
        self.addSubview(self.footerLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The space above the block: More's gap in the main list; UIKit's header, taller with a title, in the others.
    static func headerHeight(section: SettingsList2k17Section, style: SettingsList2k17Style) -> CGFloat {
        switch style {
        case .main:
            return Tokens2k17.More.blockGap
        case .grouped:
            return section.header != nil ? Tokens2k17.Settings.titledHeaderHeight : Tokens2k17.Settings.headerHeight
        }
    }

    func update(section: SettingsList2k17Section, style: SettingsList2k17Style, colors: Tokens2k17.More.Colors, settingsColors: Tokens2k17.Settings.Colors) {
        self.section = section

        while self.rowViews.count < section.rows.count {
            let rowView = SettingsRow2k17View()
            self.blockView.addRowView(rowView)
            self.rowViews.append(rowView)
        }
        while self.rowViews.count > section.rows.count {
            self.rowViews.removeLast().removeFromSuperview()
        }
        for (rowView, row) in zip(self.rowViews, section.rows) {
            rowView.update(row: row, style: style, colors: colors, settingsColors: settingsColors)
        }
        self.blockView.update(colors: colors)

        // Headers and footers are the grouped lists' only.
        let header = style == .grouped ? section.header : nil
        self.headerLabel.text = header.map { $0.uppercased() }
        self.headerLabel.textColor = settingsColors.headerText
        self.headerLabel.isHidden = header == nil
        let footer = style == .grouped ? section.footer : nil
        self.footerLabel.text = footer
        self.footerLabel.textColor = settingsColors.headerText
        self.footerLabel.isHidden = footer == nil
    }

    /// The footer's text width for a section `width` wide.
    private func footerTextWidth(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        return max(0.0, width - leftInset - rightInset - Tokens2k17.Settings.footerLeft - Tokens2k17.Settings.footerRight)
    }

    /// The footer's text height for a section `width` wide; 0 without a footer.
    private func footerTextHeight(width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        if self.footerLabel.isHidden {
            return 0.0
        }
        let textWidth = self.footerTextWidth(width: width, leftInset: leftInset, rightInset: rightInset)
        return ceil(self.footerLabel.sizeThatFits(CGSize(width: textWidth, height: CGFloat.greatestFiniteMagnitude)).height)
    }

    /// The section's height for `width`: the space above the block, the block, and (in the grouped lists) the footer.
    func height(style: SettingsList2k17Style, width: CGFloat, leftInset: CGFloat, rightInset: CGFloat) -> CGFloat {
        guard let section = self.section else {
            return 0.0
        }
        let blockHeight = Tokens2k17.More.rowHeight * CGFloat(section.rows.count)
        let headerHeight = SettingsSection2k17View.headerHeight(section: section, style: style)
        switch style {
        case .main:
            return headerHeight + blockHeight
        case .grouped:
            let footerHeight: CGFloat
            if self.footerLabel.isHidden {
                footerHeight = Tokens2k17.Settings.footerHeight
            } else {
                footerHeight = Tokens2k17.Settings.footerTextTop + self.footerTextHeight(width: width, leftInset: leftInset, rightInset: rightInset) + Tokens2k17.Settings.footerTextBottom
            }
            return headerHeight + blockHeight + footerHeight
        }
    }

    /// Lays the section out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges.
    func updateLayout(style: SettingsList2k17Style, leftInset: CGFloat, rightInset: CGFloat) {
        guard let section = self.section else {
            return
        }
        let width = self.bounds.width
        let headerHeight = SettingsSection2k17View.headerHeight(section: section, style: style)
        let rowHeight = Tokens2k17.More.rowHeight
        let blockHeight = rowHeight * CGFloat(section.rows.count)

        if !self.headerLabel.isHidden {
            self.headerLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Settings.headerFont, x: leftInset + Tokens2k17.Settings.headerLeft, baseline: Tokens2k17.Settings.headerBaseline, maxX: width - rightInset - Tokens2k17.Settings.footerRight)
        }

        self.blockView.frame = CGRect(x: 0.0, y: headerHeight, width: width, height: blockHeight)
        self.blockView.updateLayout()
        for (index, rowView) in self.rowViews.enumerated() {
            rowView.frame = CGRect(x: 0.0, y: rowHeight * CGFloat(index), width: width, height: rowHeight)
            // The block's own bottom hairline, across its full width, is along the last row's bottom edge.
            rowView.updateLayout(style: style, leftInset: leftInset, rightInset: rightInset, hasSeparator: index != self.rowViews.count - 1)
        }

        if !self.footerLabel.isHidden {
            let textWidth = self.footerTextWidth(width: width, leftInset: leftInset, rightInset: rightInset)
            let textHeight = self.footerTextHeight(width: width, leftInset: leftInset, rightInset: rightInset)
            self.footerLabel.frame = CGRect(x: leftInset + Tokens2k17.Settings.footerLeft, y: headerHeight + blockHeight + Tokens2k17.Settings.footerTextTop, width: textWidth, height: textHeight)
        }
    }
}

/// A row: in the main list the glyph, the title and the chevron; in the others a picture if any, the title, a grey value
/// and the chevron, or the title and a switch; «Выйти» its red title alone, centred. The hairline under it runs from the
/// title's left edge to the row's right edge. Grey while pressed, as the table cells of the time were, but for a switch
/// row, which only its switch changes.
private final class SettingsRow2k17View: UIControl {
    private let iconView: UIImageView
    private let pictureView: UIImageView
    private let titleLabel: UILabel
    private let valueLabel: UILabel
    private let chevronView: UIImageView
    private let checkmarkView: UIImageView
    private let switchView: ClassicSwitchView
    private let separatorView: UIView

    private var row: SettingsList2k17Row?
    /// The last update's row was «Выйти»: its title is centred.
    private var isDestructive = false
    /// The last update's row was a switch row: it is not pressed, its switch is.
    private var isToggle = false
    /// The last update's row had a picture in a grouped list: its title and hairline start after it.
    private var hasPicture = false
    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.More.Colors?

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        self.pictureView = UIImageView()
        self.pictureView.isUserInteractionEnabled = false
        self.pictureView.contentMode = .scaleAspectFill
        self.pictureView.clipsToBounds = true
        self.pictureView.layer.cornerRadius = Tokens2k17.Settings.appIconCornerRadius
        self.pictureView.layer.cornerCurve = .continuous

        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.valueLabel = UILabel()
        self.valueLabel.font = Tokens2k17.Settings.valueFont
        self.valueLabel.numberOfLines = 1
        self.valueLabel.lineBreakMode = .byTruncatingTail
        self.valueLabel.textAlignment = .right
        self.valueLabel.isUserInteractionEnabled = false

        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false

        self.checkmarkView = UIImageView()
        self.checkmarkView.isUserInteractionEnabled = false

        // The app's classic switch (iOS 13-18's, not iOS 26's glass one), as Telegram's own switch rows have it here.
        self.switchView = ClassicSwitchView()

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.iconView)
        self.addSubview(self.pictureView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.valueLabel)
        self.addSubview(self.chevronView)
        self.addSubview(self.checkmarkView)
        self.addSubview(self.switchView)
        self.addSubview(self.separatorView)

        // It draws its own background (the block's colour), so that all of it gets touches: a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
        self.switchView.addTarget(self, action: #selector(self.switchValueChanged), for: .valueChanged)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            // Grey at once under the finger; the grey fades when it lifts.
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    /// The block's colour, grey while pressed.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = (self.isHighlighted && !self.isToggle) ? colors.itemHighlightedBackground : colors.itemBackground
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
        guard let row = self.row else {
            return
        }
        if case .toggle = row.kind {
            return
        }
        row.action()
    }

    /// The user flipped the switch: its row's setting takes the new value.
    @objc private func switchValueChanged() {
        if let row = self.row, case let .toggle(_, updated) = row.kind {
            updated(self.switchView.isOn)
        }
    }

    func update(row: SettingsList2k17Row, style: SettingsList2k17Style, colors: Tokens2k17.More.Colors, settingsColors: Tokens2k17.Settings.Colors) {
        self.row = row
        self.colors = colors

        let isDestructive: Bool
        var isCheckmark = false
        var isSelected = false
        var isToggle = false
        switch row.kind {
        case .disclosure:
            isDestructive = false
        case .destructive:
            isDestructive = true
        case let .checkmark(value):
            isDestructive = false
            isCheckmark = true
            isSelected = value
        case let .toggle(isOn, _):
            isDestructive = false
            isToggle = true
            // The settings' own value; the user's flips have moved the switch already.
            if self.switchView.isOn != isOn {
                self.switchView.setOn(isOn, animated: false)
            }
        }
        self.isDestructive = isDestructive
        self.isToggle = isToggle

        // Glyphs are the main list's only.
        if style == .main, let icon = row.icon {
            self.iconView.image = icon.image(color: colors.icon)
            self.iconView.isHidden = false
        } else {
            self.iconView.image = nil
            self.iconView.isHidden = true
        }
        // Pictures are the other lists' only.
        if style == .grouped, let image = row.image {
            self.pictureView.image = image
            self.pictureView.isHidden = false
            self.hasPicture = true
        } else {
            self.pictureView.image = nil
            self.pictureView.isHidden = true
            self.hasPicture = false
        }

        self.titleLabel.text = row.title
        self.titleLabel.font = isDestructive ? Tokens2k17.Settings.destructiveFont : Tokens2k17.More.rowTitleFont
        self.titleLabel.textColor = isDestructive ? settingsColors.destructive : colors.primaryText
        self.titleLabel.textAlignment = isDestructive ? .center : .natural

        self.valueLabel.text = row.value
        self.valueLabel.textColor = settingsColors.value
        self.valueLabel.isHidden = isDestructive || isCheckmark || isToggle || (row.value ?? "").isEmpty

        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.chevronView.isHidden = isDestructive || isCheckmark || isToggle

        self.checkmarkView.image = settingsScreen2k17CheckmarkImage(color: settingsColors.checkmark)
        self.checkmarkView.isHidden = !isSelected
        self.accessibilityTraits = isSelected ? [.button, .selected] : .button

        self.switchView.isHidden = !isToggle
        self.switchView.onTintColor = settingsColors.switchOn
        self.switchView.offTintColor = settingsColors.switchOff

        self.separatorView.backgroundColor = colors.separator
        self.updateBackground(animated: false)

        // A switch row is read as its switch, which carries the title; the others as a button.
        self.isAccessibilityElement = !isToggle
        self.switchView.accessibilityLabel = isToggle ? row.title : nil
        self.accessibilityLabel = row.title
        self.accessibilityValue = self.valueLabel.isHidden ? nil : row.value
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the hairline
    /// under it runs to its right edge.
    func updateLayout(style: SettingsList2k17Style, leftInset: CGFloat, rightInset: CGFloat, hasSeparator: Bool) {
        let size = self.bounds.size

        let titleLeft: CGFloat
        let separatorLeft: CGFloat
        switch style {
        case .main:
            titleLeft = Tokens2k17.More.rowTitleLeft
            separatorLeft = Tokens2k17.More.separatorLeft
        case .grouped:
            if self.hasPicture {
                titleLeft = Tokens2k17.Settings.imageTitleLeft
                separatorLeft = Tokens2k17.Settings.imageTitleLeft
            } else {
                titleLeft = Tokens2k17.Settings.plainTitleLeft
                separatorLeft = Tokens2k17.Settings.plainSeparatorLeft
            }
        }

        let iconSize = Tokens2k17.More.iconSize
        self.iconView.frame = CGRect(x: leftInset + Tokens2k17.More.iconLeft, y: floorToScreenPixels((size.height - iconSize) / 2.0), width: iconSize, height: iconSize)

        let pictureSize = Tokens2k17.Settings.imageSize
        self.pictureView.frame = CGRect(x: leftInset + Tokens2k17.Settings.imageLeft, y: floorToScreenPixels((size.height - pictureSize) / 2.0), width: pictureSize, height: pictureSize)

        let switchSize = ClassicSwitchView.classicSize
        let switchFrame = CGRect(x: size.width - rightInset - Tokens2k17.Settings.switchRightInset - switchSize.width, y: floorToScreenPixels((size.height - switchSize.height) / 2.0), width: switchSize.width, height: switchSize.height)
        self.switchView.frame = switchFrame

        let chevronFrame = moreScreen2k17ChevronFrame(rowWidth: size.width, rowHeight: size.height, rightInset: rightInset)
        self.chevronView.frame = chevronFrame

        let checkmarkSize = Tokens2k17.Settings.checkmarkSize
        self.checkmarkView.frame = CGRect(x: size.width - rightInset - Tokens2k17.Settings.checkmarkRightInset - checkmarkSize, y: floorToScreenPixels((size.height - checkmarkSize) / 2.0), width: checkmarkSize, height: checkmarkSize)

        let titleX = leftInset + titleLeft
        if self.isDestructive {
            // «Выйти»: centred between the safe insets.
            self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Settings.destructiveFont, x: leftInset, baseline: Tokens2k17.More.rowTitleBaseline, maxX: size.width - rightInset)
        } else {
            // A choice's title stops short of the checkmark's place, a switch row's of the switch, a disclosure row's of
            // the chevron.
            var titleMaxX: CGFloat
            if self.isToggle {
                titleMaxX = switchFrame.minX - Tokens2k17.More.titleTrailingSpacing
            } else if self.chevronView.isHidden {
                titleMaxX = self.checkmarkView.frame.minX - Tokens2k17.More.titleTrailingSpacing
            } else {
                titleMaxX = chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing
            }
            if !self.valueLabel.isHidden {
                // The value keeps its width up to half the row; the title is cut short before it.
                let valueMaxX = size.width - rightInset - Tokens2k17.Settings.valueRightInset
                let valueFittingWidth = ceil(self.valueLabel.sizeThatFits(CGSize(width: size.width, height: size.height)).width)
                let valueWidth = min(valueFittingWidth, max(0.0, (valueMaxX - titleX) / 2.0))
                self.valueLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Settings.valueFont, x: valueMaxX - valueWidth, baseline: Tokens2k17.More.rowTitleBaseline, maxX: valueMaxX)
                titleMaxX = valueMaxX - valueWidth - Tokens2k17.Settings.valueLeadingSpacing
            }
            self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.rowTitleFont, x: titleX, baseline: Tokens2k17.More.rowTitleBaseline, maxX: titleMaxX)
        }

        let separatorX = leftInset + separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        self.separatorView.isHidden = !hasSeparator
    }
}

/// A picked row's checkmark: UIKit's cell checkmark of iOS 11, as the reference's pickers drew it, fitted to their
/// screenshot (its ink 15 x 14.5 pt; a 2.3 pt stroke with round ends and corner, along a short stroke down to the right
/// and a long one up).
/// Cached per colour; main thread only.
func settingsScreen2k17CheckmarkImage(color: UIColor) -> UIImage? {
    let key = color.argb
    if let image = settingsScreen2k17CheckmarkImages[key] {
        return image
    }
    let size = Tokens2k17.Settings.checkmarkSize
    let image = generateImage(CGSize(width: size, height: size), rotatedContext: { size, context in
        context.clear(CGRect(origin: CGPoint(), size: size))
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(2.3)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: CGPoint(x: 2.5, y: 9.0))
        context.addLine(to: CGPoint(x: 8.3, y: 14.2))
        context.addLine(to: CGPoint(x: 14.9, y: 2.2))
        context.strokePath()
    })
    settingsScreen2k17CheckmarkImages[key] = image
    return image
}

private var settingsScreen2k17CheckmarkImages: [UInt32: UIImage] = [:]
