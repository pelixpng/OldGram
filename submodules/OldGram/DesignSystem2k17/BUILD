load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# OldGram: the 2к17 design system: its tokens, components and screens. It shares nothing with 2к14.
swift_library(
    name = "DesignSystem2k17",
    module_name = "DesignSystem2k17",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/Display:Display",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/AccountContext:AccountContext",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/UIKitRuntimeUtils:UIKitRuntimeUtils",
        "//submodules/TabBarUI:TabBarUI",
        "//submodules/OldGram/DesignSystemCore:OldGramDesignSystemCore",
        # OldGram: the More tab (MoreScreen2k17): the account's peer, its avatar and its name.
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/AvatarNode:AvatarNode",
        "//submodules/LocalizedPeerData:LocalizedPeerData",
        # OldGram: the Notifications tab (Screens/Notifications): the stories' and the replies' previews, Telegram's
        # descriptions of a reply's media, and the stand-in avatar of a reply known only by its author's name.
        "//submodules/DirectMediaImageCache:DirectMediaImageCache",
        "//submodules/TelegramStringFormatting:TelegramStringFormatting",
        "//submodules/PersistentStringHash:PersistentStringHash",
        # OldGram: the Friends screen (Screens/Friends): Telegram's name sort order setting (PresentationPersonNameOrder).
        "//submodules/TelegramUIPreferences:TelegramUIPreferences",
        # OldGram: the News tab (Screens/News): Telegram's story viewer, opened at a peer's stories from the stories row.
        "//submodules/TelegramUI/Components/Stories/StoryContainerScreen:StoryContainerScreen",
        # OldGram: the Messages tab's chat folders (Screens/Messages): Telegram's folder predicate and folder unread counts
        # (chatListFilterItems, oldGramMessagesTabFolderPredicate).
        "//submodules/ChatListUI:ChatListUI",
        # OldGram: the settings (Screens/Settings): Telegram's settings screens the rows open (notifications, privacy,
        # blocked users, power saving, proxy, two-step verification, phone number, username, log out, and text size and
        # message corners through its settings links), the other accounts, the alert and spinner of its help rows, its
        # FAQ and privacy policy pages, the phone number's format.
        "//submodules/SettingsUI:SettingsUI",
        "//submodules/AccountUtils:AccountUtils",
        "//submodules/PresentationDataUtils:PresentationDataUtils",
        "//submodules/OverlayStatusController:OverlayStatusController",
        "//submodules/InstantPageCache:InstantPageCache",
        "//submodules/PhoneNumberFormat:PhoneNumberFormat",
        # OldGram: what the settings offer in place of Telegram's own settings and its Appearance screen
        # (Screens/Settings): the name's colours, Recent Calls, Telegram Passport, the wallet's availability and
        # balance, the app icons' pictures and the iPad check of its ⌘+Enter switch, and the settings' mini apps and
        # their icons.
        "//submodules/TelegramUI/Components/Settings/PeerNameColorScreen:PeerNameColorScreen",
        "//submodules/CallListUI:CallListUI",
        "//submodules/PassportUI:PassportUI",
        "//submodules/WalletContext:WalletContext",
        "//submodules/AppBundle:AppBundle",
        "//submodules/Utils/DeviceModel:DeviceModel",
        "//submodules/WebUI:WebUI",
        "//submodules/AttachmentUI:AttachmentUI",
        "//submodules/PhotoResources:PhotoResources",
        # OldGram: the News feed of channel posts (Screens/News): a post's text with its entities, and the album's
        # photo grid.
        "//submodules/TextFormat:TextFormat",
        "//submodules/MosaicLayout:MosaicLayout",
        # OldGram: the page of a person (Screens/Profile): Telegram's profile photo gallery and its cached photo list,
        # the account's story archive (the wall's archive row), and the toasts ("Ссылка скопирована").
        "//submodules/PeerAvatarGalleryUI:PeerAvatarGalleryUI",
        "//submodules/TelegramUI/Components/PeerInfo/PeerInfoStoryGridScreen:PeerInfoStoryGridScreen",
        "//submodules/UndoUI:UndoUI",
        # OldGram: the person's gifts (Screens/Profile/ProfileGiftsScreen2k17): a gift's animated sticker, and
        # Telegram's screen of a gift.
        "//submodules/AnimatedStickerNode:AnimatedStickerNode",
        "//submodules/TelegramAnimatedStickerNode:TelegramAnimatedStickerNode",
        "//submodules/TelegramUI/Components/Gifts/GiftViewScreen:GiftViewScreen",
        # OldGram: the page of a channel (Screens/Channel): Telegram's list of the channel's join requests, which its
        # admins' blue row opens.
        "//submodules/InviteLinksUI:InviteLinksUI",
        # OldGram: the 2к17 dialog (Screens/Dialog): stickers, voice waveforms and their playback status, map snapshots.
        "//submodules/StickerResources:StickerResources",
        "//submodules/AudioWaveform:AudioWaveform",
        "//submodules/FileMediaResourceStatus:FileMediaResourceStatus",
        "//submodules/MediaPlayer:UniversalMediaPlayer",
        "//submodules/LocationResources:LocationResources",
    ],
    visibility = [
        # Only TelegramUI may depend on a design system (and the system's own modules, if it is split
        # later), so that 2к17 and 2к14 can never use each other's code.
        "//submodules/TelegramUI:__pkg__",
        "//submodules/OldGram/DesignSystem2k17:__subpackages__",
    ],
)
