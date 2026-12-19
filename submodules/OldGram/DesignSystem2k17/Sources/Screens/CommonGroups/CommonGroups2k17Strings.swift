import Foundation

// OldGram: the texts of the 2к17 «Общие группы» (CommonGroups2k17Screen), in Russian and English, as the other 2к17
// screens' strings are. A row's second line is the Groups screen's (GroupsScreen2k17Strings.subtitle).
struct CommonGroups2k17Strings {
    /// The bar's title.
    let title: String
    /// What VoiceOver says for the back button.
    let back: String
    /// The list when there is no group in common, and when the server has not answered in time.
    let empty: String
    let loadFailed: String
    /// The Groups screen's texts, for the rows' second lines.
    let groups: GroupsScreen2k17Strings

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        self.groups = GroupsScreen2k17Strings(languageCode: languageCode)
        if languageCode.lowercased().hasPrefix("ru") {
            self.title = "Общие группы"
            self.back = "Назад"
            self.empty = "Нет общих групп"
            self.loadFailed = "Не удалось загрузить общие группы. Проверьте соединение."
        } else {
            self.title = "Groups in Common"
            self.back = "Back"
            self.empty = "No groups in common"
            self.loadFailed = "Could not load the groups in common. Check your connection."
        }
    }
}
