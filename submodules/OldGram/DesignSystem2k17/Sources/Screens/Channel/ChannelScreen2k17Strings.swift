import Foundation

// OldGram: the 2к17 channel page's own texts (ChannelScreen2k17, its header and its details screen ChannelDetailsScreen2k17),
// in Russian and English, as the other 2к17 screens' are (Telegram's language packs know nothing about them): the
// reference app's words for a public page («Сообщение», «Подписаться», «Вы подписаны», «подписчиков», «Смотреть»,
// «Описание»), its abbreviated counters («814,5K»), the captions of Telegram's kinds of attachment the reference did
// not count («файлов», «ссылок», «голосовых», «GIF», «опросов»), and the words for what Telegram has in place of the
// reference's: the category line («Открытый канал»), the blue row («Отложенные записи», «Предложить новость») and the
// subscription's sheet.
struct ChannelScreen2k17Strings {
    let isRussian: Bool

    /// What VoiceOver says for the bar's back and "•••" buttons and the header's (i).
    let back: String
    let more: String
    let info: String

    /// The category line under the name, where the reference had a community's category: the channel has a username (a
    /// public link), or not.
    let publicChannel: String
    let privateChannel: String

    /// The header's buttons: «Сообщение», then «Подписаться» (not subscribed) or «Вы подписаны».
    let message: String
    let subscribe: String
    /// A private channel that refused the join: it takes members by invite links.
    let privateChannelJoinFailed: String
    let subscribed: String

    /// The compose row of an account that may post (the reference's «ЗАПИСЬ» with its pencil, as on the account's own
    /// page of a person; its word there too).
    let compose: String

    /// The stories block's second line, and what VoiceOver says for its blue dot.
    let watchStories: String
    let newStories: String

    /// The blue row under the header block: an admin's scheduled posts.
    let scheduledPosts: String

    /// The subscription's sheet and the bar's menu: notifications, the archive (the 2к17 News lists the main chat list's
    /// channels, its «Архив» the archive's), leaving.
    let mute: String
    let unmute: String
    let hideFromNews: String
    let showInNews: String
    let unsubscribe: String

    /// The bar's menu.
    let copyLink: String
    let linkCopied: String
    let share: String
    let qrCode: String
    let report: String
    let telegramProfile: String
    let cancel: String

    /// The details screen's titles: the description, an admin's invite link.
    let detailsDescription: String
    let detailsInviteLink: String

    /// Where the wall would be for a channel the account cannot see (the reference's «Это закрытая группа»).
    let privateChannelNotice: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.back = "Назад"
            self.more = "Ещё"
            self.info = "Подробная информация"
            self.publicChannel = "Открытый канал"
            self.privateChannel = "Закрытый канал"
            self.message = "Сообщение"
            self.subscribe = "Подписаться"
            self.privateChannelJoinFailed = "Это закрытый канал: подписаться можно только по ссылке-приглашению."
            self.subscribed = "Вы подписаны"
            self.compose = "ЗАПИСЬ"
            self.watchStories = "Смотреть"
            self.newStories = "есть новые"
            self.scheduledPosts = "Отложенные записи"
            self.mute = "Отключить уведомления"
            self.unmute = "Включить уведомления"
            self.hideFromNews = "Не показывать в новостях"
            self.showInNews = "Показывать в новостях"
            self.unsubscribe = "Отписаться"
            self.copyLink = "Скопировать ссылку"
            self.linkCopied = "Ссылка скопирована"
            self.share = "Поделиться"
            self.qrCode = "QR-код"
            self.report = "Пожаловаться"
            self.telegramProfile = "Профиль Telegram"
            self.cancel = "Отмена"
            self.detailsDescription = "Описание"
            self.detailsInviteLink = "Пригласительная ссылка"
            self.privateChannelNotice = "Это закрытый канал"
        } else {
            self.back = "Back"
            self.more = "More"
            self.info = "Details"
            self.publicChannel = "Public channel"
            self.privateChannel = "Private channel"
            self.message = "Message"
            self.subscribe = "Subscribe"
            self.privateChannelJoinFailed = "This is a private channel: you can only join it with an invite link."
            self.subscribed = "Subscribed"
            self.compose = "POST"
            self.watchStories = "Watch"
            self.newStories = "new"
            self.scheduledPosts = "Scheduled posts"
            self.mute = "Mute notifications"
            self.unmute = "Unmute notifications"
            self.hideFromNews = "Hide from News"
            self.showInNews = "Show in News"
            self.unsubscribe = "Unsubscribe"
            self.copyLink = "Copy link"
            self.linkCopied = "Link copied"
            self.share = "Share"
            self.qrCode = "QR code"
            self.report = "Report"
            self.telegramProfile = "Telegram profile"
            self.cancel = "Cancel"
            self.detailsDescription = "Description"
            self.detailsInviteLink = "Invite link"
            self.privateChannelNotice = "This channel is private"
        }
    }

    /// The Russian noun form for `count` ("1 подписчик", "2 подписчика", "5 подписчиков") or the English one.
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

    /// The reference's header numbers: under 1000 as they are; then thousands or millions truncated to tenths, the ",0"
    /// dropped ("1K", "1,2K", "814,5K", "1M", "2,3M"; English with a "."). Unlike the person page's (whole thousands
    /// from 10K), a community's subscribers kept their tenth: «814,5K подписчиков».
    func counterNumber(_ count: Int) -> String {
        let count = max(0, count)
        if count < 1000 {
            return "\(count)"
        }
        let separator = self.isRussian ? "," : "."
        let tenths: Int
        let suffix: String
        if count < 1000000 {
            tenths = count / 100
            suffix = "K"
        } else {
            tenths = count / 100000
            suffix = "M"
        }
        if tenths % 10 == 0 {
            return "\(tenths / 10)\(suffix)"
        }
        return "\(tenths / 10)\(separator)\(tenths % 10)\(suffix)"
    }

    /// A counter's caption under its number. The noun agrees with `count` under 1000; an abbreviated number («814,5K»)
    /// takes the "many" form, as the reference wrote it («814,5K подписчиков», not «подписчика»).
    func counterCaption(_ kind: ChannelCounter2k17Kind, count: Int) -> String {
        // The form for the number as written: an abbreviated one reads as "many".
        let formCount = count < 1000 ? count : 5
        switch kind {
        case .subscribers:
            return self.plural(formCount, one: "подписчик", few: "подписчика", many: "подписчиков", englishOne: "subscriber", englishMany: "subscribers")
        case .discussion:
            return self.isRussian ? "в обсуждении" : "in discussion"
        case .photos:
            return self.isRussian ? "фото" : (formCount == 1 ? "photo" : "photos")
        case .videos:
            return self.isRussian ? "видео" : (formCount == 1 ? "video" : "videos")
        case .audios:
            return self.isRussian ? "аудио" : "audio"
        case .files:
            return self.plural(formCount, one: "файл", few: "файла", many: "файлов", englishOne: "file", englishMany: "files")
        case .links:
            return self.plural(formCount, one: "ссылка", few: "ссылки", many: "ссылок", englishOne: "link", englishMany: "links")
        case .voice:
            // Voice and round video messages: «1 голосовое», «2 голосовых», «5 голосовых».
            return self.plural(formCount, one: "голосовое", few: "голосовых", many: "голосовых", englishOne: "voice", englishMany: "voice")
        case .gifs:
            return self.isRussian ? "GIF" : (formCount == 1 ? "GIF" : "GIFs")
        case .polls:
            return self.plural(formCount, one: "опрос", few: "опроса", many: "опросов", englishOne: "poll", englishMany: "polls")
        case .gifts:
            return self.plural(formCount, one: "подарок", few: "подарка", many: "подарков", englishOne: "gift", englishMany: "gifts")
        }
    }

    // MARK: - Stories, the blue row, the sheet

    /// The stories block's title: «1 история», «2 истории», «5 историй»; "1 story", "2 stories".
    func storiesTitle(count: Int) -> String {
        return "\(count) " + self.plural(count, one: "история", few: "истории", many: "историй", englishOne: "story", englishMany: "stories")
    }

    /// The blue row of an admin whose channel has pending join requests: «1 заявка на вступление», «3 заявки на
    /// вступление», «5 заявок на вступление»; "1 join request", "3 join requests".
    func joinRequests(count: Int) -> String {
        return "\(count) " + self.plural(count, one: "заявка на вступление", few: "заявки на вступление", many: "заявок на вступление", englishOne: "join request", englishMany: "join requests")
    }

    /// The question before «Отписаться» leaves the channel: «Отписаться от канала «Наука и техника»?»; "Unsubscribe from
    /// “Science”?".
    func unsubscribeConfirmation(channelTitle: String) -> String {
        if self.isRussian {
            return "Отписаться от канала «\(channelTitle)»?"
        }
        return "Unsubscribe from “\(channelTitle)”?"
    }
}
