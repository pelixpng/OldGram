import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramPresentationData
import LocalizedPeerData
import SettingsUI
import AccountUtils
import PresentationDataUtils
import InstantPageCache
import OverlayStatusController
import PhoneNumberFormat
import TelegramUIPreferences
import TelegramStringFormatting
import AppBundle
import DeviceModel
import WalletContext
import PeerNameColorScreen
import CallListUI
import PassportUI

// OldGram: the 2к17 settings: the reference app's «Настройки» of March 2018, which the More tab's gear pushes
// (MoreScreen2k17), and the lists it opens, each a SettingsScreen2k17 (SettingsList2k17View). Everything Telegram's
// settings and its Appearance screen offer is in these lists, drawn as the reference's: there is no row for Telegram's
// own settings. A row opens a screen of Telegram's, as its own settings open it (PeerInfoScreenSettingsActions,
// themeSettingsController), pushed on the root's stack over this one; what Telegram's screens changed in place (the app
// icon, the Appearance switches) these lists change themselves. A row Telegram shows only under a condition is shown
// under the same one:
// - «Настройки»: Уведомления (Notifications and Sounds), Учётная запись, Основные, Приватность (Privacy and Security),
//   Чёрный список (Blocked Users), О приложении, Выйти (Telegram's log out options, as a sheet). The reference's
//   «Не беспокоить», «Баланс» and «Подписка на музыку» are left out: Telegram has no global mute for a while, and
//   OldGram sells nothing.
// - «Учётная запись»: the reference's phone number, password and username over Telegram's (Change Number, Two-Step
//   Verification, Username); My Profile, Your Color (the name's and the profile's colours) and Devices; the wallet
//   (when the server offers it) and the TON balance (when there is one); Telegram Passport (when it holds documents);
//   then the other accounts (a tap switches to one) and Add Account. The reference's Email is left out: Telegram's
//   login email is in Privacy and Security.
// - «Основные»: «Оформление» (this screen's own picker of the light and the dark theme), Text Size, Message Corners,
//   Animations (Power Saving, as Telegram's Appearance opens it) and «Иконка приложения» (this screen's own list of the
//   app's icons); Language; Data and Storage, Power Saving (on or off now) and Proxy (when there are proxies); Chat
//   Folders and Recent Calls (2к17 has no Calls tab); «Другое»: Stickers and Emoji and the Appearance screen's switches
//   (Show Next Media on Tap, and Send with ⌘+Enter on an iPad); then the mini apps that ask to be in the settings, with
//   their icons (SettingsMiniApp2k17).
// - «О приложении»: the app's icon and version, then Telegram's support (the reference's «Обратная связь»), FAQ and
//   Features, its privacy policy, and OldGram's source code.
// The rest of Telegram's settings is elsewhere: the name, bio, birthday, photo, personal channel and chat automation in
// the edit mode of My Profile (the «Редактировать» of the reference's page), Saved Messages in Messages («Избранное»),
// the contacts in «Друзья», the QR code in the reference's page menu. Premium, Stars, Business and gifts are not in
// OldGram, nor Premium's emoji status row and the Premium app icons for an account without Premium; Telegram's
// suggestions over its settings (to check the phone number or the password, to set one up) are reminders, not settings,
// and are left out; and Telegram's Apple Watch row never shows, in Telegram either (its settings data has no watch
// app).
// Telegram's settings stay alive behind the More tab (OldGramRootTabs.settingsHostIndex) for the tab's badge and for
// what the root opens on them (the profile's edit mode, the birthday, the avatars), which goes over this screen
// (OldGramRootTabs.settingsHomeController).

/// Which list a SettingsScreen2k17 shows.
enum SettingsPage2k17 {
    /// «Настройки», which the More tab's gear pushes.
    case main
    /// «Учётная запись».
    case account
    /// «Основные».
    case general
    /// «О приложении».
    case about
    /// «Оформление»: the light or the dark theme, which «Основные» opens.
    case appearance
    /// «Иконка приложения»: the app's icons, which «Основные» opens.
    case appIcon
}

/// When the night theme is on, as «Оформление» picks it.
private enum SettingsTheme2k17Mode {
    /// Never: «Светлая».
    case light
    /// Always: «Тёмная».
    case dark
    /// When iOS is dark: «Как в системе», the default.
    case system

    /// The mode the theme settings hold: forced night, no trigger, or else iOS's (OldGram keeps no other trigger).
    init(settings: PresentationThemeSettings) {
        if settings.automaticThemeSwitchSetting.force {
            self = .dark
        } else if case .explicitNone = settings.automaticThemeSwitchSetting.trigger {
            self = .light
        } else {
            self = .system
        }
    }
}

/// «Основные»'s view of the app's shared settings: the text size (iOS's, or the chats' and the lists' sizes), the
/// Appearance switches and the proxies.
private struct SettingsGeneral2k17Settings: Equatable {
    var useSystemFont: Bool
    var chatFontSize: CGFloat
    var listsFontSize: CGFloat
    var media: MediaDisplaySettings
    var chat: ChatSettings
    var proxy: ProxySettings
}

/// OldGram's source code, which «О приложении» opens: this repository on GitHub.
private let settingsScreen2k17SourceCodeUrl = "https://github.com/pelixpng/OldGram"

final class SettingsScreen2k17: ViewController {
    private let context: AccountContext
    private let page: SettingsPage2k17

    private var presentationData: PresentationData
    private var strings: SettingsScreen2k17Strings
    private var presentationDataDisposable: Disposable?
    /// The account's own peer: its phone number and username («Учётная запись»), its Premium («Иконка приложения»).
    private var peer: EnginePeer?
    private var peerDisposable: Disposable?
    /// The other accounts logged in on the device, with their unread counts («Учётная запись»).
    private var otherAccounts: [(context: AccountContext, peer: EnginePeer, unreadCount: Int32)] = []
    private var accountsDisposable: Disposable?
    /// «Учётная запись»: the wallet's balance in nanotons (nil until the wallet is set up), the account's TON balance
    /// (nil until it is read), and whether Telegram Passport holds documents.
    private var walletBalance: Int64?
    private var tonBalance: Int64?
    private var hasPassport = false
    private var accountDataDisposable: Disposable?
    /// «Оформление»: the mode the theme settings hold; nil until they are read.
    private var themeMode: SettingsTheme2k17Mode?
    private var themeSettingsDisposable: Disposable?
    /// «Основные»: the shared settings it shows (nil until they are read), whether power saving is on now (nil until it
    /// is known), and the mini apps that ask to be in the settings with their icons, by the bot's id, as they load.
    private var generalSettings: SettingsGeneral2k17Settings?
    private var isPowerSavingOn: Bool?
    private var miniApps: [AttachMenuBot] = []
    private var miniAppIcons: [EnginePeer.Id: UIImage] = [:]
    private var miniAppIconIds = Set<EnginePeer.Id>()
    private let miniAppIconDisposables = DisposableDict<EnginePeer.Id>()
    private var generalDataDisposable: Disposable?
    /// «Иконка приложения»: the icon picked, by its name; nil for none (the primary icon when no icon is the default).
    private var appIconName: String?
    /// The support chat («Обратная связь») or the tips channel being looked up.
    private let lookupDisposable = MetaDisposable()
    /// Telegram's FAQ page, looked up once the first time it is asked for, as Telegram's settings do.
    private let cachedFaq = Promise<ResolvedUrl?>()
    private var didSetCachedFaq = false

    private var contentView: SettingsScreen2k17ContentView?

    init(context: AccountContext, page: SettingsPage2k17) {
        self.context = context
        self.page = page
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.presentationData = presentationData
        self.strings = SettingsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)

        super.init(navigationBarPresentationData: nil)

        // The bar under the status bar is blue by day and dark at night: the status bar is white in both.
        self.statusBar.statusBarStyle = .White

        // A tap on the status bar.
        self.scrollToTop = { [weak self] in
            self?.contentView?.scrollToTop()
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings || previous.nameDisplayOrder != presentationData.nameDisplayOrder || previous.dateTimeFormat != presentationData.dateTimeFormat {
                self.strings = SettingsScreen2k17Strings(languageCode: presentationData.strings.baseLanguageCode)
                if self.isNodeLoaded {
                    self.displayNode.backgroundColor = moreScreen2k17Colors(theme: presentationData.theme).background
                }
                self.contentView?.update(presentationData: presentationData, title: self.pageTitle(), backTitle: self.strings.back)
                self.updateContent()
            }
        })

        switch page {
        case .main, .about:
            break
        case .appearance:
            self.themeSettingsDisposable = (context.sharedContext.accountManager.sharedData(keys: Set([ApplicationSpecificSharedDataKeys.presentationThemeSettings]))
            |> deliverOnMainQueue).start(next: { [weak self] view in
                guard let self else {
                    return
                }
                let settings = view.entries[ApplicationSpecificSharedDataKeys.presentationThemeSettings]?.get(PresentationThemeSettings.self) ?? PresentationThemeSettings.defaultSettings
                let themeMode = SettingsTheme2k17Mode(settings: settings)
                if self.themeMode != themeMode {
                    self.themeMode = themeMode
                    self.updateContent()
                }
            })
        case .account:
            self.subscribePeer()
            self.accountsDisposable = (activeAccountsAndPeers(context: context)
            |> deliverOnMainQueue).start(next: { [weak self] _, others in
                guard let self else {
                    return
                }
                self.otherAccounts = others.map { item in
                    return (context: item.0, peer: item.1, unreadCount: item.2)
                }
                self.updateContent()
            })
            // As Telegram's settings read them (peerInfoScreenSettingsData): the wallet's balance once it is set up, the
            // TON balance, and Passport's documents from the two-step data.
            let walletBalance: Signal<Int64?, NoError>
            if let walletContext = context.walletContext {
                walletBalance = walletContext.state
                |> map { state -> Int64? in
                    guard case .wallet = state.phase else {
                        return nil
                    }
                    return state.balance.currentValue
                }
                |> distinctUntilChanged
            } else {
                walletBalance = .single(nil)
            }
            let tonBalance: Signal<Int64?, NoError>
            if let tonContext = context.tonContext {
                tonBalance = tonContext.state
                |> map { state -> Int64? in
                    return state?.balance.value
                }
                |> distinctUntilChanged
            } else {
                tonBalance = .single(nil)
            }
            let hasPassport: Signal<Bool, NoError> = context.twoStepAuthData.get()
            |> map { data -> Bool in
                return data?.hasSecretValues ?? false
            }
            |> distinctUntilChanged
            self.accountDataDisposable = (combineLatest(walletBalance, tonBalance, hasPassport)
            |> deliverOnMainQueue).start(next: { [weak self] walletBalance, tonBalance, hasPassport in
                guard let self else {
                    return
                }
                self.walletBalance = walletBalance
                self.tonBalance = tonBalance
                self.hasPassport = hasPassport
                self.updateContent()
            })
        case .general:
            let sharedData = context.sharedContext.accountManager.sharedData(keys: Set([
                ApplicationSpecificSharedDataKeys.presentationThemeSettings,
                ApplicationSpecificSharedDataKeys.mediaDisplaySettings,
                ApplicationSpecificSharedDataKeys.chatSettings,
                SharedDataKeys.proxySettings
            ]))
            |> map { view -> SettingsGeneral2k17Settings in
                let theme = view.entries[ApplicationSpecificSharedDataKeys.presentationThemeSettings]?.get(PresentationThemeSettings.self) ?? PresentationThemeSettings.defaultSettings
                return SettingsGeneral2k17Settings(
                    useSystemFont: theme.useSystemFont,
                    chatFontSize: theme.fontSize.baseDisplaySize,
                    listsFontSize: theme.listsFontSize.baseDisplaySize,
                    media: view.entries[ApplicationSpecificSharedDataKeys.mediaDisplaySettings]?.get(MediaDisplaySettings.self) ?? MediaDisplaySettings.defaultSettings,
                    chat: view.entries[ApplicationSpecificSharedDataKeys.chatSettings]?.get(ChatSettings.self) ?? ChatSettings.defaultSettings,
                    proxy: view.entries[SharedDataKeys.proxySettings]?.get(ProxySettings.self) ?? ProxySettings.defaultSettings
                )
            }
            |> distinctUntilChanged
            // Whether power saving is on now (by its switch, or by the battery's level), as Telegram's settings show it.
            let isPowerSavingOn = context.sharedContext.automaticMediaDownloadSettings
            |> mapToSignal { settings -> Signal<Bool, NoError> in
                return automaticEnergyUsageShouldBeOn(settings: settings)
            }
            |> distinctUntilChanged
            // The mini apps that ask to be in the settings, as Telegram's settings list them.
            let miniApps = context.engine.messages.attachMenuBotsUpdates()
            |> map { bots -> [AttachMenuBot] in
                return bots.filter { $0.flags.contains(.showInSettings) }
            }
            |> distinctUntilChanged
            self.generalDataDisposable = (combineLatest(sharedData, isPowerSavingOn, miniApps)
            |> deliverOnMainQueue).start(next: { [weak self] settings, isPowerSavingOn, miniApps in
                guard let self else {
                    return
                }
                self.generalSettings = settings
                self.isPowerSavingOn = isPowerSavingOn
                self.miniApps = miniApps
                self.updateMiniAppIcons()
                self.updateContent()
            })
            self.appIconName = self.currentAppIconName()
        case .appIcon:
            self.subscribePeer()
            self.appIconName = self.currentAppIconName()
        }
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
        self.peerDisposable?.dispose()
        self.accountsDisposable?.dispose()
        self.accountDataDisposable?.dispose()
        self.themeSettingsDisposable?.dispose()
        self.generalDataDisposable?.dispose()
        self.miniAppIconDisposables.dispose()
        self.lookupDisposable.dispose()
    }

    /// The account's own peer, kept up to date.
    private func subscribePeer() {
        self.peerDisposable = (self.context.engine.data.subscribe(TelegramEngine.EngineData.Item.Peer.Peer(id: self.context.account.peerId))
        |> deliverOnMainQueue).start(next: { [weak self] peer in
            guard let self else {
                return
            }
            self.peer = peer
            self.updateContent()
        })
    }

    override func displayNodeDidLoad() {
        self.displayNode.backgroundColor = moreScreen2k17Colors(theme: self.presentationData.theme).background

        let contentView = SettingsScreen2k17ContentView(presentationData: self.presentationData, title: self.pageTitle(), backTitle: self.strings.back, content: self.makeContent(), backPressed: { [weak self] in
            self?.dismiss()
        })
        self.displayNode.view.addSubview(contentView)
        self.contentView = contentView

        super.displayNodeDidLoad()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // What nothing reports: «Основные» shows the icon picked on «Иконка приложения» when it comes back to it, and
        // «Учётная запись» the wallet as the app's configuration offers it now.
        switch self.page {
        case .general:
            self.appIconName = self.currentAppIconName()
            self.updateContent()
        case .account:
            self.updateContent()
        case .main, .about, .appearance, .appIcon:
            break
        }
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        if let contentView = self.contentView {
            contentView.frame = CGRect(origin: CGPoint(), size: layout.size)
            contentView.update(layout: layout)
        }
    }

    /// The bar's title: the list's name.
    private func pageTitle() -> String {
        switch self.page {
        case .main:
            return self.strings.title
        case .account:
            return self.strings.account
        case .general:
            return self.strings.general
        case .about:
            return self.strings.about
        case .appearance:
            return self.presentationData.strings.Settings_Appearance
        case .appIcon:
            return self.presentationData.strings.Appearance_AppIcon
        }
    }

    private func updateContent() {
        self.contentView?.update(content: self.makeContent())
    }

    // MARK: - The lists

    private func makeContent() -> SettingsList2k17Content {
        switch self.page {
        case .main:
            return self.makeMainContent()
        case .account:
            return self.makeAccountContent()
        case .general:
            return self.makeGeneralContent()
        case .about:
            return self.makeAboutContent()
        case .appearance:
            return self.makeAppearanceContent()
        case .appIcon:
            return self.makeAppIconContent()
        }
    }

    /// «Настройки»: the reference's rows and glyphs, without «Не беспокоить», «Баланс» and «Подписка на музыку».
    private func makeMainContent() -> SettingsList2k17Content {
        let strings = self.strings
        return SettingsList2k17Content(style: .main, about: nil, sections: [
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(icon: .bell, title: strings.notifications, action: { [weak self] in
                    self?.openNotifications()
                })
            ]),
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(icon: .person, title: strings.account, action: { [weak self] in
                    self?.openPage(.account)
                }),
                SettingsList2k17Row(icon: .gear, title: strings.general, action: { [weak self] in
                    self?.openPage(.general)
                }),
                SettingsList2k17Row(icon: .hand, title: strings.privacy, action: { [weak self] in
                    self?.openPrivacy()
                }),
                SettingsList2k17Row(icon: .twoPeople, title: strings.blocked, action: { [weak self] in
                    self?.openBlocked()
                })
            ]),
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(icon: .info, title: strings.about, action: { [weak self] in
                    self?.openPage(.about)
                })
            ]),
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: strings.logOut, kind: .destructive, action: { [weak self] in
                    self?.openLogOut()
                })
            ])
        ])
    }

    /// «Учётная запись»: the phone number, the password and the username; My Profile, Your Color and Devices; the wallet
    /// and the TON balance; Telegram Passport; the accounts.
    private func makeAccountContent() -> SettingsList2k17Content {
        let strings = self.strings
        let telegramStrings = self.presentationData.strings
        let dateTimeFormat = self.presentationData.dateTimeFormat

        var phoneNumber: String?
        var username: String?
        if case let .user(user) = self.peer {
            if let phone = user.phone, !phone.isEmpty {
                phoneNumber = formatPhoneNumber(context: self.context, number: phone)
            }
        }
        if let addressName = self.peer?.addressName, !addressName.isEmpty {
            username = "@" + addressName
        }

        var sections: [SettingsList2k17Section] = [
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: strings.phoneNumber, value: phoneNumber, action: { [weak self] in
                    self?.openChangePhoneNumber()
                }),
                SettingsList2k17Row(title: strings.password, action: { [weak self] in
                    self?.openTwoStepVerification()
                }),
                SettingsList2k17Row(title: strings.username, value: username, action: { [weak self] in
                    self?.openUsername()
                })
            ]),
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: telegramStrings.Settings_MyProfile, action: { [weak self] in
                    self?.openMyProfile()
                }),
                SettingsList2k17Row(title: telegramStrings.Settings_YourColor, action: { [weak self] in
                    self?.openNameColor()
                }),
                SettingsList2k17Row(title: telegramStrings.Settings_Devices, action: { [weak self] in
                    self?.openDevices()
                })
            ])
        ]

        // The wallet, when the server offers it, with its balance from a hundredth of a TON, two decimals at least; and
        // the account's TON balance when there is one: as Telegram's settings show them.
        var moneyRows: [SettingsList2k17Row] = []
        if WalletConfiguration.with(appConfiguration: self.context.currentAppConfiguration.with { $0 }).isAvailable {
            var balanceText: String?
            if let balance = self.walletBalance, balance > 10_000_000 {
                var formattedBalance = formatTonAmountText(balance, dateTimeFormat: dateTimeFormat)
                if let decimalRange = formattedBalance.range(of: dateTimeFormat.decimalSeparator) {
                    let fractionalDigitsCount = formattedBalance[decimalRange.upperBound...].count
                    formattedBalance += String(repeating: "0", count: max(0, 2 - fractionalDigitsCount))
                } else {
                    formattedBalance += dateTimeFormat.decimalSeparator + "00"
                }
                balanceText = formattedBalance
            }
            moneyRows.append(SettingsList2k17Row(title: telegramStrings.Settings_Money, value: balanceText, action: { [weak self] in
                self?.openWallet()
            }))
        }
        if let tonBalance = self.tonBalance, tonBalance != 0 {
            moneyRows.append(SettingsList2k17Row(title: telegramStrings.Settings_MyTon, value: formatTonAmountText(tonBalance, dateTimeFormat: dateTimeFormat), action: { [weak self] in
                self?.openTon()
            }))
        }
        if !moneyRows.isEmpty {
            sections.append(SettingsList2k17Section(rows: moneyRows))
        }

        if self.hasPassport {
            sections.append(SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: telegramStrings.Settings_Passport, action: { [weak self] in
                    self?.openPassport()
                })
            ]))
        }

        var accountRows: [SettingsList2k17Row] = []
        for account in self.otherAccounts {
            let name = account.peer.displayTitle(strings: telegramStrings, displayOrder: self.presentationData.nameDisplayOrder)
            let id = account.context.account.id
            accountRows.append(SettingsList2k17Row(title: name, value: account.unreadCount > 0 ? "\(account.unreadCount)" : nil, action: { [weak self] in
                self?.context.sharedContext.switchToAccount(id: id, fromSettingsController: nil, withChatListController: nil)
            }))
        }
        accountRows.append(SettingsList2k17Row(title: telegramStrings.Settings_AddAccount, action: { [weak self] in
            self?.addAccount()
        }))
        sections.append(SettingsList2k17Section(header: strings.accounts, rows: accountRows))

        return SettingsList2k17Content(style: .grouped, about: nil, sections: sections)
    }

    /// «Основные»: the look (the theme, the text size, the message corners, the animations, the app icon), the language,
    /// the data, the folders and the calls, the other settings with the Appearance screen's switches, the mini apps.
    private func makeGeneralContent() -> SettingsList2k17Content {
        let telegramStrings = self.presentationData.strings
        let settings = self.generalSettings

        // The text size as Telegram's Appearance shows it: «System», or the chats' size and the lists' when they differ.
        var textSize: String?
        if let settings {
            if settings.useSystemFont {
                textSize = telegramStrings.Appearance_TextSize_Automatic
            } else if settings.chatFontSize == settings.listsFontSize {
                textSize = "\(Int(settings.chatFontSize))pt"
            } else {
                textSize = "\(Int(settings.chatFontSize))pt / \(Int(settings.listsFontSize))pt"
            }
        }

        var lookRows: [SettingsList2k17Row] = [
            SettingsList2k17Row(title: telegramStrings.Settings_Appearance, action: { [weak self] in
                self?.openPage(.appearance)
            }),
            SettingsList2k17Row(title: telegramStrings.Appearance_TextSizeSetting, value: textSize, action: { [weak self] in
                self?.openTelegramSettingsPath("appearance/text-size")
            }),
            SettingsList2k17Row(title: telegramStrings.Appearance_BubbleCornersSetting, action: { [weak self] in
                self?.openTelegramSettingsPath("appearance/message-corners")
            }),
            SettingsList2k17Row(title: telegramStrings.AppearanceSettings_Animations, action: { [weak self] in
                self?.openPowerSaving()
            })
        ]
        let appIcons = self.availableAppIcons()
        if !appIcons.isEmpty {
            let currentIcon = appIcons.first(where: { $0.name == self.appIconName })
            lookRows.append(SettingsList2k17Row(title: telegramStrings.Appearance_AppIcon, value: currentIcon.map { settingsScreen2k17AppIconTitle($0, strings: telegramStrings) }, action: { [weak self] in
                self?.openPage(.appIcon)
            }))
        }

        // The language's name, as Telegram's settings show it.
        let languageName = telegramStrings.primaryComponent.localizedName

        var dataRows: [SettingsList2k17Row] = [
            SettingsList2k17Row(title: telegramStrings.Settings_ChatSettings, action: { [weak self] in
                self?.openDataAndStorage()
            }),
            SettingsList2k17Row(title: telegramStrings.Settings_PowerSaving, value: self.isPowerSavingOn.map { $0 ? telegramStrings.Settings_PowerSavingOn : telegramStrings.Settings_PowerSavingOff }, action: { [weak self] in
                self?.openPowerSaving()
            })
        ]
        // Proxy once there are proxies, with the active one's type, as Telegram's settings show it.
        if let proxy = settings?.proxy, !proxy.servers.isEmpty {
            let proxyType: String
            if proxy.enabled, let activeServer = proxy.activeServer {
                switch activeServer.connection {
                case .mtp:
                    proxyType = telegramStrings.SocksProxySetup_ProxyTelegram
                case .web:
                    proxyType = telegramStrings.SocksProxySetup_ProxyWeb
                case .socks5:
                    proxyType = telegramStrings.SocksProxySetup_ProxySocks5
                }
            } else {
                proxyType = telegramStrings.Settings_ProxyDisabled
            }
            dataRows.append(SettingsList2k17Row(title: telegramStrings.Settings_Proxy, value: proxyType, action: { [weak self] in
                self?.openProxy()
            }))
        }

        // «Другое», as the reference's «Основные» has it for its stickers: Telegram's Appearance switches below them.
        var otherRows: [SettingsList2k17Row] = [
            SettingsList2k17Row(title: telegramStrings.ChatSettings_StickersAndReactions, action: { [weak self] in
                self?.openStickers()
            })
        ]
        var otherFooter: String?
        if let settings {
            if DeviceModel.current.isIpad {
                otherRows.append(SettingsList2k17Row(title: telegramStrings.Appearance_SendWithCmdEnter, kind: .toggle(isOn: settings.chat.sendWithCmdEnter, updated: { [weak self] value in
                    self?.updateSendWithCmdEnter(value)
                })))
            }
            otherRows.append(SettingsList2k17Row(title: telegramStrings.Appearance_ShowNextMediaOnTap, kind: .toggle(isOn: settings.media.showNextMediaOnTap, updated: { [weak self] value in
                self?.updateShowNextMediaOnTap(value)
            })))
            otherFooter = telegramStrings.Appearance_ShowNextMediaOnTapInfo
        }

        var sections: [SettingsList2k17Section] = [
            SettingsList2k17Section(rows: lookRows),
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: telegramStrings.Settings_AppLanguage, value: languageName.isEmpty ? telegramStrings.Localization_LanguageName : languageName, action: { [weak self] in
                    self?.openLanguage()
                })
            ]),
            SettingsList2k17Section(rows: dataRows),
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: telegramStrings.Settings_ChatFolders, action: { [weak self] in
                    self?.openChatFolders()
                }),
                SettingsList2k17Row(title: telegramStrings.CallSettings_RecentCalls, action: { [weak self] in
                    self?.openRecentCalls()
                })
            ]),
            SettingsList2k17Section(header: telegramStrings.Appearance_Other, footer: otherFooter, rows: otherRows)
        ]

        // The mini apps, each with its icon at the left, as the reference's «Уведомления» has its glyphs: an empty
        // square until the icon loads (or for an app without one), as Telegram's settings keep its place.
        if !self.miniApps.isEmpty {
            sections.append(SettingsList2k17Section(rows: self.miniApps.map { bot in
                return SettingsList2k17Row(image: self.miniAppIcons[bot.peer.id] ?? UIImage(), title: bot.shortName, action: { [weak self] in
                    self?.openMiniApp(bot)
                })
            }))
        }

        return SettingsList2k17Content(style: .grouped, about: nil, sections: sections)
    }

    /// «О приложении»: the icon and the version, Telegram's help, its privacy policy and OldGram's source code.
    private func makeAboutContent() -> SettingsList2k17Content {
        let strings = self.strings
        let telegramStrings = self.presentationData.strings
        return SettingsList2k17Content(style: .grouped, about: SettingsList2k17About(icon: settingsScreen2k17AppIcon(), version: strings.version(settingsScreen2k17AppVersion())), sections: [
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: strings.feedback, action: { [weak self] in
                    self?.openSupport()
                }),
                SettingsList2k17Row(title: telegramStrings.Settings_FAQ, action: { [weak self] in
                    self?.openFaq()
                }),
                SettingsList2k17Row(title: telegramStrings.Settings_Tips, action: { [weak self] in
                    self?.openTips()
                })
            ]),
            SettingsList2k17Section(footer: strings.sourceCodeFooter, rows: [
                SettingsList2k17Row(title: strings.privacyPolicy, action: { [weak self] in
                    self?.openPrivacyPolicy()
                }),
                SettingsList2k17Row(title: strings.sourceCode, action: { [weak self] in
                    self?.openSourceCode()
                })
            ])
        ])
    }

    // MARK: - The rows' actions

    /// A frozen account can change neither its number nor its username: Telegram's screen about the freeze instead, as
    /// Telegram's settings show it. True if it was shown.
    private func presentAccountFrozenInfoIfNeeded() -> Bool {
        if self.context.isFrozen {
            self.push(self.context.sharedContext.makeAccountFreezeInfoScreen(context: self.context))
            return true
        }
        return false
    }

    private func openPage(_ page: SettingsPage2k17) {
        self.push(SettingsScreen2k17(context: self.context, page: page))
    }

    private func openNotifications() {
        // The exceptions are loaded by the screen itself, as when iOS's settings open it (ApplicationContext).
        self.push(notificationsAndSoundsController(context: self.context, exceptionsList: nil))
    }

    private func openPrivacy() {
        // As Telegram's settings open it, with the account's shared two-step data: the login email row needs its
        // pattern. The screen loads the rest itself. Its "set a public photo" goes through Telegram's settings' avatar
        // editor, which is theirs alone: from here it does nothing.
        let context = self.context
        let loginEmailPattern = context.twoStepAuthData.get() |> map { data -> String? in
            return data?.loginEmailPattern
        }
        self.push(privacyAndSecurityController(context: context, loginEmailPattern: loginEmailPattern, updatedTwoStepAuthData: {
            context.twoStepAuthData.set(
                context.engine.auth.twoStepAuthData()
                |> map(Optional.init)
                |> `catch` { _ -> Signal<TwoStepAuthData?, NoError> in
                    return .single(nil)
                }
            )
        }))
    }

    private func openBlocked() {
        self.push(blockedPeersController(context: self.context, blockedPeersContext: BlockedPeersContext(account: self.context.account, subject: .blocked)))
    }

    /// «Выйти»: Telegram's log out options, a sheet whose own confirmation logs out, as from Telegram's settings. Not
    /// for an account without a phone number, as there.
    private func openLogOut() {
        let context = self.context
        let _ = (context.engine.data.get(TelegramEngine.EngineData.Item.Peer.Peer(id: context.account.peerId))
        |> deliverOnMainQueue).startStandalone(next: { [weak self] peer in
            guard let self, case let .user(user) = peer, let phoneNumber = user.phone, let navigationController = self.navigationController as? NavigationController else {
                return
            }
            navigationController.pushViewController(logoutOptionsController(context: context, navigationController: navigationController, canAddAccounts: true, phoneNumber: phoneNumber))
        })
    }

    private func openChangePhoneNumber() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        guard case let .user(user) = self.peer, let phoneNumber = user.phone else {
            return
        }
        let context = self.context
        let introController = PrivacyIntroController(context: context, mode: .changePhoneNumber(phoneNumber), proceedAction: { [weak self] in
            if let navigationController = self?.navigationController as? NavigationController {
                navigationController.replaceTopController(ChangePhoneNumberController(context: context), animated: true)
            }
        })
        self.push(introController)
    }

    private func openTwoStepVerification() {
        // Telegram's two-step verification, which asks for the password first; without one, the intro to set one up.
        self.push(twoStepVerificationUnlockSettingsController(context: self.context, mode: .access(intro: true, data: nil)))
    }

    private func openUsername() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.push(usernameSetupController(context: self.context))
    }

    private func openMyProfile() {
        guard let peer = self.peer else {
            return
        }
        let context = self.context
        // Telegram's "My Profile", whose Edit edits the name, the bio, the birthday and the photo.
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            context.sharedContext.pushPeerInfoController(context: context, updatedPresentationData: nil, peer: peer, mode: .myProfile, avatarInitiallyExpanded: false, fromChat: false, requestsContext: nil, source: self, push: { [weak self] controller in
                self?.push(controller)
            })
        }
    }

    /// Your Color: Telegram's screen of the name's and the profile's colours, as the profile's edit mode opens it (not
    /// for a frozen account).
    private func openNameColor() {
        if self.presentAccountFrozenInfoIfNeeded() {
            return
        }
        self.push(UserAppearanceScreen(context: self.context))
    }

    private func openDevices() {
        self.push(self.context.sharedContext.makeRecentSessionsController(context: self.context, activeSessionsContext: self.context.engine.privacy.activeSessions()))
    }

    /// The wallet, which the row offers only while the server makes it available.
    private func openWallet() {
        self.push(self.context.sharedContext.makeWalletScreen(context: self.context))
    }

    /// The TON balance's transactions, as Telegram's settings open them.
    private func openTon() {
        guard let tonContext = self.context.tonContext else {
            return
        }
        self.push(self.context.sharedContext.makeStarsTransactionsScreen(context: self.context, starsContext: tonContext))
    }

    /// Telegram Passport's documents, which ask for the cloud password first.
    private func openPassport() {
        self.push(SecureIdAuthController(context: self.context, mode: .list))
    }

    /// Add Account, with Telegram's limit: 3 accounts, 4 when one of them has Premium (test accounts are not counted).
    /// At the limit, Telegram's screen about it.
    private func addAccount() {
        let context = self.context
        let _ = (activeAccountsAndPeers(context: context)
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] accountAndPeer, accountsAndPeers in
            guard let self else {
                return
            }
            var maximumAvailableAccounts: Int = 3
            if accountAndPeer?.1.isPremium == true && !context.account.testingEnvironment {
                maximumAvailableAccounts = 4
            }
            var count: Int = 1
            for (accountContext, peer, _) in accountsAndPeers {
                if !accountContext.account.testingEnvironment {
                    if peer.isPremium {
                        maximumAvailableAccounts = 4
                    }
                    count += 1
                }
            }

            if count >= maximumAvailableAccounts {
                var replaceImpl: ((ViewController) -> Void)?
                let controller = context.sharedContext.makePremiumLimitController(context: context, subject: .accounts, count: Int32(count), forceDark: false, cancel: {}, action: {
                    replaceImpl?(context.sharedContext.makePremiumIntroController(context: context, source: .accounts, forceDark: false, dismissed: nil))
                    return true
                })
                replaceImpl = { [weak controller] replacement in
                    controller?.replace(with: replacement)
                }
                self.push(controller)
            } else {
                context.sharedContext.beginNewAuth(testingEnvironment: context.account.testingEnvironment)
            }
        })
    }

    /// «Оформление»: «Светлая», «Тёмная» and «Как в системе», the mode the settings hold checked (none until they are
    /// read, a moment after the list opens).
    private func makeAppearanceContent() -> SettingsList2k17Content {
        let strings = self.strings
        let themeMode = self.themeMode
        return SettingsList2k17Content(style: .grouped, about: nil, sections: [
            SettingsList2k17Section(rows: [
                SettingsList2k17Row(title: strings.lightTheme, kind: .checkmark(isSelected: themeMode == .light), action: { [weak self] in
                    self?.selectTheme(.light)
                }),
                SettingsList2k17Row(title: strings.darkTheme, kind: .checkmark(isSelected: themeMode == .dark), action: { [weak self] in
                    self?.selectTheme(.dark)
                }),
                SettingsList2k17Row(title: strings.systemTheme, kind: .checkmark(isSelected: themeMode == .system), action: { [weak self] in
                    self?.selectTheme(.system)
                })
            ])
        ])
    }

    /// Picks when the night theme is on. OldGram's look is fixed, Classic by day and Night at night
    /// (PresentationThemeSettings' decoding), and these settings keep only that: «Тёмная» turns the night theme on for
    /// good, as Telegram's Night Mode switch does (`automaticThemeSwitchSetting.force`); «Светлая» turns it off and stops
    /// following iOS's dark mode (the automatic switch's trigger), which would otherwise bring it back; «Как в системе»
    /// follows it again (`.system`, the default).
    private func selectTheme(_ mode: SettingsTheme2k17Mode) {
        if self.themeMode == mode {
            return
        }
        // Checked at once; the settings' own update follows.
        self.themeMode = mode
        self.updateContent()
        let _ = updatePresentationThemeSettingsInteractively(accountManager: self.context.sharedContext.accountManager, { current in
            var current = current
            switch mode {
            case .light:
                current.automaticThemeSwitchSetting.force = false
                current.automaticThemeSwitchSetting.trigger = .explicitNone
            case .dark:
                current.automaticThemeSwitchSetting.force = true
            case .system:
                current.automaticThemeSwitchSetting.force = false
                current.automaticThemeSwitchSetting.trigger = .system
            }
            return current
        }).start()
    }

    /// «Иконка приложения»: the app's icons, each with its picture, the one picked checked. An icon is chosen at once,
    /// and iOS confirms it with its own alert; the check follows what iOS reports once it has answered. An icon whose
    /// picture the bundle lacks is left out, as Telegram's grid leaves it out.
    private func makeAppIconContent() -> SettingsList2k17Content {
        let telegramStrings = self.presentationData.strings
        let appIconName = self.appIconName
        var rows: [SettingsList2k17Row] = []
        for icon in self.availableAppIcons() {
            guard let image = UIImage(named: icon.imageName, in: getAppBundle(), compatibleWith: nil) else {
                continue
            }
            rows.append(SettingsList2k17Row(image: image, title: settingsScreen2k17AppIconTitle(icon, strings: telegramStrings), kind: .checkmark(isSelected: icon.name == appIconName), action: { [weak self] in
                self?.selectAppIcon(icon)
            }))
        }
        return SettingsList2k17Content(style: .grouped, about: nil, sections: [
            SettingsList2k17Section(rows: rows)
        ])
    }

    /// The app's icons as Telegram's Appearance lists them, but for the Premium ones, which OldGram offers only to an
    /// account that has Premium (or keeps the one picked): it sells nothing, so it shows no locked icons.
    private func availableAppIcons() -> [PresentationAppIcon] {
        let premiumConfiguration = PremiumConfiguration.with(appConfiguration: self.context.currentAppConfiguration.with { $0 })
        let canUsePremiumIcons = !premiumConfiguration.isPremiumDisabled && !self.context.account.testingEnvironment && (self.peer?.isPremium ?? self.context.isPremium)
        let appIconName = self.appIconName
        return self.context.sharedContext.applicationBindings.getAvailableAlternateIcons().filter { icon in
            return !icon.isPremium || canUsePremiumIcons || icon.name == appIconName
        }
    }

    /// The icon iOS shows: the alternate icon set, or else the default one.
    private func currentAppIconName() -> String? {
        let bindings = self.context.sharedContext.applicationBindings
        if let alternateIconName = bindings.getAlternateIconName() {
            return alternateIconName
        }
        return bindings.getAvailableAlternateIcons().first(where: { $0.isDefault })?.name
    }

    /// Sets the app's icon, as Telegram's Appearance does: the default icon is iOS's primary icon (no alternate name).
    private func selectAppIcon(_ icon: PresentationAppIcon) {
        if self.appIconName == icon.name {
            return
        }
        // Checked at once; iOS's answer follows.
        self.appIconName = icon.name
        self.updateContent()
        self.context.sharedContext.applicationBindings.requestSetAlternateIconName(icon.isDefault ? nil : icon.name, { [weak self] _ in
            Queue.mainQueue().async {
                guard let self else {
                    return
                }
                self.appIconName = self.currentAppIconName()
                self.updateContent()
            }
        })
    }

    /// A screen of Telegram's that its own module keeps to itself (Text Size, Message Corners), pushed as its
    /// `tg://settings/…` links and its settings search open it.
    private func openTelegramSettingsPath(_ path: String) {
        guard let navigationController = self.navigationController as? NavigationController else {
            return
        }
        handleSettingsPathUrl(context: self.context, path: path, navigationController: navigationController)
    }

    private func openProxy() {
        self.push(proxySettingsController(context: self.context))
    }

    /// Recent Calls, as Telegram's settings push it (2к17 has no Calls tab).
    private func openRecentCalls() {
        self.push(CallListController(context: self.context, mode: .navigation))
    }

    private func openMiniApp(_ bot: AttachMenuBot) {
        settingsScreen2k17OpenMiniApp(context: self.context, bot: bot, controller: self)
    }

    /// Loads the icons of the mini apps listed, once per app, and forgets those of the apps no longer listed.
    private func updateMiniAppIcons() {
        let ids = Set(self.miniApps.map { $0.peer.id })
        for id in self.miniAppIconIds.subtracting(ids) {
            self.miniAppIconDisposables.set(nil, forKey: id)
            self.miniAppIcons[id] = nil
        }
        for bot in self.miniApps where !self.miniAppIconIds.contains(bot.peer.id) {
            let id = bot.peer.id
            self.miniAppIconDisposables.set((settingsScreen2k17MiniAppIcon(context: self.context, bot: bot)
            |> deliverOnMainQueue).start(next: { [weak self] image in
                guard let self, let image else {
                    return
                }
                self.miniAppIcons[id] = image
                self.updateContent()
            }), forKey: id)
        }
        self.miniAppIconIds = ids
    }

    /// Show Next Media on Tap, as Telegram's Appearance switch sets it.
    private func updateShowNextMediaOnTap(_ value: Bool) {
        let _ = updateMediaDisplaySettingsInteractively(accountManager: self.context.sharedContext.accountManager, { current in
            return current.withUpdatedShowNextMediaOnTap(value)
        }).start()
    }

    /// Send with ⌘+Enter (an iPad's), as Telegram's Appearance switch sets it.
    private func updateSendWithCmdEnter(_ value: Bool) {
        let _ = updateChatSettingsInteractively(accountManager: self.context.sharedContext.accountManager, { current in
            return current.withUpdatedSendWithCmdEnter(value)
        }).start()
    }

    private func openLanguage() {
        self.push(self.context.sharedContext.makeLocalizationListController(context: self.context))
    }

    private func openDataAndStorage() {
        self.push(self.context.sharedContext.makeDataAndStorageController(context: self.context, sensitiveContent: false))
    }

    private func openPowerSaving() {
        self.push(energySavingSettingsScreen(context: self.context))
    }

    private func openChatFolders() {
        self.push(self.context.sharedContext.makeFilterSettingsController(context: self.context, modal: false, scrollToTags: false, dismissed: nil))
    }

    private func openStickers() {
        // The archived packs are loaded by the screen itself.
        self.push(self.context.sharedContext.makeInstalledStickerPacksController(context: self.context, mode: .general, forceTheme: nil))
    }

    /// «Обратная связь»: Telegram's "Ask a Question": its alert about the volunteers, with the FAQ, then the support
    /// chat.
    private func openSupport() {
        let context = self.context
        let presentationData = self.presentationData
        let supportPeer = Promise<EnginePeer.Id?>()
        supportPeer.set(context.engine.peers.supportPeerId())

        self.present(textAlertController(context: context, title: nil, text: presentationData.strings.Settings_FAQ_Intro, actions: [
            TextAlertAction(type: .genericAction, title: presentationData.strings.Settings_FAQ_Button, action: { [weak self] in
                self?.openFaq()
            }),
            TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: { [weak self] in
                guard let self else {
                    return
                }
                self.lookupDisposable.set((supportPeer.get()
                |> take(1)
                |> deliverOnMainQueue).startStrict(next: { [weak self] peerId in
                    if let self, let peerId {
                        self.push(context.sharedContext.makeChatController(context: context, chatLocation: .peer(id: peerId), subject: nil, botStart: nil, mode: .standard(.default), params: nil))
                    }
                }))
            })
        ]), in: .window(.root))
    }

    /// Telegram's FAQ page, behind a spinner if it takes a moment, as Telegram's settings open it.
    private func openFaq() {
        if !self.didSetCachedFaq {
            self.cachedFaq.set(.single(nil) |> then(cachedFaqInstantPage(context: self.context) |> map(Optional.init)))
            self.didSetCachedFaq = true
        }

        let presentationData = self.presentationData
        let progressSignal = Signal<Never, NoError> { [weak self] _ in
            let controller = OverlayStatusController(theme: presentationData.theme, type: .loading(cancelled: nil))
            self?.present(controller, in: .window(.root))
            return ActionDisposable { [weak controller] in
                Queue.mainQueue().async() {
                    controller?.dismiss()
                }
            }
        }
        |> runOn(Queue.mainQueue())
        |> delay(0.15, queue: Queue.mainQueue())
        let progressDisposable = progressSignal.start()

        let _ = (self.cachedFaq.get()
        |> filter { $0 != nil }
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] resolvedUrl in
            progressDisposable.dispose()
            if let self, let resolvedUrl {
                self.openResolvedUrl(resolvedUrl)
            }
        })
    }

    /// Telegram's Features: its tips channel, as Telegram's settings open it.
    private func openTips() {
        let context = self.context
        let controller = OverlayStatusController(theme: self.presentationData.theme, type: .loading(cancelled: nil))
        self.present(controller, in: .window(.root))

        self.lookupDisposable.set((context.engine.peers.resolvePeerByName(name: self.presentationData.strings.Settings_TipsUsername, referrer: nil)
        |> mapToSignal { result -> Signal<EnginePeer?, NoError> in
            guard case let .result(result) = result else {
                return .complete()
            }
            return .single(result)
        }
        |> deliverOnMainQueue).startStrict(next: { [weak self, weak controller] peer in
            controller?.dismiss()
            if let self, let peer, let navigationController = self.navigationController as? NavigationController {
                // The stack stays: back from the channel comes back here, as the 2к17 screens open chats.
                context.sharedContext.navigateToChatController(NavigateToChatControllerParams(navigationController: navigationController, context: context, chatLocation: .peer(peer), keepStack: .always))
            }
        }))
    }

    /// Telegram's privacy policy, as Telegram's settings search opens it.
    private func openPrivacyPolicy() {
        let _ = (cachedPrivacyPage(context: self.context)
        |> take(1)
        |> deliverOnMainQueue).startStandalone(next: { [weak self] resolvedUrl in
            self?.openResolvedUrl(resolvedUrl)
        })
    }

    private func openSourceCode() {
        let navigationController = self.navigationController as? NavigationController
        self.context.sharedContext.openExternalUrl(context: self.context, urlContext: .generic, url: settingsScreen2k17SourceCodeUrl, forceExternal: false, presentationData: self.presentationData, navigationController: navigationController, dismissInput: {})
    }

    /// Opens a page Telegram resolved (the FAQ, the privacy policy), pushed over this screen.
    private func openResolvedUrl(_ resolvedUrl: ResolvedUrl) {
        self.context.sharedContext.openResolvedUrl(resolvedUrl, context: self.context, urlContext: .generic, navigationController: self.navigationController as? NavigationController, forceExternal: false, forceUpdate: false, openPeer: { _, _ in
        }, sendFile: nil, sendSticker: nil, sendEmoji: nil, requestMessageActionUrlAuth: nil, joinVoiceChat: nil, present: { [weak self] controller, _ in
            self?.push(controller)
        }, dismissInput: {}, contentContext: nil, progress: nil, completion: nil)
    }
}

/// An app icon's name, as Telegram's Appearance names it.
private func settingsScreen2k17AppIconTitle(_ icon: PresentationAppIcon, strings: PresentationStrings) -> String {
    switch icon.name {
    case "BlueIcon":
        return strings.Appearance_AppIconDefault
    case "BlackIcon":
        return strings.Appearance_AppIconDefaultX
    case "BlueClassicIcon":
        return strings.Appearance_AppIconClassic
    case "BlackClassicIcon":
        return strings.Appearance_AppIconClassicX
    case "BlueFilledIcon":
        return strings.Appearance_AppIconFilled
    case "BlackFilledIcon":
        return strings.Appearance_AppIconFilledX
    case "WhiteFilled":
        return "⍺ White"
    case "New1":
        return strings.Appearance_AppIconNew1
    case "New2":
        return strings.Appearance_AppIconNew2
    case "Premium":
        return strings.Appearance_AppIconPremium
    case "PremiumBlack":
        return strings.Appearance_AppIconBlack
    case "PremiumTurbo":
        return strings.Appearance_AppIconTurbo
    default:
        return icon.name
    }
}

/// The app's icon, for «О приложении»: the primary icon the bundle lists, if it can be loaded by name.
private func settingsScreen2k17AppIcon() -> UIImage? {
    guard let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any], let primaryIcon = icons["CFBundlePrimaryIcon"] as? [String: Any] else {
        return nil
    }
    if let files = primaryIcon["CFBundleIconFiles"] as? [String], let name = files.last, let image = UIImage(named: name) {
        return image
    }
    if let name = primaryIcon["CFBundleIconName"] as? String, let image = UIImage(named: name) {
        return image
    }
    return nil
}

/// The app's version and build, for «О приложении»: «12.3 (4567)».
private func settingsScreen2k17AppVersion() -> String {
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    let build = Bundle.main.infoDictionary?[kCFBundleVersionKey as String] as? String ?? ""
    if build.isEmpty {
        return version
    }
    return "\(version) (\(build))"
}
