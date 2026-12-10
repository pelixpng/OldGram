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
    /// What follows the name in bold: a birthday today, a birthday tomorrow (the date line under it says "завтра", so
    /// the text does not repeat it), a reaction to a story, a reply.
    let birthdayToday: String
    let birthdayTomorrow: String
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
            self.birthdayToday = "празднует день рождения"
            self.birthdayTomorrow = "празднует день рождения"
            self.likedStory = "оценил(а) Вашу историю"
            self.repliedToComment = "ответил(а) на Ваш комментарий"
            self.quoteOpening = "«"
            self.quoteClosing = "»"
        } else {
            self.notifications = "Notifications"
            self.comments = "Comments"
            self.noNotifications = "No notifications yet"
            self.noReplies = "No replies yet"
            self.birthdayToday = "is celebrating a birthday"
            self.birthdayTomorrow = "has a birthday"
            self.likedStory = "liked your story"
            self.repliedToComment = "replied to your comment"
            self.quoteOpening = "“"
            self.quoteClosing = "”"
        }
    }
}
