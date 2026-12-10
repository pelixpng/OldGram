import XCTest
import Postbox
import TelegramCore
@testable import ChatListUI

// OldGram: what the 2к17 Messages tab's list leaves out (`chatListPeerIsLeftOutOfMessagesTab`,
// `chatListFilterPredicateHidingChannels`): broadcast channels and the Replies chat, which the 2к17 Notifications tab
// shows; a folder's "Channels" chat type stays channels alone. And what the Replies chat adds to the tab badge's total
// (`oldGramRepliesChatUnreadContribution`), as Postbox counts a chat into it (`ChatListIndexTable`).
final class ChatListMessagesTabPredicateTests: XCTestCase {
    private let accountPeerId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(1))
    private let otherUserId = EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(2))
    private let channelId = EnginePeer.Id(namespace: Namespaces.Peer.CloudChannel, id: EnginePeer.Id.Id._internalFromInt64Value(100))
    /// The Replies user's ids, the production servers' and the test servers' (`PeerId.isReplies`).
    private let repliesPeerIds: [EnginePeer.Id] = [
        EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(1271266957)),
        EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(708513))
    ]

    private func user(_ id: EnginePeer.Id, isBot: Bool = false) -> EnginePeer {
        return .user(TelegramUser(id: id, accessHash: nil, firstName: "U", lastName: nil, username: nil, phone: nil, photo: [], botInfo: isBot ? BotUserInfo(flags: [], inlinePlaceholder: nil) : nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil))
    }

    private func channel(isBroadcast: Bool) -> EnginePeer {
        let info: TelegramChannelInfo = isBroadcast ? .broadcast(TelegramChannelBroadcastInfo(flags: [])) : .group(TelegramChannelGroupInfo(flags: []))
        return .channel(TelegramChannel(id: self.channelId, accessHash: nil, title: "C", username: nil, photo: [], creationDate: 0, version: 0, participationStatus: .member, info: info, flags: [], restrictionInfo: nil, adminRights: nil, bannedRights: nil, defaultBannedRights: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, emojiStatus: nil, approximateBoostLevel: nil, subscriptionUntilDate: nil, verificationIconFileId: nil, sendPaidMessageStars: nil, linkedMonoforumId: nil))
    }

    /// The Replies user as the server sends it: a bot.
    private var replies: EnginePeer {
        return self.user(self.repliesPeerIds[0], isBot: true)
    }

    private func folder(categories: ChatListFilterPeerCategories = [], include: [EnginePeer.Id] = [], pinned: [EnginePeer.Id] = []) -> ChatListFilterData {
        var includePeers = ChatListFilterIncludePeers()
        for peerId in include {
            let _ = includePeers.addPeer(peerId)
        }
        for peerId in pinned.reversed() {
            let _ = includePeers.addPinnedPeer(peerId)
        }
        return ChatListFilterData(isShared: false, hasSharedLinks: false, categories: categories, excludeMuted: false, excludeRead: false, excludeArchived: false, includePeers: includePeers, excludePeers: [], color: nil)
    }

    /// Whether `predicate` takes `peer`, an unmuted non-contact, into the root list's spaces it tests.
    private func shows(_ predicate: ChatListFilterPredicate, _ peer: EnginePeer, isUnread: Bool = true) -> Bool {
        return predicate.includes(peer: peer._asPeer(), groupId: .root, isRemovedFromTotalUnreadCount: false, isUnread: isUnread, isContact: false, messageCounterResult: nil)
    }

    // MARK: - What the tab leaves out

    func testTheRepliesChatIsLeftOutOnEitherServerBotOrNot() {
        for peerId in self.repliesPeerIds {
            XCTAssertTrue(chatListPeerIsLeftOutOfMessagesTab(self.user(peerId, isBot: true)._asPeer()))
            XCTAssertTrue(chatListPeerIsLeftOutOfMessagesTab(self.user(peerId, isBot: false)._asPeer()))
        }
    }

    func testABroadcastChannelIsLeftOut() {
        XCTAssertTrue(chatListPeerIsLeftOutOfMessagesTab(self.channel(isBroadcast: true)._asPeer()))
    }

    func testPeopleBotsAndSupergroupsStay() {
        XCTAssertFalse(chatListPeerIsLeftOutOfMessagesTab(self.user(self.otherUserId)._asPeer()))
        XCTAssertFalse(chatListPeerIsLeftOutOfMessagesTab(self.user(self.otherUserId, isBot: true)._asPeer()))
        XCTAssertFalse(chatListPeerIsLeftOutOfMessagesTab(self.channel(isBroadcast: false)._asPeer()))
    }

    // MARK: - A folder's chat types are unchanged

    func testTheRepliesChatIsNotAChannel() {
        XCTAssertFalse(chatListPeerIsChannel(self.replies._asPeer()))
    }

    func testABotsFolderStillShowsTheRepliesChat() {
        let predicate = chatListFilterPredicate(filter: self.folder(categories: [.bots]), accountPeerId: self.accountPeerId)
        XCTAssertTrue(self.shows(predicate, self.replies))
    }

    func testANonContactsFolderStillShowsTheRepliesChatWithoutBotInfo() {
        let predicate = chatListFilterPredicate(filter: self.folder(categories: [.nonContacts]), accountPeerId: self.accountPeerId)
        XCTAssertTrue(self.shows(predicate, self.user(self.repliesPeerIds[0], isBot: false)))
    }

    // MARK: - The tab's list

    func testTheTabsListWithoutAFolderKeepsItsLayoutAndLeavesTheRepliesChatOut() {
        let predicate = chatListFilterPredicateHidingChannels(base: nil)
        XCTAssertTrue(predicate.keepsGroupLayout)
        XCTAssertFalse(self.shows(predicate, self.replies))
        XCTAssertFalse(self.shows(predicate, self.channel(isBroadcast: true)))
        XCTAssertTrue(self.shows(predicate, self.user(self.otherUserId)))
    }

    func testARepliesChatPinnedInAFolderLeavesItsPinnedChats() {
        let base = chatListFilterPredicate(filter: self.folder(categories: .all, pinned: [self.repliesPeerIds[0], self.otherUserId]), accountPeerId: self.accountPeerId)
        XCTAssertEqual(base.pinnedPeerIds, [self.repliesPeerIds[0], self.otherUserId])
        let predicate = chatListFilterPredicateHidingChannels(base: base)
        XCTAssertEqual(predicate.pinnedPeerIds, [self.otherUserId])
        XCTAssertFalse(self.shows(predicate, self.replies))
    }

    func testARepliesChatAFolderNamesIsLeftOut() {
        let base = chatListFilterPredicate(filter: self.folder(include: [self.repliesPeerIds[0], self.otherUserId]), accountPeerId: self.accountPeerId)
        let predicate = chatListFilterPredicateHidingChannels(base: base)
        XCTAssertFalse(self.shows(predicate, self.replies))
        XCTAssertTrue(self.shows(predicate, self.user(self.otherUserId)))
    }

    func testTheUnreadOnlyModeOverAFolderLeavesAPinnedRepliesChatOut() {
        let base = chatListFilterPredicate(filter: self.folder(categories: .all, pinned: [self.repliesPeerIds[0], self.otherUserId]), accountPeerId: self.accountPeerId)
        let predicate = chatListUnreadOnlyFilterPredicate(base: chatListFilterPredicateHidingChannels(base: base))
        XCTAssertFalse(self.shows(predicate, self.replies, isUnread: true))
        XCTAssertTrue(self.shows(predicate, self.user(self.otherUserId), isUnread: true))
    }

    // MARK: - What the Replies chat adds to the badge's total

    private func contribution(peer: EnginePeer?, isContact: Bool = false, isInRootChatList: Bool = true, muteState: EnginePeer.NotificationSettings.MuteState = .unmuted, privateChatsEnabled: Bool = true, count: Int32, markedUnread: Bool = false, category: EngineChatListTotalUnreadStateCategory = .filtered, statsType: EngineChatListTotalUnreadStateStats = .messages, includeTags: EnginePeerSummaryCounterTags = .all) -> (tag: EnginePeerSummaryCounterTags, count: Int32)? {
        let readCounters = EnginePeerReadCounters(incomingReadId: 10, outgoingReadId: 0, count: count, markedUnread: markedUnread)
        return oldGramRepliesChatUnreadContribution(peer: peer, isContact: isContact, isInRootChatList: isInRootChatList, muteState: muteState, privateChatsEnabled: privateChatsEnabled, readCounters: readCounters, category: category, statsType: statsType, includeTags: includeTags)
    }

    func testTheRepliesBotCountsItsUnreadMessagesUnderTheBotTag() {
        let result = self.contribution(peer: self.replies, count: 3)
        XCTAssertEqual(result?.tag, .bot)
        XCTAssertEqual(result?.count, 3)
    }

    func testWithoutBotInfoItCountsAsAContactOrANonContact() {
        let peer = self.user(self.repliesPeerIds[0], isBot: false)
        XCTAssertEqual(self.contribution(peer: peer, isContact: false, count: 2)?.tag, .nonContact)
        XCTAssertEqual(self.contribution(peer: peer, isContact: true, count: 2)?.tag, .contact)
    }

    func testMarkedUnreadWithNoUnreadMessageCountsOne() {
        XCTAssertEqual(self.contribution(peer: self.replies, count: 0, markedUnread: true)?.count, 1)
        XCTAssertEqual(self.contribution(peer: self.replies, count: 0, markedUnread: true, statsType: .chats)?.count, 1)
    }

    func testInChatsAnUnreadChatCountsOne() {
        XCTAssertEqual(self.contribution(peer: self.replies, count: 5, statsType: .chats)?.count, 1)
    }

    func testAReadChatAddsNothing() {
        XCTAssertNil(self.contribution(peer: self.replies, count: 0))
        XCTAssertNil(self.contribution(peer: self.replies, count: 0, statsType: .chats))
    }

    func testAMutedChatAddsNothingToTheFilteredTotalOnly() {
        XCTAssertNil(self.contribution(peer: self.replies, muteState: .muted(until: Int32.max), count: 3))
        // Muted until a date gone by too: Postbox counts the mute until its timer drops it.
        XCTAssertNil(self.contribution(peer: self.replies, muteState: .muted(until: 0), count: 3))
        XCTAssertEqual(self.contribution(peer: self.replies, muteState: .muted(until: Int32.max), count: 3, category: .raw)?.count, 3)
    }

    func testTheDefaultFollowsTheGlobalSettingOfPrivateChats() {
        XCTAssertEqual(self.contribution(peer: self.replies, muteState: .default, privateChatsEnabled: true, count: 3)?.count, 3)
        XCTAssertNil(self.contribution(peer: self.replies, muteState: .default, privateChatsEnabled: false, count: 3))
    }

    func testOutsideTheRootListOrUnknownItAddsNothing() {
        XCTAssertNil(self.contribution(peer: self.replies, isInRootChatList: false, count: 3))
        XCTAssertNil(self.contribution(peer: nil, count: 3))
    }

    func testATagTheBadgeLeavesOutAddsNothing() {
        XCTAssertNil(self.contribution(peer: self.replies, count: 3, includeTags: [.contact, .nonContact, .group]))
    }
}
