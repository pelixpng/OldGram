import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore

public enum ChatListControllerLocation: Equatable {
    case chatList(groupId: EngineChatList.Group)
    case forum(peerId: EnginePeer.Id)
    case savedMessagesChats(peerId: EnginePeer.Id)
}

public protocol ChatListController: ViewController {
    var context: AccountContext { get }
    var location: ChatListControllerLocation { get }
    var lockViewFrame: CGRect? { get }
    
    /// Set by a host that opens the list's threads itself (the chat side list). Called with the parent peer and thread a
    /// tap resolved to; returning true consumes the tap.
    var interceptPeerSelection: ((EnginePeer.Id, Int64?, EngineMessage.Id?) -> Bool)? { get set }
    
    var isSearchActive: Bool { get }
    func activateSearch(filter: ChatListSearchFilter, query: String?)
    func deactivateSearch(animated: Bool)
    func activateCompose()
    func maybeAskForPeerChatRemoval(peer: EngineRenderedPeer, joined: Bool, deleteGloballyIfPossible: Bool, completion: @escaping (Bool) -> Void, removed: @escaping () -> Void)
    
    func playSignUpCompletedAnimation()
    
    func navigateToFolder(folderId: Int32, completion: @escaping () -> Void)
    
    func openStories(peerId: EnginePeer.Id)
    func openStoriesFromNotification(peerId: EnginePeer.Id, storyId: Int32)
    
    func resetForumStackIfOpen()
    
    func activateEdit()
    func openEmojiStatusSetup()

    // What code outside the chat list reaches the screen for (the stack searches, the story upload, the chat side
    // list): every chat list screen offers it, so either one is found wherever the other is.

    /// A context-menu preview of the list, not a screen in the navigation stack.
    var previewing: Bool { get }
    /// The location shown: an inline forum's while one is open beside the root list, else `location`.
    var effectiveLocation: ChatListControllerLocation { get }
    /// The forum list open inline beside the root list, or nil.
    var inlineChatListLocation: ChatListControllerLocation? { get }
    func setInlineChatList(location: ChatListControllerLocation?, animated: Bool)
    /// Opens search in the list's own location (a forum's message search).
    func activateSearch(query: String?)

    var hasPendingStories: Signal<Bool, NoError> { get }
    func storyCameraTransitionOut() -> (Stories.PendingTarget?, Bool) -> StoryCameraTransitionOut?
    func scrollToStories(peerId: EnginePeer.Id?)

    /// The list is a chat's side list (`ChatControllerSideList`).
    var isSideList: Bool { get }
    var listContentsReady: Signal<Bool, NoError> { get }
    var sideListMoreAction: ((UIView, ContextGesture?) -> Void)? { get set }
    var subChatRemovalConfirmed: ((EnginePeer.Id, Int64) -> Void)? { get set }
    var subChatRemovalUndone: ((EnginePeer.Id, Int64) -> Void)? { get set }

    /// OldGram: the list leaves out channels (a `TelegramChannel` whose info is `.broadcast`, what a chat folder's
    /// "Channels" type means) and the Replies chat (the service user @replies, `PeerId.isReplies`), which the 2к17
    /// design system's Notifications tab shows instead. They are filtered by the database so that paging, holes and
    /// scrolling work as usual: users, other bots, groups, supergroups and forums stay, pinned chats keep their place
    /// (a pinned channel or Replies chat leaves; only a channel pinned in a folder stays) and the archive row stays (its
    /// preview without them). The archive the list opens leaves them out too, and the list's tab badge does not count
    /// them. Search still finds them, and a notification or a link still opens them. Off by default, with the list
    /// exactly as upstream; switching it reloads the list from its top, also once the list is on screen. Set by the 2к17
    /// design system on the root chat list it keeps behind its Messages tab, whose badge the tab shows and whose archive
    /// and story openings the root still uses. The name is older than the Replies chat's part in it.
    var oldGramHidesChannels: Bool { get set }
}

public protocol CommunityViewScreen: ViewController {
    
}
