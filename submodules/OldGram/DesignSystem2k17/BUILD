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
    ],
    visibility = [
        # Only TelegramUI may depend on a design system (and the system's own modules, if it is split
        # later), so that 2к17 and 2к14 can never use each other's code.
        "//submodules/TelegramUI:__pkg__",
        "//submodules/OldGram/DesignSystem2k17:__subpackages__",
    ],
)
