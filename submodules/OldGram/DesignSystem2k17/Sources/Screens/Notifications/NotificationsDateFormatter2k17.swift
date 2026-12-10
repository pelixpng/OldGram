import Foundation
import TelegramPresentationData

// OldGram: the grey date line under a 2к17 notification or reply (NotificationsScreen2k17), as the reference wrote it in 2017, in
// the app's language (Russian, English otherwise) and the device's time zone, with the time in Telegram's 12- or 24-hour
// setting (PresentationDateTimeFormat.timeFormat). Its own words and month abbreviations, not DateFormatter's, which
// would write "сент." and "26 сент. 2015 г.":
//
//   Russian                    English
//   сегодня в 11:12            today at 11:12
//   вчера в 9:27               yesterday at 9:27
//   26 сен в 16:22             Sep 26 at 16:22             (this year)
//   27 окт 2015 в 16:22        Oct 27, 2015 at 16:22       (another year)
//   сегодня в 4:22 PM          today at 4:22 PM            (12-hour time; 12:05 AM just after midnight)
//
// A birthday has a day, not a time: "сегодня" or "завтра" ("today", "tomorrow"; birthdayString).

/// Formats the date line of the Notifications tab's rows. Pure: everything it reads is given to it, the current time
/// included.
struct NotificationsDateFormatter2k17 {
    /// The months' abbreviations, January's first: the reference's Russian ones (genitive, "мая" for May) and English ones.
    private static let russianMonths: [String] = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    private static let englishMonths: [String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    private let isRussian: Bool
    private let timeFormat: PresentationTimeFormat
    private let calendar: Calendar

    /// `languageCode` is PresentationStrings.baseLanguageCode, `timeFormat` PresentationDateTimeFormat.timeFormat
    /// (.regular is 12-hour time, .military 24-hour time). `timeZone` is the device's unless a test gives another.
    init(languageCode: String, timeFormat: PresentationTimeFormat, timeZone: TimeZone = TimeZone.current) {
        self.isRussian = languageCode.lowercased().hasPrefix("ru")
        self.timeFormat = timeFormat
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    /// The date line of an event at `timestamp` (seconds since 1970), seen at `now`: today's and yesterday's by name,
    /// others by day and month, and the year when it is not `now`'s. A time later today (a clock ahead of the device's)
    /// is today's too; a later day is written with its date.
    func string(timestamp: Int32, now: Date = Date()) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let components = self.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let time = self.timeString(hour: components.hour ?? 0, minute: components.minute ?? 0)
        let at = self.isRussian ? "в" : "at"

        if self.calendar.isDate(date, inSameDayAs: now) {
            let today = self.isRussian ? "сегодня" : "today"
            return "\(today) \(at) \(time)"
        }
        if let yesterdayDate = self.calendar.date(byAdding: .day, value: -1, to: now), self.calendar.isDate(date, inSameDayAs: yesterdayDate) {
            let yesterday = self.isRussian ? "вчера" : "yesterday"
            return "\(yesterday) \(at) \(time)"
        }

        let year = components.year ?? 1970
        let day = components.day ?? 1
        let monthIndex = max(0, min(11, (components.month ?? 1) - 1))
        let isThisYear = year == self.calendar.component(.year, from: now)
        if self.isRussian {
            let month = NotificationsDateFormatter2k17.russianMonths[monthIndex]
            if isThisYear {
                return "\(day) \(month) \(at) \(time)"
            } else {
                return "\(day) \(month) \(year) \(at) \(time)"
            }
        } else {
            let month = NotificationsDateFormatter2k17.englishMonths[monthIndex]
            if isThisYear {
                return "\(month) \(day) \(at) \(time)"
            } else {
                return "\(month) \(day), \(year) \(at) \(time)"
            }
        }
    }

    /// The date line of a birthday `daysUntil` days away: "сегодня" for 0, "завтра" for 1 ("today", "tomorrow"). The
    /// Notifications tab shows no other.
    func birthdayString(daysUntil: Int) -> String {
        if daysUntil <= 0 {
            return self.isRussian ? "сегодня" : "today"
        } else {
            return self.isRussian ? "завтра" : "tomorrow"
        }
    }

    /// "9:27" or "16:22" in 24-hour time, "9:27 AM" or "4:22 PM" in 12-hour time (12 for the hours after midnight and
    /// noon): the hour without a leading zero, as the reference wrote it.
    private func timeString(hour: Int, minute: Int) -> String {
        let minuteString = minute < 10 ? "0\(minute)" : "\(minute)"
        switch self.timeFormat {
        case .military:
            return "\(hour):\(minuteString)"
        case .regular:
            let twelveHour = hour % 12 == 0 ? 12 : hour % 12
            let period = hour < 12 ? "AM" : "PM"
            return "\(twelveHour):\(minuteString) \(period)"
        }
    }
}
