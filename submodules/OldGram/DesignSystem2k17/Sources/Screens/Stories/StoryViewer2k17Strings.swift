import Foundation

// OldGram: the texts of the 2к17 story viewer (StoryViewer2k17Screen), in Russian and English, as the other 2к17 screens'
// strings are. The reference's field said «Сообщение…»; its sheets' items are the reference's and Telegram's. The date
// under the author's name is PostScreen2k17Strings' («только что», «час назад», «сегодня в 11:07»), as the reference
// wrote a story's.
struct StoryViewer2k17Strings {
    let isRussian: Bool

    /// The reply field's placeholder.
    let messagePlaceholder: String
    /// The «•••» sheet's items.
    let copyLink: String
    let report: String
    let delete: String
    let cancel: String
    /// The question before «Удалить».
    let deleteConfirmation: String
    /// The toasts.
    let linkCopied: String
    let messageSent: String
    /// A story the viewer cannot show (a live stream, a kind it does not know): the text and the button that opens it in
    /// Telegram's viewer.
    let unsupported: String
    let liveStream: String
    let openInTelegram: String
    /// A story that did not load in time, and the stories themselves (nothing to show after the wait).
    let loadFailed: String
    let storiesLoadFailed: String
    /// What VoiceOver says for the buttons.
    let close: String
    let share: String
    let more: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.messagePlaceholder = "Сообщение…"
            self.copyLink = "Скопировать ссылку"
            self.report = "Пожаловаться"
            self.delete = "Удалить"
            self.cancel = "Отмена"
            self.deleteConfirmation = "Удалить эту историю?"
            self.linkCopied = "Ссылка скопирована"
            self.messageSent = "Сообщение отправлено"
            self.unsupported = "Эту историю можно посмотреть только в Telegram."
            self.liveStream = "Это прямой эфир: его можно посмотреть в Telegram."
            self.openInTelegram = "Открыть в Telegram"
            self.loadFailed = "Историю не удалось загрузить. Проверьте соединение или откройте её в Telegram."
            self.storiesLoadFailed = "Истории не удалось загрузить. Проверьте соединение и попробуйте ещё раз."
            self.close = "Закрыть"
            self.share = "Поделиться"
            self.more = "Ещё"
        } else {
            self.messagePlaceholder = "Message…"
            self.copyLink = "Copy Link"
            self.report = "Report"
            self.delete = "Delete"
            self.cancel = "Cancel"
            self.deleteConfirmation = "Delete this story?"
            self.linkCopied = "Link copied"
            self.messageSent = "Message sent"
            self.unsupported = "This story can only be viewed in Telegram."
            self.liveStream = "This is a live stream: you can watch it in Telegram."
            self.openInTelegram = "Open in Telegram"
            self.loadFailed = "The story could not be loaded. Check your connection or open it in Telegram."
            self.storiesLoadFailed = "The stories could not be loaded. Check your connection and try again."
            self.close = "Close"
            self.share = "Share"
            self.more = "More"
        }
    }

    /// The progress for VoiceOver: «История 2 из 5».
    func position(_ index: Int, of count: Int) -> String {
        if self.isRussian {
            return "История \(index + 1) из \(count)"
        } else {
            return "Story \(index + 1) of \(count)"
        }
    }
}
