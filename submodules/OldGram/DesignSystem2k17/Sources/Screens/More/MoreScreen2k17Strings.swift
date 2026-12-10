import Foundation

// OldGram: the More tab's texts (MoreScreen2k17). Telegram's language packs come from its servers and know nothing about
// these, so they live here, in Russian and English, as TabBar2k17Strings do.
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
        }
    }
}
