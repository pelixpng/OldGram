import Foundation
import TelegramPresentationData

// OldGram: the texts of the 2к17 dialog's list (DialogList2k17View, DialogBubbles2k17Views) in Russian and English, as
// the other 2к17 screens' are: Telegram's language packs know nothing about these words. They are the reference app's
// where it had them: the day's title «сегодня, 18 декабря», «нет сообщений», a document's «PDF · 1,8 МБ», a GIF's
// «GIF · 600 КБ»; a channel's (which the reference did not show in a dialog) are ours: a post's views «1,2K», its
// comments row «12 комментариев».
struct DialogBubbles2k17Strings {
    let isRussian: Bool

    /// An empty dialog.
    let empty: String
    /// What VoiceOver says for the parts of a bubble, and the names of a file or a music file without one.
    let photo: String
    let video: String
    let gif: String
    let sticker: String
    let voiceMessage: String
    let audio: String
    let unknownArtist: String
    let document: String
    let location: String
    let liveLocation: String
    let article: String
    let link: String
    /// A forwarded message's author that cannot be named.
    let unknownAuthor: String
    /// A message being sent, one that could not be (its mark, which sends it again), one the other side has not read.
    let sending: String
    let notSent: String
    let resend: String
    let unread: String
    /// A forwarded message's header and a reply's quote, for VoiceOver.
    let forwarded: String
    let replyTo: String
    /// A group's new chat photo under its service row, for VoiceOver.
    let chatPhoto: String
    /// A channel post's view count and its signature, for VoiceOver.
    let views: String
    let signature: String
    /// A channel post's comments row when it has none yet.
    let leaveComment: String

    private static let russianMonths: [String] = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября", "ноября", "декабря"]
    private static let englishMonths: [String] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.empty = "нет сообщений"
            self.photo = "Фотография"
            self.video = "Видеозапись"
            self.gif = "GIF"
            self.sticker = "Стикер"
            self.voiceMessage = "Голосовое сообщение"
            self.audio = "Аудиозапись"
            self.unknownArtist = "Неизвестный исполнитель"
            self.document = "Документ"
            self.location = "Карта"
            self.liveLocation = "Трансляция геопозиции"
            self.article = "Статья"
            self.link = "Ссылка"
            self.unknownAuthor = "Неизвестный"
            self.sending = "Отправляется"
            self.notSent = "Не отправлено"
            self.resend = "Отправить заново"
            self.unread = "Не прочитано"
            self.forwarded = "Пересланное сообщение"
            self.replyTo = "В ответ"
            self.chatPhoto = "Фотография беседы"
            self.views = "Просмотры"
            self.signature = "Автор"
            self.leaveComment = "Оставить комментарий"
        } else {
            self.empty = "no messages"
            self.photo = "Photo"
            self.video = "Video"
            self.gif = "GIF"
            self.sticker = "Sticker"
            self.voiceMessage = "Voice message"
            self.audio = "Audio"
            self.unknownArtist = "Unknown artist"
            self.document = "Document"
            self.location = "Map"
            self.liveLocation = "Live location"
            self.article = "Article"
            self.link = "Link"
            self.unknownAuthor = "Unknown"
            self.sending = "Sending"
            self.notSent = "Not sent"
            self.resend = "Send again"
            self.unread = "Unread"
            self.forwarded = "Forwarded message"
            self.replyTo = "In reply to"
            self.chatPhoto = "Group photo"
            self.views = "Views"
            self.signature = "Author"
            self.leaveComment = "Leave a comment"
        }
    }

    /// A day's title for the day starting at `dayStart` (its local midnight), seen at `now`: «сегодня, 18 декабря»,
    /// «вчера, 17 декабря», «15 декабря», «15 декабря 2025» in another year ("today, December 18", "yesterday,
    /// December 17", "December 15", "December 15, 2025").
    func dayTitle(dayStart: Int32, now: Date = Date()) -> String {
        let calendar = Calendar.current
        // The middle of the day, so that a midnight a summer-time change moved is still that day.
        let date = Date(timeIntervalSince1970: TimeInterval(dayStart) + 12.0 * 60.0 * 60.0)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let day = components.day ?? 1
        let monthIndex = max(0, min(11, (components.month ?? 1) - 1))
        let year = components.year ?? 1970
        let isThisYear = year == calendar.component(.year, from: now)

        let dayAndMonth: String
        if self.isRussian {
            dayAndMonth = "\(day) \(DialogBubbles2k17Strings.russianMonths[monthIndex])"
        } else {
            dayAndMonth = "\(DialogBubbles2k17Strings.englishMonths[monthIndex]) \(day)"
        }
        if calendar.isDate(date, inSameDayAs: now) {
            return self.isRussian ? "сегодня, \(dayAndMonth)" : "today, \(dayAndMonth)"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return self.isRussian ? "вчера, \(dayAndMonth)" : "yesterday, \(dayAndMonth)"
        }
        if isThisYear {
            return dayAndMonth
        }
        return self.isRussian ? "\(dayAndMonth) \(year)" : "\(dayAndMonth), \(year)"
    }

    /// A message's time beside its bubble: «10:33» («09:05», two digits, as the reference's), "9:05 PM" in 12-hour
    /// time.
    func time(_ timestamp: Int32, timeFormat: PresentationTimeFormat) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        let minuteString = minute < 10 ? "0\(minute)" : "\(minute)"
        switch timeFormat {
        case .military:
            let hourString = hour < 10 ? "0\(hour)" : "\(hour)"
            return "\(hourString):\(minuteString)"
        case .regular:
            let twelveHour = hour % 12 == 0 ? 12 : hour % 12
            let period = hour < 12 ? "AM" : "PM"
            return "\(twelveHour):\(minuteString) \(period)"
        }
    }

    /// A forwarded message's date in its header: «сегодня в 06:25», «вчера в 22:05», «15 дек в 21:13» (the
    /// Notifications tab's, which the reference shared).
    func forwardDate(_ timestamp: Int32, presentationData: PresentationData, now: Date = Date()) -> String {
        return NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat).string(timestamp: timestamp, now: now)
    }

    /// A file's size as the reference wrote it: «84 КБ», «1,8 МБ», «45,6 МБ» ("84 KB", "1.8 MB").
    func fileSize(_ size: Int64) -> String {
        let separator = self.isRussian ? "," : "."
        let units = self.isRussian ? ["Б", "КБ", "МБ", "ГБ"] : ["B", "KB", "MB", "GB"]
        if size < 1024 {
            return "\(max(0, size)) \(units[0])"
        }
        if size < 1024 * 1024 {
            return "\(size / 1024) \(units[1])"
        }
        let unitIndex = size < 1024 * 1024 * 1024 ? 2 : 3
        let unit = unitIndex == 2 ? Int64(1024 * 1024) : Int64(1024 * 1024 * 1024)
        let tenths = size * 10 / unit
        if tenths % 10 == 0 {
            return "\(tenths / 10) \(units[unitIndex])"
        }
        return "\(tenths / 10)\(separator)\(tenths % 10) \(units[unitIndex])"
    }

    /// A document row's grey line: its extension in capitals and its size, «PDF · 1,8 МБ»; either alone when the other
    /// is not known.
    func documentSubtitle(fileName: String?, size: Int64?) -> String {
        var parts: [String] = []
        if let fileName, let dot = fileName.lastIndex(of: "."), fileName.index(after: dot) < fileName.endIndex {
            let fileExtension = String(fileName[fileName.index(after: dot)...])
            if fileExtension.count <= 8 && !fileExtension.contains(" ") {
                parts.append(fileExtension.uppercased())
            }
        }
        if let size, size > 0 {
            parts.append(self.fileSize(size))
        }
        return parts.joined(separator: " · ")
    }

    /// A GIF's badge: «GIF · 600 КБ», «GIF» when its size is not known.
    func gifBadge(size: Int64?) -> String {
        if let size, size > 0 {
            return "\(self.gif) · \(self.fileSize(size))"
        }
        return self.gif
    }

    /// A duration: "0:47", "3:34", "1:02:03".
    func duration(_ seconds: Int) -> String {
        let seconds = max(0, seconds)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let rest = seconds % 60
        let restString = rest < 10 ? "0\(rest)" : "\(rest)"
        if hours > 0 {
            let minutesString = minutes < 10 ? "0\(minutes)" : "\(minutes)"
            return "\(hours):\(minutesString):\(restString)"
        }
        return "\(minutes):\(restString)"
    }

    /// A count shortened as the News feed's counters: as it is under 1000, then thousands or millions with a tenth
    /// under 100 of them, the ",0" dropped: «999», «1K», «1,2K», «12,3K», «123K», «1,2M» (English with a ".").
    func counter(_ count: Int) -> String {
        let count = max(0, count)
        if count < 1000 {
            return "\(count)"
        }
        let separator = self.isRussian ? "," : "."
        let unit = count < 1000000 ? 1000 : 1000000
        let suffix = count < 1000000 ? "K" : "M"
        if count >= unit * 100 {
            return "\(count / unit)\(suffix)"
        }
        let tenths = count / (unit / 10)
        if tenths % 10 == 0 {
            return "\(tenths / 10)\(suffix)"
        }
        return "\(tenths / 10)\(separator)\(tenths % 10)\(suffix)"
    }

    /// A channel post's comments row: «1 комментарий», «3 комментария», «12 комментариев», «1,2K комментариев» (a
    /// shortened count takes the "many" form), "12 comments"; «Оставить комментарий» while it has none.
    func comments(_ count: Int) -> String {
        if count <= 0 {
            return self.leaveComment
        }
        let number = self.counter(count)
        if self.isRussian {
            let formCount = count < 1000 ? count : 5
            let noun: String
            switch friendsScreen2k17RussianPluralForm(formCount) {
            case .one:
                noun = "комментарий"
            case .few:
                noun = "комментария"
            case .many:
                noun = "комментариев"
            }
            return "\(number) \(noun)"
        }
        return count == 1 ? "1 comment" : "\(number) comments"
    }

    /// A link row's grey line: the page's domain without "www." («example.com»).
    func domain(url: String, displayUrl: String) -> String {
        var host = URL(string: url)?.host ?? displayUrl
        if host.hasPrefix("www.") {
            host = String(host.dropFirst(4))
        }
        if let slash = host.firstIndex(of: "/") {
            host = String(host[..<slash])
        }
        return host
    }
}
