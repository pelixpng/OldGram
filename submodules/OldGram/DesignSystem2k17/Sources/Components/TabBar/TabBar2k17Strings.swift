import Foundation

// OldGram: the names of the 2к17 tabs: what VoiceOver says for the bar's items, and the empty tabs' titles. Telegram's
// language packs come from its servers and know nothing about these, so they live here, in Russian and English.
struct TabBar2k17Strings {
    let news: String
    let search: String
    let messages: String
    let notifications: String
    let settings: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.news = "Новости"
            self.search = "Поиск"
            self.messages = "Сообщения"
            self.notifications = "Уведомления"
            self.settings = "Настройки"
        } else {
            self.news = "News"
            self.search = "Search"
            self.messages = "Messages"
            self.notifications = "Notifications"
            self.settings = "Settings"
        }
    }

    /// The name of the tab with `icon` (the menu icon is the settings tab).
    func name(of icon: TabBar2k17Icon) -> String {
        switch icon {
        case .news:
            return self.news
        case .search:
            return self.search
        case .messages:
            return self.messages
        case .notifications:
            return self.notifications
        case .menu:
            return self.settings
        }
    }
}
