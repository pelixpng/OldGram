import Foundation

// OldGram: the 2к17 Groups screen's texts (GroupsScreen2k17). Telegram's language packs come from its servers and know
// nothing about these, so they live here, in Russian and English, as FriendsScreen2k17Strings do. The communities'
// names are Telegram's.
struct GroupsScreen2k17Strings {
    /// The screen's title: the More tab's row that opens it.
    let title: String
    /// What VoiceOver says for the back button.
    let back: String
    /// The search band's texts («Поиск», «Отмена»): Friends', whose band (FriendsSearchBand2k17View) this screen
    /// shares.
    let searchBand: FriendsScreen2k17Strings
    /// The header of the global search's section, under the account's own matches; in capitals on screen.
    let globalSearch: String
    /// A row's second line: what the community is. Public means it has a username (a link anyone can open).
    let publicChannel: String
    let privateChannel: String
    let publicGroup: String
    let privateGroup: String
    /// The text of an empty list: no channel subscribed to, nothing managed, nothing found by the search.
    let noSubscriptions: String
    let noManaged: String
    let nothingFound: String
    /// Whether the texts are Russian (the counts take Russian plural forms).
    private let isRussian: Bool

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.title = MoreScreen2k17Strings(languageCode: languageCode).groups
        self.searchBand = FriendsScreen2k17Strings(languageCode: languageCode)
        if languageCode.lowercased().hasPrefix("ru") {
            self.isRussian = true
            self.back = "Назад"
            self.globalSearch = "Глобальный поиск"
            self.publicChannel = "Открытый канал"
            self.privateChannel = "Закрытый канал"
            self.publicGroup = "Открытая группа"
            self.privateGroup = "Закрытая группа"
            self.noSubscriptions = "Вы пока не подписаны ни на один канал"
            self.noManaged = "Вы пока не администратор ни одной группы или канала"
            self.nothingFound = "Ничего не найдено"
        } else {
            self.isRussian = false
            self.back = "Back"
            self.globalSearch = "Global search"
            self.publicChannel = "Public channel"
            self.privateChannel = "Private channel"
            self.publicGroup = "Public group"
            self.privateGroup = "Private group"
            self.noSubscriptions = "You aren't subscribed to any channels yet"
            self.noManaged = "You aren't an admin of any group or channel yet"
            self.nothingFound = "Nothing found"
        }
    }

    /// The first segment's title: "1 подписка", "3 подписки", "12 подписок", "21 подписка"; "1 subscription",
    /// "12 subscriptions".
    func subscriptionsCount(_ count: Int) -> String {
        if self.isRussian {
            return "\(count) " + groupsScreen2k17RussianWord(count, one: "подписка", few: "подписки", many: "подписок")
        } else {
            return count == 1 ? "1 subscription" : "\(count) subscriptions"
        }
    }

    /// The second segment's title: "4 в управлении", "4 managed" (the same for every number, as Friends' "онлайн").
    func managedCount(_ count: Int) -> String {
        if self.isRussian {
            return "\(count) в управлении"
        } else {
            return "\(count) managed"
        }
    }

    /// A row's second line: what the community is («Открытый канал»), or for the global search's rows, whose counts come
    /// with the search, what it is and how many subscribe to the channel or are in the group: «Канал, 12 345
    /// подписчиков». Those rows are public (found by their username), so «Открытый» would say nothing, and without it
    /// a seven-digit count still fits a 320 pt row.
    func subtitle(isChannel: Bool, isPublic: Bool, memberCount: Int?) -> String {
        guard let memberCount else {
            if isChannel {
                return isPublic ? self.publicChannel : self.privateChannel
            } else {
                return isPublic ? self.publicGroup : self.privateGroup
            }
        }
        let kind: String
        if self.isRussian {
            kind = isChannel ? "Канал" : "Группа"
        } else {
            kind = isChannel ? "Channel" : "Group"
        }
        let number = groupsScreen2k17GroupedNumber(memberCount, separator: self.isRussian ? "\u{00A0}" : ",")
        let count: String
        if self.isRussian {
            if isChannel {
                count = number + " " + groupsScreen2k17RussianWord(memberCount, one: "подписчик", few: "подписчика", many: "подписчиков")
            } else {
                count = number + " " + groupsScreen2k17RussianWord(memberCount, one: "участник", few: "участника", many: "участников")
            }
        } else {
            if isChannel {
                count = number + (memberCount == 1 ? " subscriber" : " subscribers")
            } else {
                count = number + (memberCount == 1 ? " member" : " members")
            }
        }
        return kind + ", " + count
    }
}

/// The form of a Russian noun after `count` (Friends' plural rule): `one` after 1, 21, 101; `few` after 2 to 4, 22 to
/// 24; `many` otherwise.
private func groupsScreen2k17RussianWord(_ count: Int, one: String, few: String, many: String) -> String {
    switch friendsScreen2k17RussianPluralForm(count) {
    case .one:
        return one
    case .few:
        return few
    case .many:
        return many
    }
}

/// `value` with its digits in threes, `separator` between the groups: "12 345" (a no-break space, as Russian writes
/// it), "12,345". A count is never negative; the sign is kept all the same.
private func groupsScreen2k17GroupedNumber(_ value: Int, separator: String) -> String {
    let digits = String(value.magnitude)
    var groups: [Substring] = []
    var end = digits.endIndex
    while end > digits.startIndex {
        let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
        groups.insert(digits[start ..< end], at: 0)
        end = start
    }
    let result = groups.joined(separator: separator)
    return value < 0 ? "-" + result : result
}
