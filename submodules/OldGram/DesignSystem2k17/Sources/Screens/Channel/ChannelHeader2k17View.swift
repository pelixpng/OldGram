import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import DirectMediaImageCache

// OldGram: the 2к17 channel page's header block (ChannelScreen2k17), as the reference app drew a public page («Наука и
// техника», March 2018): the person page's header (ProfileHeader2k17View) mirrored. On white, the name and the category
// («Открытый канал») on the left, the (i) left of the avatar, the avatar on the right; under them «Сообщение» and
// «Подписаться» / «Вы подписаны» and the counters row (the person page's own button, counter and row views), for an
// account that may post the compose row («ЗАПИСЬ» with the reference's pencil, as on the account's own page of a
// person), then a grey band and the stories block («1 история •», «Смотреть», up to three thumbnails), and under the
// block, after a grey gap, the blue row the reference had for «N предложенных новости». Its top part
// (ChannelHeaderTop2k17View) is also the details screen's header (ChannelDetailsScreen2k17). Numbers and colours are
// Tokens2k17.Profile's where the reference's community page is the person page, Tokens2k17.Channel's where it is not
// (reference notes §2-§6).

/// The channel page's colours of its own (the rest are Tokens2k17.Profile's, profileScreen2k17Colors(theme:)).
func channelScreen2k17Colors(theme: PresentationTheme) -> Tokens2k17.Channel.Colors {
    return theme.overallDarkAppearance ? Tokens2k17.Channel.night : Tokens2k17.Channel.day
}

/// The reference's hairline under the stories block, half a point (a pixel at its 2 px per point) under the block's
/// white: part of the header block's height, so that the grey gap and the blue row under it start where the reference's
/// do (305 under the block's top) on any screen. The hairline itself is drawn a pixel thick, in the block's last pixel.
private let channelHeader2k17StoriesHairline: CGFloat = 0.5

/// The top of the header: avatar on the right; name (the reference's tick when verified) and category on the left, up
/// to the (i) (or near the avatar without it, on the details screen). Lays out against its bounds' top; clear
/// background.
final class ChannelHeaderTop2k17View: UIView {
    private let context: AccountContext
    private let avatarButton: ProfileHeaderAvatar2k17Button
    private let nameLabel: UILabel
    private let verifiedView: UIImageView
    private let categoryLabel: UILabel
    private let infoButton: MoreScreen2k17BarButton

    /// A tap on the avatar (the photo gallery).
    var avatarPressed: (() -> Void)?
    /// A tap on the (i) (the details screen).
    var infoPressed: (() -> Void)?

    /// The last update's model and options; nil before it.
    private var model: ChannelHeaderTop2k17Model?
    private var showsInfoButton: Bool = false
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0
    /// The name's width rounded up to a whole point: the tick goes after it.
    private var nameWidth: CGFloat = 0.0

    init(context: AccountContext) {
        self.context = context

        self.avatarButton = ProfileHeaderAvatar2k17Button(imageCache: profileHeader2k17ImageCache(context: context))

        self.nameLabel = UILabel()
        self.nameLabel.font = Tokens2k17.Profile.Header.nameFont
        self.nameLabel.numberOfLines = 1
        self.nameLabel.lineBreakMode = .byTruncatingTail

        self.verifiedView = UIImageView()
        self.verifiedView.isUserInteractionEnabled = false
        self.verifiedView.isAccessibilityElement = false

        self.categoryLabel = UILabel()
        self.categoryLabel.font = Tokens2k17.Profile.Header.statusFont
        self.categoryLabel.numberOfLines = 1
        self.categoryLabel.lineBreakMode = .byTruncatingTail

        self.infoButton = MoreScreen2k17BarButton(frame: CGRect())

        super.init(frame: CGRect())

        // Clear, but not empty: a drag that starts beside the texts scrolls the list it is in, since a layer that renders
        // nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = profileHeader2k17TransparentContents

        // VoiceOver reads the texts first, then the (i), then the avatar, as they stand from the left.
        self.addSubview(self.nameLabel)
        self.addSubview(self.verifiedView)
        self.addSubview(self.categoryLabel)
        self.addSubview(self.infoButton)
        self.addSubview(self.avatarButton)

        self.avatarButton.pressed = { [weak self] in
            self?.avatarPressed?()
        }
        self.infoButton.pressed = { [weak self] in
            self?.infoPressed?()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The avatar's circle (the gallery's transition source).
    var avatarView: UIView {
        return self.avatarButton
    }

    /// `leftInset` and `rightInset` are the safe insets: the content keeps them from the view's edges.
    func update(model: ChannelHeaderTop2k17Model, showsInfoButton: Bool, colors: Tokens2k17.Profile.Colors, theme: PresentationTheme, leftInset: CGFloat, rightInset: CGFloat) {
        self.model = model
        self.showsInfoButton = showsInfoButton
        self.leftInset = leftInset
        self.rightInset = rightInset

        let strings = ChannelScreen2k17Strings(languageCode: self.context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode)

        self.avatarButton.update(context: self.context, theme: theme, peer: model.peer, accessibilityLabel: model.name)

        self.nameLabel.text = model.name
        self.nameLabel.textColor = colors.name
        self.nameWidth = profileHeader2k17TextWidth(model.name, font: Tokens2k17.Profile.Header.nameFont)
        // The reference's tick after a verified community's name, as the News cards draw it (its mock has none).
        self.verifiedView.isHidden = !model.isVerified
        if model.isVerified {
            self.verifiedView.image = NewsFeedIcon2k17.verified.image(color: newsPostCard2k17Colors(theme: theme).verified)
        }
        self.categoryLabel.text = model.category
        self.categoryLabel.textColor = colors.secondaryText

        self.infoButton.update(image: ProfileIcon2k17.info.image(color: colors.accent), accessibilityLabel: strings.info)
        self.infoButton.isHidden = !showsInfoButton

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard self.model != nil else {
            return
        }
        let width = self.bounds.width
        let header = Tokens2k17.Profile.Header.self
        let channel = Tokens2k17.Channel.Header.self

        // The person's avatar, mirrored: avatarRightInset from the right edge.
        let avatarSize = header.avatarSize
        self.avatarButton.frame = CGRect(x: width - self.rightInset - channel.avatarRightInset - avatarSize, y: header.avatarTop, width: avatarSize, height: avatarSize)

        // The (i) left of the avatar: its tap target centred on the glyph's square, the square centred in it.
        let infoTapSize = header.infoTapSize
        let infoCenterX = width - self.rightInset - channel.infoCenterRightInset
        self.infoButton.frame = CGRect(x: infoCenterX - infoTapSize / 2.0, y: header.infoCenterY - infoTapSize / 2.0, width: infoTapSize, height: infoTapSize)

        // The texts from the left edge to 1 pt right of the (i)'s tap target's left edge, as the reference's labels, or
        // to near the avatar without it.
        let textX = self.leftInset + channel.textLeft
        let textMaxX = max(textX, width - self.rightInset - (self.showsInfoButton ? channel.textRightInset : channel.textRightInsetWithoutInfo))

        // The name as wide as its text (cut short when it does not fit), the tick verifiedSpacing after it, centred on the
        // name's line as the cards' tick is on theirs.
        let post = Tokens2k17.NewsFeed.Post.self
        let badgeSpace = self.verifiedView.isHidden ? 0.0 : post.verifiedSpacing + post.verifiedSize
        let nameWidth = max(0.0, min(self.nameWidth, textMaxX - textX - badgeSpace))
        let nameFrame = moreScreen2k17TextFrame(font: header.nameFont, x: textX, baseline: header.nameBaseline, maxX: textX + nameWidth)
        self.nameLabel.frame = nameFrame
        if !self.verifiedView.isHidden {
            let badgeSize = post.verifiedSize
            self.verifiedView.frame = CGRect(x: textX + nameWidth + post.verifiedSpacing, y: moreScreen2k17Round(nameFrame.midY - badgeSize / 2.0), width: badgeSize, height: badgeSize)
        }

        // The category where the person page has the status.
        self.categoryLabel.frame = moreScreen2k17TextFrame(font: header.statusFont, x: textX, baseline: header.statusBaseline, maxX: textMaxX)
    }
}

/// Where the header's parts are, from its top, for a model. A part the model leaves out takes no room: the buttons and the
/// counters collapse as the person page's do (ProfileHeader2k17Layout), keeping the reference's 6 pt under the part above.
private struct ChannelHeader2k17Layout {
    /// The buttons' top.
    let buttonsTop: CGFloat?
    /// The counters row's top.
    let countersTop: CGFloat?
    /// The compose row's top, its hairline along it; nil without the row.
    let composeTop: CGFloat?
    /// The grey band's top and the stories block's top (under the band); nil without stories.
    let bandTop: CGFloat?
    let storiesTop: CGFloat?
    /// The white block's height, its bottom hairline in its last half point (the reference: 203 without stories;
    /// 203 + 9 + 84 + 0.5 = 296.5 with them; the compose row adds its 10 + 28 + 10.5 = 48.5).
    let blockHeight: CGFloat
    /// The blue row's top, Profile.headerBlockGap of grey under the block; nil without a row.
    let suggestionTop: CGFloat?
    /// The whole view's height.
    let height: CGFloat

    init(model: ChannelHeader2k17Model) {
        // The reference's spaces under the buttons and the counters (6 pt each), read off the person page's tokens.
        let spaceUnderButtons = Tokens2k17.Profile.Counters.top - (Tokens2k17.Profile.Buttons.top + Tokens2k17.Profile.Buttons.height)
        let spaceUnderCounters = Tokens2k17.Profile.Photos.headerTop - (Tokens2k17.Profile.Counters.top + Tokens2k17.Profile.Counters.height)

        var y = Tokens2k17.Profile.Buttons.top
        if model.buttons.isEmpty {
            self.buttonsTop = nil
        } else {
            self.buttonsTop = y
            y += Tokens2k17.Profile.Buttons.height + spaceUnderButtons
        }
        if model.counters.isEmpty {
            self.countersTop = nil
        } else {
            self.countersTop = y
            y += Tokens2k17.Profile.Counters.height + spaceUnderCounters
        }
        // The compose row where the person page has its action row when it shows no photos: its hairline at the
        // part's top, the lone button («ЗАПИСЬ», as on the account's own page) giftTop under it, bottomInset under the
        // button.
        if model.composeTitle == nil {
            self.composeTop = nil
        } else {
            self.composeTop = y
            y += Tokens2k17.Profile.Actions.giftTop + Tokens2k17.Profile.Actions.height + Tokens2k17.Profile.Actions.bottomInset
        }

        if model.stories == nil {
            self.bandTop = nil
            self.storiesTop = nil
            self.blockHeight = y
        } else {
            self.bandTop = y
            let storiesTop = y + Tokens2k17.Channel.Stories.bandHeight
            self.storiesTop = storiesTop
            self.blockHeight = storiesTop + Tokens2k17.Channel.Stories.height + channelHeader2k17StoriesHairline
        }

        if model.suggestion == nil {
            self.suggestionTop = nil
            self.height = self.blockHeight
        } else {
            let suggestionTop = self.blockHeight + Tokens2k17.Profile.headerBlockGap
            self.suggestionTop = suggestionTop
            self.height = suggestionTop + Tokens2k17.Profile.Wall.postponedHeight
        }
    }
}

/// The page's first row: the white header block (top, buttons, counters, band, stories block; its bottom hairline
/// inside it) and, with a suggestion, the grey gap and the blue row. Paints every part itself (white, the band's and
/// the gap's grey), so all of it gets touches.
final class ChannelHeader2k17View: UIView {
    private let topView: ChannelHeaderTop2k17View
    private var buttonViews: [ProfileHeaderButton2k17View] = []
    private let countersScrollView: ProfileHeaderRow2k17ScrollView
    private var counterViews: [ProfileCounter2k17View] = []
    private let composeView: ChannelComposeRow2k17View
    private let bandView: ChannelHeaderBand2k17View
    private let storiesBlockView: ChannelStoriesBlock2k17View
    private let bottomSeparatorView: UIView
    private let gapView: UIView
    private let suggestionRowView: ChannelSuggestionRow2k17View

    var action: ((ChannelHeaderAction2k17) -> Void)?

    /// The last update's model and insets; nil before it.
    private var model: ChannelHeader2k17Model?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    init(context: AccountContext) {
        self.topView = ChannelHeaderTop2k17View(context: context)
        self.countersScrollView = ProfileHeaderRow2k17ScrollView()
        self.composeView = ChannelComposeRow2k17View()
        self.bandView = ChannelHeaderBand2k17View()
        self.storiesBlockView = ChannelStoriesBlock2k17View(imageCache: profileHeader2k17ImageCache(context: context))

        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        // The grey between the block and the blue row: painted, so that a drag that starts on it scrolls the list.
        self.gapView = UIView()

        self.suggestionRowView = ChannelSuggestionRow2k17View()

        super.init(frame: CGRect())

        self.addSubview(self.topView)
        self.addSubview(self.countersScrollView)
        self.addSubview(self.composeView)
        self.addSubview(self.bandView)
        self.addSubview(self.storiesBlockView)
        self.addSubview(self.bottomSeparatorView)
        self.addSubview(self.gapView)
        self.addSubview(self.suggestionRowView)

        self.topView.avatarPressed = { [weak self] in
            self?.action?(.avatar)
        }
        self.topView.infoPressed = { [weak self] in
            self?.action?(.info)
        }
        self.composeView.addTarget(self, action: #selector(self.composeTouchUpInside), for: .touchUpInside)
        self.storiesBlockView.addTarget(self, action: #selector(self.storiesTouchUpInside), for: .touchUpInside)
        self.suggestionRowView.addTarget(self, action: #selector(self.suggestionTouchUpInside), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func buttonTouchUpInside(_ sender: ProfileHeaderButton2k17View) {
        guard let model = self.model, let index = self.buttonViews.firstIndex(where: { $0 === sender }), index < model.buttons.count else {
            return
        }
        self.action?(.button(model.buttons[index].kind))
    }

    @objc private func counterTouchUpInside(_ sender: ProfileCounter2k17View) {
        guard let model = self.model, let index = self.counterViews.firstIndex(where: { $0 === sender }), index < model.counters.count else {
            return
        }
        self.action?(.counter(model.counters[index].kind))
    }

    @objc private func composeTouchUpInside() {
        if self.model?.composeTitle != nil {
            self.action?(.compose)
        }
    }

    @objc private func storiesTouchUpInside() {
        if self.model?.stories != nil {
            self.action?(.stories)
        }
    }

    @objc private func suggestionTouchUpInside() {
        if let suggestion = self.model?.suggestion {
            self.action?(.suggestion(suggestion.kind))
        }
    }

    /// The row's height for `model`, independent of the width.
    static func height(model: ChannelHeader2k17Model) -> CGFloat {
        return ChannelHeader2k17Layout(model: model).height
    }

    /// The avatar's circle (the gallery's transition source).
    var avatarView: UIView {
        return self.topView.avatarView
    }

    /// The front thumbnail of the stories block (the story viewer's transition source); nil without stories.
    var storiesThumbnailView: UIView? {
        if self.model?.stories == nil {
            return nil
        }
        return self.storiesBlockView.frontThumbnailView
    }

    /// `leftInset`/`rightInset` are the safe insets: content keeps them, the white reaches the edges.
    func update(model: ChannelHeader2k17Model, presentationData: PresentationData, leftInset: CGFloat, rightInset: CGFloat) {
        let colors = profileScreen2k17Colors(theme: presentationData.theme)
        let channelColors = channelScreen2k17Colors(theme: presentationData.theme)
        let strings = ChannelScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
        self.model = model
        self.leftInset = leftInset
        self.rightInset = rightInset

        // The block's white, also behind the counters row, so that a drag that starts between two items scrolls it.
        self.backgroundColor = colors.blockBackground
        self.countersScrollView.backgroundColor = colors.blockBackground
        self.bottomSeparatorView.backgroundColor = colors.separator
        self.gapView.backgroundColor = colors.background

        self.topView.update(model: model.top, showsInfoButton: true, colors: colors, theme: presentationData.theme, leftInset: leftInset, rightInset: rightInset)

        // The buttons, a view kept for each place in the row.
        while self.buttonViews.count > model.buttons.count {
            self.buttonViews.removeLast().removeFromSuperview()
        }
        while self.buttonViews.count < model.buttons.count {
            let buttonView = ProfileHeaderButton2k17View()
            buttonView.addTarget(self, action: #selector(self.buttonTouchUpInside(_:)), for: .touchUpInside)
            self.insertSubview(buttonView, belowSubview: self.countersScrollView)
            self.buttonViews.append(buttonView)
        }
        for (index, button) in model.buttons.enumerated() {
            self.buttonViews[index].update(title: button.title, isPrimary: button.isPrimary, colors: colors)
        }

        // The counters, a view kept for each place in the row.
        while self.counterViews.count > model.counters.count {
            self.counterViews.removeLast().removeFromSuperview()
        }
        while self.counterViews.count < model.counters.count {
            let counterView = ProfileCounter2k17View()
            counterView.addTarget(self, action: #selector(self.counterTouchUpInside(_:)), for: .touchUpInside)
            self.countersScrollView.addSubview(counterView)
            self.counterViews.append(counterView)
        }
        for (index, counter) in model.counters.enumerated() {
            self.counterViews[index].update(number: counter.number, caption: counter.caption, colors: colors)
        }
        self.countersScrollView.isHidden = model.counters.isEmpty

        // The compose row, only for an account that may post.
        self.composeView.isHidden = model.composeTitle == nil
        self.composeView.update(title: model.composeTitle ?? "", colors: colors)

        // The band and the stories block, only with stories.
        let hasStories = model.stories != nil
        self.bandView.isHidden = !hasStories
        self.bandView.update(colors: colors)
        self.storiesBlockView.isHidden = !hasStories
        self.storiesBlockView.update(model: model.stories, colors: colors, channelColors: channelColors, newStoriesText: strings.newStories)

        // The blue row and the grey above it.
        let hasSuggestion = model.suggestion != nil
        self.gapView.isHidden = !hasSuggestion
        self.suggestionRowView.isHidden = !hasSuggestion
        self.suggestionRowView.update(title: model.suggestion?.title ?? "", colors: colors)

        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        guard let model = self.model else {
            return
        }
        let size = self.bounds.size
        let layout = ChannelHeader2k17Layout(model: model)
        let leftInset = self.leftInset
        let rightInset = self.rightInset

        self.topView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: Tokens2k17.Profile.Buttons.top)

        // The buttons share the row's width equally (the reference: 12, 171, 9, 171, 12); a lone one spans it.
        if let buttonsTop = layout.buttonsTop, !self.buttonViews.isEmpty {
            let count = CGFloat(self.buttonViews.count)
            let rowX = leftInset + Tokens2k17.Profile.Buttons.sideInset
            let rowWidth = max(0.0, size.width - leftInset - rightInset - Tokens2k17.Profile.Buttons.sideInset * 2.0)
            let buttonWidth = max(0.0, (rowWidth - Tokens2k17.Profile.Buttons.spacing * (count - 1.0)) / count)
            for (index, buttonView) in self.buttonViews.enumerated() {
                let minX = moreScreen2k17Round(rowX + CGFloat(index) * (buttonWidth + Tokens2k17.Profile.Buttons.spacing))
                let maxX = moreScreen2k17Round(rowX + CGFloat(index) * (buttonWidth + Tokens2k17.Profile.Buttons.spacing) + buttonWidth)
                buttonView.frame = CGRect(x: minX, y: buttonsTop, width: maxX - minX, height: Tokens2k17.Profile.Buttons.height)
            }
        }

        // The counters, each as wide as its wider text plus itemPadding on each side, the first contentInset in (the
        // reference: 5, 108 for «814,5K подписчиков», …); the row scrolls when they do not fit.
        if let countersTop = layout.countersTop {
            self.countersScrollView.frame = CGRect(x: 0.0, y: countersTop, width: size.width, height: Tokens2k17.Profile.Counters.height)
            var x = leftInset + Tokens2k17.Profile.Counters.contentInset
            for (index, counterView) in self.counterViews.enumerated() {
                let itemWidth = index < model.counters.count ? ProfileCounter2k17View.width(number: model.counters[index].number, caption: model.counters[index].caption) : 0.0
                counterView.frame = CGRect(x: x, y: 0.0, width: itemWidth, height: Tokens2k17.Profile.Counters.height)
                x += itemWidth
            }
            self.countersScrollView.updateContentWidth(x + Tokens2k17.Profile.Counters.contentInset + rightInset)
        }

        // The compose row, from its hairline down to the next part.
        if let composeTop = layout.composeTop {
            let height = Tokens2k17.Profile.Actions.giftTop + Tokens2k17.Profile.Actions.height + Tokens2k17.Profile.Actions.bottomInset
            self.composeView.frame = CGRect(x: 0.0, y: composeTop, width: size.width, height: height)
            self.composeView.updateLayout(leftInset: leftInset, rightInset: rightInset)
        }

        // The grey band, then the stories block under it.
        if let bandTop = layout.bandTop, let storiesTop = layout.storiesTop {
            self.bandView.frame = CGRect(x: 0.0, y: bandTop, width: size.width, height: Tokens2k17.Channel.Stories.bandHeight)
            self.storiesBlockView.frame = CGRect(x: 0.0, y: storiesTop, width: size.width, height: Tokens2k17.Channel.Stories.height)
            self.storiesBlockView.updateLayout(leftInset: leftInset, rightInset: rightInset)
        }

        // The block's bottom hairline, in its last pixel.
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: floorToScreenPixels(layout.blockHeight - UIScreenPixel), width: size.width, height: UIScreenPixel)

        // The grey gap and the blue row under the block.
        if let suggestionTop = layout.suggestionTop {
            self.gapView.frame = CGRect(x: 0.0, y: layout.blockHeight, width: size.width, height: suggestionTop - layout.blockHeight)
            self.suggestionRowView.frame = CGRect(x: 0.0, y: suggestionTop, width: size.width, height: Tokens2k17.Profile.Wall.postponedHeight)
            self.suggestionRowView.updateLayout(leftInset: leftInset, rightInset: rightInset)
        }
    }
}

/// The compose row of an account that may post: the person page's action row with its lone button, «ЗАПИСЬ» and the
/// reference's pencil over a square (ProfileIcon2k17.post), as the account's own page has it (Tokens2k17.Profile.Actions):
/// a hairline along its top from hairlineLeft to the right edge, the glyph and the title in the reference's blue,
/// centred together between giftLeft and giftRightInset, giftTop under the hairline; they dim while pressed. All of the
/// row (the block's white) takes the tap.
private final class ChannelComposeRow2k17View: UIControl {
    private let separatorView: UIView
    private let glyphView: UIImageView
    private let titleLabel: UILabel

    private var title: String = ""
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    override init(frame: CGRect) {
        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        self.glyphView = UIImageView()
        self.glyphView.isUserInteractionEnabled = false

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Actions.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.separatorView)
        self.addSubview(self.glyphView)
        self.addSubview(self.titleLabel)

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet {
            if self.isHighlighted == oldValue {
                return
            }
            let views: [UIView] = [self.glyphView, self.titleLabel]
            if self.isHighlighted {
                for view in views {
                    view.layer.removeAllAnimations()
                    view.alpha = Tokens2k17.More.highlightedAlpha
                }
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    for view in views {
                        view.alpha = 1.0
                    }
                })
            }
        }
    }

    func update(title: String, colors: Tokens2k17.Profile.Colors) {
        self.title = title
        // The block's white: all of the row gets touches.
        self.backgroundColor = colors.blockBackground
        self.separatorView.backgroundColor = colors.separator
        self.glyphView.image = ProfileIcon2k17.post.image(color: colors.accent)
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.accent
        self.accessibilityLabel = title
        self.setNeedsLayout()
    }

    /// The safe insets: the hairline and the button keep them; the parent sets the frame first.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.bounds.width
        let actions = Tokens2k17.Profile.Actions.self
        let hairlineX = self.leftInset + actions.hairlineLeft
        self.separatorView.frame = CGRect(x: hairlineX, y: 0.0, width: max(0.0, width - hairlineX), height: UIScreenPixel)

        // The glyph's square, glyphSpacing, then the title as wide as its text rounded up to a whole point; the three
        // centred across the button, the glyph centred on it vertically.
        let buttonX = self.leftInset + actions.giftLeft
        let buttonMaxX = max(buttonX, width - self.rightInset - actions.giftRightInset)
        let buttonWidth = buttonMaxX - buttonX
        let glyphSize = actions.glyphSize
        let spacing = actions.glyphSpacing
        let titleWidth = min(max(0.0, buttonWidth - glyphSize - spacing), profileHeader2k17TextWidth(self.title, font: actions.titleFont))
        let contentX = moreScreen2k17Round(buttonX + (buttonWidth - glyphSize - spacing - titleWidth) / 2.0)
        let buttonTop = actions.giftTop
        self.glyphView.frame = CGRect(x: contentX, y: moreScreen2k17Round(buttonTop + (actions.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)
        let titleX = contentX + glyphSize + spacing
        self.titleLabel.frame = moreScreen2k17TextFrame(font: actions.titleFont, x: titleX, baseline: buttonTop + actions.titleBaseline, maxX: titleX + titleWidth)
    }
}

/// The grey band over the stories block (the reference's SeparatorWithBorders): the page's grey, a hairline along its
/// top and its bottom, inside it.
private final class ChannelHeaderBand2k17View: UIView {
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    override init(frame: CGRect) {
        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(colors: Tokens2k17.Profile.Colors) {
        // Painted grey: a drag that starts on it scrolls the list.
        self.backgroundColor = colors.background
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)
    }
}

/// What a thumbnail's picture is of: the story and its media. Another story, or the same one with other media, is loaded
/// again; anything else about it (its views) keeps the picture shown.
private struct ChannelStoryPicture2k17Id: Equatable {
    let storyId: Int32
    let mediaId: EngineMedia.Id?
}

/// A thumbnail of the stories block: the story's picture, aspect-filled in its rounded rectangle, on the placeholder's grey
/// until it is loaded, and behind it a frame in the block's colour, thumbnailBorder wider on every side, which cuts the
/// thumbnail behind it off (the reference: a white view at 9, 9, 46 x 66, under the 40 x 60 picture at 12, 12). Its bounds
/// are the frame's; it takes no touches (the whole block is one button).
private final class ChannelStoryThumbnail2k17View: UIView {
    private let borderView: UIView
    /// The picture (the story viewer's transition source when it is the front one).
    let pictureView: UIView
    private let loadDisposable = MetaDisposable()

    /// The picture shown or being loaded; nil before the first update.
    private var pictureId: ChannelStoryPicture2k17Id?

    override init(frame: CGRect) {
        self.borderView = UIView()
        self.borderView.isUserInteractionEnabled = false
        self.borderView.layer.cornerRadius = Tokens2k17.Channel.Stories.thumbnailBorderCornerRadius

        self.pictureView = UIView()
        self.pictureView.isUserInteractionEnabled = false
        self.pictureView.layer.contentsGravity = .resizeAspectFill
        self.pictureView.layer.cornerRadius = Tokens2k17.Channel.Stories.thumbnailCornerRadius
        self.pictureView.layer.masksToBounds = true

        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.addSubview(self.borderView)
        self.addSubview(self.pictureView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.loadDisposable.dispose()
    }

    /// The frame's colour: the block's, white or grey while the block is pressed.
    var borderColor: UIColor? {
        get {
            return self.borderView.backgroundColor
        }
        set {
            self.borderView.backgroundColor = newValue
        }
    }

    func update(story: EngineStoryItem, peerReference: PeerReference, placeholderColor: UIColor, imageCache: DirectMediaImageCache) {
        self.pictureView.backgroundColor = placeholderColor

        let pictureId = ChannelStoryPicture2k17Id(storyId: story.id, mediaId: story.media.id)
        if self.pictureId == pictureId {
            return
        }
        self.pictureId = pictureId
        self.pictureView.layer.contents = nil

        switch story.media {
        case .image, .file:
            break
        default:
            self.loadDisposable.set(nil)
            return
        }
        // The preview at the thumbnail's size in pixels and its 2:3 shape; the signal gives a blurred stand-in first when
        // one is at hand, then the picture.
        let size = Tokens2k17.Channel.Stories.thumbnailSize
        let width = max(1, Int(ceil(size.width * UIScreenScale)))
        guard let loadSignal = imageCache.getImage(peer: peerReference, story: story, media: story.media._asMedia(), width: width, aspectRatio: size.width / size.height, possibleWidths: [width], includeBlurred: false, synchronous: false)?.loadSignal else {
            self.loadDisposable.set(nil)
            return
        }
        self.loadDisposable.set((loadSignal |> deliverOnMainQueue).start(next: { [weak self] image in
            guard let self, let image else {
                return
            }
            self.pictureView.layer.contents = image.cgImage
        }))
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let bounds = self.bounds
        let border = Tokens2k17.Channel.Stories.thumbnailBorder
        self.borderView.frame = bounds
        self.pictureView.frame = bounds.insetBy(dx: border, dy: border)
    }
}

/// The stories block under the band (the reference's GroupProfileStoriesButton): one button over all of it, white, grey
/// while pressed, with up to three thumbnails (the first in front, each next one 16 pt right of it and behind it), the
/// title («1 история») with the blue dot after it while a story is new, and «Смотреть» under the title.
private final class ChannelStoriesBlock2k17View: UIControl {
    private let imageCache: DirectMediaImageCache
    /// The thumbnails, front first.
    private var thumbnailViews: [ChannelStoryThumbnail2k17View] = []
    private let titleLabel: UILabel
    private let dotView: UIView
    private let watchLabel: UILabel

    /// The last update's model and colours; nil before it.
    private var model: ChannelStoriesBlock2k17Model?
    private var colors: Tokens2k17.Profile.Colors?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    init(imageCache: DirectMediaImageCache) {
        self.imageCache = imageCache

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Channel.Stories.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.dotView = UIView()
        self.dotView.isUserInteractionEnabled = false
        self.dotView.layer.cornerRadius = Tokens2k17.Channel.Stories.dotSize / 2.0

        self.watchLabel = UILabel()
        self.watchLabel.font = Tokens2k17.Channel.Stories.watchFont
        self.watchLabel.numberOfLines = 1
        self.watchLabel.lineBreakMode = .byTruncatingTail
        self.watchLabel.isUserInteractionEnabled = false

        super.init(frame: CGRect())

        self.addSubview(self.titleLabel)
        self.addSubview(self.dotView)
        self.addSubview(self.watchLabel)

        // VoiceOver reads the block as one button: "1 история, есть новые, Смотреть". It draws its own background (the
        // block's white), so that all of it gets touches.
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The front thumbnail's picture; nil without thumbnails.
    var frontThumbnailView: UIView? {
        return self.thumbnailViews.first?.pictureView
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

    /// The block's white, grey while pressed; the thumbnails' frames take the same colour, so that they stay invisible
    /// on it.
    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.blockBackground
        let thumbnailViews = self.thumbnailViews
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
                for thumbnailView in thumbnailViews {
                    thumbnailView.borderColor = color
                }
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
            for thumbnailView in thumbnailViews {
                thumbnailView.layer.removeAllAnimations()
                thumbnailView.borderColor = color
            }
        }
    }

    /// Nil takes the thumbnails away (no stories): their loads stop.
    func update(model: ChannelStoriesBlock2k17Model?, colors: Tokens2k17.Profile.Colors, channelColors: Tokens2k17.Channel.Colors, newStoriesText: String) {
        self.model = model
        self.colors = colors

        let previews = Array((model?.stories.previews ?? []).prefix(Tokens2k17.Channel.Stories.maxThumbnails))
        while self.thumbnailViews.count > previews.count {
            self.thumbnailViews.removeLast().removeFromSuperview()
        }
        while self.thumbnailViews.count < previews.count {
            // Each next thumbnail behind the ones before it.
            let thumbnailView = ChannelStoryThumbnail2k17View()
            self.insertSubview(thumbnailView, at: 0)
            self.thumbnailViews.append(thumbnailView)
        }
        if let model {
            for (thumbnailView, story) in zip(self.thumbnailViews, previews) {
                thumbnailView.update(story: story, peerReference: model.stories.peerReference, placeholderColor: colors.photoPlaceholder, imageCache: self.imageCache)
            }
        }

        self.titleLabel.text = model?.title
        self.titleLabel.textColor = channelColors.storiesTitle
        self.dotView.backgroundColor = channelColors.storiesDot
        self.dotView.isHidden = !(model?.stories.hasUnseen ?? false)
        self.watchLabel.text = model?.watchTitle
        self.watchLabel.textColor = colors.accent

        if let model {
            var parts = [model.title]
            if model.stories.hasUnseen {
                parts.append(newStoriesText)
            }
            parts.append(model.watchTitle)
            self.accessibilityLabel = parts.joined(separator: ", ")
        } else {
            self.accessibilityLabel = nil
        }

        self.updateBackground(animated: false)
        self.setNeedsLayout()
    }

    /// Lays the block out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let width = self.bounds.width
        let stories = Tokens2k17.Channel.Stories.self
        let thumbnailSize = stories.thumbnailSize
        let border = stories.thumbnailBorder

        // The thumbnails: each thumbnailStep right of the one before, their frames thumbnailBorder around them.
        let thumbnailsX = self.leftInset + stories.thumbnailLeft
        for (index, thumbnailView) in self.thumbnailViews.enumerated() {
            let x = thumbnailsX + stories.thumbnailStep * CGFloat(index)
            thumbnailView.frame = CGRect(x: x - border, y: stories.thumbnailTop - border, width: thumbnailSize.width + border * 2.0, height: thumbnailSize.height + border * 2.0)
        }

        // The texts titleSpacing right of the last thumbnail (64 for one), as far as thumbnailLeft from the right edge
        // (the reference's «Смотреть» label ends at 363).
        let lastThumbnailMaxX = self.thumbnailViews.isEmpty ? thumbnailsX - stories.titleSpacing : thumbnailsX + stories.thumbnailStep * CGFloat(self.thumbnailViews.count - 1) + thumbnailSize.width
        let textX = lastThumbnailMaxX + stories.titleSpacing
        let textMaxX = max(textX, width - self.rightInset - stories.thumbnailLeft)

        // The title as wide as its text rounded up to a whole point (cut short when the dot would not fit), the dot
        // dotSpacing after it.
        let dotSpace = self.dotView.isHidden ? 0.0 : stories.dotSpacing + stories.dotSize
        let titleWidth = min(max(0.0, textMaxX - textX - dotSpace), profileHeader2k17TextWidth(self.titleLabel.text ?? "", font: stories.titleFont))
        self.titleLabel.frame = moreScreen2k17TextFrame(font: stories.titleFont, x: textX, baseline: stories.titleBaseline, maxX: textX + titleWidth)
        self.dotView.frame = CGRect(x: textX + titleWidth + stories.dotSpacing, y: stories.dotCenterY - stories.dotSize / 2.0, width: stories.dotSize, height: stories.dotSize)

        self.watchLabel.frame = moreScreen2k17TextFrame(font: stories.watchFont, x: textX, baseline: stories.watchBaseline, maxX: textMaxX)
    }
}

/// The blue row under the header block, where the reference had «N предложенных новости»: the title in the reference's
/// blue and More's chevron, hairlines along its top and bottom edges across the full width. Grey while pressed, as the
/// table cells of the time were.
private final class ChannelSuggestionRow2k17View: UIControl {
    private let titleLabel: UILabel
    private let chevronView: UIImageView
    private let topSeparatorView: UIView
    private let bottomSeparatorView: UIView

    /// The colours of the last update; nil before it.
    private var colors: Tokens2k17.Profile.Colors?

    override init(frame: CGRect) {
        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.Profile.Wall.postponedFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.chevronView = UIImageView()
        self.chevronView.isUserInteractionEnabled = false

        self.topSeparatorView = UIView()
        self.topSeparatorView.isUserInteractionEnabled = false
        self.bottomSeparatorView = UIView()
        self.bottomSeparatorView.isUserInteractionEnabled = false

        super.init(frame: frame)

        self.addSubview(self.titleLabel)
        self.addSubview(self.chevronView)
        self.addSubview(self.topSeparatorView)
        self.addSubview(self.bottomSeparatorView)

        // It draws its own background (the block's colour), so that all of it gets touches.
        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
        self.isExclusiveTouch = true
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

    private func updateBackground(animated: Bool) {
        guard let colors = self.colors else {
            return
        }
        let color = self.isHighlighted ? colors.itemHighlightedBackground : colors.blockBackground
        if animated {
            UIView.animate(withDuration: Tokens2k17.More.Birthdays.highlightFadeDuration, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                self.backgroundColor = color
            })
        } else {
            self.layer.removeAllAnimations()
            self.backgroundColor = color
        }
    }

    func update(title: String, colors: Tokens2k17.Profile.Colors) {
        self.colors = colors
        self.titleLabel.text = title
        self.titleLabel.textColor = colors.accent
        self.chevronView.image = MoreIcon2k17.chevron.image(color: colors.chevron)
        self.topSeparatorView.backgroundColor = colors.separator
        self.bottomSeparatorView.backgroundColor = colors.separator
        self.accessibilityLabel = title
        self.updateBackground(animated: false)
    }

    /// Lays the row out in its current bounds; its content keeps `leftInset` and `rightInset` from its edges, the
    /// hairlines run across its full width.
    func updateLayout(leftInset: CGFloat, rightInset: CGFloat) {
        let size = self.bounds.size

        self.topSeparatorView.frame = CGRect(x: 0.0, y: 0.0, width: size.width, height: UIScreenPixel)
        self.bottomSeparatorView.frame = CGRect(x: 0.0, y: size.height - UIScreenPixel, width: size.width, height: UIScreenPixel)

        // More's chevron, its apex chevronApexRightInset from the right edge, centred on the row (as in the reference).
        let chevronSize = Tokens2k17.More.chevronSize
        let chevronApex = Tokens2k17.More.chevronApex
        let apexX = size.width - rightInset - Tokens2k17.Channel.Suggestion.chevronApexRightInset
        let chevronFrame = CGRect(x: moreScreen2k17Round(apexX - chevronApex.x), y: moreScreen2k17Round(size.height / 2.0 - chevronApex.y), width: chevronSize.width, height: chevronSize.height)
        self.chevronView.frame = chevronFrame

        let titleX = leftInset + Tokens2k17.Profile.Wall.postponedLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: Tokens2k17.Profile.Wall.postponedFont, x: titleX, baseline: Tokens2k17.Profile.Wall.postponedBaseline, maxX: max(titleX, chevronFrame.minX - Tokens2k17.More.titleTrailingSpacing))
    }
}
