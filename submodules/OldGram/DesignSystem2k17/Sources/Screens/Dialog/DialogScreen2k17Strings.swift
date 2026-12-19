import Foundation
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting

// OldGram: the texts of the 2к17 dialog's screen (DialogScreen2k17: its bar, its title's menu and the history's clearing
// sheet, its input bar's own words, the bars in the input bar's place, slow mode's toasts, the message sheet and its
// reply panel), for a person, a group («беседа»), a channel and a forum's topic, in Russian and English, as the other
// 2к17 screens' are: Telegram's language packs know nothing about these words. They are the reference app's where it had
// them («Написать сообщение», «заходил(а) 15 дек в 03:21», «8 участников», «Показать вложения», «Настройки беседы»); the
// bubbles' own texts are DialogBubbles2k17Strings'.
struct DialogScreen2k17Strings {
    let isRussian: Bool
    private let languageCode: String

    /// What VoiceOver says for the bar's back button, the avatar, the title (its hint), the input bar's microphone, the
    /// reply panel's cancel.
    let back: String
    let profileAccessibility: String
    let titleHint: String
    let microphone: String
    let cancelReply: String

    /// The input bar's placeholder.
    let placeholder: String

    /// The status under the name: the person is typing (or recording, choosing a sticker…), is online; the connection's
    /// state while the account is not online (in place of the status, as Telegram's chat has it).
    let typing: String
    let online: String
    let waitingForNetwork: String
    let connecting: String
    let updating: String

    /// The title's menu, as the reference's: the chat's attachments («Вложения»), its notifications off or on, a group's
    /// settings («Беседа»; VoiceOver says it for the group's avatar too), the history's clearing.
    let showAttachments: String
    let mute: String
    let unmute: String
    let groupSettings: String
    let clearHistory: String
    /// What VoiceOver says for a channel's avatar: its page (2к17's wall).
    let channelInfo: String
    /// VoiceOver's word for the struck-through speaker after a muted group's title.
    let mutedAccessibility: String

    /// A group's line in place of the input bar when the account cannot write there: it left the group, it was removed,
    /// or the group does not let it write.
    let composerLeft: String
    let composerRemoved: String
    let composerRestricted: String
    /// A channel's line when the account may not post there (the bar's other cases have buttons).
    let composerRestrictedChannel: String
    /// A forum's closed topic, where the account may not write.
    let composerTopicClosed: String

    /// The blue button in the input bar's place: a public group or channel the account is not in («Вступить в беседу»,
    /// «Подписаться»); a channel it follows without the right to post, its notifications off or on.
    let joinGroup: String
    let joinChannel: String
    let channelMute: String
    let channelUnmute: String
    /// The toast after asking to join a group or channel whose admins approve the members.
    let joinRequestSent: String

    /// Slow mode's toasts, on a tap on the countdown or a send: when the next message may go (`slowModeWait(time)`,
    /// «0:45»), or that the last one is still being sent.
    private let slowModeWaitFormat: (String) -> String
    let slowModePending: String
    /// What VoiceOver says for the countdown: `slowModeAccessibility(time)`.
    private let slowModeAccessibilityFormat: (String) -> String

    /// A message's sheet.
    let resend: String
    let reply: String
    let forward: String
    let copy: String
    let textCopied: String
    let delete: String
    let cancel: String
    /// The removal's sheet: for the account only, or for the other side too (`deleteForBoth(name)`); in a group, for
    /// every member (`deleteForEveryone`).
    let deleteForMe: String
    private let deleteForBothFormat: (String) -> String
    let deleteForEveryone: String
    /// The history's clearing sheet: the chat cleared for the account (`clearHistory`), for the person too
    /// (`clearHistoryForBoth(name)`), for every member of a group (`clearHistoryForEveryone`).
    private let clearHistoryForBothFormat: (String) -> String
    let clearHistoryForEveryone: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        self.languageCode = languageCode
        if isRussian {
            self.back = "Назад"
            self.profileAccessibility = "Профиль"
            self.titleHint = "Открывает меню"
            self.microphone = "Голосовое сообщение"
            self.cancelReply = "Отменить ответ"
            self.placeholder = "Написать сообщение"
            self.typing = "печатает…"
            self.online = "в сети"
            self.waitingForNetwork = "ожидание сети…"
            self.connecting = "соединение…"
            self.updating = "обновление…"
            self.showAttachments = "Показать вложения"
            self.mute = "Отключить уведомления"
            self.unmute = "Включить уведомления"
            self.groupSettings = "Настройки беседы"
            self.clearHistory = "Очистить историю"
            self.channelInfo = "Информация о канале"
            self.mutedAccessibility = "звук выключен"
            self.composerLeft = "Вы вышли из беседы"
            self.composerRemoved = "Вы исключены из беседы"
            self.composerRestricted = "Вы не можете писать в эту беседу"
            self.composerRestrictedChannel = "Вы не можете писать в этот канал"
            self.composerTopicClosed = "Тема закрыта"
            self.joinGroup = "Вступить в беседу"
            self.joinChannel = "Подписаться"
            self.channelMute = "Выключить уведомления"
            self.channelUnmute = "Включить уведомления"
            self.joinRequestSent = "Заявка отправлена"
            self.slowModeWaitFormat = { time in
                return "Медленный режим: следующее сообщение можно отправить через \(time)"
            }
            self.slowModePending = "Медленный режим: дождитесь, пока отправится предыдущее сообщение"
            self.slowModeAccessibilityFormat = { time in
                return "Медленный режим, осталось \(time)"
            }
            self.resend = "Отправить заново"
            self.reply = "Ответить"
            self.forward = "Переслать"
            self.copy = "Копировать"
            self.textCopied = "Текст скопирован"
            self.delete = "Удалить"
            self.cancel = "Отмена"
            self.deleteForMe = "Удалить для меня"
            self.deleteForBothFormat = { name in
                // «для» takes the genitive: «Удалить для меня и для Кирилла».
                return "Удалить для меня и для \(profileScreen2k17RussianGenitive(name))"
            }
            self.deleteForEveryone = "Удалить для всех"
            self.clearHistoryForBothFormat = { name in
                // «для» takes the genitive, as in the removal's sheet: «Очистить для меня и для Кирилла».
                return "Очистить для меня и для \(profileScreen2k17RussianGenitive(name))"
            }
            self.clearHistoryForEveryone = "Очистить для всех"
        } else {
            self.back = "Back"
            self.profileAccessibility = "Profile"
            self.titleHint = "Opens the menu"
            self.microphone = "Voice message"
            self.cancelReply = "Cancel reply"
            self.placeholder = "Write a message"
            self.typing = "typing…"
            self.online = "online"
            self.waitingForNetwork = "waiting for network…"
            self.connecting = "connecting…"
            self.updating = "updating…"
            self.showAttachments = "Show attachments"
            self.mute = "Mute notifications"
            self.unmute = "Unmute notifications"
            self.groupSettings = "Group settings"
            self.clearHistory = "Clear history"
            self.channelInfo = "Channel info"
            self.mutedAccessibility = "muted"
            self.composerLeft = "You left this group"
            self.composerRemoved = "You were removed from this group"
            self.composerRestricted = "You can't write in this group"
            self.composerRestrictedChannel = "You can't post in this channel"
            self.composerTopicClosed = "This topic is closed"
            self.joinGroup = "Join group"
            self.joinChannel = "Subscribe"
            self.channelMute = "Turn off notifications"
            self.channelUnmute = "Turn on notifications"
            self.joinRequestSent = "Request sent"
            self.slowModeWaitFormat = { time in
                return "Slow mode: you can send your next message in \(time)"
            }
            self.slowModePending = "Slow mode: wait until the previous message is sent"
            self.slowModeAccessibilityFormat = { time in
                return "Slow mode, \(time) left"
            }
            self.resend = "Send again"
            self.reply = "Reply"
            self.forward = "Forward"
            self.copy = "Copy"
            self.textCopied = "Text copied"
            self.delete = "Delete"
            self.cancel = "Cancel"
            self.deleteForMe = "Delete for me"
            self.deleteForBothFormat = { name in
                return "Delete for me and \(name)"
            }
            self.deleteForEveryone = "Delete for everyone"
            self.clearHistoryForBothFormat = { name in
                return "Clear for me and \(name)"
            }
            self.clearHistoryForEveryone = "Clear for everyone"
        }
    }

    /// «Медленный режим: следующее сообщение можно отправить через 0:45».
    func slowModeWait(_ time: String) -> String {
        return self.slowModeWaitFormat(time)
    }

    /// VoiceOver's words for the countdown in the send button's place: «Медленный режим, осталось 0:45».
    func slowModeAccessibility(_ time: String) -> String {
        return self.slowModeAccessibilityFormat(time)
    }

    /// «Удалить для меня и для Кирилла», "Delete for me and Kirill": `name` is the person's short name (their first
    /// name), declined in Russian as a man's or a woman's name ending tells.
    func deleteForBoth(_ name: String) -> String {
        return self.deleteForBothFormat(name)
    }

    /// «Очистить для меня и для Кирилла», "Clear for me and Kirill": `name` is the person's short name, declined as in
    /// `deleteForBoth`.
    func clearHistoryForBoth(_ name: String) -> String {
        return self.clearHistoryForBothFormat(name)
    }

    /// The line under the name and whether the phone glyph follows it (the reference drew it after the status of
    /// someone last seen on the phone app; everyone is, in Telegram: it follows a status with a time, as on the person's
    /// page). While the account is not online, the connection's state; while the person types, «печатает…»; online
    /// (with 2к17's grace, as the Messages tab's dot), «в сети»; else when they were last seen, as on their page
    /// («заходил(а) 15 дек в 03:21», «заходил(а) недавно»).
    func status(presence: EnginePeer.Presence?, isTyping: Bool, networkState: AccountNetworkState, dateFormatter: NotificationsDateFormatter2k17, now: Int32) -> (text: String, showsDevice: Bool) {
        switch networkState {
        case .waitingForNetwork:
            return (self.waitingForNetwork, false)
        case .connecting:
            return (self.connecting, false)
        case .updating:
            return (self.updating, false)
        case .online:
            break
        }
        if isTyping {
            return (self.typing, false)
        }
        if let presence, friendsScreen2k17OnlineUntil(presence, now: now) != nil {
            return (self.online, true)
        }
        let profileStrings = ProfileScreen2k17Strings(languageCode: self.languageCode)
        let text = profileStrings.status(presence: presence, isMyProfile: false, dateFormatter: dateFormatter, now: now)
        var showsDevice = false
        if let presence {
            switch relativeUserPresenceStatus(presence, relativeTo: now) {
            case .online, .lastSeen:
                showsDevice = true
            case .offline, .recently, .lastWeek, .lastMonth:
                showsDevice = false
            }
        }
        return (text, showsDevice)
    }

    /// A group's line under its title: while the account is not online, the connection's state; while members type,
    /// who («Иван печатает…», «Иван и Мария печатают…», «3 человека печатают…»; `typingNames` are their first names,
    /// oldest first; none known: «печатает…»); else how many members it has («8 участников»), or nothing while that is not
    /// known.
    func groupStatus(memberCount: Int?, isTyping: Bool, typingNames: [String], networkState: AccountNetworkState) -> String {
        switch networkState {
        case .waitingForNetwork:
            return self.waitingForNetwork
        case .connecting:
            return self.connecting
        case .updating:
            return self.updating
        case .online:
            break
        }
        if isTyping || !typingNames.isEmpty {
            return self.groupTyping(typingNames)
        }
        if let memberCount {
            return self.members(memberCount)
        }
        return ""
    }

    /// A channel's line under its title: while the account is not online, the connection's state; else how many
    /// subscribers it has («1 234 подписчика»), or nothing while that is not known.
    func channelStatus(subscriberCount: Int?, networkState: AccountNetworkState) -> String {
        switch networkState {
        case .waitingForNetwork:
            return self.waitingForNetwork
        case .connecting:
            return self.connecting
        case .updating:
            return self.updating
        case .online:
            break
        }
        if let subscriberCount {
            return self.subscribers(subscriberCount)
        }
        return ""
    }

    /// A forum topic's line under its title: while the account is not online, the connection's state; while members
    /// type in the topic, who (as a group's); else the forum's title.
    func topicStatus(forumTitle: String, isTyping: Bool, typingNames: [String], networkState: AccountNetworkState) -> String {
        let status = self.groupStatus(memberCount: nil, isTyping: isTyping, typingNames: typingNames, networkState: networkState)
        return status.isEmpty ? forumTitle : status
    }

    /// «8 подписчиков», «2 подписчика», «21 подписчик», «12 345 подписчиков»; "8 subscribers", "1 subscriber".
    func subscribers(_ count: Int) -> String {
        if self.isRussian {
            let word: String
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                word = "подписчик"
            case .few:
                word = "подписчика"
            case .many:
                word = "подписчиков"
            }
            return dialogScreen2k17GroupedNumber(count, separator: "\u{00A0}") + " " + word
        } else {
            return dialogScreen2k17GroupedNumber(count, separator: ",") + (count == 1 ? " subscriber" : " subscribers")
        }
    }

    /// «8 участников», «2 участника», «21 участник», «12 345 участников»; "8 members", "1 member", "12,345 members".
    func members(_ count: Int) -> String {
        if self.isRussian {
            let word: String
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                word = "участник"
            case .few:
                word = "участника"
            case .many:
                word = "участников"
            }
            return dialogScreen2k17GroupedNumber(count, separator: "\u{00A0}") + " " + word
        } else {
            return dialogScreen2k17GroupedNumber(count, separator: ",") + (count == 1 ? " member" : " members")
        }
    }

    /// Who types in a group: one name, two names, or how many people from three on.
    private func groupTyping(_ names: [String]) -> String {
        switch names.count {
        case 0:
            return self.typing
        case 1:
            return self.isRussian ? "\(names[0]) печатает…" : "\(names[0]) is typing…"
        case 2:
            return self.isRussian ? "\(names[0]) и \(names[1]) печатают…" : "\(names[0]) and \(names[1]) are typing…"
        default:
            let count = names.count
            if self.isRussian {
                switch friendsScreen2k17RussianPluralForm(count) {
                case .one:
                    return "\(count) человек печатает…"
                case .few:
                    return "\(count) человека печатают…"
                case .many:
                    return "\(count) человек печатают…"
                }
            } else {
                return "\(count) people are typing…"
            }
        }
    }
}

/// `value` with its digits in threes, `separator` between the groups: "12 345" (a no-break space, as Russian writes it),
/// "12,345".
private func dialogScreen2k17GroupedNumber(_ value: Int, separator: String) -> String {
    let digits = String(value.magnitude)
    var groups: [Substring] = []
    var end = digits.endIndex
    while end > digits.startIndex {
        let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
        groups.insert(digits[start ..< end], at: 0)
        end = start
    }
    return (value < 0 ? "-" : "") + groups.joined(separator: separator)
}
