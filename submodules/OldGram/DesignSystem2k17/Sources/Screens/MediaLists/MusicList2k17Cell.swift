import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramCore
import AccountContext
import PhotoResources

// OldGram: a track's row of a channel's 2к17 «Музыка» (MusicList2k17Screen), in a UITableView that reuses it for other
// tracks as the list scrolls, as the reference's music list drew it: the grey square tile with the note (the track's
// album art over it when Telegram has one: the file's thumbnail or its embedded artwork, playerAlbumArt), the title over
// the performer in grey, the duration in grey on the right and the blue «•••» after it (its own button: the track's
// sheet); the hairline under it from the text's left edge. The track Telegram's music player has shows a pause (playing)
// or a play (paused) glyph on its dimmed tile. Grey while pressed. VoiceOver reads it as one button, with the «•••» as its
// action. Metrics and colours are in Tokens2k17.MediaLists.Music.
final class MusicList2k17Cell: MediaLists2k17Cell {
    static let reuseIdentifier = "MusicList2k17Cell"

    private let tileView: UIView
    private let noteView: UIImageView
    private let artNode: TransformImageNode
    private let playbackOverlayView: UIView
    private let playbackGlyphView: UIImageView
    private let titleLabel: UILabel
    private let performerLabel: UILabel
    private let durationLabel: UILabel
    private let moreButton: MusicList2k17MoreButton
    private let separatorView: UIView

    /// The message shown; nil before the first update.
    private(set) var messageId: EngineMessage.Id?
    /// The file whose art the tile shows: another one is loaded again.
    private var artFileId: EngineMedia.Id?
    /// The size the art was last laid out at.
    private var artLayoutSize: CGSize?
    private var leftInset: CGFloat = 0.0
    private var rightInset: CGFloat = 0.0

    /// The «•••».
    var morePressed: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        self.tileView = UIView()
        self.tileView.isUserInteractionEnabled = false
        self.tileView.clipsToBounds = true
        self.tileView.layer.cornerRadius = Tokens2k17.MediaLists.Music.tileCornerRadius

        self.noteView = UIImageView()
        self.noteView.isUserInteractionEnabled = false

        self.artNode = TransformImageNode()
        self.artNode.isUserInteractionEnabled = false

        self.playbackOverlayView = UIView()
        self.playbackOverlayView.isUserInteractionEnabled = false
        self.playbackOverlayView.isHidden = true

        self.playbackGlyphView = UIImageView()
        self.playbackGlyphView.isUserInteractionEnabled = false
        self.playbackGlyphView.isHidden = true

        self.titleLabel = UILabel()
        self.titleLabel.font = Tokens2k17.MediaLists.Music.titleFont
        self.titleLabel.numberOfLines = 1
        self.titleLabel.lineBreakMode = .byTruncatingTail
        self.titleLabel.isUserInteractionEnabled = false

        self.performerLabel = UILabel()
        self.performerLabel.font = Tokens2k17.MediaLists.Music.performerFont
        self.performerLabel.numberOfLines = 1
        self.performerLabel.lineBreakMode = .byTruncatingTail
        self.performerLabel.isUserInteractionEnabled = false

        self.durationLabel = UILabel()
        self.durationLabel.font = Tokens2k17.MediaLists.Music.durationFont
        self.durationLabel.numberOfLines = 1
        self.durationLabel.isUserInteractionEnabled = false

        self.moreButton = MusicList2k17MoreButton()

        self.separatorView = UIView()
        self.separatorView.isUserInteractionEnabled = false

        super.init(style: style, reuseIdentifier: reuseIdentifier)

        self.tileView.addSubview(self.noteView)
        self.tileView.addSubview(self.artNode.view)
        self.tileView.addSubview(self.playbackOverlayView)
        self.tileView.addSubview(self.playbackGlyphView)
        self.contentView.addSubview(self.tileView)
        self.contentView.addSubview(self.titleLabel)
        self.contentView.addSubview(self.performerLabel)
        self.contentView.addSubview(self.durationLabel)
        self.contentView.addSubview(self.separatorView)
        self.contentView.addSubview(self.moreButton)

        self.moreButton.pressed = { [weak self] in
            self?.morePressed?()
        }

        self.isAccessibilityElement = true
        self.accessibilityTraits = .button
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Shows `item`; `playback` is the player's state when it has this track (nil otherwise); `hasSeparator` is false for
    /// the list's last row. The content keeps `leftInset` and `rightInset` from the row's sides.
    func update(context: AccountContext, item: MusicList2k17Item, playback: MusicList2k17Playback?, colors: Tokens2k17.MediaLists.Colors, strings: MediaLists2k17Strings, hasSeparator: Bool, leftInset: CGFloat, rightInset: CGFloat) {
        self.colors = colors
        self.leftInset = leftInset
        self.rightInset = rightInset
        self.messageId = item.message.id

        self.tileView.backgroundColor = colors.tileBackground
        self.noteView.image = MediaLists2k17Icon.note.image(color: colors.note)
        self.playbackOverlayView.backgroundColor = colors.playbackOverlay

        self.titleLabel.text = item.title
        self.titleLabel.textColor = colors.title
        let performer = item.performer ?? strings.unknownPerformer
        self.performerLabel.text = performer
        self.performerLabel.textColor = colors.musicSubtitle
        let duration = item.duration.map { strings.duration($0) }
        self.durationLabel.text = duration
        self.durationLabel.textColor = colors.musicSubtitle
        self.durationLabel.isHidden = duration == nil
        self.moreButton.update(image: MediaLists2k17Icon.dots.image(color: colors.accent), accessibilityLabel: strings.more)

        self.separatorView.backgroundColor = colors.separator
        self.separatorView.isHidden = !hasSeparator

        // The art over the note: the file's thumbnail or its own artwork once it is stored; nothing is drawn (the note
        // shows) when it has neither.
        if self.artFileId != item.file.fileId {
            self.artFileId = item.file.fileId
            self.artLayoutSize = nil
            let reference = MessageReference(item.message._asMessage())
            self.artNode.setSignal(playerAlbumArt(engine: context.engine, fileReference: .message(message: reference, media: item.file), albumArt: nil, thumbnail: true, drawPlaceholderWhenEmpty: false), attemptSynchronously: false)
        }

        self.update(playback: playback, strings: strings)
        self.updateBackground(animated: false)

        self.accessibilityLabel = item.title
        self.accessibilityCustomActions = [UIAccessibilityCustomAction(name: strings.more, target: self, selector: #selector(self.accessibilityMore))]

        self.setNeedsLayout()
    }

    /// The player's state of this row's track: the glyph on the dimmed tile, or none.
    func update(playback: MusicList2k17Playback?, strings: MediaLists2k17Strings) {
        guard let colors = self.colors else {
            return
        }
        let isCurrent = playback != nil && playback?.messageId == self.messageId
        self.playbackOverlayView.isHidden = !isCurrent
        self.playbackGlyphView.isHidden = !isCurrent
        var values: [String] = []
        if isCurrent, let playback {
            self.playbackGlyphView.image = (playback.isPlaying ? MediaLists2k17Icon.pause : MediaLists2k17Icon.play).image(color: colors.playbackGlyph)
            values.append(playback.isPlaying ? strings.playing : strings.paused)
        }
        if let performer = self.performerLabel.text {
            values.append(performer)
        }
        if let duration = self.durationLabel.text {
            values.append(duration)
        }
        self.accessibilityValue = values.joined(separator: ", ")
        self.setNeedsLayout()
    }

    @objc private func accessibilityMore() -> Bool {
        self.morePressed?()
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let music = Tokens2k17.MediaLists.Music.self
        let size = self.bounds.size
        let contentWidth = self.contentView.bounds.width
        let rightEdge = min(contentWidth, size.width - self.rightInset)

        // The tile, centred in the row vertically; the note centred in it, the art over it.
        let tileSize = CGSize(width: music.tileSize, height: music.tileSize)
        self.tileView.frame = CGRect(x: self.leftInset + music.tileLeft, y: floorToScreenPixels((size.height - tileSize.height) / 2.0), width: tileSize.width, height: tileSize.height)
        let tileBounds = CGRect(origin: CGPoint(), size: tileSize)
        let noteSize = music.noteSize
        self.noteView.frame = CGRect(x: floorToScreenPixels((tileSize.width - noteSize.width) / 2.0), y: floorToScreenPixels((tileSize.height - noteSize.height) / 2.0), width: noteSize.width, height: noteSize.height)
        self.artNode.frame = tileBounds
        if self.artLayoutSize != tileSize {
            self.artLayoutSize = tileSize
            let apply = self.artNode.asyncLayout()(TransformImageArguments(corners: ImageCorners(), imageSize: tileSize, boundingSize: tileSize, intrinsicInsets: UIEdgeInsets()))
            apply()
        }
        self.playbackOverlayView.frame = tileBounds
        let glyphSize = music.playbackGlyphSize
        self.playbackGlyphView.frame = CGRect(x: floorToScreenPixels((tileSize.width - glyphSize) / 2.0), y: floorToScreenPixels((tileSize.height - glyphSize) / 2.0), width: glyphSize, height: glyphSize)

        // The «•••», its tap target as tall as the row, centred on the dots.
        let dotsCenterX = rightEdge - music.dotsCenterRightInset
        self.moreButton.frame = CGRect(x: moreScreen2k17Round(dotsCenterX - music.dotsTapWidth / 2.0), y: 0.0, width: music.dotsTapWidth, height: size.height)

        // The duration, right-aligned; the texts stop before it.
        let durationMaxX = rightEdge - music.durationRightInset
        var textMaxX = durationMaxX
        if !self.durationLabel.isHidden {
            let durationWidth = ceil(self.durationLabel.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width)
            self.durationLabel.frame = moreScreen2k17TextFrame(font: music.durationFont, x: durationMaxX - durationWidth, baseline: music.durationBaseline, maxX: durationMaxX)
            textMaxX = durationMaxX - durationWidth - music.durationSpacing
        }
        let textX = self.leftInset + music.textLeft
        self.titleLabel.frame = moreScreen2k17TextFrame(font: music.titleFont, x: textX, baseline: music.titleBaseline, maxX: max(textX, textMaxX))
        self.performerLabel.frame = moreScreen2k17TextFrame(font: music.performerFont, x: textX, baseline: music.performerBaseline, maxX: max(textX, textMaxX))

        let separatorX = self.leftInset + music.separatorLeft
        self.separatorView.frame = CGRect(x: separatorX, y: size.height - UIScreenPixel, width: max(0.0, size.width - separatorX), height: UIScreenPixel)
    }
}

/// The row's «•••»: the dots centred in a tap target as tall as the row, dimmed while pressed, as the bar's buttons are.
private final class MusicList2k17MoreButton: UIControl {
    private let iconView: UIImageView

    var pressed: (() -> Void)?

    override init(frame: CGRect) {
        self.iconView = UIImageView()
        self.iconView.isUserInteractionEnabled = false

        super.init(frame: frame)

        // Transparent contents, so that all of the tap target gets touches and not only the dots' pixels: a layer that
        // renders nothing gets no real touches (root CLAUDE.md, "iOS 26/27 windows and touch delivery").
        self.layer.contents = generateImage(CGSize(width: 1.0, height: 1.0), opaque: false, rotatedContext: { size, context in
            context.clear(CGRect(origin: CGPoint(), size: size))
        })?.cgImage

        self.addSubview(self.iconView)

        // The row reads it as its custom action.
        self.isAccessibilityElement = false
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
                self.iconView.layer.removeAllAnimations()
                self.iconView.alpha = Tokens2k17.MediaLists.highlightedAlpha
            } else {
                UIView.animate(withDuration: 0.2, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
                    self.iconView.alpha = 1.0
                })
            }
        }
    }

    @objc private func touchUpInside() {
        self.pressed?()
    }

    func update(image: UIImage, accessibilityLabel: String) {
        self.iconView.image = image
        self.accessibilityLabel = accessibilityLabel
        self.setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let iconSize = self.iconView.image?.size ?? CGSize()
        self.iconView.frame = CGRect(x: moreScreen2k17Round((self.bounds.width - iconSize.width) / 2.0), y: moreScreen2k17Round((self.bounds.height - iconSize.height) / 2.0), width: iconSize.width, height: iconSize.height)
    }
}
