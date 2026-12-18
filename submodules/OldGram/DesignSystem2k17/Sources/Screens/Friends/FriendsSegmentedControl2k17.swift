import Foundation
import UIKit
import Display

// OldGram: the control in the 2к17 Friends screen's toolbar (FriendsScreen2k17), "N друзей | M онлайн", as UIKit's
// tinted control drew it in the reference's toolbar in 2017: a capsule with a thin grey border, two equal segments, the
// selected one filled grey with a white title, the other white (the toolbar's colour at night) with a grey title. The
// line between the segments has the fill's colour and merges with it. A pressed segment that is not selected is filled
// faintly. The selection changes when the finger lifts on a segment, at once, as UIKit's did; VoiceOver reads the
// segments as buttons, the selected one with its trait. It behaves as the Notifications tab's control
// (NotificationsSegmentedControl2k17), whose metrics and colours are that bar's; this one's are Tokens2k17.Friends'.
// The capsule's parts are layers' rounded corners rather than images: its height is fixed and its radius is half of it.
final class FriendsSegmentedControl2k17: UIView {
    private let backgroundView: UIView
    private let selectedFillView: UIView
    private let highlightFillView: UIView
    private let dividerView: UIView
    private let borderView: UIView
    private let segmentButtons: [FriendsSegment2k17Button]

    private var colors: Tokens2k17.Friends.Colors?
    /// The segments' titles, left to right.
    private var titles: [String] = []
    /// The selected segment.
    private(set) var selectedIndex: Int
    /// The segment being pressed, nil when none is.
    private var highlightedIndex: Int?

    /// The user selected the segment at this index.
    var selectionChanged: ((Int) -> Void)?

    /// Two segments, the one at `selectedIndex` selected.
    init(selectedIndex: Int) {
        self.selectedIndex = selectedIndex

        let radius = Tokens2k17.Friends.segmentedCornerRadius
        self.backgroundView = UIView()
        self.backgroundView.layer.cornerRadius = radius
        self.selectedFillView = UIView()
        self.selectedFillView.layer.cornerRadius = radius
        self.highlightFillView = UIView()
        self.highlightFillView.layer.cornerRadius = radius
        self.highlightFillView.alpha = Tokens2k17.Friends.segmentedHighlightedAlpha
        self.highlightFillView.isHidden = true
        self.dividerView = UIView()
        self.borderView = UIView()
        self.borderView.layer.cornerRadius = radius
        self.borderView.layer.borderWidth = Tokens2k17.Friends.segmentedBorderWidth
        self.segmentButtons = (0 ..< 2).map { _ -> FriendsSegment2k17Button in
            return FriendsSegment2k17Button()
        }

        super.init(frame: CGRect())

        // The drawn parts take no touches; the segments, over them, do.
        for view in [self.backgroundView, self.selectedFillView, self.highlightFillView, self.dividerView, self.borderView] {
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
    func update(titles: [String], colors: Tokens2k17.Friends.Colors) {
        self.titles = titles
        self.colors = colors
        self.backgroundView.backgroundColor = colors.segmentedBackground
        self.selectedFillView.backgroundColor = colors.segmentedTint
        self.highlightFillView.backgroundColor = colors.segmentedTint
        self.dividerView.backgroundColor = colors.segmentedTint
        self.borderView.layer.borderColor = colors.segmentedTint.cgColor
        self.updateSegments()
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

    /// The titles' colours, the pressed segment's fill and what VoiceOver says, for the selection.
    private func updateSegments() {
        guard let colors = self.colors else {
            return
        }
        for (index, button) in self.segmentButtons.enumerated() {
            let isSelected = index == self.selectedIndex
            button.update(title: index < self.titles.count ? self.titles[index] : "", color: isSelected ? colors.segmentedSelectedTitle : colors.segmentedTitle, isSelected: isSelected)
        }
        if let highlightedIndex = self.highlightedIndex, highlightedIndex != self.selectedIndex {
            self.highlightFillView.isHidden = false
        } else {
            self.highlightFillView.isHidden = true
        }
    }

    /// The fill of the segment at `index` (the first or the second), with the line between them, and the corners of its
    /// fill that round: the control's outer ones.
    private func fill(index: Int, segmentWidth: CGFloat) -> (frame: CGRect, corners: CACornerMask) {
        let size = self.bounds.size
        let dividerWidth = Tokens2k17.Friends.segmentedDividerWidth
        if index == 0 {
            return (frame: CGRect(x: 0.0, y: 0.0, width: segmentWidth + dividerWidth / 2.0, height: size.height), corners: [.layerMinXMinYCorner, .layerMinXMaxYCorner])
        } else {
            let x = segmentWidth - dividerWidth / 2.0
            return (frame: CGRect(x: x, y: 0.0, width: max(0.0, size.width - x), height: size.height), corners: [.layerMaxXMinYCorner, .layerMaxXMaxYCorner])
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        let segmentWidth = floorToScreenPixels(size.width / 2.0)
        let dividerWidth = Tokens2k17.Friends.segmentedDividerWidth

        self.backgroundView.frame = CGRect(origin: CGPoint(), size: size)
        self.borderView.frame = CGRect(origin: CGPoint(), size: size)
        for (index, button) in self.segmentButtons.enumerated() {
            if index == 0 {
                button.frame = CGRect(x: 0.0, y: 0.0, width: segmentWidth, height: size.height)
            } else {
                button.frame = CGRect(x: segmentWidth, y: 0.0, width: max(0.0, size.width - segmentWidth), height: size.height)
            }
        }
        self.dividerView.frame = CGRect(x: segmentWidth - dividerWidth / 2.0, y: 0.0, width: dividerWidth, height: size.height)

        let selectedFill = self.fill(index: self.selectedIndex, segmentWidth: segmentWidth)
        self.selectedFillView.frame = selectedFill.frame
        self.selectedFillView.layer.maskedCorners = selectedFill.corners
        if let highlightedIndex = self.highlightedIndex {
            let highlightFill = self.fill(index: highlightedIndex, segmentWidth: segmentWidth)
            self.highlightFillView.frame = highlightFill.frame
            self.highlightFillView.layer.maskedCorners = highlightFill.corners
        }
    }
}

/// A segment of FriendsSegmentedControl2k17: its title, and its whole rectangle as the tap target. VoiceOver reads it as
/// a button, selected or not.
private final class FriendsSegment2k17Button: UIControl {
    private let titleLabel: UILabel

    var pressed: (() -> Void)?
    var highlightChanged: ((Bool) -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Friends.segmentedFont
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

    override func layoutSubviews() {
        super.layoutSubviews()

        // The title centred in the segment, on its middle line.
        let padding = Tokens2k17.Friends.segmentedTitlePadding
        self.titleLabel.frame = CGRect(x: padding, y: 0.0, width: max(0.0, self.bounds.width - padding * 2.0), height: self.bounds.height)
    }
}
