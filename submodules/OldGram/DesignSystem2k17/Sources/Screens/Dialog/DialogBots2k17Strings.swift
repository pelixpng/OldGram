import Foundation

// OldGram: the texts of what the 2к17 dialog (DialogScreen2k17) adds for bots, a channel's direct messages and long
// histories (none of which the reference app of 2018 had): the bot's «Запустить», its status, its buttons in the input
// bar, the go-down button, the direct messages' status, in Russian and English, as the other 2к17 screens' are.
struct DialogBots2k17Strings {
    let isRussian: Bool

    /// The blue button in the input bar's place in a bot's chat never started (or blocked): Telegram's «Start».
    let start: String
    /// The status under a bot's name.
    let botStatus: String
    /// The status under a channel's name in its direct messages.
    let directMessagesStatus: String
    /// A channel's direct messages the account may not write in (its line in the input bar's place).
    let directMessagesRestricted: String
    /// What VoiceOver says for the input bar's bot buttons: the commands, the reply keyboard shown or hidden.
    let commands: String
    let showKeyboard: String
    let hideKeyboard: String
    /// The web app menu's title when the bot gives none.
    let menu: String
    /// What VoiceOver says for the go-down button, and for its badge (`unread(count)`).
    let goDown: String
    private let unreadFormat: (Int) -> String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.start = "Запустить"
            self.botStatus = "бот"
            self.directMessagesStatus = "сообщения канала"
            self.directMessagesRestricted = "Вы не можете писать этому каналу"
            self.commands = "Команды бота"
            self.showKeyboard = "Клавиатура бота"
            self.hideKeyboard = "Скрыть клавиатуру бота"
            self.menu = "Меню"
            self.goDown = "К новым сообщениям"
            self.unreadFormat = { count in
                switch friendsScreen2k17RussianPluralForm(count) {
                case .one:
                    return "\(count) непрочитанное"
                case .few, .many:
                    return "\(count) непрочитанных"
                }
            }
        } else {
            self.start = "Start"
            self.botStatus = "bot"
            self.directMessagesStatus = "direct messages"
            self.directMessagesRestricted = "You can't message this channel"
            self.commands = "Bot commands"
            self.showKeyboard = "Bot keyboard"
            self.hideKeyboard = "Hide bot keyboard"
            self.menu = "Menu"
            self.goDown = "Go to newest messages"
            self.unreadFormat = { count in
                return count == 1 ? "1 unread" : "\(count) unread"
            }
        }
    }

    /// «3 непрочитанных», "3 unread".
    func unread(_ count: Int) -> String {
        return self.unreadFormat(count)
    }
}
