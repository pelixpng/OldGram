import Foundation
import TelegramPresentationData

// OldGram: the texts of the 2к17 «Запись» screen (PostScreen2k17: a channel post and its comments) and of its rows and
// input bar (PostComments2k17Views), in Russian and English, as the other 2к17 screens' are: Telegram's language packs
// know nothing about these words. They are the reference app's (ru.lproj/Localizable.strings) where it had them, its
// 2019 threads' for the threads.
struct PostScreen2k17Strings {
    let isRussian: Bool

    /// The bar's title.
    let title: String
    /// The placeholder of the input bar's field and of a thread's field.
    let placeholder: String
    /// After a comment's date: answer it.
    let reply: String
    /// While a comment is being sent and when it could not be, in place of its date.
    let sending: String
    let notSent: String
    /// What VoiceOver says for a row's heart, a failed comment's mark, the bar's buttons.
    let likeAccessibility: String
    let resendAccessibility: String
    let attach: String
    let emoji: String
    let send: String
    let cancelReply: String

    /// The input bar's row above the field: «от своего имени» (the account), «от Книжный клуб»; «ответ Александру».
    let from: String
    let ownName: String
    let replyPrefix: String
    /// The bar of a discussion that only its members may write in; of one that takes join requests.
    let join: String
    let joinRequest: String
    /// The bar of a discussion the account may not write in, when the reason is not known.
    let restricted: String
    /// The field's placeholder in slow mode: when the next comment may be sent.
    let slowmode: (String) -> String

    /// The «Автор комментария» sheet (send-as): its title and the account's own entry.
    let sendAsTitle: String
    let sendAsSelf: String

    /// A comment's sheet.
    let like: String
    let unlike: String
    let copy: String
    let textCopied: String
    let deleteComment: String
    let report: String
    let cancel: String
    /// The screen's «•••» sheet.
    let copyLink: String
    let linkCopied: String
    let goToChannel: String

    /// The list's ends: no comments yet; the thread could not be read (and the retry under it); the post has no
    /// discussion any more.
    let noComments: String
    let loadFailed: String
    let retry: String
    let notAvailable: String

    /// `languageCode` is PresentationStrings.baseLanguageCode.
    init(languageCode: String) {
        let isRussian = languageCode.lowercased().hasPrefix("ru")
        self.isRussian = isRussian
        if isRussian {
            self.title = "Запись"
            self.placeholder = "Комментарий"
            self.reply = "Ответить"
            self.sending = "отправляется…"
            self.notSent = "не отправлен"
            self.likeAccessibility = "Мне нравится"
            self.resendAccessibility = "Отправить ещё раз"
            self.attach = "Прикрепить"
            self.emoji = "Смайлы"
            self.send = "Отправить"
            self.cancelReply = "Отменить ответ"
            self.from = "от"
            self.ownName = "своего имени"
            self.replyPrefix = "ответ"
            self.join = "Вступить"
            self.joinRequest = "Подать заявку"
            self.restricted = "Вы не можете комментировать"
            self.slowmode = { time in
                return "Медленный режим: \(time)"
            }
            self.sendAsTitle = "Автор комментария"
            self.sendAsSelf = "Вы"
            self.like = "Мне нравится"
            self.unlike = "Больше не нравится"
            self.copy = "Скопировать"
            self.textCopied = "Текст скопирован"
            self.deleteComment = "Удалить комментарий"
            self.report = "Пожаловаться"
            self.cancel = "Отмена"
            self.copyLink = "Скопировать ссылку"
            self.linkCopied = "Ссылка скопирована"
            self.goToChannel = "Перейти в канал"
            self.noComments = "Комментариев пока нет"
            self.loadFailed = "Не удалось загрузить комментарии"
            self.retry = "Повторить"
            self.notAvailable = "Комментарии недоступны"
        } else {
            self.title = "Post"
            self.placeholder = "Comment"
            self.reply = "Reply"
            self.sending = "sending…"
            self.notSent = "not sent"
            self.likeAccessibility = "Like"
            self.resendAccessibility = "Send again"
            self.attach = "Attach"
            self.emoji = "Emoji"
            self.send = "Send"
            self.cancelReply = "Cancel reply"
            self.from = "as"
            self.ownName = "yourself"
            self.replyPrefix = "reply"
            self.join = "Join"
            self.joinRequest = "Request to join"
            self.restricted = "You can't comment here"
            self.slowmode = { time in
                return "Slow mode: \(time)"
            }
            self.sendAsTitle = "Comment as"
            self.sendAsSelf = "You"
            self.like = "Like"
            self.unlike = "Unlike"
            self.copy = "Copy"
            self.textCopied = "Text copied"
            self.deleteComment = "Delete comment"
            self.report = "Report"
            self.cancel = "Cancel"
            self.copyLink = "Copy link"
            self.linkCopied = "Link copied"
            self.goToChannel = "Go to channel"
            self.noComments = "No comments yet"
            self.loadFailed = "Couldn't load the comments"
            self.retry = "Try again"
            self.notAvailable = "Comments are not available"
        }
    }

    /// «Показать 8 ответов» under a thread's first answer: `count` answers more.
    func showReplies(_ count: Int) -> String {
        if self.isRussian {
            let noun: String
            switch friendsScreen2k17RussianPluralForm(count) {
            case .one:
                noun = "ответ"
            case .few:
                noun = "ответа"
            case .many:
                noun = "ответов"
            }
            return "Показать \(count) \(noun)"
        } else {
            return count == 1 ? "Show 1 reply" : "Show \(count) replies"
        }
    }

    /// «Показать ещё 17 из 27 комментариев» over the first thread, in its parts: the numbers are drawn in Medium. The
    /// reference's `detail_more_show` and `countX_comment_gen`: «из 21 комментария», «из 27 комментариев».
    func showOlder(hidden: Int, total: Int) -> [(text: String, isNumber: Bool)] {
        if self.isRussian {
            let noun: String
            switch friendsScreen2k17RussianPluralForm(total) {
            case .one:
                noun = "комментария"
            case .few, .many:
                noun = "комментариев"
            }
            return [("Показать ещё ", false), ("\(hidden)", true), (" из ", false), ("\(total)", true), (" \(noun)", false)]
        } else {
            return [("Show ", false), ("\(hidden)", true), (" more of ", false), ("\(total)", true), (total == 1 ? " comment" : " comments", false)]
        }
    }

    /// Whom a comment answers, after its author's name in grey («Максим Илюкович Александру») and after «ответ» in the
    /// input bar: in Russian a person's first name in the dative (postScreen2k17RussianDative), a community's title as
    /// it is; in English "to" and the name. `name` is the answered author's first name or title (compactDisplayTitle).
    func replyTarget(_ name: String, isCommunity: Bool) -> String {
        if self.isRussian {
            return isCommunity ? name : postScreen2k17RussianDative(name)
        } else {
            return "to \(name)"
        }
    }

    /// A comment's date line at `timestamp`, seen at `now`, as the reference wrote it: «только что» under a minute,
    /// «минуту назад», «две минуты назад» (words up to four, as the reference's website; «5 минут назад» in digits from
    /// five, as the design), «час назад», «два часа назад», «три часа назад», then NotificationsDateFormatter2k17's
    /// «сегодня в 14:20», «вчера в 16:33», «15 дек в 21:13».
    func date(timestamp: Int32, presentationData: PresentationData, now: Date) -> String {
        let age = now.timeIntervalSince1970 - TimeInterval(timestamp)
        if age >= -60.0 && age < 60.0 {
            return self.isRussian ? "только что" : "just now"
        }
        if age >= 60.0 && age < 3600.0 {
            let minutes = Int(age / 60.0)
            if self.isRussian {
                switch minutes {
                case 1:
                    return "минуту назад"
                case 2:
                    return "две минуты назад"
                case 3:
                    return "три минуты назад"
                case 4:
                    return "четыре минуты назад"
                default:
                    let noun: String
                    switch friendsScreen2k17RussianPluralForm(minutes) {
                    case .one:
                        noun = "минуту"
                    case .few:
                        noun = "минуты"
                    case .many:
                        noun = "минут"
                    }
                    return "\(minutes) \(noun) назад"
                }
            } else {
                return minutes == 1 ? "a minute ago" : "\(minutes) minutes ago"
            }
        }
        if age >= 3600.0 && age < 4.0 * 3600.0 {
            let hours = Int(age / 3600.0)
            if self.isRussian {
                switch hours {
                case 1:
                    return "час назад"
                case 2:
                    return "два часа назад"
                default:
                    return "три часа назад"
                }
            } else {
                return hours == 1 ? "an hour ago" : "\(hours) hours ago"
            }
        }
        return NotificationsDateFormatter2k17(languageCode: presentationData.strings.baseLanguageCode, timeFormat: presentationData.dateTimeFormat.timeFormat).string(timestamp: timestamp, now: now)
    }

    /// Slow mode's wait: "0:42", "4:05", "1:02:03".
    func slowmodeTime(_ seconds: Int32) -> String {
        let seconds = max(0, Int(seconds))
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
}

/// A Russian first name in the dative, as the reference wrote the one a comment answers («ответил Александру»,
/// `first_name_dat`): "Александр" → "Александру", "Евгений" → "Евгению", "Игорь" → "Игорю", "Илья" → "Илье",
/// "Ольга" → "Ольге", "Анна" → "Анне", "Мария" → "Марии". Telegram does not know a person's gender, so a name ending in
/// a consonant or in "ь" is taken for a man's (but "Любовь" → "Любови"). A name that is not written in Cyrillic, is
/// more than one word (a title), or ends in a letter Russian names do not decline on (Отто, Мари) is left as it is, as
/// is a name already in the dative, so that the dative of a dative is the same name.
func postScreen2k17RussianDative(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespaces)
    guard let last = trimmed.last, trimmed.count > 1 else {
        return name
    }
    if trimmed.contains(where: { $0.isWhitespace }) {
        return name
    }
    let isCyrillic = trimmed.unicodeScalars.contains(where: { (0x0400 ... 0x04FF).contains($0.value) })
    guard isCyrillic else {
        return name
    }
    if trimmed.lowercased() == "любовь" {
        return String(trimmed.dropLast(2)) + (last.isUppercase ? "ВИ" : "ви")
    }
    let lower = Character(last.lowercased())
    let isUpper = last.isUppercase
    func ending(_ value: String) -> String {
        return isUpper ? value.uppercased() : value
    }
    let stem = String(trimmed.dropLast())
    let before = stem.last.map { Character($0.lowercased()) }
    let consonants: Set<Character> = ["б", "в", "г", "д", "ж", "з", "к", "л", "м", "н", "п", "р", "с", "т", "ф", "х", "ц", "ч", "ш", "щ"]
    switch lower {
    case "й", "ь":
        return stem + ending("ю")
    case "а":
        return stem + ending("е")
    case "я":
        // Мария → Марии, but Илья → Илье, Таня → Тане.
        if before == "и" {
            return stem + ending("и")
        }
        return stem + ending("е")
    default:
        if consonants.contains(lower) {
            return trimmed + ending("у")
        }
        return name
    }
}
