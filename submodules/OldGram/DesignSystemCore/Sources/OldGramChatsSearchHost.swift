import Foundation

// OldGram: how the root reaches the search of a tab that stands in for Telegram's chat list (2к17's Messages,
// `OldGramRootTabs.chatListHostIndex`): Telegram's list cannot search off screen, so the root asks the tab instead.

/// A design system's tab that stands in for Telegram's chat list (`OldGramRootTabs.chatListHostIndex`) and searches the
/// chats itself: the root asks it to search where it would ask Telegram's list (the "Search" quick action, music
/// artist search, `tg://` links).
public protocol OldGramChatsSearchHost: AnyObject {
    /// Shows the tab's search with `query` in its field (nil: an empty field) and the keyboard up.
    func oldGramActivateSearch(query: String?)
}
