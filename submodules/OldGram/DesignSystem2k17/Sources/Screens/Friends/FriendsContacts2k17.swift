import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramUIPreferences

// OldGram: the data of the 2к17 Friends screen (FriendsScreen2k17): the account's contacts, live, with who of them is
// online, sorted and grouped as the reference's list was, and the contacts the user marked as important.
//
// - The contacts are Telegram's contact list (TelegramEngine.EngineData.Item.Contacts.List with presences), without the
//   account itself, deleted accounts and contacts with no name (Telegram's contacts list leaves those out too). The list
//   comes again when a contact is added or removed and when a contact's presence changes, but not when a contact is
//   renamed or changes their photo: Telegram's own contacts tab shows those once it is opened again, and so does this
//   screen. Sorting happens only when the contacts themselves change, not on a presence's change.
// - Sorting follows Telegram's name sort order setting (PresentationData.nameSortOrder): by first or by last name (the
//   other one when that one is empty), then the other name. A contact's section is the first letter of that name, in
//   the reference's order: the Cyrillic letters (Ё goes with Е, Й keeps its own section), the Latin ones (accents
//   dropped: É goes with E), then "#" for everything else.
// - A contact is online while Telegram shows them online, and for two minutes after (`friendsScreen2k17OnlineGrace`),
//   as the reference counted a person online for a while after they left: Telegram's online status with an expiry
//   (EnginePeer.Presence.Status .present(until:)) whose expiry, or last-seen time, is at most two minutes ago. A
//   contact who hides when they were last seen comes as "recently", "last week" or "last month" and is not online here
//   (Telegram itself shows such a contact online for 30 seconds after they type; this does not). One timer, for the
//   end nearest to come, takes the contacts off as their time passes.
// - The important contacts are the user's own choice, per account: their peer ids in UserDefaults
//   (FriendsImportantContacts2k17), empty at first. Ids of people who are no longer contacts are kept but not shown, so
//   that a contact deleted and added again, or a list read before the contacts were synchronized, keeps the mark.

/// Where a contact's section is in the list, and its header and index title.
struct FriendsLetter2k17: Hashable, Comparable {
    /// The sections' groups in their order: the Cyrillic letters, the Latin letters, then "#".
    static let cyrillicGroup = 0
    static let latinGroup = 1
    static let otherGroup = 2

    let group: Int
    /// The letter's place in its group.
    let rank: Int
    let title: String

    /// "#", the section of names that start with no Cyrillic or Latin letter.
    static let other = FriendsLetter2k17(group: FriendsLetter2k17.otherGroup, rank: 0, title: "#")

    static func <(lhs: FriendsLetter2k17, rhs: FriendsLetter2k17) -> Bool {
        if lhs.group != rhs.group {
            return lhs.group < rhs.group
        }
        if lhs.rank != rhs.rank {
            return lhs.rank < rhs.rank
        }
        return lhs.title < rhs.title
    }
}

/// A contact as the Friends list shows, sorts and searches it.
struct FriendsContact2k17 {
    let peer: EnginePeer
    /// The peer id as stored for the important contacts.
    let idValue: Int64
    /// The names as shown: "First Last", the last name in a heavier weight.
    let firstName: String
    let lastName: String
    let letter: FriendsLetter2k17
    /// The names in the sort order, case and accents folded, compared with `<` within a section.
    let sortKey: String
    /// The words of the names and of the usernames, lowercased with ё as е: a search word matches their beginnings.
    let searchWords: [String]

    /// "First Last", or the one name there is: what VoiceOver and the long press's menu say.
    var displayName: String {
        if self.lastName.isEmpty {
            return self.firstName
        }
        if self.firstName.isEmpty {
            return self.lastName
        }
        return self.firstName + " " + self.lastName
    }
}

/// A section of the list: the important contacts, or the contacts of a letter.
struct FriendsSection2k17 {
    enum Kind: Equatable {
        case important
        case letter(FriendsLetter2k17)
    }

    let kind: Kind
    let contacts: [FriendsContact2k17]
}

/// The Cyrillic letters in the order of their sections: Russian's alphabet with Ukrainian's and Belarusian's letters in
/// their places. Other Cyrillic letters follow, in the order of their code points.
private let friendsScreen2k17CyrillicAlphabet: [String] = Array("АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУЎФХЦЧШЩЪЫЬЭЮЯ").map { String($0) }

/// The section of a name: its first letter, upper case. Ё is Е's section; a Latin letter loses its accents.
func friendsScreen2k17Letter(of name: String) -> FriendsLetter2k17 {
    guard let first = name.first, first.isLetter else {
        return .other
    }
    var letter = String(first).uppercased().precomposedStringWithCanonicalMapping
    if letter == "Ё" {
        letter = "Е"
    }
    let scalars = Array(letter.unicodeScalars)
    if scalars.count == 1 && scalars[0].value >= 0x0400 && scalars[0].value <= 0x04FF {
        let rank: Int
        if let index = friendsScreen2k17CyrillicAlphabet.firstIndex(of: letter) {
            rank = index
        } else {
            rank = friendsScreen2k17CyrillicAlphabet.count + Int(scalars[0].value)
        }
        return FriendsLetter2k17(group: FriendsLetter2k17.cyrillicGroup, rank: rank, title: letter)
    }
    let folded = letter.folding(options: .diacriticInsensitive, locale: nil)
    let foldedScalars = Array(folded.unicodeScalars)
    if foldedScalars.count == 1 && foldedScalars[0].value >= 0x41 && foldedScalars[0].value <= 0x5A {
        return FriendsLetter2k17(group: FriendsLetter2k17.latinGroup, rank: Int(foldedScalars[0].value), title: folded)
    }
    return .other
}

/// The words a search matches against, or a query's words: lowercased, ё as е, split at anything but letters and digits.
func friendsScreen2k17SearchWords(_ string: String) -> [String] {
    let normalized = string.lowercased().precomposedStringWithCanonicalMapping.replacingOccurrences(of: "ё", with: "е")
    return normalized.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { word in
        return !word.isEmpty
    }
}

/// Whether every word of the query begins a word of the contact's names or usernames. An empty query matches everyone.
func friendsScreen2k17Matches(_ contact: FriendsContact2k17, queryWords: [String]) -> Bool {
    for queryWord in queryWords {
        if !contact.searchWords.contains(where: { word in
            return word.hasPrefix(queryWord)
        }) {
            return false
        }
    }
    return true
}

/// How long after Telegram stops showing a person online 2к17 still counts them online (the Friends screen's «онлайн»,
/// the dialogs' green dot), in seconds: two minutes, the user's choice, as the reference showed people online for a
/// while after they left rather than only to the second.
let friendsScreen2k17OnlineGrace: Int32 = 120

/// The time until which `presence` counts its contact online, if that is still to come at `now`: Telegram's online
/// status with an expiry (for someone offline, their last-seen time), plus `friendsScreen2k17OnlineGrace`. A hidden
/// last-seen time ("recently" and the others) is never online here.
func friendsScreen2k17OnlineUntil(_ presence: EnginePeer.Presence, now: Int32) -> Int32? {
    if case let .present(until) = presence.status {
        let onlineUntil = until + friendsScreen2k17OnlineGrace
        if onlineUntil >= now {
            return onlineUntil
        }
    }
    return nil
}

/// The contact the list shows for `peer`, sorted by `sortOrder`'s name; nil for a peer that is not a person with a name.
private func friendsScreen2k17Contact(peer: EnginePeer, sortOrder: PresentationPersonNameOrder) -> FriendsContact2k17? {
    guard case let .user(user) = peer else {
        return nil
    }
    let firstName = (user.firstName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let lastName = (user.lastName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if firstName.isEmpty && lastName.isEmpty {
        return nil
    }
    // The name the sort order puts first, or the other one when it is empty, and the rest.
    let key: String
    let rest: String
    switch sortOrder {
    case .firstLast:
        key = firstName.isEmpty ? lastName : firstName
        rest = firstName.isEmpty ? "" : lastName
    case .lastFirst:
        key = lastName.isEmpty ? firstName : lastName
        rest = lastName.isEmpty ? "" : firstName
    }
    let sortName = rest.isEmpty ? key : key + " " + rest
    let addressNames: [String]
    switch peer.indexName {
    case let .personName(_, _, names, _):
        addressNames = names
    case let .title(_, names):
        addressNames = names
    }
    var searchWords = friendsScreen2k17SearchWords(firstName) + friendsScreen2k17SearchWords(lastName)
    for addressName in addressNames {
        searchWords.append(contentsOf: friendsScreen2k17SearchWords(addressName))
    }
    return FriendsContact2k17(
        peer: peer,
        idValue: peer.id.toInt64(),
        firstName: firstName,
        lastName: lastName,
        letter: friendsScreen2k17Letter(of: key),
        sortKey: sortName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil),
        searchWords: searchWords
    )
}

/// Whether `peer` is listed: a person with a name, not the account itself, not a deleted account.
private func friendsScreen2k17Lists(_ peer: EnginePeer, accountPeerId: EnginePeer.Id) -> Bool {
    guard case let .user(user) = peer else {
        return false
    }
    if user.id == accountPeerId || peer.isDeleted {
        return false
    }
    let firstName = (user.firstName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    let lastName = (user.lastName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return !firstName.isEmpty || !lastName.isEmpty
}

/// The list's order: by section, then by the sort key, then by id.
private func friendsScreen2k17Precedes(_ lhs: FriendsContact2k17, _ rhs: FriendsContact2k17) -> Bool {
    if lhs.letter != rhs.letter {
        return lhs.letter < rhs.letter
    }
    if lhs.sortKey != rhs.sortKey {
        return lhs.sortKey < rhs.sortKey
    }
    return lhs.peer.id < rhs.peer.id
}

/// The sections of `contacts` (in the list's order) that pass the filters: the important ones first (in the same
/// order; they stay in their letters' sections too), then a section per letter. `onlineIds`, if given, keeps only the
/// contacts online; `queryWords` only those the search matches. No section is empty.
func friendsScreen2k17Sections(contacts: [FriendsContact2k17], importantIds: Set<Int64>, onlineIds: Set<EnginePeer.Id>?, queryWords: [String]) -> [FriendsSection2k17] {
    var important: [FriendsContact2k17] = []
    var sections: [FriendsSection2k17] = []
    var currentLetter: FriendsLetter2k17?
    var currentContacts: [FriendsContact2k17] = []
    for contact in contacts {
        if let onlineIds, !onlineIds.contains(contact.peer.id) {
            continue
        }
        if !friendsScreen2k17Matches(contact, queryWords: queryWords) {
            continue
        }
        if importantIds.contains(contact.idValue) {
            important.append(contact)
        }
        if contact.letter != currentLetter {
            if let currentLetter, !currentContacts.isEmpty {
                sections.append(FriendsSection2k17(kind: .letter(currentLetter), contacts: currentContacts))
            }
            currentLetter = contact.letter
            currentContacts = []
        }
        currentContacts.append(contact)
    }
    if let currentLetter, !currentContacts.isEmpty {
        sections.append(FriendsSection2k17(kind: .letter(currentLetter), contacts: currentContacts))
    }
    if !important.isEmpty {
        sections.insert(FriendsSection2k17(kind: .important, contacts: important), at: 0)
    }
    return sections
}

/// The account's contacts, sorted, and which of them are online, live. Main thread only.
final class FriendsContacts2k17 {
    private let accountPeerId: EnginePeer.Id
    private var sortOrder: PresentationPersonNameOrder
    /// The listed contacts by id; nil before the first list came.
    private var peers: [EnginePeer.Id: EnginePeer]?
    private var presences: [EnginePeer.Id: EnginePeer.Presence] = [:]
    private var disposable: Disposable?
    /// Fires as the nearest online contact's expiry passes.
    private var expiryTimer: SwiftSignalKit.Timer?

    /// The contacts in the list's order; nil before the first list came.
    private(set) var contacts: [FriendsContact2k17]?
    /// The contacts online now.
    private(set) var onlineIds = Set<EnginePeer.Id>()

    /// The contacts or who of them is online changed: `contactsChanged` when the contacts did (or their order).
    var updated: ((_ contactsChanged: Bool) -> Void)?

    /// `sortOrder` is PresentationData.nameSortOrder.
    init(context: AccountContext, sortOrder: PresentationPersonNameOrder) {
        self.accountPeerId = context.account.peerId
        self.sortOrder = sortOrder

        self.disposable = (context.engine.data.subscribe(TelegramEngine.EngineData.Item.Contacts.List(includePresences: true))
        |> deliverOnMainQueue).start(next: { [weak self] contactList in
            self?.update(contactList: contactList)
        })
    }

    deinit {
        self.disposable?.dispose()
        self.expiryTimer?.invalidate()
    }

    /// Sorts the contacts by `sortOrder` (PresentationData.nameSortOrder) from now on.
    func update(sortOrder: PresentationPersonNameOrder) {
        if self.sortOrder == sortOrder {
            return
        }
        self.sortOrder = sortOrder
        self.rebuildContacts()
        self.updated?(true)
    }

    /// Takes off the contacts whose online time has passed: as the screen appears and the app comes back, when the
    /// timer may not have fired (it does not while the app is suspended).
    func updateOnline() {
        if self.updateOnlineIds() {
            self.updated?(false)
        }
    }

    private func update(contactList: EngineContactList) {
        var peers: [EnginePeer.Id: EnginePeer] = [:]
        for peer in contactList.peers {
            if friendsScreen2k17Lists(peer, accountPeerId: self.accountPeerId) {
                peers[peer.id] = peer
            }
        }
        // A presence's change brings the whole list again: the contacts are sorted again only if they changed.
        let contactsChanged = self.peers != peers
        self.peers = peers
        self.presences = contactList.presences
        if contactsChanged {
            self.rebuildContacts()
        }
        let onlineChanged = self.updateOnlineIds()
        if contactsChanged || onlineChanged {
            self.updated?(contactsChanged)
        }
    }

    private func rebuildContacts() {
        guard let peers = self.peers else {
            self.contacts = nil
            return
        }
        var contacts: [FriendsContact2k17] = []
        contacts.reserveCapacity(peers.count)
        for peer in peers.values {
            if let contact = friendsScreen2k17Contact(peer: peer, sortOrder: self.sortOrder) {
                contacts.append(contact)
            }
        }
        contacts.sort(by: friendsScreen2k17Precedes)
        self.contacts = contacts
    }

    /// The contacts online now, and the timer for the nearest expiry; whether they changed.
    private func updateOnlineIds() -> Bool {
        self.expiryTimer?.invalidate()
        self.expiryTimer = nil

        let now = Int32(Date().timeIntervalSince1970)
        var onlineIds = Set<EnginePeer.Id>()
        var nearestExpiry: Int32?
        if let peers = self.peers {
            for (peerId, presence) in self.presences {
                guard peers[peerId] != nil, let until = friendsScreen2k17OnlineUntil(presence, now: now) else {
                    continue
                }
                onlineIds.insert(peerId)
                if let current = nearestExpiry {
                    nearestExpiry = min(current, until)
                } else {
                    nearestExpiry = until
                }
            }
        }
        if let nearestExpiry {
            // A second after the expiry, when the contact is no longer online (until >= now is).
            let timer = SwiftSignalKit.Timer(timeout: Double(nearestExpiry - now) + 1.0, repeat: false, completion: { [weak self] in
                self?.updateOnline()
            }, queue: Queue.mainQueue())
            self.expiryTimer = timer
            timer.start()
        }

        if self.onlineIds == onlineIds {
            return false
        }
        self.onlineIds = onlineIds
        return true
    }
}

/// The contacts the user marked as important, per account, in UserDefaults: the peer ids, as Int64. Ids of people who
/// are no longer contacts stay, unshown. Main thread only.
final class FriendsImportantContacts2k17 {
    private let key: String
    private(set) var ids: Set<Int64>

    init(context: AccountContext) {
        // The account's peer id, which stays the same across logins (the account record's id does not); the test
        // servers' accounts apart.
        let environment = context.account.testingEnvironment ? "test." : ""
        self.key = "OldGram.2k17.importantContacts.\(environment)\(context.account.peerId.toInt64())"
        let stored = UserDefaults.standard.array(forKey: self.key) as? [Int64] ?? []
        self.ids = Set(stored)
    }

    func setImportant(_ isImportant: Bool, id: Int64) {
        if isImportant {
            self.ids.insert(id)
        } else {
            self.ids.remove(id)
        }
        UserDefaults.standard.set(self.ids.sorted(), forKey: self.key)
    }
}
