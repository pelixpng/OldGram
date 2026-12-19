import Foundation

// OldGram: the 2к17 «Беседа» screen's texts (GroupSettings2k17Screen), in Russian and English, as the other 2к17
// screens' strings are: the reference's words for its rows («Звук», «Не беспокоить», «Показать вложения», «Добавить
// участника», «Покинуть беседу»), an admin's «Управление беседой» (ours) and edit mode («Пригласил(а) X», «Создатель беседы»). Telegram does not know a person's
// gender, so the inviter line says «Пригласил(а)». A member's status is the person page's (ProfileScreen2k17Strings).
struct GroupSettings2k17Strings {
    let isRussian: Bool

    /// The bar.
    let title: String
    let back: String
    let edit: String
    let done: String

    /// The top: the photo (VoiceOver), the name's header and the field's placeholder.
    let photo: String
    let nameHeader: String
    let namePlaceholder: String
    let nameFailed: String

    /// «УВЕДОМЛЕНИЯ».
    let notificationsHeader: String
    let sound: String
    let doNotDisturb: String
    let muteForHour: String
    let muteForEightHours: String
    let muteForTwoDays: String
    let muteForever: String
    let unmute: String

    let attachments: String

    /// «УЧАСТНИКИ».
    let membersHeader: String
    let addMember: String
    let creator: String
    let admin: String
    let bot: String
    let joinedByLink: String
    let removeMember: String
    let removeMemberAction: String
    let removeMemberFailed: String

    /// An admin's row to Telegram's group info and its admin tools (not the reference's: it had no such tools).
    let manage: String

    let leave: String
    let leaveConfirmation: String

    let cancel: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        if languageCode.lowercased().hasPrefix("ru") {
            self.isRussian = true
            self.title = "Беседа"
            self.back = "Назад"
            self.edit = "Править"
            self.done = "Готово"
            self.photo = "Фотография беседы"
            self.nameHeader = "Название беседы"
            self.namePlaceholder = "Название беседы"
            self.nameFailed = "Не удалось изменить название беседы."
            self.notificationsHeader = "Уведомления"
            self.sound = "Звук"
            self.doNotDisturb = "Не беспокоить"
            self.muteForHour = "На 1 час"
            self.muteForEightHours = "На 8 часов"
            self.muteForTwoDays = "На 2 дня"
            self.muteForever = "Навсегда"
            self.unmute = "Включить уведомления"
            self.attachments = "Показать вложения"
            self.membersHeader = "Участники"
            self.addMember = "Добавить участника"
            self.creator = "Создатель беседы"
            self.admin = "админ"
            self.bot = "бот"
            self.joinedByLink = "Вступил(а) по ссылке"
            self.removeMember = "Исключить из беседы"
            self.removeMemberAction = "Исключить"
            self.removeMemberFailed = "Не удалось исключить участника."
            self.manage = "Управление беседой"
            self.leave = "Покинуть беседу"
            self.leaveConfirmation = "Вы больше не будете получать сообщения этой беседы."
            self.cancel = "Отмена"
        } else {
            self.isRussian = false
            self.title = "Chat"
            self.back = "Back"
            self.edit = "Edit"
            self.done = "Done"
            self.photo = "Chat photo"
            self.nameHeader = "Chat name"
            self.namePlaceholder = "Chat name"
            self.nameFailed = "Couldn't change the chat's name."
            self.notificationsHeader = "Notifications"
            self.sound = "Sound"
            self.doNotDisturb = "Do not disturb"
            self.muteForHour = "For 1 hour"
            self.muteForEightHours = "For 8 hours"
            self.muteForTwoDays = "For 2 days"
            self.muteForever = "Forever"
            self.unmute = "Turn on notifications"
            self.attachments = "Show attachments"
            self.membersHeader = "Members"
            self.addMember = "Add member"
            self.creator = "Chat creator"
            self.admin = "admin"
            self.bot = "bot"
            self.joinedByLink = "Joined via link"
            self.removeMember = "Remove from chat"
            self.removeMemberAction = "Remove"
            self.removeMemberFailed = "Couldn't remove the member."
            self.manage = "Manage chat"
            self.leave = "Leave chat"
            self.leaveConfirmation = "You will no longer receive messages from this chat."
            self.cancel = "Cancel"
        }
    }

    /// «УЧАСТНИКИ 12 345» (on screen in capitals): the group's member count, the account included, as the dialog's bar
    /// counts them; the word alone while it is not known.
    func membersHeader(count: Int?) -> String {
        guard let count, count > 0 else {
            return self.membersHeader
        }
        return self.membersHeader + " " + groupSettings2k17GroupedNumber(count, separator: self.isRussian ? "\u{00A0}" : ",")
    }

    /// Edit mode's line under a member's name: «Пригласил(а) Алексей Морозов».
    func invitedBy(_ name: String) -> String {
        return self.isRussian ? "Пригласил(а) \(name)" : "Invited by \(name)"
    }

    /// The question before a member is removed: «Исключить Максима из беседы?» needs a case Telegram does not know, so
    /// the name stands alone: «Максим Григорьев будет исключён из беседы.»
    func removeMemberConfirmation(_ name: String) -> String {
        return self.isRussian ? "\(name) будет исключён(а) из беседы." : "\(name) will be removed from the chat."
    }

    /// The question before leaving: «Покинуть беседу «Выпускной 2018»?» and what it means.
    func leaveConfirmation(title: String) -> String {
        if self.isRussian {
            return "Покинуть беседу «\(title)»? " + self.leaveConfirmation
        }
        return "Leave \"\(title)\"? " + self.leaveConfirmation
    }

    /// «Не беспокоить»'s value while the group is muted until `timestamp` (seconds since 1970): «до 15:30» today, «до 19
    /// дек в 15:30» on another day (the date line of the Notifications tab, NotificationsDateFormatter2k17).
    func mutedUntil(_ timestamp: Int32, dateFormatter: NotificationsDateFormatter2k17, now: Date) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        var text = dateFormatter.string(timestamp: timestamp, now: now)
        if Calendar.current.isDate(date, inSameDayAs: now) {
            let todayPrefix = self.isRussian ? "сегодня в " : "today at "
            if text.hasPrefix(todayPrefix) {
                text = String(text.dropFirst(todayPrefix.count))
            }
        }
        return self.isRussian ? "до \(text)" : "until \(text)"
    }
}

/// `value` with its digits in threes, `separator` between the groups: "12 345" (a no-break space, as Russian writes it),
/// "12,345".
private func groupSettings2k17GroupedNumber(_ value: Int, separator: String) -> String {
    let digits = String(value.magnitude)
    var groups: [Substring] = []
    var end = digits.endIndex
    while end > digits.startIndex {
        let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
        groups.insert(digits[start ..< end], at: 0)
        end = start
    }
    let result = groups.joined(separator: separator)
    return value < 0 ? "-" + result : result
}
