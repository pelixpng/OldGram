import Foundation
import UIKit
import SwiftSignalKit
import TelegramCore
import AccountContext
import LocalizedPeerData

// OldGram: the contacts' birthdays that the 2к17 More tab shows under its sections (MoreScreen2k17) and lists in full
// (BirthdaysScreen2k17), and that the Notifications tab shows for today and tomorrow (NotificationsEvents2k17).
// Telegram knows a contact's birthday from two places: the server's list
// (AccountStateManager.contactBirthdays, from contacts.getBirthdays, which has only the birthdays from yesterday to
// tomorrow) and the contact's cached full info (known for the contacts whose full info was loaded). Both are merged, the
// server's winning. The server's list is followed live; the cached ones are read once at each reload, which the screens
// make as they appear (the first read is a tab's first appearance, not the tab's creation at launch, where it would
// compete with the launch for the database), since a live view of every contact's cached data would be too much for an
// account with thousands of contacts. Nothing is shown before the first reload. The days until each birthday are counted
// from the day of the last update, and counted again on a new day (UIApplication.significantTimeChangeNotification: at
// midnight, and as the app comes back if one passed while it was suspended), with no read: "Today" never stays on
// yesterday's birthday when the app is left on the More tab overnight.

/// A day of the Gregorian calendar: its year, month (1...12) and day of the month.
struct CalendarDay2k17: Equatable {
    let year: Int
    let month: Int
    let day: Int

    /// The day `date` is on in the device's time zone.
    init(date: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: components.year ?? 1970, month: components.month ?? 1, day: components.day ?? 1)
    }

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day before this one.
    var previous: CalendarDay2k17 {
        if self.day > 1 {
            return CalendarDay2k17(year: self.year, month: self.month, day: self.day - 1)
        }
        if self.month > 1 {
            return CalendarDay2k17(year: self.year, month: self.month - 1, day: calendarDay2k17MonthLengths(year: self.year)[self.month - 2])
        }
        return CalendarDay2k17(year: self.year - 1, month: 12, day: 31)
    }
}

/// Whether `year` has a February 29 (the Gregorian rule).
func calendarDay2k17IsLeapYear(_ year: Int) -> Bool {
    return year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

/// The number of days in each month of `year`, January's first.
private func calendarDay2k17MonthLengths(year: Int) -> [Int] {
    return [31, calendarDay2k17IsLeapYear(year) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
}

/// The day of the year of `day` of `month` in `year`, 1 for January 1. It must be a day that `year` has.
private func calendarDay2k17DayOfYear(year: Int, month: Int, day: Int) -> Int {
    return calendarDay2k17MonthLengths(year: year).prefix(month - 1).reduce(0, +) + day
}

/// The month and day that a birthday on `day` of `month` falls on in `year`: its own, but March 1 for February 29 in a
/// year without one.
private func birthday2k17Occurrence(day: Int, month: Int, year: Int) -> (month: Int, day: Int) {
    if month == 2 && day == 29 && !calendarDay2k17IsLeapYear(year) {
        return (3, 1)
    }
    return (month, day)
}

/// The days from `today` to the next birthday on `day` of `month`: 0 when it is today, 1 tomorrow, at most 365. Nil for
/// a day that no year has (a malformed birthday, such as April 31).
///
/// From December 10, 2026: December 10 is 0, December 11 is 1, December 9 is 364; February 29 is March 1, 2027, 81 days
/// on (21 left in December, 31 in January, 28 in February, and 1). From December 31, 2026, January 1 is 1. From
/// February 28, 2028 (a leap year), February 29 is 1; from March 1, 2027, it is 0.
func birthday2k17DaysUntil(day: Int, month: Int, from today: CalendarDay2k17) -> Int? {
    // 2000 is a leap year: every day a birthday can be on, February 29 too.
    guard month >= 1 && month <= 12 && day >= 1 && day <= calendarDay2k17MonthLengths(year: 2000)[month - 1] else {
        return nil
    }
    let todayOfYear = calendarDay2k17DayOfYear(year: today.year, month: today.month, day: today.day)
    let thisYear = birthday2k17Occurrence(day: day, month: month, year: today.year)
    let thisYearOfYear = calendarDay2k17DayOfYear(year: today.year, month: thisYear.month, day: thisYear.day)
    if thisYearOfYear >= todayOfYear {
        return thisYearOfYear - todayOfYear
    }
    // Past for this year: next year's, after the rest of this one.
    let nextYear = birthday2k17Occurrence(day: day, month: month, year: today.year + 1)
    let daysInYear = calendarDay2k17IsLeapYear(today.year) ? 366 : 365
    return daysInYear - todayOfYear + calendarDay2k17DayOfYear(year: today.year + 1, month: nextYear.month, day: nextYear.day)
}

/// A contact's birthday as the screens show it.
struct ContactBirthday2k17: Equatable {
    let peer: EnginePeer
    /// The birthday's day of the month and month (1...12). Its year, if known, is not shown.
    let day: Int
    let month: Int
    /// The days from today to the birthday: 0 today, 1 tomorrow.
    let daysUntil: Int
}

/// The birthdays to show, the nearest first (today's, then tomorrow's, and so on; contacts with the same day by name):
/// every contact of `contacts` with a birthday in `serverBirthdays`, or else in `cachedBirthdays`. A birthday that was
/// yesterday (the server lists those too) is left out: it has just passed, and the next one is a year away.
func contactBirthdays2k17Entries(contacts: [EnginePeer], cachedBirthdays: [EnginePeer.Id: TelegramBirthday], serverBirthdays: [EnginePeer.Id: TelegramBirthday], today: CalendarDay2k17) -> [ContactBirthday2k17] {
    let yesterday = today.previous
    var entries: [ContactBirthday2k17] = []
    for peer in contacts {
        guard let birthday = serverBirthdays[peer.id] ?? cachedBirthdays[peer.id] else {
            continue
        }
        let day = Int(birthday.day)
        let month = Int(birthday.month)
        guard let daysUntil = birthday2k17DaysUntil(day: day, month: month, from: today) else {
            continue
        }
        if birthday2k17DaysUntil(day: day, month: month, from: yesterday) == 0 {
            continue
        }
        entries.append(ContactBirthday2k17(peer: peer, day: day, month: month, daysUntil: daysUntil))
    }
    entries.sort { lhs, rhs in
        if lhs.daysUntil != rhs.daysUntil {
            return lhs.daysUntil < rhs.daysUntil
        }
        let order = lhs.peer.compactDisplayTitle.localizedCaseInsensitiveCompare(rhs.peer.compactDisplayTitle)
        if order != .orderedSame {
            return order == .orderedAscending
        }
        return lhs.peer.id < rhs.peer.id
    }
    return entries
}

/// Whether a contact's birthday may be shown: a person's, not the account's own, a deleted account's or a bot's.
private func contactBirthdays2k17Shows(peer: EnginePeer, accountPeerId: EnginePeer.Id) -> Bool {
    guard case let .user(user) = peer else {
        return false
    }
    return user.id != accountPeerId && !peer.isDeleted && user.botInfo == nil
}

/// The formatter of a birthday's day and month ("15 декабря", "December 15") in the app's language, `languageCode`
/// (PresentationStrings.baseLanguageCode). It formats the dates contactBirthday2k17DateText makes: no time zone of the
/// device's comes into it.
func contactBirthday2k17DateFormatter(languageCode: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: languageCode)
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.setLocalizedDateFormatFromTemplate("dMMMM")
    return formatter
}

/// The line under a contact's name: "Today", "Tomorrow", or the birthday's day and month (`formatter`, made by
/// contactBirthday2k17DateFormatter).
func contactBirthday2k17DateText(_ entry: ContactBirthday2k17, strings: MoreScreen2k17Strings, formatter: DateFormatter) -> String {
    switch entry.daysUntil {
    case 0:
        return strings.today
    case 1:
        return strings.tomorrow
    default:
        var components = DateComponents()
        components.calendar = formatter.calendar
        components.timeZone = formatter.timeZone
        // A leap year, which has every birthday's day, February 29 too.
        components.year = 2000
        components.month = entry.month
        components.day = entry.day
        guard let date = components.date else {
            return ""
        }
        return formatter.string(from: date)
    }
}

/// An account's contacts' birthdays, for the More tab and the list of all of them, which share one, and for the
/// Notifications tab's birthdays (NotificationsEvents2k17), which may share it too (MoreScreen2k17's init that takes one).
/// Main thread only.
final class ContactBirthdays2k17 {
    private let context: AccountContext
    /// The server's birthdays (yesterday to tomorrow), followed live.
    private var serverBirthdays: [EnginePeer.Id: TelegramBirthday] = [:]
    /// The contacts whose birthdays may be shown, and their cached birthdays, as last read; nil until the first read.
    private var contacts: (peers: [EnginePeer], cachedBirthdays: [EnginePeer.Id: TelegramBirthday])?
    private var serverBirthdaysDisposable: Disposable?
    private let contactsDisposable = MetaDisposable()
    /// The observer of a new day, which counts the days again.
    private var significantTimeChangeObserver: NSObjectProtocol?
    private let entriesPromise = ValuePromise<[ContactBirthday2k17]>([], ignoreRepeated: true)
    private let loadedEntriesPromise = ValuePromise<[ContactBirthday2k17]?>(nil, ignoreRepeated: true)

    /// The birthdays to show, the nearest first; empty while none is known.
    var entries: Signal<[ContactBirthday2k17], NoError> {
        return self.entriesPromise.get()
    }

    /// The same birthdays, but nil until the contacts were first read (`entries` gives an empty list then): for a screen
    /// that tells "not read yet" from "none" (the Notifications tab's empty text).
    var loadedEntries: Signal<[ContactBirthday2k17]?, NoError> {
        return self.loadedEntriesPromise.get()
    }

    init(context: AccountContext) {
        self.context = context

        self.serverBirthdaysDisposable = (context.account.stateManager.contactBirthdays
        |> deliverOnMainQueue).start(next: { [weak self] birthdays in
            guard let self else {
                return
            }
            self.serverBirthdays = birthdays
            self.update()
        })
        // The contacts and their cached birthdays are first read at the first reload (a tab's viewWillAppear),
        // not here: the tab is made at launch, and the read decodes every contact's cached full info on the database's
        // queue.

        // A new day moves "Today" and "Tomorrow" on while a screen stays on show: the app left on the More tab past
        // midnight, or suspended over midnight (the notification then comes as the app returns). A change of the time
        // zone or of the clock posts it too.
        self.significantTimeChangeObserver = NotificationCenter.default.addObserver(forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main, using: { [weak self] _ in
            self?.update()
        })
    }

    deinit {
        self.serverBirthdaysDisposable?.dispose()
        self.contactsDisposable.dispose()
        if let significantTimeChangeObserver = self.significantTimeChangeObserver {
            NotificationCenter.default.removeObserver(significantTimeChangeObserver)
        }
    }

    /// Reads the contacts and their cached birthdays (once, with no view kept open, on the database's queue), and counts
    /// the days from today again. A read still running is cancelled.
    func reload() {
        let engine = self.context.engine
        let accountPeerId = self.context.account.peerId
        let signal = engine.data.get(TelegramEngine.EngineData.Item.Contacts.List(includePresences: false))
        |> mapToSignal { contactList -> Signal<([EnginePeer], [EnginePeer.Id: TelegramBirthday]), NoError> in
            let peers = contactList.peers.filter { peer in
                return contactBirthdays2k17Shows(peer: peer, accountPeerId: accountPeerId)
            }
            return engine.data.get(EngineDataMap(peers.map { peer in
                return TelegramEngine.EngineData.Item.Peer.Birthday(id: peer.id)
            }))
            |> map { birthdays -> ([EnginePeer], [EnginePeer.Id: TelegramBirthday]) in
                var cachedBirthdays: [EnginePeer.Id: TelegramBirthday] = [:]
                for (peerId, birthday) in birthdays {
                    if let birthday {
                        cachedBirthdays[peerId] = birthday
                    }
                }
                return (peers, cachedBirthdays)
            }
        }
        self.contactsDisposable.set((signal
        |> deliverOnMainQueue).start(next: { [weak self] peers, cachedBirthdays in
            guard let self else {
                return
            }
            self.contacts = (peers, cachedBirthdays)
            self.update()
        }))
    }

    /// The entries for what is known now, counted from today.
    private func update() {
        guard let contacts = self.contacts else {
            return
        }
        let entries = contactBirthdays2k17Entries(
            contacts: contacts.peers,
            cachedBirthdays: contacts.cachedBirthdays,
            serverBirthdays: self.serverBirthdays,
            today: CalendarDay2k17(date: Date())
        )
        self.entriesPromise.set(entries)
        self.loadedEntriesPromise.set(entries)
    }
}
