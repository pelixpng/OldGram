import Foundation
import UIKit
import Display
import TelegramPresentationData

// OldGram: what a channel's «Видео» and «Музыка» in 2к17 share (VideoList2k17Screen, MusicList2k17Screen): their colours,
// More's blue bar with the back chevron and the centred title (laid out as on Groups and the other pushed 2к17 screens),
// and the list's table view, whose drag starting on a row's button scrolls it too.

/// The lists' colours for `theme`: night for a dark theme, day otherwise.
func mediaLists2k17Colors(theme: PresentationTheme) -> Tokens2k17.MediaLists.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.MediaLists.night : Tokens2k17.MediaLists.day
}

/// The bar, More's: the back chevron on the left, the title centred on the screen. The parent sets its frame (from the
/// window's top: the status bar's area is the bar's colour too) and calls updateLayout.
final class MediaLists2k17BarView: UIView {
    private let titleLabel: UILabel
    private let backButton: MoreScreen2k17BarButton
    /// The hairline along the bar's bottom edge where the bar and what is under it are close in colour (night).
    private let separatorView: UIView

    var backPressed: (() -> Void)?

    /// The bar's height in `layout`, the status bar's area included.
    static func height(layout: ContainerViewLayout) -> CGFloat {
        return (layout.navigationBarStatusBarHeight ?? 0.0) + Tokens2k17.More.barHeight
    }

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.More.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.accessibilityTraits = .header

        self.backButton = MoreScreen2k17BarButton()

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false
        self.separatorView.isHidden = true

        super.init(frame: frame)

        // VoiceOver reads the back button, then the title.
        self.addSubview(self.backButton)
        self.addSubview(self.titleLabel)
        self.addSubview(self.separatorView)

        self.backButton.pressed = { [weak self] in
            self?.backPressed?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The bar's texts and colours; `showsSeparator` draws Friends' bar hairline (night only) along its bottom edge, for
    /// a list right under the bar (a search band draws its own).
    func update(title: String, backLabel: String, colors: Tokens2k17.Friends.Colors, showsSeparator: Bool) {
        self.backgroundColor = colors.barBackground
        self.titleLabel.textColor = colors.barForeground
        self.titleLabel.text = title
        self.backButton.update(image: MoreIcon2k17.back.image(color: colors.barForeground), accessibilityLabel: backLabel)
        if showsSeparator, let barSeparator = colors.barSeparator {
            self.separatorView.backgroundColor = barSeparator
            self.separatorView.isHidden = false
        } else {
            self.separatorView.isHidden = true
        }
    }

    /// Lays the back button and the title out in the bar's bounds, for `layout`.
    func updateLayout(layout: ContainerViewLayout) {
        let size = self.bounds.size
        self.separatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
        let leftInset = layout.safeInsets.left
        let rightInset = layout.safeInsets.right
        let statusBarHeight = layout.navigationBarStatusBarHeight ?? 0.0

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
        let titleFittingWidth = ceil(self.titleLabel.sizeThatFits(CGSize(width: size.width, height: size.height)).width)
        let titleWidth = min(titleFittingWidth, max(0.0, titleMaxX - titleMinX))
        let titleX = horizontallyCenteredOrigin(width: titleWidth, containerWidth: size.width, minX: titleMinX, maxX: titleMaxX)
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.More.titleFont, x: titleX, baseline: statusBarHeight + Tokens2k17.More.titleBaseline, maxX: titleX + titleWidth)
    }
}

/// The lists' table view: a drag that starts on a row's button (the «•••») scrolls it too, the button's touch cancelled,
/// whereas a plain UIScrollView leaves controls their touches.
final class MediaLists2k17TableView: UITableView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        return true
    }
}

/// Whether `scrollView`'s visible part ends within Tokens2k17.MediaLists.loadMoreDistance of its content's end: the next
/// page is asked for.
func mediaLists2k17IsNearEnd(_ scrollView: UIScrollView) -> Bool {
    let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height - scrollView.adjustedContentInset.bottom
    return visibleBottom >= scrollView.contentSize.height - Tokens2k17.MediaLists.loadMoreDistance
}

/// The rows of a list sharing one pressed-row behaviour: the row's colour, grey at once under the finger, the grey
/// fading when it lifts. Always opaque: the row gets touches all over (root CLAUDE.md, "iOS 26/27 windows and touch
/// delivery").
class MediaLists2k17Cell: UITableViewCell {
    var colors: Tokens2k17.MediaLists.Colors?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        // The row draws its own pressed grey (setHighlighted), and is never left selected.
        self.selectionStyle = .none
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func setHighlighted(_ highlighted: Bool, animated: Bool) {
        super.setHighlighted(highlighted, animated: animated)

        self.updateBackground(animated: !highlighted)
    }

    func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.background
        if animated {
            UIView.animate(withDuration: Tokens2k17.MediaLists.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
                self.contentView.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.contentView.layer.removeAllAnimations()
            self.backgroundColor = color
            self.contentView.backgroundColor = color
        }
    }
}

/// Shows a list's new rows (`newIds`, one section, a row per id) where it showed `oldIds`: rows added after the same rows
/// (the next page) are inserted and the rows on screen updated in place by `reconfigureVisible`; anything else (a search,
/// rows gone or reordered) reloads the table. A reload hands the cells on screen to other rows, whose pictures are then
/// dropped and loaded again: the list flickered at every page while scrolling.
func mediaLists2k17ApplyRows<Id: Equatable>(tableView: UITableView, oldIds: [Id], newIds: [Id], reconfigureVisible: () -> Void) {
    guard !oldIds.isEmpty, newIds.count >= oldIds.count, Array(newIds.prefix(oldIds.count)) == oldIds else {
        tableView.reloadData()
        return
    }
    if newIds.count > oldIds.count {
        let inserted = (oldIds.count ..< newIds.count).map { IndexPath(row: $0, section: 0) }
        UIView.performWithoutAnimation {
            tableView.performBatchUpdates({
                tableView.insertRows(at: inserted, with: .none)
            }, completion: nil)
        }
    }
    reconfigureVisible()
}
