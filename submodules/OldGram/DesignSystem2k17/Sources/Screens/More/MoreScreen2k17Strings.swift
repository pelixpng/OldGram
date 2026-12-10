import Foundation

// OldGram: the More tab's texts (MoreScreen2k17), the birthdays list's (BirthdaysScreen2k17) too. Telegram's language packs
// come from its servers and know nothing about these, so they live here, in Russian and English, as TabBar2k17Strings do.
// A birthday's date is not here: it is the day and month in the app's language (contactBirthday2k17DateFormatter).
struct MoreScreen2k17Strings {
    /// The screen's title: the tab's own name.
    let title: String
    /// Under the account's name.
    let goToProfile: String
    /// What VoiceOver says for the gear.
    let settings: String
    let friends: String
    let groups: String
    let photos: String
    let music: String
    let videos: String
    let bookmarks: String
    let documents: String
    /// The birthdays block's header, and the title of the list of all of them.
    let birthdays: String
    /// The birthdays block's link to the list of all of them.
    let showAll: String
    /// A birthday that is today, under the contact's name.
    let today: String
    /// A birthday that is tomorrow.
    let tomorrow: String
    /// What VoiceOver says for the back button of the birthdays list.
    let back: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.title = TabBar2k17Strings(languageCode: languageCode).name(of: .menu)
        if languageCode.lowercased().hasPrefix("ru") {
            self.goToProfile = "Перейти в профиль"
            self.settings = "Настройки"
            self.friends = "Друзья"
            self.groups = "Группы"
            self.photos = "Фотографии"
            self.music = "Музыка"
            self.videos = "Видео"
            self.bookmarks = "Закладки"
            self.documents = "Документы"
            self.birthdays = "Дни рождения"
            self.showAll = "Показать все"
            self.today = "Сегодня"
            self.tomorrow = "Завтра"
            self.back = "Назад"
        } else {
            self.goToProfile = "Go to profile"
            self.settings = "Settings"
            self.friends = "Friends"
            self.groups = "Groups"
            self.photos = "Photos"
            self.music = "Music"
            self.videos = "Videos"
            self.bookmarks = "Bookmarks"
            self.documents = "Documents"
            self.birthdays = "Birthdays"
            self.showAll = "Show All"
            self.today = "Today"
            self.tomorrow = "Tomorrow"
            self.back = "Back"
        }
    }
}
