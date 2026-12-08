load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# OldGram: the screen, shown once after sign-in, that asks which design system to use. It belongs to
# neither system.
swift_library(
    name = "OldGramDesignSystemPicker",
    module_name = "OldGramDesignSystemPicker",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/Display:Display",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/OldGram/DesignSystemCore:OldGramDesignSystemCore",
    ],
    visibility = [
        "//visibility:public",
    ],
)
