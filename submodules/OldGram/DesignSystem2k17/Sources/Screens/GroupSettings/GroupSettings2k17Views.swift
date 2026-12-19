import Foundation
import UIKit
import Display
import TelegramCore
import AccountContext
import TelegramPresentationData
import TelegramStringFormatting
import AvatarNode

// OldGram: the 2к17 «Беседа» screen's content (GroupSettings2k17Screen), drawn as the reference app's group settings of
// 2018 (Tokens2k17.GroupSettings): More's blue bar with the back chevron, «Беседа» and «Править» / «Готово»; under it, on
// the grouped background, the group's round photo beside the «НАЗВАНИЕ БЕСЕДЫ» block (a text field in edit mode),
// «УВЕДОМЛЕНИЯ» («Звук» with UIKit's switch of the time, «Не беспокоить»), «Показать вложения», for an admin
// «Управление беседой» (ours: Telegram's group info and its admin tools), a red «Покинуть беседу» (above the members, as
// the user asked; the reference had it after them), then «УЧАСТНИКИ N» («Добавить участника», a row per member: avatar,
// the creator's ★, name, status and the phone). In edit mode the members the account may remove get UIKit's red delete
// control and move right, their status
// line says who invited them or «Создатель беседы», the switch and the chevrons go, as UIKit's table did. Only the
// member rows on screen exist (a supergroup may have thousands); the rest is laid out by hand in one scroll view.

/// What the screen's content shows: the data's state and the screen's own mode.
struct GroupSettings2k17ContentModel {
    let state: GroupSettings2k17State
    let isEditing: Bool
    /// A new name being saved, shown instead of the group's until it has it.
    let pendingTitle: String?
}

/// The screen's content: the bar over the list, which scrolls below it. Laid out across the full width; the rows' content
/// keeps within the safe insets.
final class GroupSettings2k17ContentView: UIView, UIScrollViewDelegate, UITextFieldDelegate {
    private let context: AccountContext
    private var presentationData: PresentationData
    private var strings: GroupSettings2k17Strings
    private var colors: Tokens2k17.More.Colors
    private var settingsColors: Tokens2k17.Settings.Colors
    private var screenColors: Tokens2k17.GroupSettings.Colors
    private var model: GroupSettings2k17ContentModel
    private var currentLayout: ContainerViewLayout?

    var backPressed: (() -> Void)?
    var editPressed: (() -> Void)?
    var photoPressed: (() -> Void)?
    /// A tap on the name's block outside edit mode (only when the account may rename the group).
    var nameRowPressed: (() -> Void)?
    /// Return in the name's field.
    var nameReturnPressed: (() -> Void)?
    /// The switch of «Звук» was flipped: true for sound on (the group unmuted).
    var soundChanged: ((Bool) -> Void)?
    var doNotDisturbPressed: (() -> Void)?
    var attachmentsPressed: (() -> Void)?
    var addMemberPressed: (() -> Void)?
    var memberPressed: ((GroupSettings2k17Member) -> Void)?
    var removeMemberPressed: ((GroupSettings2k17Member) -> Void)?
    /// «Управление беседой» (an admin's): Telegram's group info.
    var managePressed: (() -> Void)?
    var leavePressed: (() -> Void)?
    /// The list is near the last member read: the next ones are wanted.
    var loadMoreMembers: (() -> Void)?

    private let barView: UIView
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    private let editButton: GroupSettings2k17BarTextButton
    private let scrollView: MoreScreen2k17ScrollView

    private let photoButton: ProfileHeaderAvatar2k17Button
    private let nameHeaderLabel: UILabel
    private let nameRow: GroupSettings2k17NameRowView
    private let notificationsHeaderLabel: UILabel
    private let notificationsBlock: MoreScreen2k17BlockView
    private let soundRow: GroupSettings2k17RowView
    private let doNotDisturbRow: GroupSettings2k17RowView
    private let attachmentsBlock: MoreScreen2k17BlockView
    private let attachmentsRow: GroupSettings2k17RowView
    private let membersHeaderLabel: UILabel
    private let membersBlock: MoreScreen2k17BlockView
    private let addRow: GroupSettings2k17RowView
    private let loadingView: UIActivityIndicatorView
    private let manageBlock: MoreScreen2k17BlockView
    private let manageRow: GroupSettings2k17RowView
    private let leaveBlock: MoreScreen2k17BlockView
    private let leaveRow: GroupSettings2k17RowView

    /// The member rows on screen, by member, and the rows put aside for reuse.
    private var memberRowViews: [EnginePeer.Id: GroupSettings2k17MemberRowView] = [:]
    private var reusableMemberRowViews: [GroupSettings2k17MemberRowView] = []
    /// Where the members' rows start in the members block (under «Добавить участника» when it is there).
    private var membersTopInBlock: CGFloat = 0.0
    private var membersBlockFrame = CGRect()
    /// The name's field may be edited now: edit mode, and the account may rename the group. In edit mode the field keeps
    /// what is typed until edit mode ends.
    private var isNameFieldEditable = false

    init(context: AccountContext, presentationData: PresentationData, model: GroupSettings2k17ContentModel) {
        self.context = context
        self.presentationData = presentationData
        self.strings = GroupSettings2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.settingsColors = settingsScreen2k17Colors(theme: presentationData.theme)
        self.screenColors = groupSettings2k17Colors(theme: presentationData.theme)
        self.model = model

        self.barView = UIView()

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()
        self.editButton = GroupSettings2k17BarTextButton()

        self.scrollView = MoreScreen2k17ScrollView()
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.automaticallyAdjustsScrollIndicatorInsets = false
        self.scrollView.alwaysBounceVertical = true
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.keyboardDismissMode = .onDrag
        // A tap on the status bar scrolls up through the controller's scrollToTop, as on Telegram's screens.
        self.scrollView.scrollsToTop = false

        self.photoButton = ProfileHeaderAvatar2k17Button(imageCache: profileHeader2k17ImageCache(context: context))
        self.nameHeaderLabel = groupSettings2k17HeaderLabel()
        self.nameRow = GroupSettings2k17NameRowView()
        self.notificationsHeaderLabel = groupSettings2k17HeaderLabel()
        self.soundRow = GroupSettings2k17RowView()
        self.doNotDisturbRow = GroupSettings2k17RowView()
        self.notificationsBlock = MoreScreen2k17BlockView(rowViews: [self.soundRow, self.doNotDisturbRow])
        self.attachmentsRow = GroupSettings2k17RowView()
        self.attachmentsBlock = MoreScreen2k17BlockView(rowViews: [self.attachmentsRow])
        self.membersHeaderLabel = groupSettings2k17HeaderLabel()
        self.addRow = GroupSettings2k17RowView()
        self.loadingView = UIActivityIndicatorView(style: .medium)
        self.loadingView.hidesWhenStopped = true
        self.membersBlock = MoreScreen2k17BlockView(rowViews: [self.addRow, self.loadingView])
        self.manageRow = GroupSettings2k17RowView()
        self.manageBlock = MoreScreen2k17BlockView(rowViews: [self.manageRow])
        self.leaveRow = GroupSettings2k17RowView()
        self.leaveBlock = MoreScreen2k17BlockView(rowViews: [self.leaveRow])

        super.init(frame: CGRect())

        self.addSubview(self.scrollView)
        self.addSubview(self.barView)
        // VoiceOver reads the back button first, then the title, then «Править», as on the navigation bars.
        self.barView.addSubview(self.backButton)
        self.barView.addSubview(self.titleLabel)
        self.barView.addSubview(self.editButton)

        self.scrollView.delegate = self
        self.scrollView.addSubview(self.photoButton)
        self.scrollView.addSubview(self.nameHeaderLabel)
        self.scrollView.addSubview(self.nameRow)
        self.scrollView.addSubview(self.notificationsHeaderLabel)
        self.scrollView.addSubview(self.notificationsBlock)
        self.scrollView.addSubview(self.attachmentsBlock)
        self.scrollView.addSubview(self.membersHeaderLabel)
        self.scrollView.addSubview(self.membersBlock)
        self.scrollView.addSubview(self.manageBlock)
        self.scrollView.addSubview(self.leaveBlock)

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
        self.editButton.pressed = { [weak self] in
            self?.editPressed?()
        }
        self.photoButton.pressed = { [weak self] in
            self?.photoPressed?()
        }
        self.nameRow.pressed = { [weak self] in
            self?.nameRowPressed?()
        }
        self.nameRow.textField.delegate = self
        self.soundRow.switchChanged = { [weak self] isOn in
            self?.soundChanged?(isOn)
        }
        self.doNotDisturbRow.pressed = { [weak self] in
            self?.doNotDisturbPressed?()
        }
        self.attachmentsRow.pressed = { [weak self] in
            self?.attachmentsPressed?()
        }
        self.addRow.pressed = { [weak self] in
            self?.addMemberPressed?()
        }
        self.manageRow.pressed = { [weak self] in
            self?.managePressed?()
        }
        self.leaveRow.pressed = { [weak self] in
            self?.leavePressed?()
        }

        self.updateContent()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Updates

    func update(presentationData: PresentationData) {
        self.presentationData = presentationData
        self.strings = GroupSettings2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.colors = moreScreen2k17Colors(theme: presentationData.theme)
        self.settingsColors = settingsScreen2k17Colors(theme: presentationData.theme)
        self.screenColors = groupSettings2k17Colors(theme: presentationData.theme)
        // Every member row is drawn again in the new colours.
        for rowView in self.memberRowViews.values {
            rowView.removeFromSuperview()
        }
        self.memberRowViews.removeAll()
        self.reusableMemberRowViews.removeAll()
        self.updateContent()
        if let currentLayout = self.currentLayout {
            self.update(layout: currentLayout)
        }
    }

    /// Shows `model`; `animated` moves the rows into edit mode or out of it as UIKit's table did.
    func update(model: GroupSettings2k17ContentModel, animated: Bool) {
        let wasEditing = self.model.isEditing
        self.model = model
        if wasEditing != model.isEditing {
            // A new edit mode starts from the group's name as it is now.
            self.nameRow.textField.text = self.shownTitle
        }
        guard let currentLayout = self.currentLayout else {
            self.updateContent()
            return
        }
        if animated {
            // The switch and the chevrons fade, the delete controls slide in with the rows' content.
            UIView.animate(withDuration: Tokens2k17.GroupSettings.editAnimationDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.updateContent()
                self.update(layout: currentLayout)
                for rowView in self.memberRowViews.values {
                    rowView.layoutIfNeeded()
                }
                self.addRow.layoutIfNeeded()
                self.soundRow.layoutIfNeeded()
                self.attachmentsRow.layoutIfNeeded()
                self.manageRow.layoutIfNeeded()
            })
        } else {
            self.updateContent()
            self.update(layout: currentLayout)
        }
    }

    /// Draws the member rows on screen again at the current time (their «online», «заходил(а) …»).
    func refreshTimes() {
        self.updateVisibleMembers()
    }

    /// The name's field's text, as typed.
    var nameText: String {
        return self.nameRow.textField.text ?? ""
    }

    func focusName() {
        self.nameRow.textField.becomeFirstResponder()
    }

    func unfocusName() {
        self.nameRow.textField.resignFirstResponder()
    }

    func scrollToTop() {
        self.scrollView.setContentOffset(CGPoint(), animated: true)
    }

    /// The photo's circle (the gallery's transition source).
    var photoView: UIView {
        return self.photoButton
    }

    /// The group's name as the block shows it: the one being saved, else the group's.
    private var shownTitle: String {
        if let pendingTitle = self.model.pendingTitle {
            return pendingTitle
        }
        return self.model.state.peer.map(groupSettings2k17Title) ?? ""
    }

    /// Texts, colours and what is shown, for the model and the presentation data.
    private func updateContent() {
        let colors = self.colors
        let settingsColors = self.settingsColors
        let screenColors = self.screenColors
        let strings = self.strings
        let state = self.model.state
        let isEditing = self.model.isEditing
        let theme = self.presentationData.theme

        // The bar.
        self.barView.backgroundColor = colors.barBackground
        self.titleLabel.textColor = colors.barForeground
        self.titleLabel.text = strings.title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: strings.back)
        self.editButton.update(title: isEditing ? strings.done : strings.edit, font: isEditing ? Tokens2k17.GroupSettings.doneFont : Tokens2k17.GroupSettings.editFont, color: colors.barForeground)
        self.editButton.isHidden = !(isEditing || (state.canEdit && state.isMember))

        // The list's own background, the screen's: a drag that starts between the blocks scrolls the list too, since a
        // layer that renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.scrollView.backgroundColor = colors.background
        self.scrollView.indicatorStyle = theme.overallDarkAppearance ? .white : .black

        // The photo and the name.
        if let peer = state.peer {
            self.photoButton.isHidden = false
            self.photoButton.update(context: self.context, theme: theme, peer: peer, accessibilityLabel: strings.photo)
            if !isEditing {
                self.nameRow.textField.text = self.shownTitle
            }
        } else {
            self.photoButton.isHidden = true
        }
        self.nameHeaderLabel.text = strings.nameHeader.uppercased()
        self.nameHeaderLabel.textColor = settingsColors.headerText
        self.isNameFieldEditable = isEditing && state.canChangeInfo
        self.nameRow.update(isEditable: self.isNameFieldEditable, isTappable: !isEditing && state.canChangeInfo, showsChevron: state.canChangeInfo, placeholder: strings.namePlaceholder, colors: colors, accent: screenColors.link, keyboardAppearance: theme.overallDarkAppearance ? .dark : .light)

        // «УВЕДОМЛЕНИЯ».
        self.notificationsHeaderLabel.text = strings.notificationsHeader.uppercased()
        self.notificationsHeaderLabel.textColor = settingsColors.headerText
        self.notificationsBlock.update(colors: colors)
        self.soundRow.update(model: GroupSettings2k17RowModel(
            title: strings.sound,
            titleFont: Tokens2k17.GroupSettings.rowTitleFont,
            titleColor: colors.primaryText,
            titleLeft: Tokens2k17.GroupSettings.plainTitleLeft,
            accessory: isEditing ? .none : .toggle(isOn: !state.isMuted),
            separatorLeft: Tokens2k17.GroupSettings.plainSeparatorLeft,
            isTappable: false
        ), colors: colors, settingsColors: settingsColors)
        let dndValue: String?
        if let mutedUntil = state.mutedUntil {
            let dateFormatter = NotificationsDateFormatter2k17(languageCode: self.presentationData.strings.baseLanguageCode, timeFormat: self.presentationData.dateTimeFormat.timeFormat)
            dndValue = strings.mutedUntil(mutedUntil, dateFormatter: dateFormatter, now: Date())
        } else {
            dndValue = nil
        }
        self.doNotDisturbRow.update(model: GroupSettings2k17RowModel(
            title: strings.doNotDisturb,
            titleFont: Tokens2k17.GroupSettings.rowTitleFont,
            titleColor: colors.primaryText,
            titleLeft: Tokens2k17.GroupSettings.plainTitleLeft,
            accessory: dndValue.map { .value($0) } ?? .none,
            separatorLeft: nil,
            isTappable: !isEditing
        ), colors: colors, settingsColors: settingsColors)

        // «Показать вложения».
        self.attachmentsBlock.update(colors: colors)
        self.attachmentsRow.update(model: GroupSettings2k17RowModel(
            glyph: TitleMenu2k17Icon.gallery.image(color: screenColors.glyph),
            glyphCenterX: Tokens2k17.GroupSettings.glyphCenterX,
            title: strings.attachments,
            titleFont: Tokens2k17.GroupSettings.rowTitleFont,
            titleColor: colors.primaryText,
            titleLeft: Tokens2k17.GroupSettings.glyphTitleLeft,
            titleBaseline: Tokens2k17.GroupSettings.rowBaseline,
            accessory: isEditing ? .none : .chevron,
            separatorLeft: nil,
            isTappable: !isEditing
        ), colors: colors, settingsColors: settingsColors)

        // «УЧАСТНИКИ».
        self.membersHeaderLabel.text = strings.membersHeader(count: state.memberCount).uppercased()
        self.membersHeaderLabel.accessibilityLabel = strings.membersHeader(count: state.memberCount)
        self.membersHeaderLabel.textColor = settingsColors.headerText
        self.membersBlock.update(colors: colors)
        let addShift = isEditing ? Tokens2k17.GroupSettings.addGlyphEditShift : 0.0
        self.addRow.update(model: GroupSettings2k17RowModel(
            glyph: groupSettings2k17PlusImage(color: screenColors.link),
            glyphCenterX: Tokens2k17.GroupSettings.addGlyphCenterX + addShift,
            title: strings.addMember,
            titleFont: Tokens2k17.GroupSettings.addTitleFont,
            titleColor: screenColors.link,
            titleLeft: Tokens2k17.GroupSettings.memberTextLeft + (isEditing ? Tokens2k17.GroupSettings.addTitleEditShift : 0.0),
            titleBaseline: Tokens2k17.GroupSettings.addTitleBaseline,
            accessory: .none,
            separatorLeft: state.members.isEmpty && !self.showsLoadingRow ? nil : Tokens2k17.GroupSettings.memberSeparatorLeft,
            isTappable: true
        ), colors: colors, settingsColors: settingsColors)
        self.loadingView.color = screenColors.spinner
        if self.showsLoadingRow {
            self.loadingView.startAnimating()
        } else {
            self.loadingView.stopAnimating()
        }

        // «Управление беседой» (an admin's), as «Показать вложения».
        self.manageBlock.update(colors: colors)
        self.manageRow.update(model: GroupSettings2k17RowModel(
            glyph: TitleMenu2k17Icon.gear.image(color: screenColors.glyph),
            glyphCenterX: Tokens2k17.GroupSettings.glyphCenterX,
            title: strings.manage,
            titleFont: Tokens2k17.GroupSettings.rowTitleFont,
            titleColor: colors.primaryText,
            titleLeft: Tokens2k17.GroupSettings.glyphTitleLeft,
            titleBaseline: Tokens2k17.GroupSettings.rowBaseline,
            accessory: isEditing ? .none : .chevron,
            separatorLeft: nil,
            isTappable: !isEditing
        ), colors: colors, settingsColors: settingsColors)

        // «Покинуть беседу».
        self.leaveBlock.update(colors: colors)
        self.leaveRow.update(model: GroupSettings2k17RowModel(
            title: strings.leave,
            titleFont: Tokens2k17.GroupSettings.leaveFont,
            titleColor: screenColors.leave,
            titleLeft: Tokens2k17.GroupSettings.plainTitleLeft,
            titleBaseline: Tokens2k17.GroupSettings.rowBaseline,
            accessory: .none,
            separatorLeft: nil,
            isTappable: true
        ), colors: colors, settingsColors: settingsColors)
    }

    /// The spinner's row under the members: while the first ones are read, or more of a supergroup's.
    private var showsLoadingRow: Bool {
        let state = self.model.state
        return state.isLoadingMembers && (state.members.isEmpty || state.hasMoreMembers)
    }

    // MARK: Layout

    func update(layout: ContainerViewLayout) {
        self.currentLayout = layout

        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right
        let state = self.model.state

        // The bar, the status bar's area above it in the bar's colour: the More tab's.
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0
        let barHeight = statusBarHeight + Tokens2k17.More.barHeight
        self.barView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: barHeight)

        let backSize = Tokens2k17.More.backSize
        let backCenterX = leftInset + Tokens2k17.More.backLeft + backSize.width / 2.0
        let backCenterY = statusBarHeight + Tokens2k17.More.backCenterY
        let backTapSize = Tokens2k17.More.backTapSize
        let backFrame = CGRect(x: moreScreen2k17Round(backCenterX - backTapSize / 2.0), y: moreScreen2k17Round(backCenterY - backTapSize / 2.0), width: backTapSize, height: backTapSize)
        self.backButton.frame = backFrame

        // «Править» / «Готово», its text ending editRightInset before the right safe edge (and a status island beside
        // the bar, iPhone Duo).
        let editOutset = Tokens2k17.GroupSettings.editTapOutset
        let editTextWidth = self.editButton.titleWidth()
        let editTextMaxX = size.width - rightInset - layout.navigationBarTrailingButtonsInset - Tokens2k17.GroupSettings.editRightInset
        let editFrame = CGRect(x: editTextMaxX - editTextWidth - editOutset, y: statusBarHeight, width: editTextWidth + editOutset * 2.0, height: Tokens2k17.More.barHeight)
        self.editButton.frame = editFrame
        self.editButton.updateLayout(textX: editOutset, textWidth: editTextWidth)

        // The title, centred on the screen, clear of the back button and of the edit button's longest title.
        let longestEditWidth = max(groupSettings2k17TextWidth(self.strings.edit, font: Tokens2k17.GroupSettings.editFont), groupSettings2k17TextWidth(self.strings.done, font: Tokens2k17.GroupSettings.doneFont))
        let titleMinX = backFrame.maxX
        let titleMaxX = min(size.width - rightInset - layout.navigationBarTrailingButtonsInset - (backFrame.maxX - leftInset), editTextMaxX - longestEditWidth - Tokens2k17.More.titleTrailingSpacing)
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: barHeight)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)

        // The list, below the bar, clear of the home indicator and of the keyboard.
        let bottomInset = max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom, layout.inputHeight ?? 0.0)
        self.scrollView.frame = CGRect(x: 0.0, y: barHeight, width: size.width, height: max(0.0, size.height - barHeight))
        let contentInset = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: 0.0)
        if self.scrollView.contentInset != contentInset {
            self.scrollView.contentInset = contentInset
        }
        self.scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 0.0, left: 0.0, bottom: bottomInset, right: rightInset)

        // The photo and the name's block beside it.
        let photoSize = Tokens2k17.GroupSettings.photoSize
        self.photoButton.frame = CGRect(x: leftInset + Tokens2k17.GroupSettings.photoLeft, y: Tokens2k17.GroupSettings.photoTop, width: photoSize, height: photoSize)
        let nameBlockX = leftInset + Tokens2k17.GroupSettings.nameBlockLeft
        let nameTextX = nameBlockX + Tokens2k17.GroupSettings.nameTextInset
        self.nameHeaderLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.headerFont, x: nameTextX, baseline: Tokens2k17.GroupSettings.nameHeaderBaseline, maxX: size.width - rightInset - Tokens2k17.Settings.footerRight)
        self.nameRow.frame = CGRect(x: nameBlockX, y: Tokens2k17.GroupSettings.nameBlockTop, width: max(0.0, size.width - nameBlockX), height: Tokens2k17.GroupSettings.nameBlockHeight)
        self.nameRow.updateLayout(rightInset: rightInset)

        var y = Tokens2k17.GroupSettings.nameBlockTop + Tokens2k17.GroupSettings.nameBlockHeight
        let headerMaxX = size.width - rightInset - Tokens2k17.Settings.footerRight

        // «УВЕДОМЛЕНИЯ»: for a member.
        let showsNotifications = state.peer != nil && state.isMember
        self.notificationsHeaderLabel.isHidden = !showsNotifications
        self.notificationsBlock.isHidden = !showsNotifications
        if showsNotifications {
            y += Tokens2k17.GroupSettings.titledGap
            self.notificationsHeaderLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.headerFont, x: leftInset + Tokens2k17.GroupSettings.headerLeft, baseline: y - Tokens2k17.GroupSettings.headerBaselineAboveBlock, maxX: headerMaxX)
            let rowHeight = Tokens2k17.GroupSettings.notificationRowHeight
            self.notificationsBlock.frame = CGRect(x: 0.0, y: y, width: size.width, height: rowHeight * 2.0)
            self.notificationsBlock.updateLayout()
            self.soundRow.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: rowHeight)
            self.soundRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            self.doNotDisturbRow.frame = CGRect(x: 0.0, y: rowHeight, width: size.width, height: rowHeight)
            self.doNotDisturbRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            y += rowHeight * 2.0
        }

        // «Показать вложения».
        let showsAttachments = state.peer != nil
        self.attachmentsBlock.isHidden = !showsAttachments
        if showsAttachments {
            y += Tokens2k17.GroupSettings.gap
            let rowHeight = Tokens2k17.GroupSettings.rowHeight
            self.attachmentsBlock.frame = CGRect(x: 0.0, y: y, width: size.width, height: rowHeight)
            self.attachmentsBlock.updateLayout()
            self.attachmentsRow.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: rowHeight)
            self.attachmentsRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            y += rowHeight
        }

        // «Управление беседой»: for the creator and the admins.
        let showsManage = state.peer != nil && state.isAdmin
        self.manageBlock.isHidden = !showsManage
        if showsManage {
            y += Tokens2k17.GroupSettings.gap
            let rowHeight = Tokens2k17.GroupSettings.rowHeight
            self.manageBlock.frame = CGRect(x: 0.0, y: y, width: size.width, height: rowHeight)
            self.manageBlock.updateLayout()
            self.manageRow.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: rowHeight)
            self.manageRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            y += rowHeight
        }

        // «Покинуть беседу» (above the members, as the user asked, not after them as the reference had it).
        self.leaveBlock.isHidden = !state.canLeave
        if state.canLeave {
            y += Tokens2k17.GroupSettings.gap
            let rowHeight = Tokens2k17.GroupSettings.rowHeight
            self.leaveBlock.frame = CGRect(x: 0.0, y: y, width: size.width, height: rowHeight)
            self.leaveBlock.updateLayout()
            self.leaveRow.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: rowHeight)
            self.leaveRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            y += rowHeight
        }

        // «УЧАСТНИКИ»: «Добавить участника», the members, the spinner while more are read.
        let showsAdd = state.canAddMembers
        let addHeight = showsAdd ? Tokens2k17.GroupSettings.rowHeight : 0.0
        let loadingHeight = self.showsLoadingRow ? Tokens2k17.GroupSettings.loadingRowHeight : 0.0
        let membersHeight = Tokens2k17.GroupSettings.memberRowHeight * CGFloat(state.members.count)
        let membersBlockHeight = addHeight + membersHeight + loadingHeight
        let showsMembers = state.peer != nil && membersBlockHeight > 0.0
        self.membersHeaderLabel.isHidden = !showsMembers
        self.membersBlock.isHidden = !showsMembers
        self.addRow.isHidden = !showsAdd
        if showsMembers {
            y += Tokens2k17.GroupSettings.titledGap
            self.membersHeaderLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.headerFont, x: leftInset + Tokens2k17.GroupSettings.headerLeft, baseline: y - Tokens2k17.GroupSettings.headerBaselineAboveBlock, maxX: headerMaxX)
            self.membersBlockFrame = CGRect(x: 0.0, y: y, width: size.width, height: membersBlockHeight)
            self.membersBlock.frame = self.membersBlockFrame
            self.membersBlock.updateLayout()
            if showsAdd {
                self.addRow.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: addHeight)
                self.addRow.updateLayout(leftInset: leftInset, rightInset: rightInset)
            }
            self.membersTopInBlock = addHeight
            let loadingCenter = CGPoint(x: leftInset + (size.width - leftInset - rightInset) / 2.0, y: addHeight + membersHeight + loadingHeight / 2.0)
            self.loadingView.center = loadingCenter
            y += membersBlockHeight
        } else {
            self.membersBlockFrame = CGRect()
        }

        y += Tokens2k17.GroupSettings.bottomGap

        self.scrollView.updateContentSize(CGSize(width: size.width, height: y))
        self.updateVisibleMembers()
    }

    // MARK: Members

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        self.updateVisibleMembers()
    }

    /// The member rows on screen (and a little beyond), each showing its member; the others go back to the pool. Asks
    /// for more members when the last one read is near.
    private func updateVisibleMembers() {
        guard let layout = self.currentLayout else {
            return
        }
        let state = self.model.state
        let members = state.members
        let rowHeight = Tokens2k17.GroupSettings.memberRowHeight
        let size = layout.size
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right

        var visibleIds = Set<EnginePeer.Id>()
        if !self.membersBlock.isHidden && !members.isEmpty {
            let visibleTop = self.scrollView.contentOffset.y - rowHeight * 2.0 - self.membersBlockFrame.minY - self.membersTopInBlock
            let visibleBottom = self.scrollView.contentOffset.y + self.scrollView.bounds.height + rowHeight * 2.0 - self.membersBlockFrame.minY - self.membersTopInBlock
            let firstIndex = max(0, Int(floor(visibleTop / rowHeight)))
            let lastIndex = min(members.count - 1, Int(floor(visibleBottom / rowHeight)))
            if firstIndex <= lastIndex {
                let now = Int32(Date().timeIntervalSince1970)
                let dateFormatter = NotificationsDateFormatter2k17(languageCode: self.presentationData.strings.baseLanguageCode, timeFormat: self.presentationData.dateTimeFormat.timeFormat)
                let profileStrings = ProfileScreen2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode)
                for index in firstIndex ... lastIndex {
                    let member = members[index]
                    visibleIds.insert(member.peer.id)
                    let rowView: GroupSettings2k17MemberRowView
                    var isNew = false
                    if let current = self.memberRowViews[member.peer.id] {
                        rowView = current
                    } else if let reused = self.reusableMemberRowViews.popLast() {
                        isNew = true
                        rowView = reused
                        rowView.isHidden = false
                        self.memberRowViews[member.peer.id] = rowView
                    } else {
                        isNew = true
                        rowView = GroupSettings2k17MemberRowView()
                        rowView.pressed = { [weak self, weak rowView] in
                            guard let self, let member = rowView?.member else {
                                return
                            }
                            self.memberPressed?(member)
                        }
                        rowView.removePressed = { [weak self, weak rowView] in
                            guard let self, let member = rowView?.member else {
                                return
                            }
                            self.removeMemberPressed?(member)
                        }
                        self.membersBlock.addRowView(rowView)
                        self.memberRowViews[member.peer.id] = rowView
                    }
                    let line = self.memberLine(member, dateFormatter: dateFormatter, profileStrings: profileStrings, now: now)
                    let rank: String?
                    if let memberRank = member.rank, !memberRank.isEmpty {
                        rank = memberRank
                    } else if member.role == .admin {
                        rank = self.strings.admin
                    } else {
                        rank = nil
                    }
                    let updateRow = {
                        rowView.update(
                            context: self.context,
                            theme: self.presentationData.theme,
                            member: member,
                            name: member.peer.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder),
                            status: line.text,
                            showsDevice: line.showsDevice,
                            rank: rank,
                            isEditing: self.model.isEditing,
                            hasSeparator: index != members.count - 1 || self.showsLoadingRow,
                            colors: self.colors,
                            screenColors: self.screenColors,
                            strings: self.strings
                        )
                        let frame = CGRect(x: 0.0, y: self.membersTopInBlock + rowHeight * CGFloat(index), width: size.width, height: rowHeight)
                        if rowView.frame != frame {
                            rowView.frame = frame
                        }
                        rowView.updateLayout(leftInset: leftInset, rightInset: rightInset)
                    }
                    if isNew {
                        // A row that comes on screen is laid out where it is, even while the others move.
                        UIView.performWithoutAnimation(updateRow)
                    } else {
                        updateRow()
                    }
                }
            }
        }

        for (id, rowView) in self.memberRowViews where !visibleIds.contains(id) {
            self.memberRowViews[id] = nil
            rowView.isHidden = true
            rowView.prepareForReuse()
            self.reusableMemberRowViews.append(rowView)
        }

        // More of a supergroup's members when the last one read comes near the screen's bottom.
        if state.hasMoreMembers && !state.isLoadingMembers && !members.isEmpty {
            let lastBottom = self.membersBlockFrame.minY + self.membersTopInBlock + rowHeight * CGFloat(members.count)
            let screenBottom = self.scrollView.contentOffset.y + self.scrollView.bounds.height
            if lastBottom - screenBottom < Tokens2k17.GroupSettings.loadMoreDistance {
                self.loadMoreMembers?()
            }
        }
    }

    /// The line under a member's name: in edit mode who invited them or «Создатель беседы» where the data says so; else
    /// «бот», «online» or when they were last seen (the person page's words, the phone after a status with a time).
    private func memberLine(_ member: GroupSettings2k17Member, dateFormatter: NotificationsDateFormatter2k17, profileStrings: ProfileScreen2k17Strings, now: Int32) -> (text: String, showsDevice: Bool) {
        if self.model.isEditing {
            if member.role == .creator {
                return (self.strings.creator, false)
            }
            if let inviterId = member.inviterId {
                if inviterId == member.peer.id {
                    return (self.strings.joinedByLink, false)
                }
                if let inviter = member.inviter {
                    return (self.strings.invitedBy(inviter.displayTitle(strings: self.presentationData.strings, displayOrder: self.presentationData.nameDisplayOrder)), false)
                }
            }
        }
        if case let .user(user) = member.peer, user.botInfo != nil {
            return (self.strings.bot, false)
        }
        if let presence = member.presence, friendsScreen2k17OnlineUntil(presence, now: now) != nil {
            return ("online", true)
        }
        let text = profileStrings.status(presence: member.presence, isMyProfile: false, dateFormatter: dateFormatter, now: now)
        var showsDevice = false
        if let presence = member.presence {
            switch relativeUserPresenceStatus(presence, relativeTo: now) {
            case .online, .lastSeen:
                showsDevice = true
            case .offline, .recently, .lastWeek, .lastMonth:
                showsDevice = false
            }
        }
        return (text, showsDevice)
    }

    // MARK: The name's field

    func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool {
        return self.isNameFieldEditable
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        self.nameReturnPressed?()
        return false
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        // A group's title is at most 128 characters (Telegram's group info's limit).
        let current = (textField.text ?? "") as NSString
        let updated = current.replacingCharacters(in: range, with: string)
        return (updated as NSString).length <= 128
    }
}

/// The screen's colours for `theme`: night for a dark theme, day otherwise.
func groupSettings2k17Colors(theme: PresentationTheme) -> Tokens2k17.GroupSettings.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.GroupSettings.night : Tokens2k17.GroupSettings.day
}

/// `text`'s width in `font`, rounded up to a whole point.
private func groupSettings2k17TextWidth(_ text: String, font: UIFont) -> CGFloat {
    return ceil((text as NSString).size(withAttributes: [.font: font]).width)
}

/// A section header's label (in capitals, VoiceOver reads it as a header).
private func groupSettings2k17HeaderLabel() -> UILabel {
    let label = UILabel()
    label.font = Tokens2k17.GroupSettings.headerFont
    label.numberOfLines = 1
    label.lineBreakMode = .byTruncatingTail
    label.accessibilityTraits = .header
    label.isUserInteractionEnabled = false
    return label
}

// MARK: - The bar's text button

/// «Править» / «Готово» on the bar: the text, dimmed while pressed, as the bar buttons of the time were. Its tap target is
/// the bar's height and a little wider than the text (the frame its owner gives it).
private final class GroupSettings2k17BarTextButton: UIControl {
    private let titleLabel: UILabel
    private var font: UIFont = Tokens2k17.GroupSettings.editFont

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the tap target gets touches and not only the text's pixels: a layer that
        // renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = profileHeader2k17TransparentContents

        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true

        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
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
                self.titleLabel.layer.removeAllAnimations()
                self.titleLabel.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.titleLabel.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, font: UIFont, color: UIColor) {
        self.font = font
        self.titleLabel.font = font
        self.titleLabel.text = title
        self.titleLabel.textColor = color
        self.accessibilityLabel = title
    }

    func titleWidth() -> CGFloat {
        return groupSettings2k17TextWidth(self.titleLabel.text ?? "", font: self.font)
    }

    /// The text `textX` from the button's left edge, `textWidth` wide, on the bar title's baseline.
    func updateLayout(textX: CGFloat, textWidth: CGFloat) {
        self.titleLabel.frame = moreScreen2k17TextFrame(font: self.font, x: textX, baseline: Tokens2k17.More.titleBaseline, maxX: textX + textWidth)
    }
}

// MARK: - The name's block

/// The «НАЗВАНИЕ БЕСЕДЫ» block: the rows' colour with hairlines along its top and bottom, the group's name in it (a text
/// field, editable in edit mode when the account may rename the group) and the chevron when it may. Outside edit mode a
/// tap on it (grey while pressed) asks for edit mode.
private final class GroupSettings2k17NameRowView: UIControl {
    let textField: UITextField
    private let chevronView: UIImageView
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    private var colors: Tokens2k17.More.Colors?
    private var isTappable = false

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.textField = UITextField()
        self.textField.font = Tokens2k17.GroupSettings.nameFont
        self.textField.borderStyle = .none
        self.textField.returnKeyType = .done
        self.textField.autocorrectionType = .default
        self.textField.clearButtonMode = .whileEditing
        self.textField.contentVerticalAlignment = .center

        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false
        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.textField)
        self.addSubview(self.chevronView)
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = (self.isHighlighted && self.isTappable) ? colors.itemHighlightedBackground : colors.itemBackground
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
        if self.isTappable {
            self.pressed?()
        } else if self.textField.isUserInteractionEnabled {
            self.textField.becomeFirstResponder()
        }
    }

    func update(isEditable: Bool, isTappable: Bool, showsChevron: Bool, placeholder: String, colors: Tokens2k17.More.Colors, accent: UIColor, keyboardAppearance: UIKeyboardAppearance) {
        self.colors = colors
        self.isTappable = isTappable
        // The field takes touches only while it may be edited; otherwise they are the block's.
        self.textField.isUserInteractionEnabled = isEditable
        if !isEditable && self.textField.isFirstResponder {
            self.textField.resignFirstResponder()
        }
        self.textField.textColor = colors.primaryText
        self.textField.tintColor = accent
        self.textField.keyboardAppearance = keyboardAppearance
        self.textField.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.font: Tokens2k17.GroupSettings.nameFont, .foregroundColor: colors.secondaryText])
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.chevronView.isHidden = !showsChevron
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
        self.accessibilityTraits = isTappable ? .button : .staticText
        self.updateBackground(animated: false)
    }

    /// Lays the block out in its bounds; its content keeps `rightInset` from its right edge.
    func updateLayout(rightInset: CGFloat) {
        let size = self.bounds.size
        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)

        let chevronFrame = moreScreen2k17ChevronFrame(rowWidth: size.width, rowHeight: size.height, rightInset: rightInset)
        self.chevronView.frame = chevronFrame

        let textX = Tokens2k17.GroupSettings.nameTextInset
        let textMaxX = (self.chevronView.isHidden ? size.width - rightInset - Tokens2k17.Settings.footerRight : chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing)
        // The field is the block's height, so that a tap anywhere on the name reaches it; it centres its line in it,
        // which is moved to put the baseline where the reference has it.
        let font = Tokens2k17.GroupSettings.nameFont
        let centeredBaseline = (size.height - font.lineHeight) / 2.0 + font.ascender
        self.textField.frame = CGRect(x: textX, y: Tokens2k17.GroupSettings.nameBaseline - centeredBaseline, width: max(0.0, textMaxX - textX), height: size.height)
    }
}

// MARK: - Rows

/// What a plain row shows.
struct GroupSettings2k17RowModel {
    enum Accessory {
        case none
        case chevron
        /// UIKit's switch of the time; the row reports its flips (`switchChanged`).
        case toggle(isOn: Bool)
        /// A grey value at the right end.
        case value(String)
    }

    var glyph: UIImage? = nil
    var glyphCenterX: CGFloat = 0.0
    var title: String
    var titleFont: UIFont
    var titleColor: UIColor
    var titleLeft: CGFloat
    /// Nil: centred on the row.
    var titleBaseline: CGFloat? = nil
    var accessory: Accessory
    /// The hairline under the row from here to its right edge; nil for none (the block's own hairline).
    var separatorLeft: CGFloat?
    /// A tap does something: the row is grey while pressed.
    var isTappable: Bool
}

/// A plain row of the screen: an optional glyph, the title, and a chevron, a switch or a grey value. Grey while pressed
/// when it does something. Positions are given from the row's left edge inside the left safe inset.
private final class GroupSettings2k17RowView: UIControl {
    private let glyphView: UIImageView
    private let titleLabel: UILabel
    private let valueLabel: UILabel
    private let chevronView: UIImageView
    private let switchView: ClassicSwitchView
    private let separatorView: UIView

    private var model: GroupSettings2k17RowModel?
    private var colors: Tokens2k17.More.Colors?

    var pressed: (() -> Void)?
    var switchChanged: ((Bool) -> Void)?

    override init(frame: CGRect) {
        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false
        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false
        self.valueLabel = UILabel()
        self.valueLabel.font = Tokens2k17.GroupSettings.valueFont
        self.valueLabel.numberOfLines = 1
        self.valueLabel.textAlignment = .right
        self.valueLabel.isUserInteractionEnabled = false
        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false
        // The app's classic switch (iOS 13-18's, not iOS 26's glass one), as the settings' switch rows have it.
        self.switchView = ClassicSwitchView()
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.glyphView)
        self.addSubview(self.titleLabel)
        self.addSubview(self.valueLabel)
        self.addSubview(self.chevronView)
        self.addSubview(self.switchView)
        self.addSubview(self.separatorView)

        self.isAccessibilityElement = true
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
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = (self.isHighlighted && (self.model?.isTappable ?? false)) ? colors.itemHighlightedBackground : colors.itemBackground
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
        if self.model?.isTappable ?? false {
            self.pressed?()
        }
    }

    @objc private func switchValueChanged() {
        self.switchChanged?(self.switchView.isOn)
    }

    func update(model: GroupSettings2k17RowModel, colors: Tokens2k17.More.Colors, settingsColors: Tokens2k17.Settings.Colors) {
        self.model = model
        self.colors = colors

        self.glyphView.image = model.glyph
        self.glyphView.isHidden = model.glyph == nil
        self.titleLabel.text = model.title
        self.titleLabel.font = model.titleFont
        self.titleLabel.textColor = model.titleColor

        var showsChevron = false
        var showsSwitch = false
        var value: String?
        switch model.accessory {
        case .none:
            break
        case .chevron:
            showsChevron = true
        case let .toggle(isOn):
            showsSwitch = true
            // The setting's own value; the user's flip has moved the switch already.
            if self.switchView.isOn != isOn {
                self.switchView.setOn(isOn, animated: false)
            }
        case let .value(text):
            value = text
        }
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.chevronView.alpha = showsChevron ? 1.0 : 0.0
        self.switchView.alpha = showsSwitch ? 1.0 : 0.0
        self.switchView.isUserInteractionEnabled = showsSwitch
        self.switchView.onTintColor = settingsColors.switchOn
        self.switchView.offTintColor = settingsColors.switchOff
        self.valueLabel.text = value
        self.valueLabel.textColor = settingsColors.value
        self.valueLabel.isHidden = value == nil

        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = model.separatorLeft == nil
        self.updateBackground(animated: false)

        // A switch row is read as its switch, which carries the title; the others as a button or a text.
        self.isAccessibilityElement = !showsSwitch
        self.switchView.accessibilityLabel = showsSwitch ? model.title : nil
        self.accessibilityLabel = model.title
        self.accessibilityValue = value
        self.accessibilityTraits = model.isTappable ? .button : .staticText
        self.setNeedsLayout()
    }

    /// Lays the row out in its bounds; its content keeps `leftInset` and `rightInset` from its sides.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        guard let model = self.model else {
            return
        }
        let size = self.bounds.size

        if let glyph = model.glyph {
            let glyphSize = glyph.size
            self.glyphView.frame = CGRect(x: moreScreen2k17Round(leftInset + model.glyphCenterX - glyphSize.width / 2.0), y: moreScreen2k17Round((size.height - glyphSize.height) / 2.0), width: glyphSize.width, height: glyphSize.height)
        }

        let switchSize = ClassicSwitchView.classicSize
        let switchFrame = CGRect(x: size.width - rightInset - Tokens2k17.Settings.switchRightInset - switchSize.width, y: floorToScreenPixels((size.height - switchSize.height) / 2.0), width: switchSize.width, height: switchSize.height)
        self.switchView.frame = switchFrame
        let chevronFrame = moreScreen2k17ChevronFrame(rowWidth: size.width, rowHeight: size.height, rightInset: rightInset)
        self.chevronView.frame = chevronFrame

        let titleX = leftInset + model.titleLeft
        var titleMaxX = size.width - rightInset - Tokens2k17.Settings.footerRight
        if self.switchView.alpha > 0.0 {
            titleMaxX = switchFrame.minX - Tokens2k17.More.titleTrailingSpacing
        } else if self.chevronView.alpha > 0.0 {
            titleMaxX = chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing
        }
        let baseline = model.titleBaseline ?? groupSettings2k17CenteredBaseline(font: model.titleFont, rowHeight: size.height)
        if !self.valueLabel.isHidden {
            // The value keeps its width up to half the row; the title is cut short before it.
            let valueMaxX = size.width - rightInset - Tokens2k17.GroupSettings.valueRightInset
            let valueFittingWidth = ceil(self.valueLabel.sizeThatFits(CGSize(width: size.width, height: size.height)).width)
            let valueWidth = min(valueFittingWidth, max(0.0, (valueMaxX - titleX) / 2.0))
            self.valueLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.valueFont, x: valueMaxX - valueWidth, baseline: baseline, maxX: valueMaxX)
            titleMaxX = min(titleMaxX, valueMaxX - valueWidth - Tokens2k17.Settings.valueLeadingSpacing)
        }
        self.titleLabel.frame = moreScreen2k17TextFrame(font: model.titleFont, x: titleX, baseline: baseline, maxX: max(titleX, titleMaxX))

        if let separatorLeft = model.separatorLeft {
            let separatorX = leftInset + separatorLeft
            self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        }
    }
}

/// The baseline of a line of `font` centred in a row `rowHeight` tall (the reference's rows centre their titles: «Звук»
/// 30.5 pt below the top of its 49 pt row, «Показать вложения» 28 pt in its 44 pt one).
private func groupSettings2k17CenteredBaseline(font: UIFont, rowHeight: CGFloat) -> CGFloat {
    return rowHeight / 2.0 + (font.ascender + font.descender) / 2.0 + 0.5
}

// MARK: - A member's row

/// A member's row: the avatar (the creator's ★ badge over its corner), the name, the status under it (the phone after a
/// status with a time), an admin's rank at the right; in edit mode, for a member the account may remove, the red delete
/// control at the left and the rest moved right. Grey while pressed outside edit mode; reused for other members as the
/// list scrolls.
private final class GroupSettings2k17MemberRowView: UIControl {
    private let avatarNode: AvatarNode
    private let badgeView: UIImageView
    private let nameLabel: UILabel
    private let statusLabel: UILabel
    private let deviceView: UIImageView
    private let rankLabel: UILabel
    private let removeButton: GroupSettings2k17RemoveButton
    private let separatorView: UIView

    private(set) var member: GroupSettings2k17Member?
    private var colors: Tokens2k17.More.Colors?
    private var isEditingRow = false
    private var showsDevice = false
    private var hasSeparator = true
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    var pressed: (() -> Void)?
    var removePressed: (() -> Void)?

    override init(frame: CGRect) {
        self.avatarNode = AvatarNode(font: Tokens2k17.GroupSettings.avatarFont)
        self.avatarNode.isUserInteractionEnabled = false
        self.badgeView = UIImageView()
        self.badgeView.isUserInteractionEnabled = false
        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.GroupSettings.memberNameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail
        self.nameLabel.isUserInteractionEnabled = false
        self.statusLabel = UILabel()
        self.statusLabel.font = Tokens2k17.GroupSettings.memberStatusFont
        self.statusLabel.numberOfLines = 1
        self.statusLabel.lineBreakMode = .byTruncatingTail
        self.statusLabel.isUserInteractionEnabled = false
        self.deviceView = UIImageView()
        self.deviceView.isUserInteractionEnabled = false
        self.rankLabel = UILabel()
        self.rankLabel.font = Tokens2k17.GroupSettings.rankFont
        self.rankLabel.numberOfLines = 1
        self.rankLabel.textAlignment = .right
        self.rankLabel.isUserInteractionEnabled = false
        self.removeButton = GroupSettings2k17RemoveButton()
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.avatarNode.view)
        self.addSubview(self.badgeView)
        self.addSubview(self.nameLabel)
        self.addSubview(self.statusLabel)
        self.addSubview(self.deviceView)
        self.addSubview(self.rankLabel)
        self.addSubview(self.separatorView)
        self.addSubview(self.removeButton)

        self.isAccessibilityElement = true
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
        self.removeButton.pressed = { [weak self] in
            self?.removePressed?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            self.updateBackground(animated: !self.isHighlighted)
        }
    }

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = (self.isHighlighted && !self.isEditingRow) ? colors.itemHighlightedBackground : colors.itemBackground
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
        // In edit mode the rows are not opened, as UIKit's table did not select them.
        if !self.isEditingRow {
            self.pressed?()
        }
    }

    func prepareForReuse() {
        self.member = nil
        self.layer.removeAllAnimations()
    }

    func update(context: AccountContext, theme: PresentationTheme, member: GroupSettings2k17Member, name: String, status: String, showsDevice: Bool, rank: String?, isEditing: Bool, hasSeparator: Bool, colors: Tokens2k17.More.Colors, screenColors: Tokens2k17.GroupSettings.Colors, strings: GroupSettings2k17Strings) {
        let previousId = self.member?.peer.id
        self.member = member
        self.colors = colors
        self.isEditingRow = isEditing
        self.showsDevice = showsDevice
        self.hasSeparator = hasSeparator

        let avatarSize = Tokens2k17.GroupSettings.avatarSize
        self.avatarNode.setPeer(context: context, theme: theme, peer: member.peer, displayDimensions: CGSize(width: avatarSize, height: avatarSize))
        self.badgeView.image = member.role == .creator ? groupSettings2k17BadgeImage(ring: colors.itemBackground, disc: screenColors.badge, star: screenColors.badgeStar) : nil
        self.badgeView.isHidden = member.role != .creator

        self.nameLabel.text = name
        self.nameLabel.textColor = screenColors.memberName
        self.statusLabel.text = status
        self.statusLabel.textColor = screenColors.memberStatus
        self.deviceView.image = ProfileIcon2k17.device.image(color: screenColors.memberStatus)
        self.deviceView.isHidden = !showsDevice
        self.rankLabel.text = rank
        self.rankLabel.textColor = screenColors.memberStatus
        self.rankLabel.isHidden = rank == nil

        self.removeButton.update(disc: screenColors.remove, bar: screenColors.removeBar, accessibilityLabel: strings.removeMember)
        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator

        // A row taken for another member drops what it was doing (a press, a move) and is laid out at once.
        if previousId != member.peer.id {
            self.layer.removeAllAnimations()
        }
        self.updateBackground(animated: false)

        var accessibilityParts = [name]
        if let rank {
            accessibilityParts.append(rank)
        }
        accessibilityParts.append(status)
        self.accessibilityLabel = accessibilityParts.joined(separator: ", ")
        self.accessibilityTraits = isEditing ? .staticText : .button
        // The row is one element for VoiceOver: its delete control is offered as the row's action.
        if isEditing && member.canRemove {
            self.accessibilityCustomActions = [UIAccessibilityCustomAction(name: strings.removeMember, actionHandler: { [weak self] _ in
                self?.removePressed?()
                return true
            })]
        } else {
            self.accessibilityCustomActions = nil
        }
        self.setNeedsLayout()
    }

    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.layoutContent()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.layoutContent()
    }

    private func layoutContent() {
        let size = self.bounds.size
        let leftInset = self.leftInset
        let rightInset = self.rightInset
        let canRemove = self.isEditingRow && (self.member?.canRemove ?? false)
        let shift = canRemove ? Tokens2k17.GroupSettings.editShift : 0.0

        // The delete control slides in from the left with the row's content, and fades.
        let removeTapSize = Tokens2k17.GroupSettings.removeTapSize
        let removeCenterX = leftInset + Tokens2k17.GroupSettings.removeCenterX - (canRemove ? 0.0 : Tokens2k17.GroupSettings.editShift)
        self.removeButton.frame = CGRect(x: removeCenterX - removeTapSize / 2.0, y: floorToScreenPixels((size.height - removeTapSize) / 2.0), width: removeTapSize, height: removeTapSize)
        self.removeButton.alpha = canRemove ? 1.0 : 0.0
        self.removeButton.isUserInteractionEnabled = canRemove

        let avatarSize = Tokens2k17.GroupSettings.avatarSize
        let avatarFrame = CGRect(x: leftInset + Tokens2k17.GroupSettings.avatarLeft + shift, y: floorToScreenPixels((size.height - avatarSize) / 2.0), width: avatarSize, height: avatarSize)
        self.avatarNode.frame = avatarFrame
        if let badgeImage = self.badgeView.image {
            let badgeSize = badgeImage.size
            let center = CGPoint(x: avatarFrame.midX + Tokens2k17.GroupSettings.badgeCenterOffset, y: avatarFrame.midY + Tokens2k17.GroupSettings.badgeCenterOffset)
            self.badgeView.frame = CGRect(x: center.x - badgeSize.width / 2.0, y: center.y - badgeSize.height / 2.0, width: badgeSize.width, height: badgeSize.height)
        }

        let textX = leftInset + Tokens2k17.GroupSettings.memberTextLeft + shift
        let textMaxX = size.width - rightInset - Tokens2k17.GroupSettings.memberTextRightInset
        var nameMaxX = textMaxX
        if !self.rankLabel.isHidden {
            let rankWidth = min(ceil(self.rankLabel.sizeThatFits(CGSize(width: size.width, height: size.height)).width), max(0.0, (textMaxX - textX) / 2.0))
            self.rankLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.rankFont, x: textMaxX - rankWidth, baseline: Tokens2k17.GroupSettings.memberNameBaseline, maxX: textMaxX)
            nameMaxX = textMaxX - rankWidth - Tokens2k17.GroupSettings.rankSpacing
        }
        self.nameLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.memberNameFont, x: textX, baseline: Tokens2k17.GroupSettings.memberNameBaseline, maxX: max(textX, nameMaxX))

        // The status as wide as its text rounded up to a whole point, the phone deviceSpacing after it.
        let deviceSize = ProfileIcon2k17.deviceSize
        let deviceSpace = self.showsDevice ? Tokens2k17.GroupSettings.deviceSpacing + deviceSize.width : 0.0
        let statusMaxWidth = max(0.0, textMaxX - textX - deviceSpace)
        let statusWidth = min(groupSettings2k17TextWidth(self.statusLabel.text ?? "", font: Tokens2k17.GroupSettings.memberStatusFont), statusMaxWidth)
        self.statusLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.GroupSettings.memberStatusFont, x: textX, baseline: Tokens2k17.GroupSettings.memberStatusBaseline, maxX: textX + statusWidth)
        self.deviceView.frame = CGRect(x: textX + statusWidth + Tokens2k17.GroupSettings.deviceSpacing, y: moreScreen2k17Round(Tokens2k17.GroupSettings.memberStatusBaseline + Tokens2k17.GroupSettings.deviceBelowBaseline - deviceSize.height), width: deviceSize.width, height: deviceSize.height)

        // The hairline stays where it is in edit mode, as the reference's.
        let separatorX = leftInset + Tokens2k17.GroupSettings.memberSeparatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}

/// UIKit's red delete control of the time in a member's row: the disc with its white bar, in a larger tap target.
private final class GroupSettings2k17RemoveButton: UIControl {
    private let discView: UIImageView

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.discView = UIImageView()
        self.discView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.layer.contents = profileHeader2k17TransparentContents
        self.addSubview(self.discView)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            self.discView.alpha = self.isHighlighted ? Tokens2k17.More.highlightedAlpha : 1.0
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(disc: UIColor, bar: UIColor, accessibilityLabel: String) {
        self.discView.image = groupSettings2k17RemoveImage(disc: disc, bar: bar)
        self.accessibilityLabel = accessibilityLabel
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = Tokens2k17.GroupSettings.removeSize
        self.discView.frame = CGRect(x: floorToScreenPixels((self.bounds.width - size) / 2.0), y: floorToScreenPixels((self.bounds.height - size) / 2.0), width: size, height: size)
    }
}

// MARK: - Glyphs

private var groupSettings2k17ImageCache: [String: UIImage] = [:]

/// An image drawn once per key; main thread only.
private func groupSettings2k17CachedImage(key: String, size: CGSize, draw: (CGContext, CGSize) -> Void) -> UIImage {
    if let image = groupSettings2k17ImageCache[key] {
        return image
    }
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        draw(rendererContext.cgContext, size)
    }
    groupSettings2k17ImageCache[key] = image
    return image
}

/// «Добавить участника»'s plus: two 2 pt strokes across an 18 pt square.
private func groupSettings2k17PlusImage(color: UIColor) -> UIImage {
    let side = Tokens2k17.GroupSettings.addGlyphSize
    let line = Tokens2k17.GroupSettings.addGlyphLineWidth
    return groupSettings2k17CachedImage(key: "plus-\(color.argb)", size: CGSize(width: side, height: side), draw: { context, size in
        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: (size.width - line) / 2.0, y: 0.0, width: line, height: size.height))
        context.fill(CGRect(x: 0.0, y: (size.height - line) / 2.0, width: size.width, height: line))
    })
}

/// The delete control: a red disc with a white bar across its middle.
private func groupSettings2k17RemoveImage(disc: UIColor, bar: UIColor) -> UIImage {
    let side = Tokens2k17.GroupSettings.removeSize
    let barSize = Tokens2k17.GroupSettings.removeBarSize
    return groupSettings2k17CachedImage(key: "remove-\(disc.argb)-\(bar.argb)", size: CGSize(width: side, height: side), draw: { context, size in
        context.setFillColor(disc.cgColor)
        context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
        context.setFillColor(bar.cgColor)
        context.fill(CGRect(x: (size.width - barSize.width) / 2.0, y: (size.height - barSize.height) / 2.0, width: barSize.width, height: barSize.height))
    })
}

/// The creator's badge: a ring of the row's colour, the blue disc in it and a white five-pointed star.
private func groupSettings2k17BadgeImage(ring: UIColor, disc: UIColor, star: UIColor) -> UIImage {
    let discSize = Tokens2k17.GroupSettings.badgeSize
    let ringWidth = Tokens2k17.GroupSettings.badgeRingWidth
    let side = discSize + ringWidth * 2.0
    return groupSettings2k17CachedImage(key: "badge-\(ring.argb)-\(disc.argb)-\(star.argb)", size: CGSize(width: side, height: side), draw: { context, size in
        context.setFillColor(ring.cgColor)
        context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
        context.setFillColor(disc.cgColor)
        context.fillEllipse(in: CGRect(x: ringWidth, y: ringWidth, width: discSize, height: discSize))

        let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0 + 0.25)
        let outerRadius = Tokens2k17.GroupSettings.badgeStarOuterRadius
        let innerRadius = Tokens2k17.GroupSettings.badgeStarInnerRadius
        context.setFillColor(star.cgColor)
        context.setLineJoin(.round)
        for index in 0 ..< 10 {
            let radius = index % 2 == 0 ? outerRadius : innerRadius
            // The first point straight up, y going down.
            let angle = -CGFloat.pi / 2.0 + CGFloat(index) * CGFloat.pi / 5.0
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 {
                context.move(to: point)
            } else {
                context.addLine(to: point)
            }
        }
        context.closePath()
        context.fillPath()
    })
}
