load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# OldGram: what the app needs to know about its two design systems (which ones exist, which one the user
# chose, how a system hands over its interface), and nothing that either of them draws.
swift_library(
    name = "OldGramDesignSystemCore",
    module_name = "OldGramDesignSystemCore",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/Display:Display",
        "//submodules/AccountContext:AccountContext",
        # A system's page of a person or a channel (OldGramDesignSystemEntry.makePeerProfile) takes it as an EnginePeer.
        "//submodules/TelegramCore:TelegramCore",
        # A system's root tabs carry its own bar (TabBarControllerCustomBar).
        "//submodules/TabBarUI:TabBarUI",
    ],
    visibility = [
        "//visibility:public",
    ],
)
