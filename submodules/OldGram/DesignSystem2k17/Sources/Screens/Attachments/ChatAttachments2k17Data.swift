import Foundation
import UIKit
import TelegramCore

// OldGram: the data of a chat's «Вложения» in 2к17 (ChatAttachments2k17Screen): its kinds, each a Telegram message tag
// whose messages MediaList2k17Loader reads (the chat's, a forum topic's), newest first, a page at a time; and what the
// kinds' views make of the messages: the grid's tiles of the photos and the GIFs (PhotoAlbumItem2k17, as a channel's
// «Фотографии» has its posts' photos), the rows of the documents, the links, the voice messages and the polls. The videos
// and the music are the channel lists' items (videoList2k17Items, musicList2k17Items). No Postbox type is named.

/// A kind of attachment: the title menu's rows, in the reference's order and then Telegram's three the reference lacked.
enum ChatAttachments2k17Kind: String, CaseIterable {
    case photos
    case videos
    case music
    case documents
    case links
    case voice
    case gifs
    /// Polls and quizzes (Telegram's `.polls` tag, the server's poll filter).
    case polls

    /// The messages' tag in Telegram's history.
    var tag: EngineMessage.Tags {
        switch self {
        case .photos:
            return .photo
        case .videos:
            return .video
        case .music:
            return .music
        case .documents:
            return .file
        case .links:
            return .webPage
        case .voice:
            return .voiceOrInstantVideo
        case .gifs:
            return .gif
        case .polls:
            return .polls
        }
    }

    /// The glyph of its row in the title menu.
    var icon: TitleMenu2k17Icon {
        switch self {
        case .photos:
            return .camera
        case .videos:
            return .film
        case .music:
            return .note
        case .documents:
            return .document
        case .links:
            return .link
        case .voice:
            return .microphone
        case .gifs:
            return .gif
        case .polls:
            return .poll
        }
    }

    func title(strings: ChatAttachments2k17Strings) -> String {
        switch self {
        case .photos:
            return strings.photos
        case .videos:
            return strings.videos
        case .music:
            return strings.music
        case .documents:
            return strings.documents
        case .links:
            return strings.links
        case .voice:
            return strings.voice
        case .gifs:
            return strings.gifs
        case .polls:
            return strings.polls
        }
    }

    /// The line an empty kind shows, centred.
    func emptyText(strings: ChatAttachments2k17Strings) -> String {
        switch self {
        case .photos:
            return strings.noPhotos
        case .videos:
            return strings.noVideos
        case .music:
            return strings.noMusic
        case .documents:
            return strings.noDocuments
        case .links:
            return strings.noLinks
        case .voice:
            return strings.noVoice
        case .gifs:
            return strings.noGifs
        case .polls:
            return strings.noPolls
        }
    }
}

// MARK: - The grid's tiles

/// The aspect of `dimensions`, nil when it has no area.
private func chatAttachments2k17Aspect(_ dimensions: CGSize?) -> CGFloat? {
    guard let dimensions, dimensions.width > 0.0, dimensions.height > 0.0 else {
        return nil
    }
    return dimensions.width / dimensions.height
}

/// The grid's tiles of `messages` (newest first), in their order: a photo per message of the photos, a GIF per message of
/// the GIFs; a message without one gives none.
func chatAttachments2k17GridItems(messages: [EngineMessage], kind: ChatAttachments2k17Kind) -> [PhotoAlbumItem2k17] {
    var items: [PhotoAlbumItem2k17] = []
    for message in messages {
        let hasSpoiler = message.attributes.contains(where: { $0 is MediaSpoilerMessageAttribute })
        for media in message.engineMedia {
            switch media {
            case let .image(image) where kind == .photos:
                let aspect = chatAttachments2k17Aspect(largestImageRepresentation(image.representations)?.dimensions.cgSize) ?? 1.0
                items.append(PhotoAlbumItem2k17(id: .message(message.id), content: .message(message, media: media, hasSpoiler: hasSpoiler), aspect: aspect))
            case let .file(file) where kind == .gifs && file.isAnimated && !file.isSticker && !file.isVideoSticker && !file.isAnimatedSticker:
                let aspect = chatAttachments2k17Aspect(file.dimensions?.cgSize) ?? 1.0
                items.append(PhotoAlbumItem2k17(id: .message(message.id), content: .message(message, media: media, hasSpoiler: hasSpoiler), aspect: aspect))
            default:
                continue
            }
            break
        }
    }
    return items
}

// MARK: - The rows

/// A row of the documents, the links, the voice messages or the polls.
struct ChatAttachments2k17Row {
    enum Content {
        /// A document: its file (its name, its size).
        case document(TelegramMediaFile)
        /// A link: its address and Telegram's preview of its page (its title, its picture, its Instant View), if any.
        case link(url: String, webpage: TelegramMediaWebpage?)
        /// A voice message, or a round video message (`isVideo`).
        case voice(TelegramMediaFile, isVideo: Bool)
        /// A poll or a quiz: its question, its votes, whether it is over.
        case poll(TelegramMediaPoll)
    }

    let message: EngineMessage
    let content: Content

    var id: EngineMessage.Id {
        return self.message.id
    }
}

/// The address of the first link in `message`'s text (a bare address, a text link, an e-mail address as "mailto:"), nil
/// for none.
private func chatAttachments2k17FirstUrl(_ message: EngineMessage) -> String? {
    guard let entities = message.attributes.compactMap({ $0 as? TextEntitiesMessageAttribute }).first?.entities else {
        return nil
    }
    let text = message.text as NSString
    for entity in entities {
        switch entity.type {
        case .Url, .Email:
            let range = NSRange(location: entity.range.lowerBound, length: entity.range.count)
            guard range.location >= 0, range.location + range.length <= text.length, range.length > 0 else {
                continue
            }
            let value = text.substring(with: range)
            if case .Email = entity.type {
                return "mailto:" + value
            }
            return value
        case let .TextUrl(url):
            if !url.isEmpty {
                return url
            }
        default:
            continue
        }
    }
    return nil
}

/// The rows of `messages` (newest first) for `kind` (.documents, .links, .voice, .polls), in their order; a message
/// without what the kind shows gives none.
func chatAttachments2k17Rows(messages: [EngineMessage], kind: ChatAttachments2k17Kind) -> [ChatAttachments2k17Row] {
    var rows: [ChatAttachments2k17Row] = []
    for message in messages {
        var content: ChatAttachments2k17Row.Content?
        switch kind {
        case .documents:
            // Telegram tags as files the files that are no video, no audio, no GIF and no sticker: the message's file.
            for media in message.engineMedia {
                if case let .file(file) = media, !file.isSticker, !file.isAnimatedSticker, !file.isVideoSticker {
                    content = .document(file)
                    break
                }
            }
        case .links:
            var preview: (webpage: TelegramMediaWebpage, url: String)?
            for media in message.engineMedia {
                if case let .webpage(webpage) = media, case let .Loaded(loaded) = webpage.content {
                    preview = (webpage, loaded.url)
                    break
                }
            }
            if let preview {
                content = .link(url: preview.url, webpage: preview.webpage)
            } else if let url = chatAttachments2k17FirstUrl(message) {
                content = .link(url: url, webpage: nil)
            }
        case .voice:
            for media in message.engineMedia {
                if case let .file(file) = media, file.isVoice || file.isInstantVideo {
                    content = .voice(file, isVideo: file.isInstantVideo)
                    break
                }
            }
        case .polls:
            for media in message.engineMedia {
                if case let .poll(poll) = media {
                    content = .poll(poll)
                    break
                }
            }
        default:
            break
        }
        if let content {
            rows.append(ChatAttachments2k17Row(message: message, content: content))
        }
    }
    return rows
}

/// The domain of `url` without "www." («example.com»), nil when it has none (an e-mail address).
func chatAttachments2k17Host(_ url: String) -> String? {
    if url.lowercased().hasPrefix("mailto:") {
        return nil
    }
    var candidate = url
    if !candidate.contains("://") {
        candidate = "https://" + candidate
    }
    guard var host = URL(string: candidate)?.host, !host.isEmpty else {
        return nil
    }
    if host.hasPrefix("www.") {
        host = String(host.dropFirst(4))
    }
    return host
}

/// Whether `poll` takes no more votes: closed by its author, or its deadline (if any) passed by `now`.
func chatAttachments2k17PollIsClosed(_ poll: TelegramMediaPoll, now: Int32) -> Bool {
    if poll.isClosed {
        return true
    }
    if let deadlineDate = poll.deadlineDate, deadlineDate <= now {
        return true
    }
    return false
}
