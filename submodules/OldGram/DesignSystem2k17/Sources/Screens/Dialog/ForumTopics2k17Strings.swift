import Foundation
import TelegramCore

// OldGram: the texts of the 2к17 list of a forum's topics (ForumTopics2k17Screen): its bar, its title's menu, its join
// bar and its toasts, in Russian and English, as the other 2к17 screens' are: Telegram's language packs know nothing
// about these words. The reference app of 2018 had no forums; the words follow its «беседа» («8 участников»,
// «Настройки беседы»). The rows' own words (a draft's label, the typing line) are the Messages tab's
// (MessagesScreen2k17Strings); the topics' titles, the descriptions of media and service messages are Telegram's.
struct ForumTopics2k17Strings {
    private let isRussian: Bool

    /// What VoiceOver says for the bar's back button, the title (its hint), the avatar.
    let back: String
    let titleHint: String
    /// The title's menu: the forum's 2к17 settings («Беседа»). VoiceOver says it for the forum's avatar too.
    let groupSettings: String

    /// The status under the title while the account is not online, as Telegram's chat has it.
    let waitingForNetwork: String
    let connecting: String
    let updating: String

    /// The text of a forum with no topic the account can see.
    let noTopics: String
    /// What VoiceOver says among a topic's parts: closed, muted, pinned, the account's last message not read yet, the last
    /// message not sent.
    let closed: String
    let muted: String
    let pinned: String
    let outgoingUnread: String
    let failed: String

    /// The bar at the bottom while the account is not in the forum, and its toasts: the request sent to a forum whose
    /// admins approve members, a join that failed.
    let join: String
    let joinRequestSent: String
    let joinFailed: String
    let tooManyChannels: String

    /// `languageCode` is PresentationStrings.baseLanguageCode: Russian when it starts with "ru", English otherwise.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.back = "Назад"
            self.titleHint = "Открывает меню"
            self.groupSettings = "Настройки беседы"
            self.waitingForNetwork = "ожидание сети…"
            self.connecting = "соединение…"
            self.updating = "обновление…"
            self.noTopics = "В этой беседе пока нет тем"
            self.closed = "тема закрыта"
            self.muted = "звук выключен"
            self.pinned = "закреплена"
            self.outgoingUnread = "не прочитано"
            self.failed = "не отправлено"
            self.join = "Вступить в беседу"
            self.joinRequestSent = "Заявка отправлена"
            self.joinFailed = "Не удалось вступить в беседу"
            self.tooManyChannels = "Вы состоите в слишком большом числе групп и каналов"
        } else {
            self.back = "Back"
            self.titleHint = "Opens the menu"
            self.groupSettings = "Group settings"
            self.waitingForNetwork = "waiting for network…"
            self.connecting = "connecting…"
            self.updating = "updating…"
            self.noTopics = "This group has no topics yet"
            self.closed = "topic closed"
            self.muted = "muted"
            self.pinned = "pinned"
            self.outgoingUnread = "not read yet"
            self.failed = "not sent"
            self.join = "Join group"
            self.joinRequestSent = "Request sent"
            self.joinFailed = "Could not join the group"
            self.tooManyChannels = "You are in too many groups and channels"
        }
    }

    /// «8 участников», «38 403 участника» (участник / участника / участников; digits in threes with a no-break space),
    /// "8 members", "38,403 members".
    func members(_ count: Int) -> String {
        if self.isRussian {
            let number = forumTopics2k17GroupedNumber(count, separator: "\u{00A0}")
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                return "\(number) участник"
            case .few:
                return "\(number) участника"
            case .many:
                return "\(number) участников"
            }
        } else {
            let number = forumTopics2k17GroupedNumber(count, separator: ",")
            return count == 1 ? "1 member" : "\(number) members"
        }
    }

    /// The line under the forum's title: while the account is not online, the connection's state; else how many members
    /// the forum has, or nothing while that is not known.
    func status(memberCount: Int?, networkState: AccountNetworkState) -> String {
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
        if let memberCount {
            return self.members(memberCount)
        }
        return ""
    }
}

/// `value` with its digits in threes, `separator` between the groups: "38 403", "38,403".
private func forumTopics2k17GroupedNumber(_ value: Int, separator: String) -> String {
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
