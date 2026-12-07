load("@rules_cc//cc:objc_library.bzl", "objc_library")

load(
    "@build_configuration//:variables.bzl",
    "telegram_api_id",
    "telegram_api_hash",
    "telegram_is_internal_build",
    "telegram_is_appstore_build",
    "telegram_appstore_id",
    "telegram_app_specific_url_scheme",
    "telegram_enable_icloud",
    "telegram_enable_siri",
    "telegram_bundle_id",
    "telegram_enable_app_store_purchases",
)

# OldGram: Apple Pay needs the merchant IDs that only the official bundle is entitled to (`apple_pay_merchants` in
# Telegram/BUILD), so any other bundle id builds without it.
telegram_is_apple_pay_enabled = telegram_bundle_id == "ph.telegra.Telegraph"

objc_library(
    name = "BuildConfig",
    module_name = "BuildConfig",
    enable_modules = True,
    srcs = glob([
        "Sources/*.m",
    ]),
    copts = [
        "-Werror",
        "-DAPP_CONFIG_API_ID={}".format(telegram_api_id),
        "-DAPP_CONFIG_API_HASH=\\\"{}\\\"".format(telegram_api_hash),
        "-DAPP_CONFIG_IS_INTERNAL_BUILD={}".format(telegram_is_internal_build),
        "-DAPP_CONFIG_IS_APPSTORE_BUILD={}".format(telegram_is_appstore_build),
        "-DAPP_CONFIG_APPSTORE_ID={}".format(telegram_appstore_id),
        "-DAPP_SPECIFIC_URL_SCHEME=\\\"{}\\\"".format(telegram_app_specific_url_scheme),
        "-DAPP_CONFIG_IS_ICLOUD_ENABLED={}".format("true" if telegram_enable_icloud else "false"),
        "-DAPP_CONFIG_IS_SIRI_ENABLED={}".format("true" if telegram_enable_siri else "false"),
        "-DAPP_CONFIG_ARE_APP_STORE_PURCHASES_ENABLED={}".format("true" if telegram_enable_app_store_purchases else "false"),
        "-DAPP_CONFIG_IS_APPLE_PAY_ENABLED={}".format("true" if telegram_is_apple_pay_enabled else "false"),
    ],
    hdrs = glob([
        "PublicHeaders/**/*.h",
    ]),
    includes = [
        "PublicHeaders",
    ],
    deps = [
    ],
    visibility = ["//visibility:public"],
)
