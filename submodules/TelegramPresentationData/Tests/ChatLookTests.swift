import Foundation
import UIKit
import XCTest
import Postbox
import TelegramCore
import TelegramUIPreferences
import TelegramPresentationData

/// `resolveChatLook`: the chat screen's rule for a chat's theme and wallpaper, which the profile's chat tabs share.
final class ChatLookTests: XCTestCase {
    private let mediaBox = makeTestMediaBox()
    private let baseTheme = makeDefaultPresentationTheme(reference: .dayClassic, serviceBackgroundColor: nil)

    private func inputs(
        bubbleMode: Bool = true,
        chatThemes: [TelegramTheme] = [],
        chatTheme: ChatTheme? = nil,
        chatWallpaper: TelegramWallpaper? = nil,
        isAccountPeer: Bool = false,
        forcesBubbleFreeMode: Bool = false,
        forcedWallpaper: TelegramWallpaper? = nil
    ) -> ChatLookInputs {
        let corners = PresentationChatBubbleCorners(mainRadius: 16.0, auxiliaryRadius: 8.0, mergeBubbleCorners: true, bubbleMode: bubbleMode)
        return ChatLookInputs(
            base: ChatLook(theme: self.baseTheme, wallpaper: .color(0xffffff), bubbleCorners: corners),
            autoNightModeTriggered: false,
            themeSettings: PresentationThemeSettings.defaultSettings,
            chatThemes: chatThemes,
            chatTheme: chatTheme,
            chatWallpaper: chatWallpaper,
            chatThemePreview: nil,
            darkAppearancePreview: nil,
            isAccountPeer: isAccountPeer,
            forcesBubbleFreeMode: forcesBubbleFreeMode,
            forcedTheme: nil,
            forcedWallpaper: forcedWallpaper
        )
    }

    private var homeTheme: TelegramTheme {
        return TelegramTheme(id: 1, accessHash: 0, slug: "home", emoticon: "🏠", title: "Home", file: nil, settings: [TelegramThemeSettings(baseTheme: .classic, accentColor: 0xff0000, outgoingAccentColor: nil, messageColors: [0x00ff00], animateMessageColors: false, wallpaper: .color(0x0000ff))], isCreator: false, isDefault: false, installCount: nil)
    }

    // OldGram: a chat's own wallpaper and chat theme are ignored, so every chat keeps the app's look. Upstream they
    // replaced it.
    func testTheChatsWallpaperIsIgnored() {
        let resolution = resolveChatLook(self.inputs(chatWallpaper: .color(0x123456)), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: ChatLookCache())
        XCTAssertEqual(resolution.look.wallpaper, .color(0xffffff))
        XCTAssertTrue(resolution.look.theme === self.baseTheme)
        XCTAssertNil(resolution.chatTheme)
    }

    // OldGram: was testAnEmojiChatThemeBringsItsThemeAndWallpaper.
    func testAnEmojiChatThemeIsIgnored() {
        let resolution = resolveChatLook(self.inputs(chatThemes: [self.homeTheme], chatTheme: .emoticon("🏠")), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: ChatLookCache())
        XCTAssertNil(resolution.chatTheme)
        XCTAssertTrue(resolution.look.theme === self.baseTheme)
        XCTAssertEqual(resolution.look.wallpaper, .color(0xffffff))
    }

    // OldGram: new: an emoji wallpaper (a chat theme set as the chat's wallpaper) brings neither its theme nor its
    // wallpaper.
    func testAnEmojiWallpaperIsIgnored() {
        let resolution = resolveChatLook(self.inputs(chatThemes: [self.homeTheme], chatWallpaper: .emoticon("🏠")), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: ChatLookCache())
        XCTAssertTrue(resolution.look.theme === self.baseTheme)
        XCTAssertEqual(resolution.look.wallpaper, .color(0xffffff))
    }

    func testTheAccountPeerHasNoChatTheme() {
        let resolution = resolveChatLook(self.inputs(chatThemes: [self.homeTheme], chatTheme: .emoticon("🏠"), isAccountPeer: true), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: ChatLookCache())
        XCTAssertTrue(resolution.look.theme === self.baseTheme)
        XCTAssertNil(resolution.chatTheme)
    }

    func testWithoutBubblesTheChatsWallpaperGivesWayToThePage() {
        let resolution = resolveChatLook(self.inputs(bubbleMode: false, chatWallpaper: .color(0x123456)), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: ChatLookCache())
        XCTAssertEqual(resolution.look.wallpaper, bubblelessChatWallpaper(theme: resolution.look.theme))
    }

    func testAForcedWallpaperWinsOverTheChatsAndThePage() {
        let resolution = resolveChatLook(self.inputs(bubbleMode: false, chatWallpaper: .color(0x123456), forcedWallpaper: .color(0xabcdef)), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: ChatLookCache())
        XCTAssertEqual(resolution.look.wallpaper, .color(0xabcdef))
    }

    func testAChatForcedIntoTheBubbleFreeModeKeepsOneThemePerSettings() {
        let cache = ChatLookCache()
        let first = resolveChatLook(self.inputs(forcesBubbleFreeMode: true), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: cache)
        let second = resolveChatLook(self.inputs(forcesBubbleFreeMode: true), resources: ChatLookThemeResources(mediaBox: self.mediaBox), cache: cache)
        XCTAssertFalse(first.look.bubbleCorners.bubbleMode)
        XCTAssertTrue(second.look.theme === first.look.theme)
    }

    func testOnlyTheBotIsForcedIntoTheBubbleFreeMode() {
        XCTAssertTrue(chatForcesBubbleFreeMode(peerId: EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(8597026276))))
        XCTAssertFalse(chatForcesBubbleFreeMode(peerId: EnginePeer.Id(namespace: Namespaces.Peer.CloudUser, id: EnginePeer.Id.Id._internalFromInt64Value(1))))
        XCTAssertFalse(chatForcesBubbleFreeMode(peerId: nil))
    }
}
