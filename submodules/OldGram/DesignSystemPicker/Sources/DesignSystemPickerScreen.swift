import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import OldGramDesignSystemCore

// OldGram: asks, once after sign-in and before the main interface, which design system to use. It belongs
// to neither system, so it is drawn with the app's own list colours and plain UIKit views.
public final class DesignSystemPickerScreen: ViewController {
    private let presentationData: PresentationData
    private let completion: (OldGramDesignSystem) -> Void

    private var contentView: DesignSystemPickerContentView?

    /// `completion` is called once, with the system the user chose.
    public init(presentationData: PresentationData, completion: @escaping (OldGramDesignSystem) -> Void) {
        self.presentationData = presentationData
        self.completion = completion

        super.init(navigationBarPresentationData: nil)

        self.statusBar.statusBarStyle = presentationData.theme.rootController.statusBarStyle.style
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNode.backgroundColor = self.presentationData.theme.list.blocksBackgroundColor

        let contentView = DesignSystemPickerContentView(
            theme: self.presentationData.theme,
            strings: DesignSystemPickerStrings(languageCode: self.presentationData.strings.baseLanguageCode),
            completion: { [weak self] designSystem in
                self?.completion(designSystem)
            }
        )
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

        self.displayNodeDidLoad()
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        let insets = UIEdgeInsets(
            top: max(layout.statusBarHeight ?? 0.0, max(layout.intrinsicInsets.top, layout.safeInsets.top)),
            left: layout.safeInsets.left,
            // A keyboard can be up for a screen under the picker: Continue stays above it.
            bottom: max(layout.intrinsicInsets.bottom, layout.safeInsets.bottom, layout.inputHeight ?? 0.0),
            right: layout.safeInsets.right
        )
        self.contentView?.update(size: layout.size, insets: insets)
    }
}

private final class DesignSystemPickerContentView: UIView {
    private let completion: (OldGramDesignSystem) -> Void

    private let scrollView = UIScrollView()
    private let titleLabel = UILabel()
    private let textLabel = UILabel()
    private let optionViews: [DesignSystemPickerOptionView]
    private let continueButton = UIButton(type: .custom)

    private var selected: OldGramDesignSystem?
    private var isCompleted = false

    init(theme: PresentationTheme, strings: DesignSystemPickerStrings, completion: @escaping (OldGramDesignSystem) -> Void) {
        self.completion = completion
        self.optionViews = OldGramDesignSystem.allCases.map { designSystem in
            return DesignSystemPickerOptionView(designSystem: designSystem, theme: theme)
        }

        super.init(frame: CGRect())

        self.scrollView.showsVerticalScrollIndicator = false
        self.scrollView.showsHorizontalScrollIndicator = false
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.scrollView.keyboardDismissMode = .onDrag
        self.addSubview(self.scrollView)

        self.titleLabel.text = strings.title
        self.titleLabel.font = Font.bold(28.0)
        self.titleLabel.textColor = theme.list.itemPrimaryTextColor
        self.titleLabel.textAlignment = .center
        self.titleLabel.numberOfLines = 0
        self.titleLabel.accessibilityTraits = .header
        self.scrollView.addSubview(self.titleLabel)

        self.textLabel.text = strings.text
        self.textLabel.font = Font.regular(17.0)
        self.textLabel.textColor = theme.list.itemSecondaryTextColor
        self.textLabel.textAlignment = .center
        self.textLabel.numberOfLines = 0
        self.scrollView.addSubview(self.textLabel)

        for optionView in self.optionViews {
            optionView.addTarget(self, action: #selector(self.optionPressed(_:)), for: .touchUpInside)
            self.scrollView.addSubview(optionView)
        }

        self.continueButton.setTitle(strings.continueTitle, for: .normal)
        self.continueButton.setTitleColor(theme.list.itemCheckColors.foregroundColor, for: .normal)
        self.continueButton.titleLabel?.font = Font.semibold(17.0)
        self.continueButton.backgroundColor = theme.list.itemCheckColors.fillColor
        self.continueButton.layer.cornerRadius = 12.0
        self.continueButton.clipsToBounds = true
        self.continueButton.addTarget(self, action: #selector(self.continuePressed), for: .touchUpInside)
        self.addSubview(self.continueButton)

        self.updateSelection()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func optionPressed(_ sender: DesignSystemPickerOptionView) {
        if self.isCompleted {
            return
        }
        self.selected = sender.designSystem
        self.updateSelection()
    }

    @objc private func continuePressed() {
        guard let selected = self.selected, !self.isCompleted else {
            return
        }
        self.isCompleted = true
        self.updateSelection()
        self.completion(selected)
    }

    private func updateSelection() {
        for optionView in self.optionViews {
            optionView.isChosen = optionView.designSystem == self.selected
        }
        let isEnabled = self.selected != nil && !self.isCompleted
        self.continueButton.isEnabled = isEnabled
        self.continueButton.alpha = self.selected != nil ? 1.0 : 0.4
    }

    func update(size: CGSize, insets: UIEdgeInsets) {
        self.frame = CGRect(origin: CGPoint(), size: size)

        let sideInset: CGFloat = 24.0
        let availableWidth = size.width - insets.left - insets.right
        let contentWidth = max(0.0, min(420.0, availableWidth - sideInset * 2.0))
        let contentX = insets.left + floor((availableWidth - contentWidth) / 2.0)

        let buttonHeight: CGFloat = 50.0
        let buttonFrame = CGRect(x: contentX, y: size.height - max(insets.bottom, 16.0) - 16.0 - buttonHeight, width: contentWidth, height: buttonHeight)
        self.continueButton.frame = buttonFrame

        let scrollFrame = CGRect(x: 0.0, y: 0.0, width: size.width, height: max(0.0, buttonFrame.minY - 16.0))
        self.scrollView.frame = scrollFrame

        let fittingSize = CGSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude)
        let titleHeight = ceil(self.titleLabel.sizeThatFits(fittingSize).height)
        let textHeight = ceil(self.textLabel.sizeThatFits(fittingSize).height)
        let titleSpacing: CGFloat = 12.0
        let textSpacing: CGFloat = 32.0
        let optionHeight: CGFloat = 112.0
        let optionSpacing: CGFloat = 16.0
        let optionsHeight = CGFloat(self.optionViews.count) * optionHeight + CGFloat(max(0, self.optionViews.count - 1)) * optionSpacing
        let contentHeight = titleHeight + titleSpacing + textHeight + textSpacing + optionsHeight

        let topInset = insets.top + 16.0
        var y = topInset + max(0.0, floor((scrollFrame.height - topInset - contentHeight) / 2.0))

        self.titleLabel.frame = CGRect(x: contentX, y: y, width: contentWidth, height: titleHeight)
        y += titleHeight + titleSpacing

        self.textLabel.frame = CGRect(x: contentX, y: y, width: contentWidth, height: textHeight)
        y += textHeight + textSpacing

        for (index, optionView) in self.optionViews.enumerated() {
            if index != 0 {
                y += optionSpacing
            }
            optionView.frame = CGRect(x: contentX, y: y, width: contentWidth, height: optionHeight)
            y += optionHeight
        }

        self.scrollView.contentSize = CGSize(width: size.width, height: y + 16.0)
    }
}

private final class DesignSystemPickerOptionView: UIControl {
    let designSystem: OldGramDesignSystem

    private let theme: PresentationTheme
    private let nameLabel = UILabel()
    private let checkView = UIView()
    private let checkImageView = UIImageView()

    var isChosen: Bool = false {
        didSet {
            self.updateAppearance()
        }
    }

    override var isHighlighted: Bool {
        didSet {
            self.alpha = self.isHighlighted ? 0.6 : 1.0
        }
    }

    init(designSystem: OldGramDesignSystem, theme: PresentationTheme) {
        self.designSystem = designSystem
        self.theme = theme

        super.init(frame: CGRect())

        self.backgroundColor = theme.list.itemBlocksBackgroundColor
        self.layer.cornerRadius = 16.0
        self.layer.borderWidth = 2.0
        self.isAccessibilityElement = true
        self.accessibilityLabel = designSystem.displayName

        self.nameLabel.text = designSystem.displayName
        self.nameLabel.font = Font.bold(40.0)
        self.nameLabel.textColor = theme.list.itemPrimaryTextColor
        self.nameLabel.adjustsFontSizeToFitWidth = true
        self.nameLabel.minimumScaleFactor = 0.5
        self.addSubview(self.nameLabel)

        self.checkView.isUserInteractionEnabled = false
        self.checkView.layer.cornerRadius = 13.0
        self.checkView.layer.borderWidth = 2.0
        self.addSubview(self.checkView)

        self.checkImageView.image = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13.0, weight: .bold))
        self.checkImageView.tintColor = theme.list.itemCheckColors.foregroundColor
        self.checkImageView.contentMode = .center
        self.checkView.addSubview(self.checkImageView)

        self.updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        let checkSize = CGSize(width: 26.0, height: 26.0)
        self.checkView.frame = CGRect(x: bounds.width - 20.0 - checkSize.width, y: floor((bounds.height - checkSize.height) / 2.0), width: checkSize.width, height: checkSize.height)
        self.checkImageView.frame = self.checkView.bounds
        self.nameLabel.frame = CGRect(x: 24.0, y: 0.0, width: max(0.0, self.checkView.frame.minX - 24.0 - 12.0), height: bounds.height)
    }

    private func updateAppearance() {
        let colors = self.theme.list.itemCheckColors
        self.layer.borderColor = (self.isChosen ? colors.fillColor : UIColor.clear).cgColor
        self.checkView.backgroundColor = self.isChosen ? colors.fillColor : UIColor.clear
        self.checkView.layer.borderColor = (self.isChosen ? colors.fillColor : colors.strokeColor).cgColor
        self.checkImageView.isHidden = !self.isChosen
        self.accessibilityTraits = self.isChosen ? [.button, .selected] : [.button]
    }
}
