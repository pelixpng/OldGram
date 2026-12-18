import Foundation
import TelegramPresentationData

// OldGram: the time or date at the right of a 2к17 dialog's first line (MessagesScreen2k17), as the reference's dialogs
// wrote it in 2017, in the app's language (Russian, English otherwise) and the device's time zone. The time follows
// Telegram's 12- or 24-hour setting and an older date Telegram's order of day and month (PresentationDateTimeFormat).
// Its own words and month abbreviations, not DateFormatter's, which would write "сент.":
//
//   Russian         English
//   14:37           14:37 / 2:37 PM      (today; also a time later today, a clock ahead of the device's)
//   вчера           yesterday
//   12 сен          Sep 12               (this year)
//   12.09.2016      9/12/2016            (another year; English as Telegram's date format: 12/9/2016 day first)

/// Formats the time column of the Messages tab's rows. Pure: everything it reads is given to it, the current time
/// included.
struct MessagesDateFormatter2k17 {
    /// The months' abbreviations, January's first: the reference's Russian ones (genitive, "мая" for May) and English
    /// ones.
    private static let russianMonths: [String] = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    private static let englishMonths: [String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    private let isRussian: Bool
    private let dateTimeFormat: PresentationDateTimeFormat
    private let calendar: Calendar

    /// `languageCode` is PresentationStrings.baseLanguageCode (Russian when it begins with "ru"), `dateTimeFormat`
    /// PresentationData.dateTimeFormat: its time format (.regular is 12-hour time, .military 24-hour time), and, for an
    /// English date of another year, its order of day and month and its separator. `timeZone` is the device's unless a
    /// test gives another.
    init(languageCode: String, dateTimeFormat: PresentationDateTimeFormat, timeZone: TimeZone = TimeZone.current) {
        self.isRussian = languageCode.lowercased().hasPrefix("ru")
        self.dateTimeFormat = dateTimeFormat
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    /// The column's text for a message at `timestamp` (seconds since 1970), seen at `now`: today's by its time,
    /// yesterday's by name, others by day and month, with the year in numbers when it is not `now`'s. A later day (a
    /// clock ahead of the device's) is written with its date.
    func string(timestamp: Int32, now: Date = Date()) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        let components = self.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)

        if self.calendar.isDate(date, inSameDayAs: now) {
            return self.timeString(hour: components.hour ?? 0, minute: components.minute ?? 0)
        }
        if let yesterdayDate = self.calendar.date(byAdding: .day, value: -1, to: now), self.calendar.isDate(date, inSameDayAs: yesterdayDate) {
            return self.isRussian ? "вчера" : "yesterday"
        }

        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        let monthIndex = max(0, min(11, month - 1))
        if year == self.calendar.component(.year, from: now) {
            if self.isRussian {
                return "\(day) \(MessagesDateFormatter2k17.russianMonths[monthIndex])"
            } else {
                return "\(MessagesDateFormatter2k17.englishMonths[monthIndex]) \(day)"
            }
        }

        if self.isRussian {
            // The reference's numeric date: the day and the month in two digits each, whatever Telegram's date format.
            return "\(MessagesDateFormatter2k17.twoDigits(day)).\(MessagesDateFormatter2k17.twoDigits(month)).\(year)"
        }
        let separator = self.dateTimeFormat.dateSeparator
        switch self.dateTimeFormat.dateFormat {
        case .monthFirst:
            return "\(month)\(separator)\(day)\(separator)\(year)"
        case .dayFirst:
            return "\(day)\(separator)\(month)\(separator)\(year)"
        }
    }

    /// "9:27" or "16:22" in 24-hour time, "9:27 AM" or "4:22 PM" in 12-hour time (12 for the hours after midnight and
    /// noon): the hour without a leading zero, as the reference wrote it.
    private func timeString(hour: Int, minute: Int) -> String {
        let minuteString = MessagesDateFormatter2k17.twoDigits(minute)
        switch self.dateTimeFormat.timeFormat {
        case .military:
            return "\(hour):\(minuteString)"
        case .regular:
            let twelveHour = hour % 12 == 0 ? 12 : hour % 12
            let period = hour < 12 ? "AM" : "PM"
            return "\(twelveHour):\(minuteString) \(period)"
        }
    }

    /// `value` with a leading zero below 10: "09".
    private static func twoDigits(_ value: Int) -> String {
        return value < 10 ? "0\(value)" : "\(value)"
    }
}
