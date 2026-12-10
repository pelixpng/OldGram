import Foundation

// OldGram: the 2к17 Friends screen's texts (FriendsScreen2k17). Telegram's language packs come from its servers and know
// nothing about these, so they live here, in Russian and English, as MoreScreen2k17Strings do. The contacts' names are
// Telegram's.
struct FriendsScreen2k17Strings {
    /// The screen's title: the More tab's row that opens it.
    let title: String
    /// What VoiceOver says for the back button and for the "+".
    let back: String
    let addContact: String
    /// The search field's placeholder, which VoiceOver reads for it too.
    let search: String
    /// Right of the search field while searching; and the action sheet's cancel button.
    let cancel: String
    /// The section of the contacts the user marked; its header is in capitals.
    let important: String
    /// A contact's long press and swipe action.
    let addToImportant: String
    let removeFromImportant: String
    /// What VoiceOver says after the name of a contact who is online.
    let online: String
    /// The text of an empty list: no contacts at all, nobody of them online, no contact matching the search.
    let noFriends: String
    let noneOnline: String
    let nothingFound: String
    /// Whether the texts are Russian (the segments' counts take Russian plural forms).
    private let isRussian: Bool

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.title = MoreScreen2k17Strings(languageCode: languageCode).friends
        if languageCode.lowercased().hasPrefix("ru") {
            self.isRussian = true
            self.back = "Назад"
            self.addContact = "Добавить контакт"
            self.search = "Поиск"
            self.cancel = "Отмена"
            self.important = "Важные"
            self.addToImportant = "Добавить в важные"
            self.removeFromImportant = "Убрать из важных"
            self.online = "в сети"
            self.noFriends = "У Вас пока нет друзей"
            self.noneOnline = "Никого нет в сети"
            self.nothingFound = "Ничего не найдено"
        } else {
            self.isRussian = false
            self.back = "Back"
            self.addContact = "Add Contact"
            self.search = "Search"
            self.cancel = "Cancel"
            self.important = "Important"
            self.addToImportant = "Add to Important"
            self.removeFromImportant = "Remove from Important"
            self.online = "online"
            self.noFriends = "You have no friends yet"
            self.noneOnline = "No one is online"
            self.nothingFound = "Nothing found"
        }
    }

    /// The first segment's title: "1 друг", "2 друга", "5 друзей", "21 друг"; "1 friend", "5 friends".
    func friendsCount(_ count: Int) -> String {
        if self.isRussian {
            let word: String
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                word = "друг"
            case .few:
                word = "друга"
            case .many:
                word = "друзей"
            }
            return "\(count) \(word)"
        } else {
            return count == 1 ? "1 friend" : "\(count) friends"
        }
    }

    /// The second segment's title: "13 онлайн", "13 online".
    func onlineCount(_ count: Int) -> String {
        if self.isRussian {
            return "\(count) онлайн"
        } else {
            return "\(count) online"
        }
    }
}

/// The plural forms of a Russian noun after a number.
enum FriendsScreen2k17RussianPluralForm {
    /// 1, 21, 101 (but not 11, 111).
    case one
    /// 2 to 4, 22 to 24 (but not 12 to 14).
    case few
    /// 0, 5 to 20, 25 to 30, 11 to 14 after any hundred.
    case many
}

/// The plural form a Russian noun takes after `count`.
func friendsScreen2k17RussianPluralForm(_ count: Int) -> FriendsScreen2k17RussianPluralForm {
    let value = abs(count)
    let lastTwo = value % 100
    let last = value % 10
    if last == 1 && lastTwo != 11 {
        return .one
    }
    if last >= 2 && last <= 4 && (lastTwo < 12 || lastTwo > 14) {
        return .few
    }
    return .many
}
