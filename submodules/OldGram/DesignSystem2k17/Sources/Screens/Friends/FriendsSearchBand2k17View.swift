import Foundation
import UIKit
import Display

// OldGram: the search band of the 2к17 Friends screen (FriendsScreen2k17), under the bar: a light grey band with a white
// rounded field, "Поиск" and the magnifier centred in it while it is empty and not being edited, as the reference's field showed
// them. A tap on the field edits it: the magnifier moves to its left end, the text follows it, "Cancel" comes in right of
// the field and the field shortens for it, as UIKit's search bar of the time did. The field clears with its own clear
// button; Cancel clears it and ends the editing. The list filters as the text changes (FriendsScreen2k17ContentView).
// The field is a UITextField; the magnifier and the placeholder are drawn over it and take no touches. Metrics and colours
// are in Tokens2k17.Friends.
final class FriendsSearchBand2k17View: UIView, UITextFieldDelegate {
    private let field: FriendsSearchField2k17
    private let glassView: UIImageView
    private let placeholderLabel: UILabel
    private let cancelButton: FriendsSearchCancel2k17Button
    /// The hairline along the band's top at night, where the bar and the band are close in colour.
    private let separatorView: UIView

    /// The text typed.
    private(set) var query: String = ""
    /// Whether the field is being edited (between its delegate's begin and end).
    private var isEditingField = false
    /// The safe insets the band's content keeps from its sides.
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    // OldGram: the Messages tab (MessagesScreen2k17) has the same band, its resting field reaching further right, the reference's
    // dialogs having no section index beside the list.
    /// The resting field's distance from the band's right safe edge.
    private var fieldRightInset: CGFloat = Tokens2k17.Friends.searchFieldRightInset

    /// The text typed changed.
    var queryChanged: ((String) -> Void)?

    override init(frame: CGRect) {
        self.field = FriendsSearchField2k17()
        self.field.font = Tokens2k17.Friends.searchFont
        self.field.layer.cornerRadius = Tokens2k17.Friends.searchFieldCornerRadius
        self.field.clipsToBounds = true
        self.field.borderStyle = .none
        self.field.clearButtonMode = .whileEditing
        self.field.returnKeyType = .search
        self.field.autocorrectionType = .no
        self.field.autocapitalizationType = .none
        self.field.spellCheckingType = .no
        self.field.smartQuotesType = .no
        self.field.smartDashesType = .no
        self.field.accessibilityTraits = self.field.accessibilityTraits.union(.searchField)

        self.glassView = UIImageView()
        self.glassView.isUserInteractionEnabled = false
        self.glassView.isAccessibilityElement = false

        self.placeholderLabel = UILabel()
        self.placeholderLabel.font = Tokens2k17.Friends.searchFont
        self.placeholderLabel.numberOfLines = 1
        self.placeholderLabel.lineBreakMode = .byTruncatingTail
        self.placeholderLabel.isUserInteractionEnabled = false
        // VoiceOver reads the field's own label, the same text.
        self.placeholderLabel.isAccessibilityElement = false

        self.cancelButton = FriendsSearchCancel2k17Button()
        self.cancelButton.alpha = 0.0
        self.cancelButton.isHidden = true

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.field)
        // Over the field, taking no touches: a tap on them is the field's.
        self.addSubview(self.glassView)
        self.addSubview(self.placeholderLabel)
        self.addSubview(self.cancelButton)
        self.addSubview(self.separatorView)

        self.field.delegate = self
        self.field.addTarget(self, action: #selector(self.textChanged), for: .editingChanged)
        self.cancelButton.pressed = { [weak self] in
            self?.cancel()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The texts and colours; `isDark` for the dark keyboard.
    func update(strings: FriendsScreen2k17Strings, colors: Tokens2k17.Friends.Colors, isDark: Bool) {
        self.backgroundColor = colors.searchBandBackground
        self.field.backgroundColor = colors.searchFieldBackground
        self.field.textColor = colors.searchText
        self.field.tintColor = colors.accent
        self.field.keyboardAppearance = isDark ? .dark : .light
        self.field.accessibilityLabel = strings.search
        self.glassView.image = FriendsIcon2k17.search.image(color: colors.searchPlaceholder)
        self.placeholderLabel.text = strings.search
        self.placeholderLabel.textColor = colors.searchPlaceholder
        self.cancelButton.update(title: strings.cancel, color: colors.accent)
        if let barSeparator = colors.barSeparator {
            self.separatorView.backgroundColor = barSeparator
            self.separatorView.isHidden = false
        } else {
            self.separatorView.isHidden = true
        }
        self.layoutContent(animated: false)
    }

    // OldGram: `fieldRightInset`, for the Messages tab's longer field.
    /// Lays the band out in its current bounds, its content keeping `leftInset` and `rightInset` from its sides; the
    /// resting field ends `fieldRightInset` before the right one (Friends' leaves room for its section index).
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat, fieldRightInset: CGFloat = Tokens2k17.Friends.searchFieldRightInset) {
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.fieldRightInset = fieldRightInset
        self.separatorView.frame = CGRect(x: 0.0, y: 0.0, width: self.bounds.width, height: UIScreenPixel)
        self.layoutContent(animated: false)
    }

    /// Ends the editing, the text staying.
    func endSearchEditing() {
        if self.field.isFirstResponder {
            self.field.resignFirstResponder()
        }
    }

    // OldGram: no longer private: the Messages tab ends an active search when its tab is tapped again.
    /// Whether the field is being edited or holds text: Cancel is shown and the field's content is at its left.
    var isActive: Bool {
        return self.isEditingField || !self.query.isEmpty
    }

    // OldGram: the Messages tab's search, from code. A tap on the selected tab (or on the status bar) ends it as Cancel
    // would, and the root's search (the "Search" quick action, a link) starts it as a tap and typing would.
    /// Cancel, from code: the text cleared, the editing ended, `queryChanged("")` if it held text.
    func cancelSearch() {
        self.cancel()
    }

    /// The field edited with `query` in it and the keyboard up, as a tap and typing would; `queryChanged` fires if the
    /// text changed. The band must be in a window for the keyboard to come up.
    func beginSearch(query: String) {
        self.field.text = query
        self.setQuery(query)
        if !self.field.isFirstResponder {
            self.field.becomeFirstResponder()
        }
        self.layoutContent(animated: true)
    }

    /// Cancel: the text cleared, the editing ended.
    private func cancel() {
        self.field.text = ""
        self.setQuery("")
        self.endSearchEditing()
        self.layoutContent(animated: true)
    }

    @objc private func textChanged() {
        self.setQuery(self.field.text ?? "")
    }

    private func setQuery(_ query: String) {
        if self.query == query {
            return
        }
        let wasEmpty = self.query.isEmpty
        self.query = query
        // The placeholder goes as the first character comes, at once, as UIKit's did.
        self.placeholderLabel.isHidden = !query.isEmpty
        if wasEmpty != query.isEmpty {
            self.layoutContent(animated: true)
        }
        self.queryChanged?(query)
    }

    /// The field, the magnifier, the placeholder and Cancel for the band's state: resting (the magnifier and the
    /// placeholder centred in the field) or active (Cancel in, the magnifier at the field's left end).
    private func layoutContent(animated: Bool) {
        let size = self.bounds.size
        let isActive = self.isActive

        let cancelWidth = self.cancelButton.titleWidth()
        let cancelTitleX = size.width - self.rightInset - Tokens2k17.Friends.cancelRightInset - cancelWidth

        let fieldX = self.leftInset + Tokens2k17.Friends.searchFieldLeftInset
        let fieldMaxX: CGFloat
        if isActive {
            fieldMaxX = cancelTitleX - Tokens2k17.Friends.cancelSpacing
        } else {
            // OldGram: the resting field's end is the owner's (`updateLayout`), Friends' by default.
            fieldMaxX = size.width - self.rightInset - self.fieldRightInset
        }
        let fieldHeight = Tokens2k17.Friends.searchFieldHeight
        let fieldFrame = CGRect(x: fieldX, y: floorToScreenPixels((size.height - fieldHeight) / 2.0), width: max(0.0, fieldMaxX - fieldX), height: fieldHeight)

        // The magnifier and the placeholder after it: centred together in the resting field, at its left end otherwise.
        let glassSize = Tokens2k17.Friends.searchGlyphSize
        let spacing = Tokens2k17.Friends.searchGlyphSpacing
        let placeholderWidth = ceil(self.placeholderLabel.sizeThatFits(CGSize(width: size.width, height: fieldHeight)).width)
        let glassX: CGFloat
        if isActive {
            glassX = fieldFrame.minX + Tokens2k17.Friends.searchGlyphEditingLeft
        } else {
            let groupWidth = glassSize + spacing + placeholderWidth
            glassX = fieldFrame.minX + max(Tokens2k17.Friends.searchGlyphEditingLeft, floorToScreenPixels((fieldFrame.width - groupWidth) / 2.0))
        }
        let glassFrame = CGRect(x: glassX, y: moreScreen2k17Round(fieldFrame.minY + Tokens2k17.Friends.searchGlyphCenterY - glassSize / 2.0), width: glassSize, height: glassSize)
        let placeholderX = glassFrame.maxX + spacing
        // The placeholder's line is centred in the field, as the text's is.
        let placeholderFrame = CGRect(x: placeholderX, y: fieldFrame.minY, width: max(0.0, min(placeholderWidth, fieldFrame.maxX - placeholderX)), height: fieldHeight)

        // Cancel's tap target spans the band's height, from the field's right edge to the band's.
        let cancelTapX = isActive ? fieldFrame.maxX : size.width
        let cancelFrame = CGRect(x: cancelTapX, y: 0.0, width: max(0.0, size.width - fieldFrame.maxX), height: size.height)
        let cancelTitleOffset = cancelTitleX - fieldFrame.maxX

        if isActive {
            self.cancelButton.isHidden = false
        }
        let apply = {
            self.field.frame = fieldFrame
            self.glassView.frame = glassFrame
            self.placeholderLabel.frame = placeholderFrame
            self.cancelButton.frame = cancelFrame
            self.cancelButton.updateLayout(titleX: cancelTitleOffset)
            self.cancelButton.alpha = isActive ? 1.0 : 0.0
        }
        if animated {
            UIView.animate(withDuration: Tokens2k17.Friends.searchAnimationDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: apply, completion: { [weak self] _ in
                guard let self else {
                    return
                }
                // Hidden once out of sight, so that VoiceOver does not reach it; unless it came back meanwhile.
                if !self.isActive {
                    self.cancelButton.isHidden = true
                }
            })
        } else {
            apply()
            self.cancelButton.isHidden = !isActive
        }
    }

    // MARK: UITextFieldDelegate

    func textFieldDidBeginEditing(_ textField: UITextField) {
        self.isEditingField = true
        self.layoutContent(animated: true)
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        self.isEditingField = false
        self.layoutContent(animated: true)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        // The list filters as the text is typed: the return key only puts the keyboard away.
        textField.resignFirstResponder()
        return false
    }

    func textFieldShouldClear(_ textField: UITextField) -> Bool {
        // The clear button sends no editing-changed event: the list is shown in full here.
        DispatchQueue.main.async { [weak self] in
            guard let self else {
                return
            }
            self.setQuery(self.field.text ?? "")
        }
        return true
    }
}

/// The search field: its text starts after the magnifier drawn over it, and stops before the clear button while it is
/// being edited.
private final class FriendsSearchField2k17: UITextField {
    /// The text's left edge: after the magnifier at the field's left end, and the space after it.
    private var textX: CGFloat {
        return Tokens2k17.Friends.searchGlyphEditingLeft + Tokens2k17.Friends.searchGlyphSize + Tokens2k17.Friends.searchGlyphSpacing
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        let x = self.textX
        return CGRect(x: x, y: 0.0, width: max(0.0, bounds.width - x - Tokens2k17.Friends.searchGlyphEditingLeft), height: bounds.height)
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        let x = self.textX
        let clearButtonRect = self.clearButtonRect(forBounds: bounds)
        let maxX = clearButtonRect.width > 0.0 ? clearButtonRect.minX : bounds.width - Tokens2k17.Friends.searchGlyphEditingLeft
        return CGRect(x: x, y: 0.0, width: max(0.0, maxX - x), height: bounds.height)
    }
}

/// "Cancel" right of the search field while searching: its title in the accent colour, dimmed while pressed, and the
/// band's height right of the field as its tap target.
private final class FriendsSearchCancel2k17Button: UIControl {
    private let titleLabel: UILabel

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Friends.cancelFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the tap target gets touches and not only the title's pixels: a layer that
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
            if self.isHighlighted == oldValue {
                return
            }
            // The title dims at once and comes back when the finger lifts, as the bar's buttons do.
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

    func update(title: String, color: UIColor) {
        self.titleLabel.text = title
        self.titleLabel.textColor = color
        self.accessibilityLabel = title
    }

    /// The title's width in its font.
    func titleWidth() -> CGFloat {
        return ceil(self.titleLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
    }

    /// The title `titleX` from the tap target's left edge, centred vertically.
    func updateLayout(titleX: CGFloat) {
        let width = self.titleWidth()
        let height = ceil(Tokens2k17.Friends.cancelFont.lineHeight)
        self.titleLabel.frame = CGRect(x: titleX, y: floorToScreenPixels((self.bounds.height - height) / 2.0), width: width, height: height)
    }
}
