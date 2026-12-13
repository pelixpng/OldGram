import Foundation

// OldGram: the 2к17 Messages tab's texts (MessagesScreen2k17). Telegram's language packs come from its servers and know
// nothing about these, so they live here, in Russian and English, as FriendsScreen2k17Strings do. The chats' titles,
// Saved Messages' title, the descriptions of media and service messages, the unread count VoiceOver says and the search
// field's «Поиск» and «Отмена» (FriendsScreen2k17Strings) are not here: they are Telegram's or Friends'.
struct MessagesScreen2k17Strings {
    /// The bar's title: the tab's own name.
    let title: String
    /// What VoiceOver says for the compose glyph.
    let compose: String
    /// The archive row's title.
    let archive: String
    /// Before a draft's text, in red, with the space after it.
    let draft: String
    /// A private or secret chat's typing line.
    let typing: String
    /// The search's section headers: the dialogs found among the loaded ones, the other chats found on the device, the
    /// messages found on the server. Each header is in capitals.
    let dialogsSection: String
    let otherChatsSection: String
    let messagesSection: String
    /// The swipe actions: delete (or leave), mute or unmute, read or unread; the titles say what a swipe does now.
    let delete: String
    let mute: String
    let unmute: String
    let markRead: String
    let markUnread: String
    /// The delete sheet's destructive button, by the kind of chat, and its cancel button.
    let deleteChat: String
    let leaveGroup: String
    let cancel: String
    /// The text of an empty list: no chats at all, or no chat or message matching the search.
    let noChats: String
    let nothingFound: String
    /// What VoiceOver says among a row's parts: a person online, a chat muted, the account's own last message not read
    /// yet by the other side, the last message not sent.
    let online: String
    let muted: String
    let outgoingUnread: String
    let failed: String
    /// Whether the texts are Russian (the typing line takes Russian plural forms).
    private let isRussian: Bool

    /// `languageCode` is PresentationStrings.baseLanguageCode: Russian when it starts with "ru", English otherwise.
    init(languageCode: String) {
        self.title = TabBar2k17Strings(languageCode: languageCode).messages
        if languageCode.lowercased().hasPrefix("ru") {
            self.isRussian = true
            self.compose = "Новое сообщение"
            self.archive = "Архив"
            self.draft = "Черновик: "
            self.typing = "печатает"
            self.dialogsSection = "Диалоги"
            self.otherChatsSection = "Другие чаты"
            self.messagesSection = "Сообщения"
            self.delete = "Удалить"
            self.mute = "Выкл. звук"
            self.unmute = "Вкл. звук"
            self.markRead = "Прочитано"
            self.markUnread = "Не прочитано"
            self.deleteChat = "Удалить диалог"
            self.leaveGroup = "Покинуть группу"
            self.cancel = "Отмена"
            self.noChats = "У Вас пока нет диалогов"
            self.nothingFound = "Ничего не найдено"
            self.online = "в сети"
            self.muted = "звук выключен"
            self.outgoingUnread = "не прочитано"
            self.failed = "не отправлено"
        } else {
            self.isRussian = false
            self.compose = "New Message"
            self.archive = "Archive"
            self.draft = "Draft: "
            self.typing = "typing"
            self.dialogsSection = "Chats"
            self.otherChatsSection = "Other Chats"
            self.messagesSection = "Messages"
            self.delete = "Delete"
            self.mute = "Mute"
            self.unmute = "Unmute"
            self.markRead = "Read"
            self.markUnread = "Unread"
            self.deleteChat = "Delete Chat"
            self.leaveGroup = "Leave Group"
            self.cancel = "Cancel"
            self.noChats = "You have no chats yet"
            self.nothingFound = "Nothing found"
            self.online = "online"
            self.muted = "muted"
            self.outgoingUnread = "not read yet"
            self.failed = "not sent"
        }
    }

    /// A group's typing line with one person typing: «Иван печатает», "Ivan is typing".
    func userTyping(_ name: String) -> String {
        if self.isRussian {
            return "\(name) печатает"
        } else {
            return "\(name) is typing"
        }
    }

    /// A group's typing line with `count` (2 or more) people typing: «21 человек печатает», «3 человека печатают»,
    /// «5 человек печатают»; "3 people are typing".
    func peopleTyping(_ count: Int) -> String {
        if self.isRussian {
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                return "\(count) человек печатает"
            case .few:
                return "\(count) человека печатают"
            case .many:
                return "\(count) человек печатают"
            }
        } else {
            return "\(count) people are typing"
        }
    }
}
