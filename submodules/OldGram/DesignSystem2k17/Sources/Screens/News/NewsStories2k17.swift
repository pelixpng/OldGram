import Foundation
import SwiftSignalKit
import TelegramCore
import AccountContext

// OldGram: the stories at the head of the News tab (NewsScreen2k17): the account's own, if it has any up, then the
// stories of the people and channels it follows, in Telegram's order (the unseen first). Hidden (archived) peers' stories
// are not here, as they are not in the reference's row either. The list follows Telegram's story subscriptions as they change: a
// story seen in the viewer loses its ring when the viewer closes.

/// One column of the stories row after the camera.
struct NewsStory2k17: Equatable {
    let peer: EnginePeer
    /// Whether the account's own stories (named «Вы» rather than by the account's name).
    let isAccount: Bool
    /// Whether one of the peer's stories has not been seen: the ring and the blue name.
    let hasUnseen: Bool
}

/// Telegram's story subscriptions for the stories row. Main thread only.
final class NewsStories2k17 {
    /// The columns after the camera, nil before Telegram's first answer.
    private(set) var stories: [NewsStory2k17]?
    /// How many stories the account has up, against Telegram's limit when the camera is pressed.
    private(set) var accountStoryCount: Int = 0
    /// Called on the main thread when `stories` change.
    var updated: (() -> Void)?

    private let accountPeerId: EnginePeer.Id
    private var disposable: Disposable?

    init(context: AccountContext) {
        self.accountPeerId = context.account.peerId
        self.disposable = (context.engine.messages.storySubscriptions(isHidden: false)
        |> deliverOnMainQueue).start(next: { [weak self] subscriptions in
            self?.apply(subscriptions)
        })
    }

    deinit {
        self.disposable?.dispose()
    }

    /// The peers in the row's order, for the story viewer, which goes on from one to the next as the row does.
    var order: [EnginePeer.Id] {
        return (self.stories ?? []).map { $0.peer.id }
    }

    private func apply(_ subscriptions: EngineStorySubscriptions) {
        var stories: [NewsStory2k17] = []
        if let accountItem = subscriptions.accountItem {
            self.accountStoryCount = accountItem.storyCount
            // The account's own column only while it has a story up (or one being posted): the camera is always first.
            if accountItem.storyCount != 0 || accountItem.hasPending {
                stories.append(NewsStory2k17(peer: accountItem.peer, isAccount: true, hasUnseen: false))
            }
        } else {
            self.accountStoryCount = 0
        }
        for item in subscriptions.items {
            if item.peer.id == self.accountPeerId {
                continue
            }
            stories.append(NewsStory2k17(peer: item.peer, isAccount: false, hasUnseen: item.hasUnseen))
        }
        if self.stories != stories {
            self.stories = stories
            self.updated?()
        }
    }
}
