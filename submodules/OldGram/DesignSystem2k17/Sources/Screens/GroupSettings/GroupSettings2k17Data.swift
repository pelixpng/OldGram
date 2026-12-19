import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the data of the 2к17 «Беседа» screen (GroupSettings2k17Screen), for a basic group or a supergroup (a forum
// too): the group (kept fresh with keepPeerUpdated, as Telegram's group info does), its member count, its notification
// setting (and the groups' default), the account's membership and rights in it, and its members with their peers and
// presences. A basic group's members are its full info's participants (who invited whom); a supergroup's are Telegram's
// recent members list of its group info (`AccountContext.peerChannelMemberCategoriesContextsManager.recent`), read a page
// at a time and kept up to date by the same manager (members added by Telegram's picker, removed here). The account
// itself is not among the members, as in the reference's list. What the account may do follows Telegram's group info:
// changing the name and photo (`canEditPeerInfo`), adding members, and removing a member
// (`availableActionsForMemberOfPeer`'s `.restrict`); whether the account is the creator or an admin (Telegram's group
// info, with its admin tools, behind «Управление беседой»).

/// A member of the group, as the screen shows them.
struct GroupSettings2k17Member: Equatable {
    enum Role: Equatable {
        case creator
        case admin
        case member
    }

    let peer: EnginePeer
    let presence: EnginePeer.Presence?
    let role: Role
    /// The member's title in the group (Telegram's rank), if any.
    let rank: String?
    /// Who added the member (basic groups only: the member themselves for a join by link), and that peer when known.
    let inviterId: EnginePeer.Id?
    let inviter: EnginePeer?
    /// The account may remove the member (Telegram's group info's rule).
    let canRemove: Bool
}

/// What the screen shows.
struct GroupSettings2k17State: Equatable {
    /// The group; nil until it is read.
    var peer: EnginePeer?
    /// Members, the account included, as the dialog's bar counts them; nil while not known.
    var memberCount: Int?
    /// The account is in the group (not left, not removed, not a group that is gone).
    var isMember: Bool = false
    /// The group's notifications are off now, and until when if only for a while.
    var isMuted: Bool = false
    var mutedUntil: Int32?
    /// What the account may do (each false while it is not a member).
    var canChangeInfo: Bool = false
    var canAddMembers: Bool = false
    var canLeave: Bool = false
    /// The account is the group's creator or one of its admins: Telegram's group info, where the admin tools are
    /// (permissions, administrators, invite links…), is behind «Управление беседой».
    var isAdmin: Bool = false
    /// The members, the account not among them, in Telegram's order.
    var members: [GroupSettings2k17Member] = []
    /// The members are being read (the first ones, or more of a supergroup's).
    var isLoadingMembers: Bool = true
    /// A supergroup has more members than are read so far.
    var hasMoreMembers: Bool = false

    /// The account may enter edit mode: to rename the group or to remove someone.
    var canEdit: Bool {
        return self.canChangeInfo || self.members.contains(where: { $0.canRemove })
    }
}

/// A member as its list gives it, before its peer and presence are joined to it.
private struct GroupSettings2k17RawMember: Equatable {
    let id: EnginePeer.Id
    let role: GroupSettings2k17Member.Role
    let rank: String?
    let inviterId: EnginePeer.Id?
    /// The account that made an admin one (supergroups).
    let promotedBy: EnginePeer.Id?
    /// The peer the list came with (supergroups).
    let peer: EnginePeer?
}

/// Reads and changes the group for GroupSettings2k17Screen. Main queue only; every signal is disposed in deinit.
final class GroupSettings2k17Data {
    private let context: AccountContext
    let peerId: EnginePeer.Id
    /// A supergroup (its members come from the members manager); a basic group otherwise.
    private let isChannel: Bool

    private let statePromise: ValuePromise<GroupSettings2k17State>
    private(set) var currentState = GroupSettings2k17State()

    private let keepUpdatedDisposable = MetaDisposable()
    private let peerDisposable = MetaDisposable()
    private let membersDisposable = MetaDisposable()
    private let memberPeersDisposable = MetaDisposable()

    /// The latest values of each source.
    private var peer: EnginePeer?
    private var participantCount: Int?
    private var muteState: EnginePeer.NotificationSettings.MuteState = .default
    private var groupsNotify = true
    private var rawMembers: [GroupSettings2k17RawMember] = []
    private var membersKnown = false
    private var hasMoreMembers = false
    private var isLoadingMoreMembers = false
    /// The ids the peers and presences are watched for, and what they gave.
    private var watchedIds: [EnginePeer.Id] = []
    private var memberPeers: [EnginePeer.Id: EnginePeer] = [:]
    private var memberPresences: [EnginePeer.Id: EnginePeer.Presence] = [:]
    /// Reads the next page of the supergroup's list through the members manager's handle on it.
    private var loadMoreChannelMembers: (() -> Void)?

    /// The current state at once, then every change; main queue.
    var state: Signal<GroupSettings2k17State, NoError> {
        return self.statePromise.get()
    }

    init(context: AccountContext, peerId: EnginePeer.Id) {
        self.context = context
        self.peerId = peerId
        self.isChannel = peerId.namespace == Namespaces.Peer.CloudChannel
        self.statePromise = ValuePromise(GroupSettings2k17State(), ignoreRepeated: true)

        self.keepUpdatedDisposable.set(context.engine.peers.keepPeerUpdated(id: peerId, forceUpdate: true).start())
        self.subscribePeer()
        if self.isChannel {
            self.subscribeChannelMembers()
        } else {
            self.subscribeLegacyMembers()
        }
    }

    deinit {
        self.keepUpdatedDisposable.dispose()
        self.peerDisposable.dispose()
        self.membersDisposable.dispose()
        self.memberPeersDisposable.dispose()
    }

    // MARK: Reading

    /// The group, its member count and its notification setting (with the groups' default).
    private func subscribePeer() {
        let peerId = self.peerId
        self.peerDisposable.set((self.context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.Peer(id: peerId),
            TelegramEngine.EngineData.Item.Peer.ParticipantCount(id: peerId),
            TelegramEngine.EngineData.Item.Peer.NotificationSettings(id: peerId),
            TelegramEngine.EngineData.Item.NotificationSettings.Global()
        )
        |> deliverOnMainQueue).start(next: { [weak self] peer, participantCount, notificationSettings, globalSettings in
            guard let self else {
                return
            }
            self.peer = peer
            self.participantCount = participantCount
            self.muteState = notificationSettings.muteState
            self.groupsNotify = globalSettings.groupChats.enabled
            self.updateState()
        }))
    }

    /// A basic group's participants, from its full info (fetched by keepPeerUpdated).
    private func subscribeLegacyMembers() {
        let accountPeerId = self.context.account.peerId
        self.membersDisposable.set((self.context.engine.data.subscribe(
            TelegramEngine.EngineData.Item.Peer.LegacyGroupParticipants(id: self.peerId)
        )
        |> deliverOnMainQueue).start(next: { [weak self] participants in
            guard let self else {
                return
            }
            guard case let .known(list) = participants else {
                self.membersKnown = false
                self.updateState()
                return
            }
            self.membersKnown = true
            self.hasMoreMembers = false
            self.rawMembers = list.compactMap { participant -> GroupSettings2k17RawMember? in
                switch participant {
                case let .creator(id, rank):
                    if id == accountPeerId {
                        return nil
                    }
                    return GroupSettings2k17RawMember(id: id, role: .creator, rank: rank, inviterId: nil, promotedBy: nil, peer: nil)
                case let .admin(id, invitedBy, _, rank):
                    if id == accountPeerId {
                        return nil
                    }
                    return GroupSettings2k17RawMember(id: id, role: .admin, rank: rank, inviterId: invitedBy, promotedBy: nil, peer: nil)
                case let .member(id, invitedBy, _, rank):
                    if id == accountPeerId {
                        return nil
                    }
                    return GroupSettings2k17RawMember(id: id, role: .member, rank: rank, inviterId: invitedBy, promotedBy: nil, peer: nil)
                }
            }
            self.updateMemberPeersSubscription()
            self.updateState()
        }))
    }

    /// A supergroup's recent members, as Telegram's group info lists them (the manager reads the first page and keeps
    /// the list fresh; `loadMoreMembers` reads the next).
    private func subscribeChannelMembers() {
        let accountPeerId = self.context.account.peerId
        let (disposable, control) = self.context.peerChannelMemberCategoriesContextsManager.recent(engine: self.context.engine, accountPeerId: accountPeerId, peerId: self.peerId, updated: { [weak self] listState in
            let members = listState.list.compactMap { rendered -> GroupSettings2k17RawMember? in
                let id = rendered.peer.id
                if id == accountPeerId {
                    return nil
                }
                switch rendered.participant {
                case let .creator(_, _, rank):
                    return GroupSettings2k17RawMember(id: id, role: .creator, rank: rank, inviterId: nil, promotedBy: nil, peer: rendered.peer)
                case let .member(_, _, adminInfo, _, rank, _):
                    if let adminInfo {
                        return GroupSettings2k17RawMember(id: id, role: .admin, rank: rank, inviterId: nil, promotedBy: adminInfo.promotedBy, peer: rendered.peer)
                    }
                    return GroupSettings2k17RawMember(id: id, role: .member, rank: rank, inviterId: nil, promotedBy: nil, peer: rendered.peer)
                }
            }
            let known: Bool
            let isLoading: Bool
            var hasMore: Bool?
            switch listState.loadingState {
            case let .loading(initial):
                known = !initial || !listState.list.isEmpty
                isLoading = true
            case let .ready(value):
                known = true
                isLoading = false
                hasMore = value
            }
            // The manager calls on the main queue (at once with what it has, then on every change).
            if Thread.isMainThread {
                self?.applyChannelMembers(members, known: known, isLoading: isLoading, hasMore: hasMore)
            } else {
                Queue.mainQueue().async {
                    self?.applyChannelMembers(members, known: known, isLoading: isLoading, hasMore: hasMore)
                }
            }
        })
        let manager = self.context.peerChannelMemberCategoriesContextsManager
        let peerId = self.peerId
        self.loadMoreChannelMembers = {
            manager.loadMore(peerId: peerId, control: control)
        }
        self.membersDisposable.set(disposable)
    }

    /// A supergroup's list as the members manager gave it: the members, whether any are known yet, whether a page is
    /// being read, and (when none is) whether there are more.
    private func applyChannelMembers(_ members: [GroupSettings2k17RawMember], known: Bool, isLoading: Bool, hasMore: Bool?) {
        self.rawMembers = members
        self.membersKnown = known
        self.isLoadingMoreMembers = isLoading
        if let hasMore {
            self.hasMoreMembers = hasMore
        }
        self.updateMemberPeersSubscription()
        self.updateState()
    }

    /// The members' (and inviters') peers and presences, watched again when the ids change.
    private func updateMemberPeersSubscription() {
        var ids: [EnginePeer.Id] = []
        var seen = Set<EnginePeer.Id>()
        for member in self.rawMembers {
            if seen.insert(member.id).inserted {
                ids.append(member.id)
            }
            if let inviterId = member.inviterId, seen.insert(inviterId).inserted {
                ids.append(inviterId)
            }
        }
        if ids == self.watchedIds {
            return
        }
        self.watchedIds = ids
        if ids.isEmpty {
            self.memberPeersDisposable.set(nil)
            self.memberPeers = [:]
            self.memberPresences = [:]
            return
        }
        self.memberPeersDisposable.set((self.context.engine.data.subscribe(
            EngineDataMap(ids.map { TelegramEngine.EngineData.Item.Peer.Peer(id: $0) }),
            EngineDataMap(ids.map { TelegramEngine.EngineData.Item.Peer.Presence(id: $0) })
        )
        |> deliverOnMainQueue).start(next: { [weak self] peers, presences in
            guard let self else {
                return
            }
            var memberPeers: [EnginePeer.Id: EnginePeer] = [:]
            for (id, peer) in peers {
                if let peer {
                    memberPeers[id] = peer
                }
            }
            var memberPresences: [EnginePeer.Id: EnginePeer.Presence] = [:]
            for (id, presence) in presences {
                if let presence {
                    memberPresences[id] = presence
                }
            }
            self.memberPeers = memberPeers
            self.memberPresences = memberPresences
            self.updateState()
        }))
    }

    /// The state for the values read so far, at the current time (a mute's end, a presence's).
    private func updateState() {
        let accountPeerId = self.context.account.peerId
        let now = Int32(Date().timeIntervalSince1970)
        var state = GroupSettings2k17State()
        state.peer = self.peer

        let rights = groupSettings2k17Rights(peer: self.peer)
        state.isMember = rights.isMember
        state.canChangeInfo = rights.canChangeInfo
        state.canAddMembers = rights.canAddMembers
        state.canLeave = rights.isMember
        state.isAdmin = rights.isAdmin

        switch self.peer {
        case let .legacyGroup(group)?:
            state.memberCount = group.participantCount
        case .channel?:
            state.memberCount = self.participantCount
        default:
            state.memberCount = nil
        }

        switch self.muteState {
        case let .muted(until):
            state.isMuted = until > now
            if until > now && until < Int32.max {
                state.mutedUntil = until
            }
        case .unmuted:
            state.isMuted = false
        case .default:
            state.isMuted = !self.groupsNotify
        }

        state.members = self.rawMembers.compactMap { raw -> GroupSettings2k17Member? in
            guard let peer = self.memberPeers[raw.id] ?? raw.peer else {
                return nil
            }
            return GroupSettings2k17Member(
                peer: peer,
                presence: self.memberPresences[raw.id],
                role: raw.role,
                rank: raw.rank,
                inviterId: raw.inviterId,
                inviter: raw.inviterId.flatMap { self.memberPeers[$0] },
                canRemove: rights.isMember && groupSettings2k17CanRemove(raw, peer: self.peer, accountPeerId: accountPeerId)
            )
        }
        state.isLoadingMembers = !self.membersKnown || self.isLoadingMoreMembers
        state.hasMoreMembers = self.hasMoreMembers

        self.currentState = state
        self.statePromise.set(state)
    }

    /// Reads the state again at the current time: a mute that has ended, presences that have aged.
    func refresh() {
        self.updateState()
    }

    /// The next page of a supergroup's members, if it has more and none is being read.
    func loadMoreMembers() {
        guard self.isChannel, self.hasMoreMembers, !self.isLoadingMoreMembers else {
            return
        }
        self.loadMoreChannelMembers?()
    }

    // MARK: Changing

    /// «Звук»: the group's notifications on (unmuted) or off for good.
    func setMuted(_ muted: Bool) {
        let _ = self.context.engine.peers.updatePeerMuteSetting(peerId: self.peerId, threadId: nil, muteInterval: muted ? Int32.max : 0).start()
    }

    /// «Не беспокоить»: the group's notifications off for `seconds` from now.
    func mute(for seconds: Int32) {
        let _ = self.context.engine.peers.updatePeerMuteSetting(peerId: self.peerId, threadId: nil, muteInterval: seconds).start()
    }

    /// The group's new name.
    func updateTitle(_ title: String) -> Signal<Never, UpdatePeerTitleError> {
        return self.context.engine.peers.updatePeerTitle(peerId: self.peerId, title: title)
        |> ignoreValues
    }

    /// Removes a member: a basic group's deleteChatUser, a supergroup's ban through the members manager, which drops
    /// them from its lists (Telegram's group info's «Удалить»).
    func removeMember(_ memberId: EnginePeer.Id) -> Signal<Never, RemovePeerMemberError> {
        if self.isChannel {
            return self.context.peerChannelMemberCategoriesContextsManager.removeMember(engine: self.context.engine, peerId: self.peerId, memberId: memberId)
            |> ignoreValues
        }
        return self.context.engine.peers.removePeerMember(peerId: self.peerId, memberId: memberId)
        |> ignoreValues
    }

    /// «Покинуть беседу»: leaves the group and takes it out of the chat list, as Telegram's group info does when there is
    /// no chat list to ask with an undo toast (the stored messages of a supergroup stay).
    func leave() {
        let _ = self.context.engine.peers.removePeerChat(peerId: self.peerId, reportChatSpam: false, deleteGloballyIfPossible: false).start()
    }
}

/// The account's membership and rights in the group: Telegram's group info's (canEditPeerInfo for the name and photo,
/// its add member row), and whether it is the creator or an admin; all false for an account that is not in the group.
private func groupSettings2k17Rights(peer: EnginePeer?) -> (isMember: Bool, canChangeInfo: Bool, canAddMembers: Bool, isAdmin: Bool) {
    switch peer {
    case let .legacyGroup(group)?:
        let isMember = group.membership == .Member && !group.flags.contains(.deactivated) && group.migrationReference == nil
        if !isMember {
            return (false, false, false, false)
        }
        var canChangeInfo = false
        var canAddMembers = false
        var isAdmin = false
        switch group.role {
        case .creator:
            canChangeInfo = true
            canAddMembers = true
            isAdmin = true
        case let .admin(rights, _):
            canChangeInfo = rights.rights.contains(.canChangeInfo)
            canAddMembers = true
            isAdmin = true
        case .member:
            break
        }
        if !group.hasBannedPermission(.banChangeInfo) {
            canChangeInfo = true
        }
        if !group.hasBannedPermission(.banAddMembers) {
            canAddMembers = true
        }
        return (true, canChangeInfo, canAddMembers, isAdmin)
    case let .channel(channel)?:
        guard channel.participationStatus == .member else {
            return (false, false, false, false)
        }
        let canAddMembers = channel.flags.contains(.isCreator) || channel.hasPermission(.inviteMembers)
        let isAdmin = channel.flags.contains(.isCreator) || channel.adminRights != nil
        return (true, channel.hasPermission(.changeInfo), canAddMembers, isAdmin)
    default:
        return (false, false, false, false)
    }
}

/// Whether the account may remove `member` (not the account itself): Telegram's group info's rule
/// (availableActionsForMemberOfPeer, `.restrict`). In a basic group the creator may remove anyone, an admin plain
/// members, a member those they invited; in a supergroup (not a broadcast group) the creator anyone, others the admins
/// they promoted, and plain members with the right to ban.
private func groupSettings2k17CanRemove(_ member: GroupSettings2k17RawMember, peer: EnginePeer?, accountPeerId: EnginePeer.Id) -> Bool {
    if member.id == accountPeerId || member.role == .creator {
        return false
    }
    switch peer {
    case let .legacyGroup(group)?:
        switch group.role {
        case .creator:
            return true
        case .admin:
            return member.role == .member
        case .member:
            return member.role == .member && member.inviterId == accountPeerId
        }
    case let .channel(channel)?:
        if channel.flags.contains(.isGigagroup) {
            return false
        }
        if channel.flags.contains(.isCreator) {
            return true
        }
        switch member.role {
        case .creator:
            return false
        case .admin:
            return member.promotedBy == accountPeerId
        case .member:
            return channel.hasPermission(.banMembers)
        }
    default:
        return false
    }
}
