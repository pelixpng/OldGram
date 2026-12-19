import Foundation
import TelegramCore
import TelegramPresentationData
import TelegramStringFormatting

// OldGram: the 2к17 page of a person's own texts (ProfileScreen2k17, ProfileDetailsScreen2k17), in Russian and English,
// as the other 2к17 screens' strings are: the reference's words for its buttons, counters and wall, and the status and
// details lines written as the reference wrote them ("заходил 13 дек в 19:08", "31 год, Санкт-Петербург"). Telegram
// does not know a person's gender, so the status says "заходил(а)". A bot's page says «бот» (or its users) under the
// name, has «Открыть» for its mini app and «Описание» on the details screen.
struct ProfileScreen2k17Strings {
    let isRussian: Bool

    /// What VoiceOver says for the bar's buttons and the header's (i).
    let back: String
    let more: String
    let info: String

    /// The header's buttons.
    let edit: String
    let message: String
    let inFriends: String
    let addToFriends: String
    /// A bot's main mini app.
    let openApp: String

    /// The action row, in capitals.
    let actionPost: String
    let actionPhoto: String
    let actionGift: String

    /// The wall: the archive row of the account's own page, the first pill, and the line
    /// under the last post when there is none.
    let storyArchive: String
    let allPosts: String
    let noPosts: String

    /// The post footer's names (VoiceOver) and a post's menu.
    let like: String
    let share: String
    let views: String
    let copyLink: String
    let linkCopied: String
    let removeFromProfile: String
    let removeFromProfileConfirmation: String

    /// The bar's menu.
    let call: String
    let videoCall: String
    let mute: String
    let unmute: String
    let block: String
    let unblock: String
    let blockConfirmation: String
    /// The block's question on a bot's page.
    let blockBotConfirmation: String
    let qrCode: String
    let telegramProfile: String
    let cancel: String

    /// The friendship button's menu of a contact, and its confirmation.
    let removeFromFriends: String
    let removeFromFriendsConfirmation: String
    let addedToFriends: String

    /// The gifts screen: its title on the account's own page, its line when there is no gift, the block on another
    /// person's, the name of a sender Telegram does not show.
    let myGifts: String
    /// The gifts screen's title for a channel («Подарки канала»): a title is not declined.
    let channelGifts: String
    let noGifts: String
    let sendGift: String
    let unknownSender: String

    /// The details screen: its titles, the contacts' header, the gifts' header when the count is not known.
    let detailsStatus: String
    /// A bot's description, where a person's page has «Статус».
    let detailsDescription: String
    let detailsBirthday: String
    let detailsPhone: String
    let detailsContacts: String
    let detailsGifts: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.back = "Назад"
            self.more = "Ещё"
            self.info = "Подробная информация"
            self.edit = "Редактировать"
            self.message = "Сообщение"
            self.inFriends = "У Вас в друзьях"
            self.addToFriends = "Добавить в друзья"
            self.openApp = "Открыть"
            self.actionPost = "ЗАПИСЬ"
            self.actionPhoto = "ФОТО"
            self.actionGift = "ПОДАРОК"
            self.storyArchive = "Архив историй"
            self.allPosts = "Все записи"
            self.noPosts = "Нет записей"
            self.like = "Мне нравится"
            self.share = "Поделиться"
            self.views = "Просмотры"
            self.copyLink = "Скопировать ссылку"
            self.linkCopied = "Ссылка скопирована"
            self.removeFromProfile = "Убрать из профиля"
            self.removeFromProfileConfirmation = "Запись останется в архиве историй."
            self.call = "Позвонить"
            self.videoCall = "Видеозвонок"
            self.mute = "Отключить уведомления"
            self.unmute = "Включить уведомления"
            self.block = "Заблокировать"
            self.unblock = "Разблокировать"
            self.blockConfirmation = "Пользователь не сможет писать Вам и звонить."
            self.blockBotConfirmation = "Бот не сможет Вам писать."
            self.qrCode = "QR-код"
            self.telegramProfile = "Профиль Telegram"
            self.cancel = "Отмена"
            self.removeFromFriends = "Убрать из друзей"
            self.removeFromFriendsConfirmation = "Контакт будет удалён из Ваших контактов."
            self.addedToFriends = "Добавлен в друзья"
            self.myGifts = "Мои подарки"
            self.channelGifts = "Подарки канала"
            self.noGifts = "Нет подарков"
            self.sendGift = "Отправить подарок"
            self.unknownSender = "Неизвестный отправитель"
            self.detailsStatus = "Статус"
            self.detailsDescription = "Описание"
            self.detailsBirthday = "День рождения"
            self.detailsPhone = "Телефон"
            self.detailsContacts = "КОНТАКТЫ"
            self.detailsGifts = "Подарки"
        } else {
            self.back = "Back"
            self.more = "More"
            self.info = "Details"
            self.edit = "Edit"
            self.message = "Message"
            self.inFriends = "In your friends"
            self.addToFriends = "Add to friends"
            self.openApp = "Open"
            self.actionPost = "POST"
            self.actionPhoto = "PHOTO"
            self.actionGift = "GIFT"
            self.storyArchive = "Story archive"
            self.allPosts = "All posts"
            self.noPosts = "No posts"
            self.like = "Like"
            self.share = "Share"
            self.views = "Views"
            self.copyLink = "Copy link"
            self.linkCopied = "Link copied"
            self.removeFromProfile = "Remove from profile"
            self.removeFromProfileConfirmation = "The post will stay in your story archive."
            self.call = "Call"
            self.videoCall = "Video call"
            self.mute = "Mute notifications"
            self.unmute = "Unmute notifications"
            self.block = "Block"
            self.unblock = "Unblock"
            self.blockConfirmation = "They will not be able to message or call you."
            self.blockBotConfirmation = "The bot will not be able to message you."
            self.qrCode = "QR code"
            self.telegramProfile = "Telegram profile"
            self.cancel = "Cancel"
            self.removeFromFriends = "Remove from friends"
            self.removeFromFriendsConfirmation = "The contact will be deleted from your contacts."
            self.addedToFriends = "Added to friends"
            self.myGifts = "My gifts"
            self.channelGifts = "Channel gifts"
            self.noGifts = "No gifts"
            self.sendGift = "Send a gift"
            self.unknownSender = "Unknown sender"
            self.detailsStatus = "Status"
            self.detailsDescription = "Description"
            self.detailsBirthday = "Birthday"
            self.detailsPhone = "Phone"
            self.detailsContacts = "CONTACTS"
            self.detailsGifts = "Gifts"
        }
    }

    /// `count` with the Russian noun form for it ("1 друг", "2 друга", "5 друзей") or the English one.
    private func plural(_ count: Int, one: String, few: String, many: String, englishOne: String, englishMany: String) -> String {
        if self.isRussian {
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                return one
            case .few:
                return few
            case .many:
                return many
            }
        } else {
            return count == 1 ? englishOne : englishMany
        }
    }

    // MARK: - Counters

    /// A counter's caption under its number.
    func counterCaption(_ kind: ProfileCounter2k17Kind, count: Int) -> String {
        switch kind {
        case .friends:
            return self.plural(count, one: "друг", few: "друга", many: "друзей", englishOne: "friend", englishMany: "friends")
        case .commonGroups:
            return self.plural(count, one: "общая группа", few: "общие группы", many: "общих групп", englishOne: "group in common", englishMany: "groups in common")
        case .photos:
            return self.isRussian ? "фото" : (count == 1 ? "photo" : "photos")
        case .posts:
            return self.plural(count, one: "запись", few: "записи", many: "записей", englishOne: "post", englishMany: "posts")
        case .gifts:
            return self.plural(count, one: "подарок", few: "подарка", many: "подарков", englishOne: "gift", englishMany: "gifts")
        }
    }

    /// A counter's number: the reference wrote thousands as "1,2K" and "15K".
    func counterNumber(_ count: Int) -> String {
        if count < 1000 {
            return "\(count)"
        }
        if count < 10000 {
            let tenths = count / 100
            let separator = self.isRussian ? "," : "."
            if tenths % 10 == 0 {
                return "\(tenths / 10)K"
            }
            return "\(tenths / 10)\(separator)\(tenths % 10)K"
        }
        if count < 1000000 {
            return "\(count / 1000)K"
        }
        return "\(count / 1000000)M"
    }

    // MARK: - Photos, stories, wall

    /// The photos' header: "24 фотографии".
    func photosTitle(count: Int) -> String {
        return "\(count) " + self.plural(count, one: "фотография", few: "фотографии", many: "фотографий", englishOne: "photo", englishMany: "photos")
    }

    /// The stories tile: "9 историй".
    func storiesTitle(count: Int) -> String {
        return "\(count) " + self.plural(count, one: "история", few: "истории", many: "историй", englishOne: "story", englishMany: "stories")
    }

    /// The line under the last post: "3 записи", or "Нет записей".
    func postsCount(_ count: Int) -> String {
        if count <= 0 {
            return self.noPosts
        }
        return "\(count) " + self.counterCaption(.posts, count: count)
    }

    /// The wall's second kind of pill in the reference, "Записи Максим", is not used: the pills are the story albums.

    /// The gifts' header of the details screen: "5 подарков".
    func giftsTitle(count: Int) -> String {
        return "\(count) " + self.counterCaption(.gifts, count: count)
    }

    /// The gifts screen's title for another person: the reference's «Подарки Глеба», the first name in the genitive
    /// ("Gleb's gifts").
    func gifts(ofFirstName firstName: String) -> String {
        if self.isRussian {
            return "Подарки " + profileScreen2k17RussianGenitive(firstName)
        }
        return firstName + "'s gifts"
    }

    /// A video's duration on its picture: "0:15", "12:03", "1:02:03".
    func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, rest)
        }
        return String(format: "%d:%02d", minutes, rest)
    }

    // MARK: - Status and details

    /// The status under the name: "online" for the account itself and for someone online now, otherwise when they were
    /// last seen as the reference wrote it ("заходил(а) сегодня в 11:12", "заходил(а) 13 дек в 19:08"), or Telegram's
    /// vaguer times. Nil presence (not read yet, or a person who hides it entirely) reads as "заходил(а) давно".
    func status(presence: EnginePeer.Presence?, isMyProfile: Bool, dateFormatter: NotificationsDateFormatter2k17, now: Int32) -> String {
        if isMyProfile {
            return "online"
        }
        let lastSeen = self.isRussian ? "заходил(а)" : "last seen"
        guard let presence else {
            return self.isRussian ? "\(lastSeen) давно" : "\(lastSeen) a long time ago"
        }
        switch relativeUserPresenceStatus(presence, relativeTo: now) {
        case .online:
            return "online"
        case let .lastSeen(at):
            return "\(lastSeen) " + dateFormatter.string(timestamp: at, now: Date(timeIntervalSince1970: TimeInterval(now)))
        case .recently:
            return self.isRussian ? "\(lastSeen) недавно" : "\(lastSeen) recently"
        case .lastWeek:
            return self.isRussian ? "\(lastSeen) на этой неделе" : "\(lastSeen) within a week"
        case .lastMonth:
            return self.isRussian ? "\(lastSeen) в этом месяце" : "\(lastSeen) within a month"
        case .offline:
            return self.isRussian ? "\(lastSeen) давно" : "\(lastSeen) a long time ago"
        }
    }

    /// The status under a bot's name, as Telegram's profile has it: how many use it a month («12 345 пользователей»),
    /// or «бот» when Telegram does not say.
    func botStatus(subscriberCount: Int32?) -> String {
        guard let subscriberCount, subscriberCount > 0 else {
            return self.isRussian ? "бот" : "bot"
        }
        let count = Int(subscriberCount)
        let digits = String(count)
        var groups: [Substring] = []
        var end = digits.endIndex
        while end > digits.startIndex {
            let start = digits.index(end, offsetBy: -3, limitedBy: digits.startIndex) ?? digits.startIndex
            groups.insert(digits[start ..< end], at: 0)
            end = start
        }
        let number = groups.joined(separator: self.isRussian ? "\u{00A0}" : ",")
        return number + " " + self.plural(count, one: "пользователь", few: "пользователя", many: "пользователей", englishOne: "user", englishMany: "users")
    }

    /// The person's age: "31 год", "31 years old".
    func age(_ years: Int) -> String {
        if self.isRussian {
            return "\(years) " + self.plural(years, one: "год", few: "года", many: "лет", englishOne: "", englishMany: "")
        }
        return years == 1 ? "1 year old" : "\(years) years old"
    }

    /// The line under the status, the reference's "31 год, Санкт-Петербург": the age (or the birthday without a year),
    /// and the business address or else the username, joined by ", ". Nil when there is none of them.
    func details(birthday: TelegramBirthday?, businessAddress: String?, username: String?) -> String? {
        var parts: [String] = []
        if let birthday {
            if let years = ageForBirthday(birthday) {
                parts.append(self.age(years))
            } else {
                parts.append(self.birthday(birthday))
            }
        }
        if let businessAddress, !businessAddress.isEmpty {
            parts.append(businessAddress)
        } else if let username, !username.isEmpty {
            parts.append("@" + username)
        }
        if parts.isEmpty {
            return nil
        }
        return parts.joined(separator: ", ")
    }

    /// A birthday as the reference's details screen wrote it: "12 февраля 2001 г.", "12 февраля" without a year;
    /// "February 12, 2001".
    func birthday(_ birthday: TelegramBirthday) -> String {
        let monthIndex = max(0, min(11, Int(birthday.month) - 1))
        if self.isRussian {
            let months = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября", "ноября", "декабря"]
            if let year = birthday.year {
                return "\(birthday.day) \(months[monthIndex]) \(year) г."
            }
            return "\(birthday.day) \(months[monthIndex])"
        } else {
            let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
            if let year = birthday.year {
                return "\(months[monthIndex]) \(birthday.day), \(year)"
            }
            return "\(months[monthIndex]) \(birthday.day)"
        }
    }
}

/// A Russian first name in the genitive, as the reference wrote it after «Подарки»: "Глеб" → "Глеба", "Евгений" →
/// "Евгения", "Игорь" → "Игоря", "Анна" → "Анны", "Ольга" → "Ольги", "Мария" → "Марии", "Илья" → "Ильи". Telegram does
/// not know a person's gender, so a name ending in a consonant is taken for a man's. A name that is not written in
/// Cyrillic, or that ends in a letter Russian names do not decline on (Отто, Мари), is left as it is.
func profileScreen2k17RussianGenitive(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespaces)
    guard let last = trimmed.last, trimmed.count > 1 else {
        return name
    }
    let lower = Character(last.lowercased())
    let isCyrillic = trimmed.unicodeScalars.contains(where: { (0x0400 ... 0x04FF).contains($0.value) })
    guard isCyrillic else {
        return name
    }
    let isUpper = last.isUppercase
    func ending(_ value: String) -> String {
        return isUpper ? value.uppercased() : value
    }
    let stem = String(trimmed.dropLast())
    let consonants: Set<Character> = ["б", "в", "г", "д", "ж", "з", "к", "л", "м", "н", "п", "р", "с", "т", "ф", "х", "ц", "ч", "ш", "щ"]
    switch lower {
    case "й", "ь":
        return stem + ending("я")
    case "а":
        // After г, к, х, ж, ч, ш, щ Russian writes и, not ы: Ольга → Ольги, Саша → Саши.
        let before = stem.last.map { Character($0.lowercased()) }
        let soft: Set<Character> = ["г", "к", "х", "ж", "ч", "ш", "щ"]
        if let before, soft.contains(before) {
            return stem + ending("и")
        }
        return stem + ending("ы")
    case "я":
        return stem + ending("и")
    default:
        if consonants.contains(lower) {
            return trimmed + ending("а")
        }
        return name
    }
}
