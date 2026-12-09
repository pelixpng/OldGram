import Foundation
import UIKit
import AsyncDisplayKit
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData

// OldGram: a 2к17 tab that has nothing in it yet (News, Search, Notifications): an empty screen in the list's
// background colour, without a navigation bar, that follows the theme.
public final class EmptyTabScreen2k17: ViewController {
    private let icon: TabBar2k17Icon
    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?

    /// `icon` is the tab's icon in TabBar2k17; the tab is named after it.
    public init(context: AccountContext, icon: TabBar2k17Icon) {
        self.icon = icon
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }

        super.init(navigationBarPresentationData: nil)

        self.statusBar.statusBarStyle = self.presentationData.theme.rootController.statusBarStyle.style
        // The tab bar controller is ready only once every tab's item has an image. TabBar2k17 draws its own icons;
        // this one is for Telegram's bar.
        self.tabBarItem.image = icon.image(color: UIColor.black).withRenderingMode(.alwaysTemplate)
        self.updateTabBarItemTitle()

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            guard let self else {
                return
            }
            let previous = self.presentationData
            self.presentationData = presentationData
            if previous.theme !== presentationData.theme || previous.strings !== presentationData.strings {
                self.presentationDataUpdated()
            }
        })
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
    }

    override public func displayNodeDidLoad() {
        self.displayNode.backgroundColor = self.presentationData.theme.list.plainBackgroundColor

        super.displayNodeDidLoad()
    }

    private func presentationDataUpdated() {
        self.statusBar.statusBarStyle = self.presentationData.theme.rootController.statusBarStyle.style
        if self.isNodeLoaded {
            self.displayNode.backgroundColor = self.presentationData.theme.list.plainBackgroundColor
        }
        self.updateTabBarItemTitle()
    }

    /// The tab's name, which is what VoiceOver says for it.
    private func updateTabBarItemTitle() {
        let title = TabBar2k17Strings(languageCode: self.presentationData.strings.baseLanguageCode).name(of: self.icon)
        if self.tabBarItem.title != title {
            self.tabBarItem.title = title
        }
    }
}
