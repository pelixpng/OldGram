import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import ChatListUI

// OldGram: the 2к17 Messages tab's title menu and chat folders (MessagesScreen2k17). The title is «Сообщения ⌄»: a tap
// opens a menu under the bar with two switches, "Папки" (Telegram's chat folders as tabs under the search band) and
// "Каналы" (channels in the dialogs too), both off at first, and while the folders are on "Настроить папки" (Telegram's
// folder settings). The folder tabs are Telegram's folders in its order, with their unread counts (ChatListUI's
// chatListFilterItems, as Telegram's own tabs have them); a tab shows that folder's chats (MessagesFeed2k17). Metrics are
// in Tokens2k17.Messages.Menu and .Folders.
// OldGram: above the switches the menu has «Сообщения» and «Архив», as the News tab's title menu has «Новости» and
// «Архив»: the list shown is checked, and a tap on the other shows it in the tab (the title then names it, «Архив ⌄»).
// A tap anywhere outside the panel closes the menu: on the dimmed screen, on the bar (but for the title, which closes it
// itself), on the tab bar's tab.

/// The switches of the title's menu: the app's (UserDefaults), the same for every account, off until they are switched on.
enum MessagesSettings2k17 {
    private static let showsFoldersKey = "OldGram.2k17.Messages.showsFolders"
    private static let showsChannelsKey = "OldGram.2k17.Messages.showsChannels"

    /// Telegram's chat folders as tabs under the search band.
    static var showsFolders: Bool {
        get {
            return UserDefaults.standard.bool(forKey: MessagesSettings2k17.showsFoldersKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: MessagesSettings2k17.showsFoldersKey)
        }
    }

    /// Channels among the dialogs (and in the folders), as Telegram lists them.
    static var showsChannels: Bool {
        get {
            return UserDefaults.standard.bool(forKey: MessagesSettings2k17.showsChannelsKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: MessagesSettings2k17.showsChannelsKey)
        }
    }
}

/// The menu's and the folder tabs' texts, in Russian and English, as MessagesScreen2k17Strings has the tab's.
struct MessagesMenu2k17Strings {
    /// The lists the menu switches between: the dialogs (the tab's name) and the archive.
    let messages: String
    let archive: String
    let folders: String
    let channels: String
    let editFolders: String
    let allChats: String
    /// The only tab after "Все чаты" while the account has no folders: Telegram's folder settings.
    let createFolder: String
    /// What VoiceOver says for the title (it opens the menu) and for an unread count.
    let titleHint: String
    let unread: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.messages = TabBar2k17Strings(languageCode: languageCode).messages
        if languageCode.lowercased().hasPrefix("ru") {
            self.archive = "Архив"
            self.folders = "Папки"
            self.channels = "Каналы"
            self.editFolders = "Настроить папки"
            self.allChats = "Все чаты"
            self.createFolder = "Создать папку"
            self.titleHint = "Показывает настройки списка"
            self.unread = "непрочитанных"
        } else {
            self.archive = "Archive"
            self.folders = "Folders"
            self.channels = "Channels"
            self.editFolders = "Edit Folders"
            self.allChats = "All Chats"
            self.createFolder = "Create a Folder"
            self.titleHint = "Shows the list's settings"
            self.unread = "unread"
        }
    }
}

/// A folder tab: All Chats (no id, no data) or one of the account's folders.
struct MessagesFolder2k17: Equatable {
    let id: Int32?
    /// The folder's own title; nil for All Chats, which takes the strings'.
    let title: String?
    /// What the folder holds (its chat types, chats and rules); nil for All Chats.
    let data: ChatListFilterData?
    let unreadCount: Int
    /// Some of the unread chats are not muted: the counter is blue rather than grey.
    let hasUnmutedUnread: Bool
}

/// The account's folders in Telegram's order, with their unread counts, live. Main thread only.
final class MessagesFolders2k17 {
    /// Nil before Telegram's first answer.
    private(set) var folders: [MessagesFolder2k17]?
    /// Called on the main thread when `folders` change.
    var updated: (() -> Void)?
    private var disposable: Disposable?

    init(context: AccountContext) {
        self.disposable = (chatListFilterItems(context: context)
        |> deliverOnMainQueue).start(next: { [weak self] result in
            guard let self else {
                return
            }
            let folders = result.1.map { item -> MessagesFolder2k17 in
                switch item.0 {
                case .allChats:
                    return MessagesFolder2k17(id: nil, title: nil, data: nil, unreadCount: 0, hasUnmutedUnread: false)
                case let .filter(id, title, _, data):
                    return MessagesFolder2k17(id: id, title: title.text, data: data, unreadCount: item.1, hasUnmutedUnread: item.2)
                }
            }
            if self.folders != folders {
                self.folders = folders
                self.updated?()
            }
        })
    }

    deinit {
        self.disposable?.dispose()
    }
}

/// An image with nothing in it, for the layer contents of views that draw nothing themselves but must get touches (root
/// CLAUDE.md, "iOS 26/27 windows and touch delivery"). The News title menu's rows take it too (NewsMenu2k17View).
let messagesMenu2k17ClearImage: CGImage? = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
    context.clear(CGRect(origin: CGPoint(), size: size))
})?.cgImage

/// The chevron after the title, pointing down, in `color`.
private func messagesMenu2k17Chevron(color: UIColor) -> UIImage {
    let size = Tokens2k17.Messages.Menu.titleChevronSize
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    return UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        let lineWidth = Tokens2k17.Messages.Menu.titleChevronLineWidth
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let inset = lineWidth / 2.0
        context.move(to: CGPoint(x: inset, y: inset))
        context.addLine(to: CGPoint(x: size.width / 2.0, y: size.height - inset))
        context.addLine(to: CGPoint(x: size.width - inset, y: inset))
        context.strokePath()
    }
}

/// The bar's title with the chevron after it; a tap opens or closes the menu. It dims while pressed, as the bar's buttons.
/// The News tab's title is one too (NewsScreen2k17).
final class MessagesTitleButton2k17: UIControl {
    private let titleLabel: UILabel
    private let chevronView: UIImageView
    private var chevronColor: UIColor?

    var pressed: (() -> Void)?

    /// The menu is open: the chevron points up.
    var isOpen: Bool = false {
        didSet {
            if self.isOpen != oldValue {
                UIView.animate(withDuration: Tokens2k17.Messages.Menu.animationDuration, animations: {
                    self.chevronView.transform = self.isOpen ? CGAffineTransform(rotationAngle: CGFloat.pi) : CGAffineTransform.identity
                })
                self.accessibilityTraits = self.isOpen ? [.button, .selected] : .button
            }
        }
    }

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false
        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the title's area gets touches, not only the letters.
        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.titleLabel)
        self.addSubview(self.chevronView)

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
                self.layer.removeAllAnimations()
                self.alpha = Tokens2k17.More.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, color: UIColor, hint: String) {
        self.titleLabel.text = title
        self.titleLabel.textColor = color
        if self.chevronColor != color {
            self.chevronColor = color
            self.chevronView.image = messagesMenu2k17Chevron(color: color)
        }
        self.accessibilityLabel = title
        self.accessibilityHint = hint
        self.setNeedsLayout()
    }

    /// The width of the title and the chevron after it.
    var contentWidth: CGFloat {
        return self.titleWidth + Tokens2k17.Messages.Menu.titleChevronSpacing + Tokens2k17.Messages.Menu.titleChevronSize.width
    }

    /// The width of the title alone (News centres it, the chevron hanging after it).
    var titleWidth: CGFloat {
        return ceil(self.titleLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
    }

    /// The title's baseline in the button (the bar's title baseline, the button being the bar under the status bar).
    var baseline: CGFloat = Tokens2k17.More.titleBaseline

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let chevronSize = Tokens2k17.Messages.Menu.titleChevronSize
        let titleMaxX = max(0.0, size.width - Tokens2k17.Messages.Menu.titleChevronSpacing - chevronSize.width)
        let titleWidth = min(ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: size.height)).width), titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: 0.0, baseline: self.baseline, maxX: titleWidth)
        // The chevron is turned about its centre: its frame is set through bounds and centre, the transform kept.
        let chevronCenter = CGPoint(x: titleWidth + Tokens2k17.Messages.Menu.titleChevronSpacing + chevronSize.width / 2.0, y: self.baseline - Tokens2k17.Messages.Menu.titleChevronBaselineOffset)
        self.chevronView.bounds = CGRect(origin: CGPoint(), size: chevronSize)
        self.chevronView.center = CGPoint(x: moreScreen2k17Round(chevronCenter.x), y: moreScreen2k17Round(chevronCenter.y))
    }
}

/// The margin around the checkmark's ink in its image, so that the image's size is whole points.
private let messagesMenu2k17CheckmarkMargin = CGSize(width: 0.5, height: 0.75)

private var messagesMenu2k17CheckmarkImages: [UInt32: UIImage] = [:]

/// The title menu's checkmark (Tokens2k17.TitleMenu.checkmarkSize, the same strokes as TitleMenu2k17View's) in `color`,
/// with messagesMenu2k17CheckmarkMargin around its ink. Cached per colour; main thread only.
private func messagesMenu2k17Checkmark(color: UIColor) -> UIImage {
    let key = color.argb
    if let image = messagesMenu2k17CheckmarkImages[key] {
        return image
    }
    let inkSize = Tokens2k17.TitleMenu.checkmarkSize
    let margin = messagesMenu2k17CheckmarkMargin
    let size = CGSize(width: inkSize.width + margin.width * 2.0, height: inkSize.height + margin.height * 2.0)
    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreenScale
    format.opaque = false
    format.preferredRange = .standard
    let image = UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
        let context = rendererContext.cgContext
        context.translateBy(x: margin.width, y: margin.height)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(Tokens2k17.TitleMenu.checkmarkLineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.move(to: CGPoint(x: 0.9, y: 7.25))
        context.addLine(to: CGPoint(x: 5.25, y: 11.6))
        context.addLine(to: CGPoint(x: 16.1, y: 0.9))
        context.strokePath()
    }
    messagesMenu2k17CheckmarkImages[key] = image
    return image
}

/// The menu under the bar: «Сообщения» and «Архив» (the list shown checked), the switches "Папки" and "Каналы", and
/// "Настроить папки" while the folders are on, over the dimmed content; a tap anywhere outside the panel but on the
/// title (the dimmed part, the rest of the bar) closes it.
final class MessagesMenu2k17View: UIView {
    private let dimView: UIControl
    /// Over the bar but for the title: a tap there closes the menu too (the compose glyph under it is not pressed).
    private let barDismissView: UIControl
    /// The panel's clip, from the bar's bottom edge down to the panel's bottom: the panel slides out from under that
    /// edge, and under the clip only the dimming takes touches.
    private let panelClipView: UIView
    private let panelView: UIView
    private let messagesRow: MessagesMenu2k17CheckRow
    private let archiveRow: MessagesMenu2k17CheckRow
    private let foldersRow: MessagesMenu2k17SwitchRow
    private let channelsRow: MessagesMenu2k17SwitchRow
    private let editRow: MessagesMenu2k17ActionRow
    /// The hairline under each row but the last shown.
    private let separatorViews: [UIView]
    private let bottomSeparatorView: UIView
    private var isDark: Bool = false
    private var currentLayout: (size: CGSize, top: CGFloat, titleFrame: CGRect, leftInset: CGFloat, rightInset: CGFloat)?

    /// «Сообщения» (false) or «Архив» (true) was pressed.
    var listSelected: ((Bool) -> Void)?
    var foldersChanged: ((Bool) -> Void)?
    var channelsChanged: ((Bool) -> Void)?
    var editFoldersPressed: (() -> Void)?
    var dismissRequested: (() -> Void)?

    override init(frame: CGRect) {
        self.dimView = UIControl()
        self.dimView.backgroundColor = UIColor.black
        self.barDismissView = UIControl()
        // It draws nothing over the bar, but must get touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.barDismissView.layer.contents = messagesMenu2k17ClearImage
        self.barDismissView.isAccessibilityElement = false
        self.panelClipView = UIView()
        self.panelClipView.clipsToBounds = true
        self.panelView = UIView()
        self.panelView.clipsToBounds = true
        self.messagesRow = MessagesMenu2k17CheckRow()
        self.archiveRow = MessagesMenu2k17CheckRow()
        self.foldersRow = MessagesMenu2k17SwitchRow()
        self.channelsRow = MessagesMenu2k17SwitchRow()
        self.editRow = MessagesMenu2k17ActionRow()
        self.separatorViews = [UIView(), UIView(), UIView(), UIView()]
        self.bottomSeparatorView = UIView()

        super.init(frame: frame)

        self.addSubview(self.dimView)
        self.addSubview(self.barDismissView)
        self.addSubview(self.panelClipView)
        self.panelClipView.addSubview(self.panelView)
        for row in self.rows {
            self.panelView.addSubview(row)
        }
        for separatorView in self.separatorViews {
            separatorView.isUserInteractionEnabled = false
            self.panelView.addSubview(separatorView)
        }
        self.bottomSeparatorView.isUserInteractionEnabled = false
        self.panelView.addSubview(self.bottomSeparatorView)

        self.dimView.addTarget(self, action: #selector(self.dimTapped), for: .touchUpInside)
        self.dimView.isAccessibilityElement = false
        self.barDismissView.addTarget(self, action: #selector(self.dimTapped), for: .touchUpInside)
        self.messagesRow.pressed = { [weak self] in
            self?.listSelected?(false)
        }
        self.archiveRow.pressed = { [weak self] in
            self?.listSelected?(true)
        }
        self.foldersRow.valueChanged = { [weak self] value in
            self?.foldersChanged?(value)
        }
        self.channelsRow.valueChanged = { [weak self] value in
            self?.channelsChanged?(value)
        }
        self.editRow.pressed = { [weak self] in
            self?.editFoldersPressed?()
        }
        self.accessibilityViewIsModal = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The rows from the top; "Настроить папки" is hidden while the folders are off.
    private var rows: [UIView] {
        return [self.messagesRow, self.archiveRow, self.foldersRow, self.channelsRow, self.editRow]
    }

    @objc private func dimTapped() {
        self.dismissRequested?()
    }

    /// VoiceOver's escape gesture closes the menu, as a tap on the dimmed screen does.
    override func accessibilityPerformEscape() -> Bool {
        self.dismissRequested?()
        return true
    }

    func update(strings: MessagesMenu2k17Strings, colors: Tokens2k17.More.Colors, accent: UIColor, isDark: Bool, showsArchive: Bool, showsFolders: Bool, showsChannels: Bool) {
        self.isDark = isDark
        self.panelView.backgroundColor = colors.itemBackground
        for separatorView in self.separatorViews {
            separatorView.backgroundColor = colors.separator
        }
        self.bottomSeparatorView.backgroundColor = colors.separator
        let checkmark = messagesMenu2k17Checkmark(color: accent)
        self.messagesRow.update(title: strings.messages, isChecked: !showsArchive, checkmark: checkmark, colors: colors)
        self.archiveRow.update(title: strings.archive, isChecked: showsArchive, checkmark: checkmark, colors: colors)
        self.foldersRow.update(title: strings.folders, isOn: showsFolders, colors: colors, accent: accent)
        self.channelsRow.update(title: strings.channels, isOn: showsChannels, colors: colors, accent: accent)
        self.editRow.update(title: strings.editFolders, colors: colors, accent: accent)
        self.editRow.isHidden = !showsFolders
        if let currentLayout = self.currentLayout {
            self.updateLayout(size: currentLayout.size, top: currentLayout.top, titleFrame: currentLayout.titleFrame, leftInset: currentLayout.leftInset, rightInset: currentLayout.rightInset)
        }
    }

    /// The rows shown, from the top.
    private var visibleRows: [UIView] {
        return self.rows.filter { !$0.isHidden }
    }

    /// The panel's height: a row per list, per switch, and the folder settings' row while the folders are on.
    private var panelHeight: CGFloat {
        return Tokens2k17.More.rowHeight * CGFloat(self.visibleRows.count)
    }

    /// The menu over a screen `size` big, its panel from `top` (the bar's bottom); `titleFrame` is the bar's title in
    /// the menu's space, which keeps its own touches.
    func updateLayout(size: CGSize, top: CGFloat, titleFrame: CGRect, leftInset: CGFloat, rightInset: CGFloat) {
        self.currentLayout = (size, top, titleFrame, leftInset, rightInset)
        self.dimView.frame = CGRect(x: 0.0, y: top, width: size.width, height: max(0.0, size.height - top))
        if self.dimView.layer.animationKeys() == nil {
            self.dimView.alpha = self.dimAlpha
        }
        self.barDismissView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: top)
        let rowHeight = Tokens2k17.More.rowHeight
        let panelHeight = self.panelHeight
        // The clip only as tall as the panel: below it the dimming must get the taps that close the menu.
        self.panelClipView.frame = CGRect(x: 0.0, y: top, width: size.width, height: min(panelHeight, max(0.0, size.height - top)))
        if self.panelView.layer.animationKeys() == nil {
            self.panelView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: panelHeight)
        } else {
            self.panelView.bounds = CGRect(x: 0.0, y: 0.0, width: size.width, height: panelHeight)
        }
        let visibleRows = self.visibleRows
        for (index, row) in visibleRows.enumerated() {
            row.frame = CGRect(x: 0.0, y: rowHeight * CGFloat(index), width: size.width, height: rowHeight)
            if let row = row as? MessagesMenu2k17SwitchRow {
                row.updateLayout(leftInset: leftInset, rightInset: rightInset)
            } else if let row = row as? MessagesMenu2k17ActionRow {
                row.updateLayout(leftInset: leftInset)
            } else if let row = row as? MessagesMenu2k17CheckRow {
                row.updateLayout(leftInset: leftInset, rightInset: rightInset)
            }
        }
        let separatorX = leftInset + Tokens2k17.Messages.Menu.rowTitleLeftInset
        for (index, separatorView) in self.separatorViews.enumerated() {
            separatorView.isHidden = index >= visibleRows.count - 1
            separatorView.frame = CGRect(x: separatorX, y: rowHeight * CGFloat(index + 1) - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
        }
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: panelHeight - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }

    private var dimAlpha: CGFloat {
        return self.isDark ? Tokens2k17.Messages.Menu.nightDimAlpha : Tokens2k17.Messages.Menu.dimAlpha
    }

    /// Nothing on the bar's title: the title under the menu keeps its touches there (it closes the menu). The rest of the
    /// bar is the menu's, and closes it.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if let currentLayout = self.currentLayout, point.y < currentLayout.top, currentLayout.titleFrame.contains(point) {
            return false
        }
        return super.point(inside: point, with: event)
    }

    /// The panel slides down from the bar's bottom edge (its clip hides it above that edge) and the dimming fades in.
    func animateIn() {
        let panelFrame = self.panelView.frame
        self.panelView.frame = panelFrame.offsetBy(dx: 0.0, dy: -panelFrame.height)
        self.dimView.alpha = 0.0
        UIView.animate(withDuration: Tokens2k17.Messages.Menu.animationDuration, delay: 0.0, options: [.curveEaseOut], animations: {
            self.panelView.frame = panelFrame
            self.dimView.alpha = self.dimAlpha
        })
    }

    /// The panel slides back up and the dimming fades out; then `completion`.
    func animateOut(completion: @escaping () -> Void) {
        self.isUserInteractionEnabled = false
        let panelFrame = self.panelView.frame
        UIView.animate(withDuration: Tokens2k17.Messages.Menu.animationDuration, delay: 0.0, options: [.curveEaseIn], animations: {
            self.panelView.frame = panelFrame.offsetBy(dx: 0.0, dy: -panelFrame.height)
            self.dimView.alpha = 0.0
        }, completion: { _ in
            completion()
        })
    }
}

/// A row of the menu that shows a list: More's row title on the left, the checkmark in the switches' blue on the right
/// while it is the list shown; grey while pressed, as More's rows.
private final class MessagesMenu2k17CheckRow: UIControl {
    private let titleLabel: UILabel
    private let checkmarkView: UIImageView
    private var colors: Tokens2k17.More.Colors?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.rowTitleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false
        self.checkmarkView = UIImageView()
        self.checkmarkView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.checkmarkView)
        self.isAccessibilityElement = true
        self.isExclusiveTouch = true
        self.addTarget(self, action: #selector(self.touchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if let colors = self.colors {
                self.backgroundColor = self.isHighlighted ? colors.itemHighlightedBackground : colors.itemBackground
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, isChecked: Bool, checkmark: UIImage, colors: Tokens2k17.More.Colors) {
        self.colors = colors
        self.backgroundColor = self.isHighlighted ? colors.itemHighlightedBackground : colors.itemBackground
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.primaryText
        self.checkmarkView.image = checkmark
        self.checkmarkView.isHidden = !isChecked
        self.accessibilityLabel = title
        self.accessibilityTraits = isChecked ? [.button, .selected] : .button
    }

    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size
        // The checkmark's ink ends checkmarkRightInset before the right safe edge, centred on the row.
        let margin = messagesMenu2k17CheckmarkMargin
        let inkSize = Tokens2k17.TitleMenu.checkmarkSize
        let checkmarkSize = CGSize(width: inkSize.width + margin.width * 2.0, height: inkSize.height + margin.height * 2.0)
        let checkmarkFrame = CGRect(x: size.width - rightInset - Tokens2k17.Messages.Menu.checkmarkRightInset - inkSize.width - margin.width, y: moreScreen2k17Round((size.height - checkmarkSize.height) / 2.0), width: checkmarkSize.width, height: checkmarkSize.height)
        self.checkmarkView.frame = checkmarkFrame
        let titleX = leftInset + Tokens2k17.Messages.Menu.rowTitleLeftInset
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.rowTitleFont, x: titleX, baseline: Tokens2k17.More.rowTitleBaseline, maxX: checkmarkFrame.minX - Tokens2k17.More.titleTrailingSpacing)
    }
}

/// A row of the menu with a switch: More's row title on the left, the switch in the bar's blue on the right.
private final class MessagesMenu2k17SwitchRow: UIView {
    private let titleLabel: UILabel
    private let switchView: UISwitch

    var valueChanged: ((Bool) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.rowTitleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isAccessibilityElement = false
        self.switchView = UISwitch()

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.switchView)
        self.switchView.addTarget(self, action: #selector(self.switchChanged), for: .valueChanged)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func switchChanged() {
        self.valueChanged?(self.switchView.isOn)
    }

    func update(title: String, isOn: Bool, colors: Tokens2k17.More.Colors, accent: UIColor) {
        // The row's own background, the panel's: a tap between the title and the switch does not reach the dimming.
        self.backgroundColor = colors.itemBackground
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.primaryText
        self.switchView.onTintColor = accent
        if self.switchView.isOn != isOn {
            self.switchView.setOn(isOn, animated: false)
        }
        self.switchView.accessibilityLabel = title
    }

    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size
        let switchSize = self.switchView.sizeThatFits(size)
        let switchFrame = CGRect(x: size.width - rightInset - Tokens2k17.Messages.Menu.rowSwitchRightInset - switchSize.width, y: floorToScreenPixels((size.height - switchSize.height) / 2.0), width: switchSize.width, height: switchSize.height)
        self.switchView.frame = switchFrame
        let titleX = leftInset + Tokens2k17.Messages.Menu.rowTitleLeftInset
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.rowTitleFont, x: titleX, baseline: Tokens2k17.More.rowTitleBaseline, maxX: switchFrame.minX - Tokens2k17.More.titleTrailingSpacing)
    }
}

/// The menu's "Настроить папки": its title in the bar's blue; grey while pressed, as More's rows.
private final class MessagesMenu2k17ActionRow: UIControl {
    private let titleLabel: UILabel
    private var colors: Tokens2k17.More.Colors?

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.rowTitleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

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
            if let colors = self.colors {
                self.backgroundColor = self.isHighlighted ? colors.itemHighlightedBackground : colors.itemBackground
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, colors: Tokens2k17.More.Colors, accent: UIColor) {
        self.colors = colors
        self.backgroundColor = colors.itemBackground
        self.titleLabel.text = title
        self.titleLabel.textColor = accent
        self.accessibilityLabel = title
    }

    func updateLayout(leftInset: CGFloat) {
        let titleX = leftInset + Tokens2k17.Messages.Menu.rowTitleLeftInset
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.rowTitleFont, x: titleX, baseline: Tokens2k17.More.rowTitleBaseline, maxX: self.bounds.width - Tokens2k17.More.titleTrailingSpacing)
    }
}

/// The folder tabs under the search band.
final class MessagesFoldersStrip2k17: UIView {
    private let scrollView: UIScrollView
    private let separatorView: UIView
    private var tabViews: [MessagesFolderTab2k17] = []
    /// The tabs' folders, and a last tab "Создать папку" while the account has only All Chats.
    private var folders: [MessagesFolder2k17] = []
    private var showsCreateTab: Bool = false
    private var selectedIndex: Int = 0
    private var currentLayout: (size: CGSize, leftInset: CGFloat, rightInset: CGFloat)?

    /// A folder's tab: its index in the folders given.
    var folderSelected: ((Int) -> Void)?
    /// "Создать папку".
    var createPressed: (() -> Void)?

    override init(frame: CGRect) {
        self.scrollView = UIScrollView()
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.alwaysBounceHorizontal = true
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.scrollsToTop = false
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.scrollView)
        self.addSubview(self.separatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func tabTouchUpInside(_ sender: MessagesFolderTab2k17) {
        guard let index = self.tabViews.firstIndex(where: { $0 === sender }) else {
            return
        }
        if index < self.folders.count {
            self.folderSelected?(index)
        } else {
            self.createPressed?()
        }
    }

    func update(folders: [MessagesFolder2k17], selectedIndex: Int, strings: MessagesMenu2k17Strings, colors: Tokens2k17.More.Colors, accent: UIColor, counterColors: (unmuted: UIColor, muted: UIColor, text: UIColor)) {
        self.folders = folders
        self.showsCreateTab = !folders.contains(where: { $0.id != nil })
        self.selectedIndex = selectedIndex
        // The strip's own background: a drag between the tabs scrolls them too.
        self.backgroundColor = colors.itemBackground
        self.scrollView.backgroundColor = colors.itemBackground
        self.separatorView.backgroundColor = colors.separator

        let tabCount = folders.count + (self.showsCreateTab ? 1 : 0)
        while self.tabViews.count > tabCount {
            self.tabViews.removeLast().removeFromSuperview()
        }
        while self.tabViews.count < tabCount {
            let tabView = MessagesFolderTab2k17()
            tabView.addTarget(self, action: #selector(self.tabTouchUpInside(_:)), for: .touchUpInside)
            self.scrollView.addSubview(tabView)
            self.tabViews.append(tabView)
        }
        for (index, folder) in folders.enumerated() {
            let counterColor = folder.hasUnmutedUnread ? counterColors.unmuted : counterColors.muted
            self.tabViews[index].update(title: folder.title ?? strings.allChats, count: folder.unreadCount, isSelected: index == selectedIndex, isAction: false, colors: colors, accent: accent, counterColor: counterColor, counterTextColor: counterColors.text, unreadText: strings.unread)
        }
        if self.showsCreateTab {
            self.tabViews[folders.count].update(title: strings.createFolder, count: 0, isSelected: false, isAction: true, colors: colors, accent: accent, counterColor: counterColors.muted, counterTextColor: counterColors.text, unreadText: strings.unread)
        }
        if let currentLayout = self.currentLayout {
            self.updateLayout(size: currentLayout.size, leftInset: currentLayout.leftInset, rightInset: currentLayout.rightInset)
        }
    }

    func updateLayout(size: CGSize, leftInset: CGFloat, rightInset: CGFloat) {
        self.currentLayout = (size, leftInset, rightInset)
        self.scrollView.frame = CGRect(origin: CGPoint(), size: size)
        self.separatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
        var x = leftInset + Tokens2k17.Messages.Folders.stripLeftInset
        for tabView in self.tabViews {
            let width = tabView.preferredWidth
            tabView.frame = CGRect(x: x, y: 0.0, width: width, height: size.height)
            x += width
        }
        let contentSize = CGSize(width: max(size.width, x + Tokens2k17.Messages.Folders.stripLeftInset + rightInset), height: size.height)
        if self.scrollView.contentSize != contentSize {
            self.scrollView.contentSize = contentSize
            let maxOffsetX = max(0.0, contentSize.width - size.width)
            if self.scrollView.contentOffset.x > maxOffsetX {
                self.scrollView.contentOffset = CGPoint(x: maxOffsetX, y: 0.0)
            }
        }
    }

    /// The selected tab scrolled into view.
    func scrollToSelected(animated: Bool) {
        guard self.selectedIndex < self.tabViews.count else {
            return
        }
        self.scrollView.scrollRectToVisible(self.tabViews[self.selectedIndex].frame, animated: animated)
    }
}

/// A folder tab: the title (the bar's blue and medium while selected, grey otherwise; the bar's blue for "Создать папку"),
/// the unread count in a capsule after it, the line under the selected one.
private final class MessagesFolderTab2k17: UIControl {
    private let titleLabel: UILabel
    private let counterView: UIView
    private let counterLabel: UILabel
    private let selectionView: UIView
    private var title: String = ""
    private var count: Int = 0
    private var isSelectedTab: Bool = false

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.numberOfLines = 1
        self.titleLabel.isUserInteractionEnabled = false
        self.counterView = UIView()
        self.counterView.isUserInteractionEnabled = false
        self.counterView.clipsToBounds = true
        self.counterView.layer.cornerRadius = Tokens2k17.Messages.Folders.counterHeight / 2.0
        self.counterLabel = UILabel()
        self.counterLabel.font = Tokens2k17.Messages.Folders.counterFont
        self.counterLabel.textAlignment = .center
        self.counterLabel.isUserInteractionEnabled = false
        self.selectionView = UIView()
        self.selectionView.isUserInteractionEnabled = false
        self.selectionView.clipsToBounds = true
        self.selectionView.layer.cornerRadius = Tokens2k17.Messages.Folders.selectionLineHeight / 2.0
        self.selectionView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        super.init(frame: frame)

        // Transparent contents, so that all of the tab gets touches, not only its letters.
        self.layer.contents = messagesMenu2k17ClearImage
        self.addSubview(self.titleLabel)
        self.addSubview(self.counterView)
        self.counterView.addSubview(self.counterLabel)
        self.addSubview(self.selectionView)

        self.isAccessibilityElement = true
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted != oldValue {
                self.titleLabel.alpha = self.isHighlighted ? Tokens2k17.More.highlightedAlpha : 1.0
            }
        }
    }

    func update(title: String, count: Int, isSelected: Bool, isAction: Bool, colors: Tokens2k17.More.Colors, accent: UIColor, counterColor: UIColor, counterTextColor: UIColor, unreadText: String) {
        self.title = title
        self.count = count
        self.isSelectedTab = isSelected
        self.titleLabel.text = title
        self.titleLabel.font = isSelected ? Tokens2k17.Messages.Folders.selectedTitleFont : Tokens2k17.Messages.Folders.titleFont
        self.titleLabel.textColor = (isSelected || isAction) ? accent : colors.secondaryText
        self.counterView.isHidden = count == 0
        self.counterView.backgroundColor = counterColor
        self.counterLabel.textColor = counterTextColor
        self.counterLabel.text = compactNumericCountString(count, decimalSeparator: ".")
        self.selectionView.isHidden = !isSelected
        self.selectionView.backgroundColor = accent
        self.accessibilityLabel = count == 0 ? title : "\(title), \(count) \(unreadText)"
        self.accessibilityTraits = isSelected ? [.button, .selected] : .button
        self.setNeedsLayout()
    }

    private var titleWidth: CGFloat {
        let font = self.isSelectedTab ? Tokens2k17.Messages.Folders.selectedTitleFont : Tokens2k17.Messages.Folders.titleFont
        return ceil((self.title as NSString).size(withAttributes: [.font: font]).width)
    }

    private var counterWidth: CGFloat {
        if self.count == 0 {
            return 0.0
        }
        let textWidth = ceil(self.counterLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
        return max(Tokens2k17.Messages.Folders.counterHeight, textWidth + Tokens2k17.Messages.Folders.counterHorizontalPadding * 2.0)
    }

    /// The tab's width: its title and counter with the padding on each side.
    var preferredWidth: CGFloat {
        var width = self.titleWidth
        if self.count != 0 {
            width += Tokens2k17.Messages.Folders.counterSpacing + self.counterWidth
        }
        return width + Tokens2k17.Messages.Folders.tabHorizontalPadding * 2.0
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let padding = Tokens2k17.Messages.Folders.tabHorizontalPadding
        let font = self.isSelectedTab ? Tokens2k17.Messages.Folders.selectedTitleFont : Tokens2k17.Messages.Folders.titleFont
        let titleWidth = self.titleWidth
        self.titleLabel.frame = moreScreen2k17TextFrame(font: font, x: padding, baseline: Tokens2k17.Messages.Folders.titleBaseline, maxX: padding + titleWidth)
        var contentMaxX = padding + titleWidth
        if self.count != 0 {
            let counterHeight = Tokens2k17.Messages.Folders.counterHeight
            // The capsule's middle on the title's lower-case letters' middle.
            let counterFrame = CGRect(x: contentMaxX + Tokens2k17.Messages.Folders.counterSpacing, y: moreScreen2k17Round(Tokens2k17.Messages.Folders.titleBaseline - font.xHeight / 2.0 - counterHeight / 2.0), width: self.counterWidth, height: counterHeight)
            self.counterView.frame = counterFrame
            self.counterLabel.frame = CGRect(origin: CGPoint(), size: counterFrame.size)
            contentMaxX = counterFrame.maxX
        }
        let lineHeight = Tokens2k17.Messages.Folders.selectionLineHeight
        self.selectionView.frame = CGRect(x: padding, y: size.height - lineHeight, width: contentMaxX - padding, height: lineHeight)
    }
}
