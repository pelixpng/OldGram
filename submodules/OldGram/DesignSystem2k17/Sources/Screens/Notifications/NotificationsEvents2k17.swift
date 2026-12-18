import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData

// OldGram: the rows of the 2к17 Notifications tab's first segment, "Уведомления" (NotificationsScreen2k17): the
// contacts' birthdays today, then tomorrow (ContactBirthdays2k17, which the More tab may share), then the reactions to
// the account's own stories, newest first (StoryReactions2k17). The reference showed likes and friend requests here;
// Telegram has neither, and these are its nearest. One row per event: the reference grouped several people into one
// row, this does not.

/// `context`'s presentation data as the rows' texts read it (the app's language, the order of first and last names,
/// the date format): a new one only when one of these changes, not on a change of the theme alone.
func notifications2k17TextPresentationData(context: AccountContext) -> Signal<PresentationData, NoError> {
    return context.sharedContext.presentationData
    |> distinctUntilChanged(isEqual: { lhs, rhs in
        return lhs.strings === rhs.strings && lhs.nameDisplayOrder == rhs.nameDisplayOrder && lhs.dateTimeFormat == rhs.dateTimeFormat
    })
}

/// A row of the Notifications segment.
struct NotificationsEvent2k17: Equatable {
    /// What happened.
    enum Kind: Equatable {
        /// The contact's birthday is today (`daysUntil` 0) or tomorrow (1). Its row says which day in its text and has no
        /// date line, but the "Отправить подарок" button (NotificationsScreen2k17); the badge is the birthday's.
        case birthday(daysUntil: Int)
        /// The person reacted to the account's story `storyId`; `timestamp` (seconds since 1970) is when they viewed it,
        /// for the date line (NotificationsDateFormatter2k17.string(timestamp:now:)). The badge is the like's.
        case storyReaction(storyId: Int32, timestamp: Int32)
    }

    /// A row's identity in the list, for keeping its view and its scroll position across updates.
    enum Id: Hashable {
        case birthday(EnginePeer.Id)
        case storyReaction(storyId: Int32, peerId: EnginePeer.Id)
    }

    let kind: Kind
    /// The person: the avatar.
    let peer: EnginePeer
    /// The person's name, in bold before the action (EnginePeer.displayTitle in the app's language and name order).
    let name: String
    /// The preview on the right: the story reacted to; nil for a birthday.
    let thumbnail: NotificationsThumbnail2k17?
    /// What a tap opens (NotificationsOpener2k17): the chat with the contact; the story (or, failing it, the chat with
    /// the person who reacted).
    let target: NotificationsTarget2k17

    var id: Id {
        switch self.kind {
        case .birthday:
            return .birthday(self.peer.id)
        case let .storyReaction(storyId, _):
            return .storyReaction(storyId: storyId, peerId: self.peer.id)
        }
    }
}

/// The Notifications segment's rows, and whether they are still being loaded.
struct NotificationsEventsState2k17: Equatable {
    /// The rows, top to bottom: today's birthdays, tomorrow's, then the reactions newest first.
    let events: [NotificationsEvent2k17]
    /// True until both the birthdays have been read and the stories' reactions loaded once. While it is true an empty
    /// list is not known to be empty (a spinner, or nothing); once it is false, an empty list shows the empty text.
    /// The rows known come meanwhile: the birthdays do not wait for the reactions, which need the network.
    let isLoading: Bool
}

/// The rows for what is known: `birthdays` (nil until read), `reactions`, and `presentationData` for the names.
func notificationsEvents2k17State(birthdays: [ContactBirthday2k17]?, reactions: StoryReactions2k17.State, presentationData: PresentationData) -> NotificationsEventsState2k17 {
    var events: [NotificationsEvent2k17] = []
    // Today's, then tomorrow's, each by name (ContactBirthdays2k17's order).
    for entry in birthdays ?? [] where entry.daysUntil <= 1 {
        events.append(NotificationsEvent2k17(
            kind: .birthday(daysUntil: entry.daysUntil),
            peer: entry.peer,
            name: entry.peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder),
            thumbnail: nil,
            target: .chat(entry.peer)
        ))
    }
    for reaction in reactions.reactions {
        events.append(NotificationsEvent2k17(
            kind: .storyReaction(storyId: reaction.story.id, timestamp: reaction.timestamp),
            peer: reaction.peer,
            name: reaction.peer.displayTitle(strings: presentationData.strings, displayOrder: presentationData.nameDisplayOrder),
            thumbnail: reaction.accountPeerReference.map { peerReference -> NotificationsThumbnail2k17 in
                return .story(peer: peerReference, item: reaction.story)
            },
            target: .story(id: reaction.story.id, fallbackPeer: reaction.peer)
        ))
    }
    return NotificationsEventsState2k17(events: events, isLoading: birthdays == nil || !reactions.isLoaded)
}

/// The Notifications segment's data, for one screen: the birthdays and the reactions to the account's stories. Main
/// thread only.
final class NotificationsEvents2k17 {
    private let context: AccountContext
    private let birthdays: ContactBirthdays2k17
    private let reactions: StoryReactions2k17

    /// `birthdays` may be the More tab's (MoreScreen2k17), so that one read serves both tabs.
    init(context: AccountContext, birthdays: ContactBirthdays2k17) {
        self.context = context
        self.birthdays = birthdays
        self.reactions = StoryReactions2k17(context: context)
    }

    /// The rows and whether they are still being loaded, as they change (also with the app's language and name order).
    /// Delivered on the main queue. Nothing is loaded before the first reload().
    var state: Signal<NotificationsEventsState2k17, NoError> {
        return combineLatest(
            self.birthdays.loadedEntries,
            self.reactions.state,
            notifications2k17TextPresentationData(context: self.context)
        )
        |> map { birthdays, reactions, presentationData -> NotificationsEventsState2k17 in
            return notificationsEvents2k17State(birthdays: birthdays, reactions: reactions, presentationData: presentationData)
        }
        |> distinctUntilChanged
        |> deliverOnMainQueue
    }

    /// Reads the birthdays again (and counts the days from today), and loads the stories' reactions again unless they
    /// were loaded within the last StoryReactions2k17.minimumReloadInterval seconds or are being loaded. For each
    /// appearance of the tab, and the app's return to the foreground while it is shown.
    func reload() {
        self.birthdays.reload()
        self.reactions.reload()
    }
}
