import Foundation
import TelegramCore

// OldGram: the values the 2к17 «Запись» screen (PostScreen2k17: a channel post and its comments, as the 2018 reference
// showed a post) passes between its parts: the comments' data (CommentsThread2k17), the comment rows and the input bar
// (PostComments2k17Views), and the screen. A channel post's comments are Telegram's discussion thread of the post (its
// discussion group's replies to it). They show in two levels, as the reference's comment threads (2019) did: a comment
// to the post itself starts a thread, and every comment that answers it, or answers an answer, at any depth, is listed
// under it in one second level, oldest first, with the name of the one it answers («Максим Илюкович Александру»).

/// The comment a comment answers: another comment of the discussion (nil in NewsComment2k17 when it answers the post).
struct NewsCommentReply2k17: Equatable {
    let id: EngineMessage.Id
    /// The answered comment's author's first name (a person's) or title (a community's), as the row names it after the
    /// author's name, in the dative («Александру»); nil while that comment is not known.
    let authorName: String?
    /// The answered comment's author is a community (a group or channel, or an anonymous admin).
    let isCommunity: Bool
}

/// One comment row: a comment, or an album of comments (the same `groupingKey`).
struct NewsComment2k17: Equatable {
    /// The row's identity: its first message's stableId, which survives a sent comment's local → cloud id change.
    let stableId: UInt32
    /// Oldest first.
    let messages: [EngineMessage]
    /// The comment's author: a person, the group itself for an anonymous admin, a channel posting as itself.
    let author: EnginePeer?
    /// An anonymous admin's title (the message's author signature), shown after the group's name.
    let authorSignature: String?
    /// Nil when it answers the post itself.
    let replyTo: NewsCommentReply2k17?
    /// Every reaction but paid stars, as the feed's likes.
    let likeCount: Int
    /// The account put a reaction.
    let isLiked: Bool
    let isOutgoing: Bool
    let isSending: Bool
    let isFailed: Bool
    let canDelete: Bool
    let canReport: Bool

    /// The row's first message (its text, its date, its menu).
    var message: EngineMessage {
        return self.messages[0]
    }
}

/// What the input bar can do.
enum NewsCommentsComposer2k17: Equatable {
    /// No bar: the account was removed from the discussion, or the thread is not available.
    case hidden
    /// The discussion lets only its members write: «Вступить» (or a join request) in place of the field.
    case join(isRequest: Bool)
    /// The account may not write there (banned, frozen): the reason, in place of the field.
    case restricted(String)
    /// Slow mode: the field is disabled until this time.
    case slowmode(until: Int32)
    /// The field. `sendAsPeers` (with `currentSendAs`) are the authors the account may write as («от своего имени»):
    /// empty when there is no choice. `paidStars`: what a comment costs, if the group charges.
    case available(sendAsPeers: [EnginePeer], currentSendAs: EnginePeer.Id?, paidStars: Int64?)
}

/// A thread: a comment to the post and every comment under it (answers to it and to its answers, at any depth),
/// oldest first. A comment whose chain up to the post is broken by a comment not loaded (older than the loaded ones,
/// or deleted) is put under the topmost comment of its chain that is loaded, which then starts its thread; chains broken
/// at the same missing comment share one thread, under the oldest of their topmost comments.
struct NewsCommentThread2k17: Equatable {
    let root: NewsComment2k17
    let replies: [NewsComment2k17]
}

/// What the «Запись» screen shows of the comments.
struct NewsCommentsState2k17: Equatable {
    enum Phase: Equatable {
        /// The thread is being resolved (the first request).
        case resolving
        case loaded
        /// The post has no discussion any more (the channel turned comments off, the group is private and gone).
        case notAvailable
        /// The thread could not be read (network): the screen offers a retry.
        case failed
    }

    var phase: Phase = .resolving
    /// The threads, oldest first (by their first comment), newest last (right above the input bar).
    var threads: [NewsCommentThread2k17] = []
    /// The post's comment count (its ReplyThreadMessageAttribute.count, live).
    var totalCount: Int = 0
    /// «Показать ещё K из M» (over the first thread): K, the comments older than the loaded ones (0 hides the row).
    var hiddenOlderCount: Int = 0
    var canLoadOlder: Bool = false
    var isLoadingOlder: Bool = false
    var composer: NewsCommentsComposer2k17 = .hidden
    /// The discussion group's allowed reactions (nil while not known: any) and its limit of different reactions.
    var allowedReactions: PeerAllowedReactions? = nil
    var maxReactionCount: Int? = nil
}

/// What was pressed on a comment row.
enum NewsCommentAction2k17 {
    /// The avatar or the name: the author's page.
    case author
    /// «Ответить» after the date: answer this comment (the input bar in reply mode).
    case reply
    /// The heart on the right: like it (❤) or take the account's reaction off.
    case like
    /// The row anywhere else: the reference's action sheet for the comment.
    case menu
    /// A photo or video of the comment: Telegram's gallery at it.
    case media(EngineMessage.Id)
    /// A link in the text.
    case link(NewsPostLink2k17)
    /// A failed comment's mark: send it again.
    case resend
}
