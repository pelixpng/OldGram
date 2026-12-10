import Foundation
import UIKit
import Display

// OldGram: the segmented control in the middle of the 2к17 Notifications tab's bar (NotificationsScreen2k17),
// "Уведомления | Комментарии", as UIKit's tinted control drew it on the reference's blue bar in 2017: a white frame with round
// corners, a white line between two equal segments, the selected segment filled white with its title in the bar's blue,
// the other clear with a white title. A pressed segment that is not selected is filled faintly. The selection changes
// when the finger lifts on a segment, at once, as UIKit's did. Metrics and colours are in Tokens2k17.Notifications, the
// frame and the fills are NotificationsIcon2k17's images.
final class NotificationsSegmentedControl2k17: UIView {
    private let selectedFillView: UIImageView
    private let highlightFillView: UIImageView
    private let dividerView: UIView
    private let frameView: UIImageView
    private let segmentButtons: [NotificationsSegment2k17Button]

    private var colors: Tokens2k17.Notifications.Colors?
    /// The segments' titles, left to right.
    private var titles: [String] = []
    /// The selected segment.
    private(set) var selectedIndex: Int
    /// The segment being pressed, nil when none is.
    private var highlightedIndex: Int?

    /// The user selected the segment at this index.
    var selectionChanged: ((Int) -> Void)?

    /// `segmentCount` segments, the one at `selectedIndex` selected.
    init(segmentCount: Int, selectedIndex: Int) {
        self.selectedIndex = selectedIndex

        self.selectedFillView = UIImageView()
        self.highlightFillView = UIImageView()
        self.highlightFillView.alpha = Tokens2k17.Notifications.segmentedHighlightedAlpha
        self.highlightFillView.isHidden = true
        self.dividerView = UIView()
        self.frameView = UIImageView()
        self.segmentButtons = (0 ..< segmentCount).map { _ -> NotificationsSegment2k17Button in
            return NotificationsSegment2k17Button()
        }

        super.init(frame: CGRect())

        // The drawn parts take no touches; the segments, over them, do.
        for view in [self.selectedFillView, self.highlightFillView, self.dividerView, self.frameView] as [UIView] {
            view.isUserInteractionEnabled = false
            self.addSubview(view)
        }
        for (index, button) in self.segmentButtons.enumerated() {
            button.pressed = { [weak self] in
                self?.segmentPressed(index)
            }
            button.highlightChanged = { [weak self] isHighlighted in
                self?.segmentHighlightChanged(index, isHighlighted: isHighlighted)
            }
            self.addSubview(button)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The segments' titles, left to right, and the colours.
    func update(titles: [String], colors: Tokens2k17.Notifications.Colors) {
        self.titles = titles
        self.colors = colors
        self.frameView.image = NotificationsIcon2k17.segmentedFrame(color: colors.segmentedForeground)
        self.dividerView.backgroundColor = colors.segmentedForeground
        self.updateSegments()
        self.setNeedsLayout()
    }

    /// The control's size for its titles: every segment as wide as the widest title needs (at least
    /// Tokens2k17.Notifications.segmentWidth), with the line between them.
    func preferredSize() -> CGSize {
        let width = self.segmentWidth() * CGFloat(self.segmentButtons.count) + Tokens2k17.Notifications.segmentedDividerWidth * CGFloat(max(0, self.segmentButtons.count - 1))
        return CGSize(width: width, height: Tokens2k17.Notifications.segmentedHeight)
    }

    private func segmentWidth() -> CGFloat {
        var width = Tokens2k17.Notifications.segmentWidth
        for button in self.segmentButtons {
            width = max(width, button.titleWidth() + Tokens2k17.Notifications.segmentedTitlePadding * 2.0)
        }
        return width
    }

    private func segmentPressed(_ index: Int) {
        if index == self.selectedIndex {
            return
        }
        self.selectedIndex = index
        self.updateSegments()
        self.setNeedsLayout()
        self.selectionChanged?(index)
    }

    private func segmentHighlightChanged(_ index: Int, isHighlighted: Bool) {
        if isHighlighted {
            self.highlightedIndex = index
        } else if self.highlightedIndex == index {
            self.highlightedIndex = nil
        }
        self.updateSegments()
        self.setNeedsLayout()
    }

    /// The titles' colours, the fills' images and what VoiceOver says, for the selection and the pressed segment.
    private func updateSegments() {
        guard let colors = self.colors else {
            return
        }
        for (index, button) in self.segmentButtons.enumerated() {
            let isSelected = index == self.selectedIndex
            button.update(title: index < self.titles.count ? self.titles[index] : "", color: isSelected ? colors.segmentedSelectedTitle : colors.segmentedForeground, isSelected: isSelected)
        }
        self.selectedFillView.image = NotificationsIcon2k17.segmentFill(position: self.position(of: self.selectedIndex), color: colors.segmentedForeground)
        if let highlightedIndex = self.highlightedIndex, highlightedIndex != self.selectedIndex {
            self.highlightFillView.image = NotificationsIcon2k17.segmentFill(position: self.position(of: highlightedIndex), color: colors.segmentedForeground)
            self.highlightFillView.isHidden = false
        } else {
            self.highlightFillView.isHidden = true
        }
    }

    /// Which end a segment's fill is rounded at: the first segment's on the left, the others' on the right (there are two).
    private func position(of index: Int) -> NotificationsSegmentPosition2k17 {
        return index == 0 ? .left : .right
    }

    /// The frame of the fill of the segment at `index`: the segment and the line beside it, which is in the fill's colour.
    private func fillFrame(index: Int, segmentWidth: CGFloat) -> CGRect {
        let dividerWidth = Tokens2k17.Notifications.segmentedDividerWidth
        if index == 0 {
            return CGRect(x: 0.0, y: 0.0, width: segmentWidth + dividerWidth, height: self.bounds.height)
        } else {
            let x = (segmentWidth + dividerWidth) * CGFloat(index) - dividerWidth
            return CGRect(x: x, y: 0.0, width: segmentWidth + dividerWidth, height: self.bounds.height)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let dividerWidth = Tokens2k17.Notifications.segmentedDividerWidth
        let segmentWidth = self.segmentWidth()

        for (index, button) in self.segmentButtons.enumerated() {
            button.frame = CGRect(x: (segmentWidth + dividerWidth) * CGFloat(index), y: 0.0, width: segmentWidth, height: size.height)
        }
        // The lines between the segments: there are two segments, so one.
        self.dividerView.frame = CGRect(x: segmentWidth, y: 0.0, width: dividerWidth, height: size.height)
        self.selectedFillView.frame = self.fillFrame(index: self.selectedIndex, segmentWidth: segmentWidth)
        if let highlightedIndex = self.highlightedIndex {
            self.highlightFillView.frame = self.fillFrame(index: highlightedIndex, segmentWidth: segmentWidth)
        }
        self.frameView.frame = CGRect(origin: CGPoint(), size: size)
    }
}

/// A segment of NotificationsSegmentedControl2k17: its title, and its whole rectangle as the tap target. VoiceOver reads
/// it as a button, selected or not.
private final class NotificationsSegment2k17Button: UIControl {
    private let titleLabel: UILabel

    var pressed: (() -> Void)?
    var highlightChanged: ((Bool) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Notifications.segmentedFont
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the segment gets touches and not only its title's pixels: a layer that
        // renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
        })?.cgImage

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
            if self.isHighlighted != oldValue {
                self.highlightChanged?(self.isHighlighted)
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(title: String, color: UIColor, isSelected: Bool) {
        self.titleLabel.text = title
        self.titleLabel.textColor = color
        self.accessibilityLabel = title
        self.accessibilityTraits = isSelected ? [.button, .selected] : .button
    }

    /// The title's width, rounded up.
    func titleWidth() -> CGFloat {
        return ceil(self.titleLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let padding = Tokens2k17.Notifications.segmentedTitlePadding
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Notifications.segmentedFont, x: padding, baseline: Tokens2k17.Notifications.segmentedTitleBaseline, maxX: self.bounds.width - padding)
    }
}
