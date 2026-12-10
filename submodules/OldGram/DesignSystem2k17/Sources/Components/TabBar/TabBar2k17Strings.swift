import Foundation

// OldGram: the names of the 2к17 tabs: what VoiceOver says for the bar's items, the empty tabs' titles and the More
// screen's title. Telegram's language packs come from its servers and know nothing about these, so they live here, in
// Russian and English.
struct TabBar2k17Strings {
    let news: String
    let search: String
    let messages: String
    let notifications: String
    // OldGram: the menu tab is the More screen now (MoreScreen2k17, its title too); Telegram's settings sit behind its
    // gear, so the tab is no longer called Settings.
    let more: String

    // OldGram: the menu tab's name is More (Ещё) rather than Settings, see `more`.
    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.news = "Новости"
            self.search = "Поиск"
            self.messages = "Сообщения"
            self.notifications = "Уведомления"
            self.more = "Ещё"
        } else {
            self.news = "News"
            self.search = "Search"
            self.messages = "Messages"
            self.notifications = "Notifications"
            self.more = "More"
        }
    }

    // OldGram: the menu icon's tab is More rather than Telegram's settings, see `more`.
    /// The name of the tab with `icon` (the menu icon is the More tab).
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
            return self.more
        }
    }
}
