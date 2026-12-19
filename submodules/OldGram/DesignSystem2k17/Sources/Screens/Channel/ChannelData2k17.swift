import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import PeerAvatarGalleryUI

// OldGram: the data of a broadcast channel's 2к17 page (ChannelScreen2k17, the reference app's community page) and of
// its details screen (ChannelDetailsScreen2k17), read from TelegramEngine into one ChannelPage2k17State:
// - the channel's full info is fetched again when the page opens and kept fresh while it is open
//   (TelegramEngine.Peers.keepPeerUpdated with forceUpdate, as Telegram's profile does), and fetched once more on a pull
//   to refresh; the values come from the cache at once and update as the fetch lands;
// - the channel, its notification settings (and the global ones of channels, which a channel on the default setting
//   follows), its subscribers, description, discussion group, invite link, gifts, the chat list it is in (the main one
//   or the archive) and the rest of its full info (scheduled posts, join requests, whether the account may see it): one
//   engine data subscription;
// - the photos, videos, music, files, links, voice messages, GIFs and polls of its posts: Telegram's message tag
//   summaries, which the server's counts fill (refreshMessageTagStats, one search each, as Telegram's profile counts its
//   media tabs; every one of these tags has its server filter, the polls' inputMessagesFilterPoll). The store keeps the
//   summaries of all but the polls' up to date as posts come and go; the polls' is the server's count as of the last
//   refresh (the page's opening, a pull to refresh);
// - the number of its profile photos: Telegram's cached profile photo list (peerInfoProfilePhotosWithCache, the one its
//   profile header, its avatar gallery and the «Фотографии» screen read), which first gives the current photo alone and
//   then the whole list (a search of the channel's photo changes). The «фото» counter counts both albums of
//   «Фотографии» it opens: the profile photos and the posts' photos;
// - the discussion group's members: the group's full info, asked of the server once when it is not stored (the account
//   need not be in the group);
// - the active stories (the stories block): PeerExpiringStoryListContext, which polls them every minute; a story whose
//   time is up leaves the block when it expires, by a timer, not at the next poll.
// The sources come on the main queue at their own pace: each marks the state for an update, and the state is made and
// sent once, on the next main-queue turn. Joining, leaving, muting and archiving go to the engine; the state follows
// the store as they land.

/// What the one engine data subscription gives, as it gives it.
private struct ChannelData2k17PeerValues {
    var peer: EnginePeer?
    var muteState: EnginePeer.NotificationSettings.MuteState
    /// The global setting of channels' notifications, which a channel on the default setting follows.
    var channelNotificationsEnabled: Bool
    var subscriberCount: Int?
    /// The description as stored; nil while not known.
    var about: String?
    var exportedInvitation: EngineExportedPeerInvitation?
    var giftsCount: Int32?
    var chatListGroup: EngineChatList.Group?
    var cachedData: CachedChannelData?
}

/// A channel's 2к17 page's data (ChannelScreen2k17, ChannelDetailsScreen2k17), read from TelegramEngine into one
/// ChannelPage2k17State. Main thread only.
final class ChannelData2k17 {
    /// The longest the timer for the next time-bound change (a story's expiry, a mute's end) waits: a mute "for a year"
    /// is checked again a day later instead of being timed a year ahead.
    private static let maximumRecheckInterval: Double = 24.0 * 60.0 * 60.0
    /// The media counters' message tags, in the counters' order: фото, видео, аудио, файлы, ссылки, голосовые, GIF,
    /// опросы. `mediaCount(of:)` finds a tag's count by its place here.
    private static let mediaTags: [EngineMessage.Tags] = [.photo, .video, .music, .file, .webPage, .voiceOrInstantVideo, .gif, .polls]
    /// The stories block's thumbnails: the reference's GroupProfileStoriesButton drew up to three.
    private static let maxStoryPreviews: Int = 3

    let peerId: EnginePeer.Id

    private let context: AccountContext

    /// The latest state (main queue).
    private(set) var currentState = ChannelPage2k17State()
    private let statePromise = ValuePromise<ChannelPage2k17State>(ChannelPage2k17State(), ignoreRepeated: true)

    /// Emits the current state at once on subscription, then every change, on the main queue.
    var state: Signal<ChannelPage2k17State, NoError> {
        return self.statePromise.get()
    }

    private let expiringStoriesContext: PeerExpiringStoryListContext

    /// The engine data subscription's latest values; nil before they first come.
    private var peerValues: ChannelData2k17PeerValues?
    /// The posts' media counts (ChannelData2k17.mediaTags' order), nil while not counted.
    private var mediaCounts: [Int?] = []
    /// The latest profile photo list, and whether it is the whole list (not the current photo alone).
    private var avatarEntries: [AvatarGalleryEntry] = []
    private var isAvatarListComplete = false
    /// The discussion group whose members are read (from the full info), nil for none or while not known.
    private var discussionPeerId: EnginePeer.Id?
    private var discussionMemberCount: Int?
    /// The discussion groups whose full info was asked of the server since the page opened (or was refreshed).
    private var requestedDiscussionInfoPeerIds = Set<EnginePeer.Id>()
    /// The active stories (the loaded ones, expired or not), and the newest one seen.
    private var expiringStories: [EngineStoryItem] = []
    private var storiesMaxReadId: Int32 = 0

    private var isUpdateScheduled = false
    /// Fires as the next time-bound value changes.
    private var recheckTimer: SwiftSignalKit.Timer?

    private let keepUpdatedDisposable = MetaDisposable()
    private var peerDataDisposable: Disposable?
    private let mediaStatsDisposable = MetaDisposable()
    private var mediaCountsDisposable: Disposable?
    private var avatarsDisposable: Disposable?
    private let discussionDisposable = MetaDisposable()
    private let discussionInfoDisposable = MetaDisposable()
    private var expiringStoriesDisposable: Disposable?

    init(context: AccountContext, peerId: EnginePeer.Id) {
        self.context = context
        self.peerId = peerId
        self.expiringStoriesContext = PeerExpiringStoryListContext(account: context.account, peerId: peerId)

        self.keepUpdatedDisposable.set(context.engine.peers.keepPeerUpdated(id: peerId, forceUpdate: true).start())

        self.peerDataDisposable = (context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
            TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
            TelegramEngine.EngineData.Item.NotificationSettings.Global(),
            TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: peerId),
            TelegramEngine.EngineData.Item.Peer.AboutText(id: peerId),
            TelegramEngine.EngineData.Item.Peer.LinkedDiscussionPeerId(id: peerId),
            TelegramEngine.EngineData.Item.Peer.ExportedInvitation(id: peerId),
            TelegramEngine.EngineData.Item.Peer.StarGiftsCount(id: peerId),
            TelegramEngine.EngineData.Item.Messages.ChatListGroup(id: peerId),
            TelegramEngine.EngineData.Item.Peer.CachedData(id: peerId)
        )
        |> deliverOnMainQueue).start(next: { [weak self] peer, notificationSettings, globalNotificationSettings, subscriberCount, aboutText, linkedDiscussionPeerId, exportedInvitation, giftsCount, chatListGroup, cachedData in
            guard let self else {
                return
            }
            self.peerValues = ChannelData2k17PeerValues(
                peer: peer,
                muteState: notificationSettings.muteState,
                channelNotificationsEnabled: globalNotificationSettings.channels.enabled,
                subscriberCount: subscriberCount,
                about: aboutText.knownValue ?? nil,
                exportedInvitation: exportedInvitation,
                giftsCount: giftsCount,
                chatListGroup: chatListGroup,
                cachedData: cachedData as? CachedChannelData
            )
            // Only a broadcast channel has its discussion group counted (the state of anything else stays empty).
            var discussionPeerId: EnginePeer.Id?
            if let peer, channelData2k17BroadcastChannel(peer) != nil {
                discussionPeerId = linkedDiscussionPeerId.knownValue ?? nil
            }
            self.updateDiscussionPeerId(discussionPeerId)
            self.setNeedsUpdate()
        })

        self.mediaCounts = ChannelData2k17.mediaTags.map { _ in nil }
        self.mediaCountsDisposable = (context.engine.data.subscribe(EngineDataList(ChannelData2k17.mediaTags.map { tag in
            return TelegramEngine.EngineData.Item.Messages.MessageCount(peerId: peerId, threadId: nil, tag: tag)
        }))
        |> deliverOnMainQueue).start(next: { [weak self] counts in
            guard let self else {
                return
            }
            self.mediaCounts = counts
            self.setNeedsUpdate()
        })
        self.refreshMediaCounts()

        self.avatarsDisposable = (peerInfoProfilePhotosWithCache(context: context, peerId: peerId)
        |> deliverOnMainQueue).start(next: { [weak self] completeAndEntries in
            guard let self else {
                return
            }
            let (complete, entries) = completeAndEntries
            // As the person page does: a new read of the list starts with the current photo alone, which does not
            // replace the whole list already read.
            if self.avatarEntries.count > 1 && entries.count == 1 && !complete {
                return
            }
            self.avatarEntries = entries
            self.isAvatarListComplete = complete
            self.setNeedsUpdate()
        })

        self.expiringStoriesDisposable = (self.expiringStoriesContext.state
        |> deliverOnMainQueue).start(next: { [weak self] state in
            guard let self else {
                return
            }
            var stories: [EngineStoryItem] = []
            for item in state.items {
                if case let .item(story) = item {
                    stories.append(story)
                }
            }
            self.expiringStories = stories
            self.storiesMaxReadId = state.maxReadId
            self.setNeedsUpdate()
        })
    }

    deinit {
        self.keepUpdatedDisposable.dispose()
        self.peerDataDisposable?.dispose()
        self.mediaStatsDisposable.dispose()
        self.mediaCountsDisposable?.dispose()
        self.avatarsDisposable?.dispose()
        self.discussionDisposable.dispose()
        self.discussionInfoDisposable.dispose()
        self.expiringStoriesDisposable?.dispose()
        self.recheckTimer?.invalidate()
    }

    // MARK: Interface

    /// Pull to refresh: the full info again (keepPeerUpdated restarted with forceUpdate), the media counts again
    /// (refreshMessageTagStats), the discussion group's full info again.
    func refresh() {
        // The new keeper is taken before the old one goes (MetaDisposable), so the tracker's context of the channel stays
        // and only its last fetch is forgotten: the full info is asked for at once.
        self.keepUpdatedDisposable.set(self.context.engine.peers.keepPeerUpdated(id: self.peerId, forceUpdate: true).start())
        self.refreshMediaCounts()
        self.requestedDiscussionInfoPeerIds.removeAll()
        if let discussionPeerId = self.discussionPeerId {
            self.requestDiscussionInfo(discussionPeerId)
        }
    }

    /// «Подписаться»: engine.peers.joinChannel(peerId:hash: nil) — never `forNews: true` (a News-only subscription the
    /// 2к17 feed does not show). `completion` runs once, on the main queue. The join goes on if the page closes meanwhile:
    /// the user asked for it.
    func join(completion: @escaping (ChannelJoinResult2k17) -> Void) {
        var didComplete = false
        let complete: (ChannelJoinResult2k17) -> Void = { result in
            if didComplete {
                return
            }
            didComplete = true
            completion(result)
        }
        let _ = (self.context.engine.peers.joinChannel(peerId: self.peerId, hash: nil)
        |> deliverOnMainQueue).startStandalone(next: { result in
            switch result {
            case .joined:
                complete(.joined)
            case let .webView(webView):
                complete(.webView(webView))
            }
        }, error: { error in
            switch error {
            case .inviteRequestSent:
                complete(.inviteRequestSent)
            case .tooMuchJoined:
                complete(.tooMuchJoined)
            case .tooMuchUsers:
                complete(.tooMuchUsers)
            case .generic:
                complete(.failed)
            }
        }, completed: {
            // A join that ends without an answer did not happen.
            complete(.failed)
        })
    }

    /// «Отписаться» (the page has asked): engine.peers.removePeerChat(peerId:reportChatSpam: false,
    /// deleteGloballyIfPossible: false) — leaves, takes it out of the chat list and News, keeps the stored posts.
    func leave() {
        let _ = self.context.engine.peers.removePeerChat(peerId: self.peerId, reportChatSpam: false, deleteGloballyIfPossible: false).startStandalone()
    }

    /// Notifications off for good (muteInterval Int32.max) or on (0): updatePeerMuteSetting(peerId:threadId: nil, …).
    func setMuted(_ isMuted: Bool) {
        let _ = self.context.engine.peers.updatePeerMuteSetting(peerId: self.peerId, threadId: nil, muteInterval: isMuted ? Int32.max : 0).startStandalone()
    }

    /// true: «Не показывать в новостях» (to the archive); false: «Показывать в новостях» (to the main list):
    /// updatePeersGroupIdInteractively(peerIds: [id], groupId: .archive / .root).
    func setArchived(_ isArchived: Bool) {
        let _ = self.context.engine.peers.updatePeersGroupIdInteractively(peerIds: [self.peerId], groupId: isArchived ? .archive : .root).startStandalone()
    }

    // MARK: Sources

    /// Asks the server for the posts' media counts; the tag summaries they are stored as bring them.
    private func refreshMediaCounts() {
        self.mediaStatsDisposable.set(self.context.engine.messages.refreshMessageTagStats(peerId: self.peerId, threadId: nil, tags: ChannelData2k17.mediaTags).start())
    }

    /// Follows the members of the discussion group `groupId` (nil: none), replacing the previous group's.
    private func updateDiscussionPeerId(_ groupId: EnginePeer.Id?) {
        if groupId == self.discussionPeerId {
            return
        }
        self.discussionPeerId = groupId
        self.discussionMemberCount = nil
        self.discussionInfoDisposable.set(nil)
        guard let groupId else {
            self.discussionDisposable.set(nil)
            return
        }
        self.discussionDisposable.set((self.context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: groupId))
        |> deliverOnMainQueue).start(next: { [weak self] memberCount in
            guard let self, self.discussionPeerId == groupId else {
                return
            }
            self.discussionMemberCount = memberCount
            if memberCount == nil && !self.requestedDiscussionInfoPeerIds.contains(groupId) {
                // A group the account never opened has no full info stored: asked for once.
                self.requestDiscussionInfo(groupId)
            }
            self.setNeedsUpdate()
        }))
    }

    private func requestDiscussionInfo(_ groupId: EnginePeer.Id) {
        self.requestedDiscussionInfoPeerIds.insert(groupId)
        self.discussionInfoDisposable.set(self.context.engine.peers.fetchAndUpdateCachedPeerData(peerId: groupId).start())
    }

    // MARK: The state

    /// Makes and sends the state on the next main-queue turn, once for all the changes of this one.
    private func setNeedsUpdate() {
        if self.isUpdateScheduled {
            return
        }
        self.isUpdateScheduled = true
        Queue.mainQueue().justDispatch { [weak self] in
            self?.update()
        }
    }

    private func update() {
        self.isUpdateScheduled = false

        let now = Int32(Date().timeIntervalSince1970)
        // The nearest time-bound change to come: a mute's end, an active story's expiry.
        var nextChange: Int32?

        var state = ChannelPage2k17State()
        if let values = self.peerValues, let peer = values.peer, case let (channel, broadcastInfo)? = channelData2k17BroadcastChannel(peer) {
            let cachedData = values.cachedData
            state.peer = peer

            state.isNotAccessible = cachedData?.isNotAccessible ?? false
            switch channel.participationStatus {
            case .member:
                state.membership = .subscribed
            case .kicked:
                state.membership = .cannotSubscribe
            case .left:
                // As Telegram's chat, «Подписаться» for any channel the account left that it still sees, a private one
                // too (the server decides; a private channel usually needs an invite link, and the page says so when the
                // join fails); a News-only subscription (`.left` with `.isInNews`) counts as none.
                state.membership = state.isNotAccessible ? .cannotSubscribe : .canSubscribe
            }
            state.isCreator = channel.flags.contains(.isCreator)
            state.isAdmin = state.isCreator || channel.adminRights != nil
            // The 2к17 dialog's rule for its input bar in a channel (`.allowed`): a member who may send text.
            state.canPost = channel.participationStatus == .member && channel.hasPermission(.sendText) && !state.isNotAccessible

            // Telegram's rule (peerInfoIsChatMuted): the channel's own setting, or the global one of channels.
            switch values.muteState {
            case let .muted(until):
                if until > now {
                    state.isMuted = true
                    nextChange = until
                }
            case .unmuted:
                state.isMuted = false
            case .default:
                state.isMuted = !values.channelNotificationsEnabled
            }

            state.isArchived = values.chatListGroup == .archive
            state.about = channelData2k17NonEmpty(values.about)

            var usernames: [String] = []
            if let addressName = peer.addressName, !addressName.isEmpty {
                usernames.append(addressName)
            }
            for username in channel.usernames where username.flags.contains(.isActive) && !username.username.isEmpty {
                if !usernames.contains(username.username) {
                    usernames.append(username.username)
                }
            }
            state.usernames = usernames

            if state.isAdmin, let link = values.exportedInvitation?.link, !link.isEmpty {
                state.inviteLink = link
            }

            var counts = ChannelCounts2k17()
            counts.subscribers = values.subscriberCount
            // The profile photos (their whole number, else those read) and the posts' photos, what is known of them.
            let avatarCount = profileData2k17PhotosTotalCount(entries: self.avatarEntries, isComplete: self.isAvatarListComplete, peer: peer) ?? (self.avatarEntries.isEmpty ? nil : self.avatarEntries.count)
            counts.photos = photoAlbums2k17PhotoCount(avatars: avatarCount, wall: self.mediaCount(of: .photo))
            counts.videos = self.mediaCount(of: .video)
            counts.audios = self.mediaCount(of: .music)
            counts.files = self.mediaCount(of: .file)
            counts.links = self.mediaCount(of: .webPage)
            counts.voice = self.mediaCount(of: .voiceOrInstantVideo)
            counts.gifs = self.mediaCount(of: .gif)
            counts.polls = self.mediaCount(of: .polls)
            counts.gifts = values.giftsCount.map { Int($0) }
            state.counts = counts

            if let discussionPeerId = self.discussionPeerId {
                state.discussion = ChannelDiscussion2k17(peerId: discussionPeerId, memberCount: self.discussionMemberCount)
            }

            // The active stories, newest first.
            var activeStories: [EngineStoryItem] = []
            for story in self.expiringStories where story.expirationTimestamp > now {
                activeStories.append(story)
                nextChange = min(nextChange ?? story.expirationTimestamp, story.expirationTimestamp)
            }
            if !activeStories.isEmpty, let peerReference = PeerReference(peer) {
                activeStories.sort(by: { lhs, rhs in
                    if lhs.timestamp != rhs.timestamp {
                        return lhs.timestamp > rhs.timestamp
                    }
                    return lhs.id > rhs.id
                })
                let maxReadId = self.storiesMaxReadId
                state.stories = ChannelStories2k17(
                    count: activeStories.count,
                    hasUnseen: activeStories.contains(where: { $0.id > maxReadId }),
                    isHidden: channel.storiesHidden ?? false,
                    peerReference: peerReference,
                    previews: Array(activeStories.prefix(ChannelData2k17.maxStoryPreviews))
                )
            }

            if broadcastInfo.flags.contains(.hasMonoforum), let linkedMonoforumId = channel.linkedMonoforumId {
                state.directMessagesPeerId = linkedMonoforumId
            }

            // The row under the header block, the first that applies.
            if state.isAdmin, let cachedData, cachedData.hasScheduledMessages {
                state.suggestion = .scheduledPosts
            } else if state.isAdmin, let pending = cachedData?.inviteRequestsPending, pending > 0 {
                state.suggestion = .joinRequests(count: Int(pending))
            }
        }

        self.currentState = state
        self.statePromise.set(state)

        self.updateRecheckTimer(nextChange: nextChange, now: now)
    }

    /// The posts' count of `tag` (one of ChannelData2k17.mediaTags), nil while not counted.
    private func mediaCount(of tag: EngineMessage.Tags) -> Int? {
        guard let index = ChannelData2k17.mediaTags.firstIndex(of: tag), index < self.mediaCounts.count else {
            return nil
        }
        return self.mediaCounts[index]
    }

    /// One timer for the next time-bound change, a second after it (as ProfileData2k17's): the state is made again.
    private func updateRecheckTimer(nextChange: Int32?, now: Int32) {
        self.recheckTimer?.invalidate()
        self.recheckTimer = nil
        guard let nextChange else {
            return
        }
        let timeout = min(Double(nextChange) - Double(now) + 1.0, ChannelData2k17.maximumRecheckInterval)
        let timer = SwiftSignalKit.Timer(timeout: timeout, repeat: false, completion: { [weak self] in
            self?.setNeedsUpdate()
        }, queue: Queue.mainQueue())
        self.recheckTimer = timer
        timer.start()
    }
}

/// `peer` as a broadcast channel with its broadcast info, nil for anything else (a group, a gigagroup, a person).
private func channelData2k17BroadcastChannel(_ peer: EnginePeer) -> (TelegramChannel, TelegramChannelBroadcastInfo)? {
    guard case let .channel(channel) = peer, case let .broadcast(info) = channel.info else {
        return nil
    }
    return (channel, info)
}

/// `string` trimmed, nil if nothing is left.
private func channelData2k17NonEmpty(_ string: String?) -> String? {
    guard let string else {
        return nil
    }
    let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}
