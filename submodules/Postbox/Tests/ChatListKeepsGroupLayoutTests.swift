import Foundation
import XCTest
import SwiftSignalKit
@testable import Postbox

/// OldGram: an additional chat list item (what TelegramCore's PSA and proxy promo items are) for one chat, shown whether
/// or not the chat has history.
private final class KeepsGroupLayoutFixtureItem: AdditionalChatListItem {
    static let register: Void = {
        declareEncodable(KeepsGroupLayoutFixtureItem.self, f: { KeepsGroupLayoutFixtureItem(decoder: $0) })
    }()

    let peerId: PeerId

    var includeIfNoHistory: Bool {
        return true
    }

    init(peerId: PeerId) {
        self.peerId = peerId
    }

    init(decoder: PostboxDecoder) {
        self.peerId = PeerId(decoder.decodeInt64ForKey("p", orElse: 0))
    }

    func encode(_ encoder: PostboxEncoder) {
        encoder.encodeInt64(self.peerId.toInt64(), forKey: "p")
    }

    func isEqual(to other: AdditionalChatListItem) -> Bool {
        guard let other = other as? KeepsGroupLayoutFixtureItem else {
            return false
        }
        return other.peerId == self.peerId
    }
}

/// OldGram: a predicate that keeps the group's layout (`ChatListFilterPredicate.keepsGroupLayout`, the 2к17 Messages
/// tab's list without channels) only narrows the group viewed. The chats it takes keep their pinned places and order,
/// the root list keeps its archive row and its additional items, and the chats it rejects are left out of the list, of
/// the archive row's preview and of the additional items, at load and as the list changes. A folder's predicate (false)
/// lays the list out as before.
final class ChatListKeepsGroupLayoutTests: XCTestCase {
    private var fixture: PostboxFixture!

    private let pinnedA = MessageHistoryTableFixture.peerId(1100)
    private let pinnedChannel = MessageHistoryTableFixture.peerId(1101)
    private let pinnedB = MessageHistoryTableFixture.peerId(1102)
    private let chat = MessageHistoryTableFixture.peerId(1103)
    private let channel = MessageHistoryTableFixture.peerId(1104)
    private let archivedChat = MessageHistoryTableFixture.peerId(1105)
    private let archivedChannel = MessageHistoryTableFixture.peerId(1106)
    private let archivedPinned = MessageHistoryTableFixture.peerId(1107)
    // OldGram: two chats outside the chat list, promoted as additional items.
    private let promoChat = MessageHistoryTableFixture.peerId(1108)
    private let promoChannel = MessageHistoryTableFixture.peerId(1109)
    private let archive = PeerGroupId.group(1)
    private let namespace = PostboxFixture.messageNamespace

    /// The chats the predicate rejects (the test's "channels"), read on every evaluation.
    private final class Rejected {
        var peerIds: Set<PeerId>

        init(_ peerIds: Set<PeerId>) {
            self.peerIds = peerIds
        }
    }

    /// A row of a view: its chat and its pinning index.
    private struct Row: Equatable {
        let peerId: PeerId
        let pinningIndex: UInt16?
    }

    override func setUp() {
        super.setUp()
        // OldGram: the additional items' type, for a table read that decodes them.
        let _ = KeepsGroupLayoutFixtureItem.register
        self.fixture = PostboxFixture(name: "ChatListKeepsGroupLayoutTests")
    }

    override func tearDown() {
        self.fixture.close()
        self.fixture = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func message(peerId: PeerId, id: Int32, timestamp: Int32) -> StoreMessage {
        return MessageHistoryTableFixture.storeMessage(id: MessageId(peerId: peerId, namespace: self.namespace, id: id), timestamp: timestamp, text: "m\(id)", flags: [.Incoming])
    }

    /// The root list: three pinned chats (A, a channel, B, pinned in that order, their messages in another) and two
    /// others, the channel's message the newest. The archive: a chat, a channel and a chat pinned there.
    private func seed() {
        self.fixture.transaction { transaction in
            transaction.updatePeersInternal([
                FixturePeer(id: self.pinnedA, title: "Pinned A"),
                FixturePeer(id: self.pinnedChannel, title: "Pinned channel"),
                FixturePeer(id: self.pinnedB, title: "Pinned B"),
                FixturePeer(id: self.chat, title: "Chat"),
                FixturePeer(id: self.channel, title: "Channel"),
                FixturePeer(id: self.archivedChat, title: "Archived chat"),
                FixturePeer(id: self.archivedChannel, title: "Archived channel"),
                FixturePeer(id: self.archivedPinned, title: "Archived pinned")
            ], update: { _, updated in updated })
            for peerId in [self.pinnedA, self.pinnedChannel, self.pinnedB, self.chat, self.channel] {
                transaction.updatePeerChatListInclusion(peerId, inclusion: .ifHasMessagesOrOneOf(groupId: .root, pinningIndex: nil, minTimestamp: nil))
            }
            for peerId in [self.archivedChat, self.archivedChannel, self.archivedPinned] {
                transaction.updatePeerChatListInclusion(peerId, inclusion: .ifHasMessagesOrOneOf(groupId: self.archive, pinningIndex: nil, minTimestamp: nil))
            }
            let _ = transaction.addMessages([
                self.message(peerId: self.pinnedA, id: 1, timestamp: 1000),
                self.message(peerId: self.pinnedB, id: 1, timestamp: 2000),
                self.message(peerId: self.pinnedChannel, id: 1, timestamp: 3000),
                self.message(peerId: self.chat, id: 1, timestamp: 4000),
                self.message(peerId: self.channel, id: 1, timestamp: 5000),
                self.message(peerId: self.archivedPinned, id: 1, timestamp: 500),
                self.message(peerId: self.archivedChat, id: 1, timestamp: 1500),
                self.message(peerId: self.archivedChannel, id: 1, timestamp: 2500),
            ], location: .Random)
            transaction.setPinnedItemIds(groupId: .root, itemIds: [.peer(self.pinnedA), .peer(self.pinnedChannel), .peer(self.pinnedB)])
            transaction.setPinnedItemIds(groupId: self.archive, itemIds: [.peer(self.archivedPinned)])
        }
    }

    private func predicate(keepsGroupLayout: Bool, rejected: Rejected) -> ChatListFilterPredicate {
        return ChatListFilterPredicate(includePeerIds: [], excludePeerIds: [], pinnedPeerIds: [], messageCounterKind: nil, includeAdditionalPeerGroupIds: [], keepsGroupLayout: keepsGroupLayout, include: { peer, _, _, _, _ in
            return !rejected.peerIds.contains(peer.id)
        })
    }

    private func channels() -> Rejected {
        return Rejected([self.pinnedChannel, self.channel, self.archivedChannel])
    }

    private func observe(groupId: PeerGroupId, predicate: ChatListFilterPredicate?) -> PostboxFixture.Recorder<ChatListView> {
        return self.fixture.observe(self.fixture.postbox.tailChatListView(groupId: groupId, filterPredicate: predicate, count: 10, summaryComponents: ChatListEntrySummaryComponents()) |> map { $0.0 })
    }

    /// The view's rows in order, oldest first (the view lists entries ascending: unpinned by time, then pinned ones
    /// from the last pinned to the first).
    private func rows(in view: ChatListView?) -> [Row] {
        return (view?.entries ?? []).compactMap { entry -> Row? in
            if case let .MessageEntry(data) = entry {
                return Row(peerId: data.index.messageIndex.id.peerId, pinningIndex: data.index.pinningIndex)
            }
            return nil
        }
    }

    private func topMessageId(of peerId: PeerId, in view: ChatListView?) -> Int32? {
        for entry in view?.entries ?? [] {
            if case let .MessageEntry(data) = entry, data.index.messageIndex.id.peerId == peerId {
                return data.messages.first?.id.id
            }
        }
        return nil
    }

    /// The chats the archive row's preview names, in its order (newest message first); nil without an archive row.
    private func archivePreview(in view: ChatListView?) -> [PeerId]? {
        guard let entry = view?.groupEntries.first(where: { $0.groupId == self.archive }) else {
            return nil
        }
        return entry.renderedPeers.map { $0.peer.peerId }
    }

    /// OldGram: the chats of the view's additional items, in their order.
    private func additionalItemPeerIds(in view: ChatListView?) -> [PeerId] {
        return (view?.additionalItemEntries ?? []).map { $0.info.peerId }
    }

    // MARK: - Tests

    func testWithoutAPredicateTheListShowsEveryChat() {
        self.seed()
        let view = self.observe(groupId: .root, predicate: nil).waitForValues(count: 1).last
        XCTAssertEqual(self.rows(in: view), [
            Row(peerId: self.chat, pinningIndex: nil),
            Row(peerId: self.channel, pinningIndex: nil),
            Row(peerId: self.pinnedB, pinningIndex: 2),
            Row(peerId: self.pinnedChannel, pinningIndex: 1),
            Row(peerId: self.pinnedA, pinningIndex: 0),
        ])
        XCTAssertEqual(self.archivePreview(in: view), [self.archivedChannel, self.archivedChat, self.archivedPinned])
    }

    func testTheRejectedChatsLeaveAndTheOthersKeepTheirPinnedPlacesAndTheArchiveRow() {
        self.seed()
        let view = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: true, rejected: self.channels())).waitForValues(count: 1).last
        XCTAssertEqual(self.rows(in: view), [
            Row(peerId: self.chat, pinningIndex: nil),
            Row(peerId: self.pinnedB, pinningIndex: 2),
            Row(peerId: self.pinnedA, pinningIndex: 0),
        ], "pinned chats keep their pinning indices and order, the rejected ones are gone")
        XCTAssertEqual(self.archivePreview(in: view), [self.archivedChat, self.archivedPinned], "the archive row stays, its preview without the rejected chat")
    }

    func testAFoldersPredicateStillShowsPinnedChatsAsOrdinaryRowsWithoutTheArchiveRow() {
        self.seed()
        let view = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: false, rejected: self.channels())).waitForValues(count: 1).last
        XCTAssertEqual(self.rows(in: view), [
            Row(peerId: self.pinnedA, pinningIndex: nil),
            Row(peerId: self.pinnedB, pinningIndex: nil),
            Row(peerId: self.chat, pinningIndex: nil),
        ])
        XCTAssertNil(self.archivePreview(in: view))
    }

    func testTheArchiveRowStaysWhenThePredicateRejectsEveryArchivedChat() {
        self.seed()
        let rejected = Rejected([self.archivedChat, self.archivedChannel, self.archivedPinned])
        let view = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: true, rejected: rejected)).waitForValues(count: 1).last
        XCTAssertEqual(self.archivePreview(in: view), [PeerId](), "the row stays, with an empty preview")
    }

    func testTheArchiveKeepsItsPinnedChatAndLeavesTheRejectedOneOut() {
        self.seed()
        let view = self.observe(groupId: self.archive, predicate: self.predicate(keepsGroupLayout: true, rejected: self.channels())).waitForValues(count: 1).last
        XCTAssertEqual(self.rows(in: view), [
            Row(peerId: self.archivedChat, pinningIndex: nil),
            Row(peerId: self.archivedPinned, pinningIndex: 0),
        ])
    }

    func testPinningOrderAndNewMessagesFollowTheTable() {
        self.seed()
        let recorder = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: true, rejected: self.channels()))
        recorder.waitForValues(count: 1)

        self.fixture.transaction { transaction in
            transaction.setPinnedItemIds(groupId: .root, itemIds: [.peer(self.pinnedB), .peer(self.pinnedChannel), .peer(self.pinnedA)])
        }
        XCTAssertEqual(self.rows(in: recorder.waitForValues(count: 2).last), [
            Row(peerId: self.chat, pinningIndex: nil),
            Row(peerId: self.pinnedA, pinningIndex: 2),
            Row(peerId: self.pinnedB, pinningIndex: 0),
        ], "the new pinning order")

        self.fixture.transaction { transaction in
            let _ = transaction.addMessages([
                self.message(peerId: self.channel, id: 2, timestamp: 6000),
                self.message(peerId: self.chat, id: 2, timestamp: 7000),
            ], location: .Random)
        }
        let afterMessages = recorder.waitForValues(count: 3).last
        XCTAssertEqual(self.rows(in: afterMessages), [
            Row(peerId: self.chat, pinningIndex: nil),
            Row(peerId: self.pinnedA, pinningIndex: 2),
            Row(peerId: self.pinnedB, pinningIndex: 0),
        ], "a rejected chat's new message does not bring it in")
        XCTAssertEqual(self.topMessageId(of: self.chat, in: afterMessages), 2)

        self.fixture.transaction { transaction in
            let _ = transaction.addMessages([self.message(peerId: self.archivedChannel, id: 2, timestamp: 8000)], location: .Random)
        }
        XCTAssertEqual(self.archivePreview(in: recorder.waitForValues(count: 4).last), [self.archivedChat, self.archivedPinned], "the preview read again still leaves the rejected chat out")
    }

    func testAPinnedChatThePredicateTakesLaterComesBackToItsPinnedPlace() {
        self.seed()
        let rejected = self.channels()
        let recorder = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: true, rejected: rejected))
        recorder.waitForValues(count: 1)

        // The chat's cached data changing is one of the changes after which the view tests its chats again and adds the
        // ones it now takes from the table.
        rejected.peerIds.remove(self.pinnedChannel)
        self.fixture.transaction { transaction in
            transaction.updatePeerCachedData(peerIds: [self.pinnedChannel], update: { _, _ in FixtureCachedPeerData(peerIds: []) })
        }

        XCTAssertEqual(self.rows(in: recorder.waitForValues(count: 2).last), [
            Row(peerId: self.chat, pinningIndex: nil),
            Row(peerId: self.pinnedB, pinningIndex: 2),
            Row(peerId: self.pinnedChannel, pinningIndex: 1),
            Row(peerId: self.pinnedA, pinningIndex: 0),
        ])
    }

    /// OldGram: the archive row's preview is read again when the predicate's verdict on an archived chat may have changed
    /// with no operation on the archive (here its cached data).
    func testTheArchivePreviewFollowsAVerdictChangeWithoutAnOperationOnTheArchive() {
        self.seed()
        let rejected = self.channels()
        let recorder = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: true, rejected: rejected))
        XCTAssertEqual(self.archivePreview(in: recorder.waitForValues(count: 1).last), [self.archivedChat, self.archivedPinned])

        rejected.peerIds.remove(self.archivedChannel)
        self.fixture.transaction { transaction in
            transaction.updatePeerCachedData(peerIds: [self.archivedChannel], update: { _, _ in FixtureCachedPeerData(peerIds: []) })
        }
        XCTAssertEqual(self.archivePreview(in: recorder.waitForValues(count: 2).last), [self.archivedChannel, self.archivedChat, self.archivedPinned])
    }

    /// OldGram: the root list keeps its additional items (the PSA and proxy promo items) under a predicate that keeps the
    /// group's layout, without those whose chat the predicate rejects, at load and when the items are replaced. With no
    /// predicate every item shows, as upstream.
    func testTheAdditionalItemsLeaveOutTheRejectedChats() {
        self.seed()
        self.fixture.transaction { transaction in
            transaction.updatePeersInternal([
                FixturePeer(id: self.promoChat, title: "Promo chat"),
                FixturePeer(id: self.promoChannel, title: "Promo channel")
            ], update: { _, updated in updated })
            transaction.replaceAdditionalChatListItems([KeepsGroupLayoutFixtureItem(peerId: self.promoChannel)])
        }
        let rejected = Rejected([self.pinnedChannel, self.channel, self.archivedChannel, self.promoChannel])

        XCTAssertEqual(self.additionalItemPeerIds(in: self.observe(groupId: .root, predicate: nil).waitForValues(count: 1).last), [self.promoChannel])

        let recorder = self.observe(groupId: .root, predicate: self.predicate(keepsGroupLayout: true, rejected: rejected))
        XCTAssertEqual(self.additionalItemPeerIds(in: recorder.waitForValues(count: 1).last), [PeerId]())

        self.fixture.transaction { transaction in
            transaction.replaceAdditionalChatListItems([KeepsGroupLayoutFixtureItem(peerId: self.promoChat), KeepsGroupLayoutFixtureItem(peerId: self.promoChannel)])
        }
        XCTAssertEqual(self.additionalItemPeerIds(in: recorder.waitForValues(count: 2).last), [self.promoChat])
    }

    func testIncludesReadsNoGroupRuleWhenItKeepsTheGroupsLayout() {
        let peer = FixturePeer(id: self.archivedChat, title: "Archived chat")

        let folder = self.predicate(keepsGroupLayout: false, rejected: Rejected([]))
        XCTAssertFalse(folder.includes(peer: peer, groupId: self.archive, isRemovedFromTotalUnreadCount: false, isUnread: false, isContact: false, messageCounterResult: nil), "a folder takes an archived chat only when it lists the archive")

        let layout = self.predicate(keepsGroupLayout: true, rejected: Rejected([]))
        XCTAssertTrue(layout.includes(peer: peer, groupId: self.archive, isRemovedFromTotalUnreadCount: false, isUnread: false, isContact: false, messageCounterResult: nil))
        XCTAssertTrue(layout.includes(peer: peer, groupId: .root, isRemovedFromTotalUnreadCount: false, isUnread: false, isContact: false, messageCounterResult: nil))

        let rejecting = self.predicate(keepsGroupLayout: true, rejected: Rejected([self.archivedChat]))
        XCTAssertFalse(rejecting.includes(peer: peer, groupId: self.archive, isRemovedFromTotalUnreadCount: false, isUnread: false, isContact: false, messageCounterResult: nil), "`include` still decides")

        XCTAssertFalse(ChatListFilterPredicate(includePeerIds: [], excludePeerIds: [], pinnedPeerIds: [], messageCounterKind: nil, includeAdditionalPeerGroupIds: [], include: { _, _, _, _, _ in true }).keepsGroupLayout, "false unless asked for")
    }
}
