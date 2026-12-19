import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import StoryContainerScreen

// OldGram: Telegram's story viewer for a column of the News tab's stories row (NewsScreen2k17), paging through that row
// only, in its order. Telegram's content of the viewer (StoryContentContextImpl) reads one of its two lists of story
// subscriptions, the hidden ones or the others, puts the order it is given first and then goes on to the rest of that
// list. Neither fits a row of the News tab: the news' row leaves out the peers whose chats are archived, which are in
// the list it reads, and the archive's row mixes both lists. So the row is cut into runs of peers from one list, each
// run read by Telegram's content in the run's order with the rest of its list cut off, and the viewer goes from the end
// of one run to the start of the next (and back) as from one peer to the next.

/// The viewer's content for a stories row: Telegram's for each run of the row (the one on screen and the ones next to
/// it), joined. Main thread only.
final class NewsStoriesViewerContent2k17: StoryContentContext {
    /// A run of the row: peers from one of Telegram's lists, in the row's order.
    private struct Run {
        let isHidden: Bool
        let peerIds: [EnginePeer.Id]
        let peerIdSet: Set<EnginePeer.Id>
    }

    /// Telegram's content of a run, and its last state.
    private final class RunContent {
        let content: StoryContentContextImpl
        var state: StoryContentContextState?
        let disposable = MetaDisposable()

        init(content: StoryContentContextImpl) {
            self.content = content
        }

        deinit {
            self.disposable.dispose()
        }
    }

    private let context: AccountContext
    private let runs: [Run]
    /// The peer pressed, and its run.
    private let focusedPeerId: EnginePeer.Id
    private let focusedRunIndex: Int
    /// The run on screen.
    private var currentIndex: Int
    /// The contents of the run on screen and of the runs next to it.
    private var contents: [Int: RunContent] = [:]

    private(set) var stateValue: StoryContentContextState?
    private let statePromise = Promise<StoryContentContextState>()
    private let updatedPromise = Promise<Void>()

    var state: Signal<StoryContentContextState, NoError> {
        return self.statePromise.get()
    }

    var updated: Signal<Void, NoError> {
        return self.updatedPromise.get()
    }

    /// `stories` is the row (the columns after the camera), `focusedPeerId` the column pressed. When that column has an
    /// unseen story, only the columns with unseen stories are paged through, as Telegram's viewer does from an unseen one.
    init(context: AccountContext, stories: [NewsStory2k17], focusedPeerId: EnginePeer.Id) {
        self.context = context
        self.focusedPeerId = focusedPeerId

        var row = stories
        if let focused = stories.first(where: { $0.peer.id == focusedPeerId }), focused.hasUnseen {
            row = stories.filter { $0.hasUnseen }
        }
        var runs: [Run] = []
        var peerIds: [EnginePeer.Id] = []
        var isHidden = row.first?.isHidden ?? false
        for story in row {
            if story.isHidden != isHidden && !peerIds.isEmpty {
                runs.append(Run(isHidden: isHidden, peerIds: peerIds, peerIdSet: Set(peerIds)))
                peerIds = []
            }
            isHidden = story.isHidden
            peerIds.append(story.peer.id)
        }
        if !peerIds.isEmpty || runs.isEmpty {
            // A row without the column pressed (it changed meanwhile) still opens the peer, alone.
            if peerIds.isEmpty {
                peerIds = [focusedPeerId]
            }
            runs.append(Run(isHidden: isHidden, peerIds: peerIds, peerIdSet: Set(peerIds)))
        }
        self.runs = runs
        let focusedRunIndex = runs.firstIndex(where: { $0.peerIdSet.contains(focusedPeerId) }) ?? 0
        self.focusedRunIndex = focusedRunIndex
        self.currentIndex = focusedRunIndex

        self.updateContents()
    }

    /// Telegram's contents for the run on screen and the runs next to it; the others go. A run is read from the peer
    /// pressed in its run, from its last peer before the run on screen and from its first one after it.
    private func updateContents() {
        let range = max(0, self.currentIndex - 1) ... min(self.runs.count - 1, self.currentIndex + 1)
        for index in Array(self.contents.keys) where !range.contains(index) {
            self.contents.removeValue(forKey: index)
        }
        for index in range where self.contents[index] == nil {
            let run = self.runs[index]
            let focusedPeerId: EnginePeer.Id?
            if index < self.currentIndex {
                focusedPeerId = run.peerIds.last
            } else if index > self.currentIndex {
                focusedPeerId = run.peerIds.first
            } else if index == self.focusedRunIndex {
                focusedPeerId = self.focusedPeerId
            } else {
                focusedPeerId = run.peerIds.first
            }
            let runContent = RunContent(content: StoryContentContextImpl(context: self.context, isHidden: run.isHidden, focusedPeerId: focusedPeerId, singlePeer: false, fixedOrder: run.peerIds))
            self.contents[index] = runContent
            runContent.disposable.set((runContent.content.state
            |> deliverOnMainQueue).start(next: { [weak self, weak runContent] state in
                guard let self, let runContent else {
                    return
                }
                runContent.state = state
                self.publish()
            }))
        }
    }

    /// The state of the run on screen, its ends joined to the runs next to it: before its first peer the previous run's
    /// peer, after its last the next run's, and nothing past the row's ends.
    private func publish() {
        guard let current = self.contents[self.currentIndex], let currentState = current.state else {
            return
        }
        let run = self.runs[self.currentIndex]
        var previousSlice = currentState.previousSlice.flatMap { run.peerIdSet.contains($0.peer.id) ? $0 : nil }
        var nextSlice = currentState.nextSlice.flatMap { run.peerIdSet.contains($0.peer.id) ? $0 : nil }
        if currentState.slice != nil {
            if previousSlice == nil {
                previousSlice = self.contents[self.currentIndex - 1]?.state?.slice
            }
            if nextSlice == nil {
                nextSlice = self.contents[self.currentIndex + 1]?.state?.slice
            }
        }
        let state = StoryContentContextState(slice: currentState.slice, previousSlice: previousSlice, nextSlice: nextSlice)
        self.stateValue = currentState.slice == nil ? nil : state
        self.statePromise.set(.single(state))
        self.updatedPromise.set(.single(Void()))
    }

    func resetSideStates() {
        self.contents[self.currentIndex]?.content.resetSideStates()
    }

    func navigate(navigation: StoryContentContextNavigation) {
        guard let current = self.contents[self.currentIndex] else {
            return
        }
        switch navigation {
        case let .peer(direction):
            let run = self.runs[self.currentIndex]
            let runSlice: StoryContentContextState.FocusedSlice?
            let targetIndex: Int
            switch direction {
            case .previous:
                runSlice = current.state?.previousSlice
                targetIndex = self.currentIndex - 1
            case .next:
                runSlice = current.state?.nextSlice
                targetIndex = self.currentIndex + 1
            }
            if let runSlice, run.peerIdSet.contains(runSlice.peer.id) {
                current.content.navigate(navigation: navigation)
                return
            }
            // The run's end: the run next to it, at the peer it shows.
            guard targetIndex >= 0, targetIndex < self.runs.count, self.contents[targetIndex]?.state?.slice != nil else {
                return
            }
            self.currentIndex = targetIndex
            self.updateContents()
            self.publish()
        case .item:
            current.content.navigate(navigation: navigation)
        }
    }

    func markAsSeen(id: EngineStoryId) {
        self.contents[self.currentIndex]?.content.markAsSeen(id: id)
    }
}

extension NewsScreen2k17 {
    /// Telegram's story viewer at `peerId`'s stories, paging through `stories` (the row on screen), as
    /// StoryContainerScreen.openPeerStoriesCustom opens it for Telegram's chat list: pushed once the first story's media
    /// is in (or after 4 seconds), growing out of `transitionIn` and going back into `transitionOut`'s view. `setProgress`
    /// takes the signal that does it, which is started there.
    static func openRowStories(context: AccountContext, stories: [NewsStory2k17], peerId: EnginePeer.Id, parentController: ViewController, transitionIn: @escaping () -> StoryContainerScreen.TransitionIn?, transitionOut: @escaping (EnginePeer.Id) -> StoryContainerScreen.TransitionOut?, setProgress: (Signal<Never, NoError>) -> Void) {
        let storyContent = NewsStoriesViewerContent2k17(context: context, stories: stories, focusedPeerId: peerId)
        let signal = storyContent.state
        |> take(1)
        |> mapToSignal { state -> Signal<StoryContentContextState, NoError> in
            guard let slice = state.slice else {
                return .single(state)
            }
            let preload = waitUntilStoryMediaPreloaded(context: context, peerId: slice.item.itemPeer?.id ?? slice.peer.id, storyItem: slice.item.storyItem)
            |> timeout(4.0, queue: .mainQueue(), alternate: .complete())
            // The state once the media is in.
            return Signal<StoryContentContextState, NoError> { subscriber in
                return preload.start(completed: {
                    subscriber.putNext(state)
                    subscriber.putCompletion()
                })
            }
        }
        |> deliverOnMainQueue
        |> map { [weak parentController] state -> Void in
            if state.slice == nil {
                return
            }
            let storyContainerScreen = StoryContainerScreen(
                context: context,
                content: storyContent,
                transitionIn: transitionIn(),
                transitionOut: { peerId, _ in
                    return transitionOut(peerId)
                }
            )
            parentController?.push(storyContainerScreen)
        }
        |> ignoreValues
        setProgress(signal)
    }
}
