import Foundation

// OldGram: the 2к17 settings' own texts (SettingsScreen2k17): the reference's names for its rows and lists, in Russian
// and English, as TabBar2k17Strings do, since Telegram's language packs come from its servers and know nothing about
// these. The rows that open Telegram's screens or change its settings under Telegram's names (Appearance, Language,
// Devices, Text Size, App Icon, Proxy, the switches, ...) take Telegram's texts from PresentationStrings, in every
// language Telegram has.
struct SettingsScreen2k17Strings {
    /// The main list's title, the More tab gear's name.
    let title: String
    /// The main list's rows.
    let notifications: String
    let account: String
    let general: String
    let privacy: String
    let blocked: String
    let about: String
    let logOut: String
    /// What VoiceOver says for the back button.
    let back: String

    /// «Учётная запись»: the reference's rows over Telegram's phone number, cloud password and username, the accounts'
    /// header.
    let phoneNumber: String
    let password: String
    let username: String
    let accounts: String

    /// «Оформление»: the two themes, and following iOS's dark mode.
    let lightTheme: String
    let darkTheme: String
    let systemTheme: String

    /// «О приложении»: the version under the icon (`version(_:)`), the reference's «Обратная связь» over Telegram's
    /// support, Telegram's privacy policy, OldGram's source code and its footer.
    private let versionFormat: String
    let feedback: String
    let privacyPolicy: String
    let sourceCode: String
    let sourceCodeFooter: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.title = "Настройки"
            self.notifications = "Уведомления"
            self.account = "Учётная запись"
            self.general = "Основные"
            self.privacy = "Приватность"
            self.blocked = "Чёрный список"
            self.about = "О приложении"
            self.logOut = "Выйти"
            self.back = "Назад"
            self.phoneNumber = "Номер телефона"
            self.password = "Пароль"
            self.username = "Короткое имя"
            self.accounts = "Аккаунты"
            self.lightTheme = "Светлая"
            self.darkTheme = "Тёмная"
            self.systemTheme = "Как в системе"
            self.versionFormat = "Версия %@"
            self.feedback = "Обратная связь"
            self.privacyPolicy = "Политика конфиденциальности"
            self.sourceCode = "Исходный код"
            self.sourceCodeFooter = "OldGram основан на открытом исходном коде Telegram для iOS, и его код тоже открыт."
        } else {
            self.title = "Settings"
            self.notifications = "Notifications"
            self.account = "Account"
            self.general = "General"
            self.privacy = "Privacy"
            self.blocked = "Blacklist"
            self.about = "About"
            self.logOut = "Log Out"
            self.back = "Back"
            self.phoneNumber = "Phone Number"
            self.password = "Password"
            self.username = "Username"
            self.accounts = "Accounts"
            self.lightTheme = "Light"
            self.darkTheme = "Dark"
            self.systemTheme = "System"
            self.versionFormat = "Version %@"
            self.feedback = "Feedback"
            self.privacyPolicy = "Privacy Policy"
            self.sourceCode = "Source Code"
            self.sourceCodeFooter = "OldGram is built on the open source code of Telegram for iOS, and its own code is open too."
        }
    }

    /// The version under the icon: «Версия 12.3 (4567)».
    func version(_ version: String) -> String {
        return String(format: self.versionFormat, version)
    }
}
