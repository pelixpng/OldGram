load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# OldGram: the 2к14 design system: its tokens, components and screens. It shares nothing with 2к17.
swift_library(
    name = "DesignSystem2k14",
    module_name = "DesignSystem2k14",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/Display:Display",
        "//submodules/AccountContext:AccountContext",
        "//submodules/OldGram/DesignSystemCore:OldGramDesignSystemCore",
        # OldGram: the entry's makePeerProfile takes the person as an EnginePeer.
        "//submodules/TelegramCore:TelegramCore",
    ],
    visibility = [
        # Only TelegramUI may depend on a design system (and the system's own modules, if it is split
        # later), so that 2к14 and 2к17 can never use each other's code.
        "//submodules/TelegramUI:__pkg__",
        "//submodules/OldGram/DesignSystem2k14:__subpackages__",
    ],
)
