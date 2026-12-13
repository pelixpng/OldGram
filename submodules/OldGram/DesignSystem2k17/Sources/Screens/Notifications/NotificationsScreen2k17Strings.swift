import Foundation

// OldGram: the 2к17 Notifications tab's texts (NotificationsScreen2k17). Telegram's language packs come from its servers
// and know nothing about these, so they live here, in Russian and English, as MoreScreen2k17Strings do. Telegram does
// not know a person's gender, so the Russian verbs carry both endings ("оценил(а)"). The date lines are not here: they
// are NotificationsDateFormatter2k17's.
struct NotificationsScreen2k17Strings {
    /// The segment of birthdays and reactions to the account's stories.
    let notifications: String
    /// The segment of replies to the account's comments (Telegram's Replies chat).
    let comments: String
    /// The text of an empty segment.
    let noNotifications: String
    let noReplies: String
    /// What comes before the name of a birthday's contact (as the reference's "Сегодня день рождения Олега Илларионова", in words
    /// that keep the name as it is, since Telegram knows no name's cases), today and tomorrow.
    let birthdayToday: String
    let birthdayTomorrow: String
    /// The button under a birthday's text (Telegram's gift screen), shown in capitals.
    let sendGift: String
    /// What follows the name in bold: a reaction to a story, a reply.
    let likedStory: String
    let repliedToComment: String
    /// The marks around the replied-to comment, which follows `repliedToComment`.
    let quoteOpening: String
    let quoteClosing: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.notifications = "Уведомления"
            self.comments = "Комментарии"
            self.noNotifications = "Уведомлений пока нет"
            self.noReplies = "Ответов пока нет"
            self.birthdayToday = "Сегодня день рождения отмечает"
            self.birthdayTomorrow = "Завтра день рождения отмечает"
            self.sendGift = "Отправить подарок"
            self.likedStory = "оценил(а) Вашу историю"
            self.repliedToComment = "ответил(а) на Ваш комментарий"
            self.quoteOpening = "«"
            self.quoteClosing = "»"
        } else {
            self.notifications = "Notifications"
            self.comments = "Comments"
            self.noNotifications = "No notifications yet"
            self.noReplies = "No replies yet"
            self.birthdayToday = "Today is the birthday of"
            self.birthdayTomorrow = "Tomorrow is the birthday of"
            self.sendGift = "Send a Gift"
            self.likedStory = "liked your story"
            self.repliedToComment = "replied to your comment"
            self.quoteOpening = "“"
            self.quoteClosing = "”"
        }
    }
}
