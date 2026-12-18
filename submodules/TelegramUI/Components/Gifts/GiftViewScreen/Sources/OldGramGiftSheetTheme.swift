import Foundation
import UIKit
import Display
import TelegramPresentationData
import ViewControllerComponent

// OldGram: the gift sheet (GiftViewSheetComponent) under 2к17 (`OldGramClassicLists.isEnabled`) is drawn in the
// reference's 2018 colours: its content gets the theme with the reference's blue in place of the theme's accent, so
// every link, badge, secondary text button, checkbox and the filled button follow it. Only the accent colours change;
// with 2к17 off the sheet keeps the theme as it is.

/// OldGram: the theme the gift sheet's content is drawn with, made once per theme the screen is given (by day, at night,
/// or the forced dark one) and kept while that theme is.
final class OldGramGiftSheetTheme {
    private var baseTheme: PresentationTheme?
    private var mappedTheme: PresentationTheme?

    init() {
    }

    /// `environment` with the reference's blue for its theme's accent while 2к17 is on, else `environment` itself.
    func environment(_ environment: ViewControllerComponentContainer.Environment) -> ViewControllerComponentContainer.Environment {
        guard OldGramClassicLists.isEnabled else {
            return environment
        }
        return environment.withTheme(self.theme(environment.theme))
    }

    private func theme(_ baseTheme: PresentationTheme) -> PresentationTheme {
        if let mappedTheme = self.mappedTheme, let currentBaseTheme = self.baseTheme, currentBaseTheme === baseTheme {
            return mappedTheme
        }
        let mappedTheme = OldGramGiftSheetTheme.makeTheme(baseTheme)
        self.baseTheme = baseTheme
        self.mappedTheme = mappedTheme
        return mappedTheme
    }

    /// `theme` with the reference's blue (`OldGramClassicLists`) for the accents the sheet reads: the list's accent
    /// (links, the owner's name, the badges), the action sheet's control accent (text buttons, links in descriptions)
    /// and the check colours (the filled button's and the checkboxes' fill the reference's filled-button blue, their
    /// title or check white). Every other colour is the theme's.
    private static func makeTheme(_ theme: PresentationTheme) -> PresentationTheme {
        let dark = theme.overallDarkAppearance
        let accentColor = OldGramClassicLists.accentColor(dark: dark)
        let list = theme.list.withUpdated(
            itemAccentColor: accentColor,
            itemCheckColors: theme.list.itemCheckColors.withUpdated(
                fillColor: OldGramClassicLists.buttonColor(dark: dark),
                foregroundColor: .white
            )
        )
        let actionSheet = theme.actionSheet.withUpdated(controlAccentColor: accentColor)
        let result = PresentationTheme(
            name: theme.name,
            index: theme.index,
            referenceTheme: theme.referenceTheme,
            overallDarkAppearance: theme.overallDarkAppearance,
            intro: theme.intro,
            passcode: theme.passcode,
            rootController: theme.rootController,
            list: list,
            chatList: theme.chatList,
            chat: theme.chat,
            actionSheet: actionSheet,
            contextMenu: theme.contextMenu,
            inAppNotification: theme.inAppNotification,
            chart: theme.chart,
            preview: theme.preview
        )
        result.forceSync = theme.forceSync
        result.starGift = theme.starGift
        return result
    }
}
