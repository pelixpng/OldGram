import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import ProgressNavigationButtonNode
import AccountContext

public final class AuthorizationSequenceEmailEntryController: ViewController {
    public enum Mode {
        case setup
        case change
    }
    
    private let mode: Mode
    private let blocking: Bool
    
    private var controllerNode: AuthorizationSequenceEmailEntryControllerNode {
        return self.displayNode as! AuthorizationSequenceEmailEntryControllerNode
    }
    
    private var validLayout: ContainerViewLayout?
    
    private let presentationData: PresentationData
    
    public var proceedWithEmail: ((String) -> Void)?
        
    private let hapticFeedback = HapticFeedback()
    
    public var inProgress: Bool = false {
        didSet {
            self.updateNavigationItems()
            self.controllerNode.inProgress = self.inProgress
        }
    }
    
    private var inBackground = false
    private var inBackgroundDisposable: Disposable?
    
    public init(context: AccountContext? = nil, presentationData: PresentationData, mode: Mode, blocking: Bool = false, back: @escaping () -> Void) {
        self.presentationData = presentationData
        self.mode = mode
        self.blocking = blocking
        
        super.init(navigationBarPresentationData: NavigationBarPresentationData(theme: AuthorizationSequenceController.navigationBarTheme(presentationData.theme), strings: NavigationBarStrings(presentationStrings: presentationData.strings)))
        
        self.supportedOrientations = ViewControllerSupportedOrientations(regularSize: .all, compactSize: .portrait)
        
        self.hasActiveInput = true
        
        self.statusBar.statusBarStyle = presentationData.theme.intro.statusBarStyle.style
        
        self.attemptNavigation = { _ in
            return false
        }
        self.navigationBar?.backPressed = {
            back()
        }
        
        if self.blocking {
            self.navigationItem.leftBarButtonItem = UIBarButtonItem(customView: UIView())
        }
        
        if let context {
            self.inBackgroundDisposable = (context.sharedContext.applicationBindings.applicationInForeground
            |> deliverOnMainQueue).start(next: { [weak self] value in
                guard let self else {
                    return
                }
                let previousValue = self.inBackground
                self.inBackground = value
                
                if !value && previousValue {
                    let _ = (context.engine.notices.getServerProvidedSuggestions(reload: true)
                    |> deliverOnMainQueue).start(next: { [weak self] currentValues in
                        guard let self else {
                            return
                        }
                        if !currentValues.contains(.setupLoginEmail) && !currentValues.contains(.setupLoginEmailBlocking) {
                            self.dismiss()
                        }
                    })
                }
            })
        }
    }
    
    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        self.inBackgroundDisposable?.dispose()
    }
    
    override public func loadDisplayNode() {
        self.displayNode = AuthorizationSequenceEmailEntryControllerNode(strings: self.presentationData.strings, theme: self.presentationData.theme, mode: self.mode)
        self.displayNodeDidLoad()
        
        self.controllerNode.view.disableAutomaticKeyboardHandling = [.forward, .backward]
        
        self.controllerNode.proceedWithEmail = { [weak self] _ in
            self?.nextPressed()
        }
    }
    
    override public  func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        self.controllerNode.activateInput()
    }
    
    func updateNavigationItems() {
        guard let layout = self.validLayout, layout.size.width < 360.0 else {
            return
        }
                        
        if self.inProgress {
            let item = UIBarButtonItem(customDisplayNode: ProgressNavigationButtonNode(color: self.presentationData.theme.rootController.navigationBar.accentTextColor))
            self.navigationItem.rightBarButtonItem = item
        } else {
            self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: self.presentationData.strings.Common_Next, style: .done, target: self, action: #selector(self.nextPressed))
        }
    }
    
    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        
        let hadLayout = self.validLayout != nil
        self.validLayout = layout
        
        if !hadLayout {
            self.updateNavigationItems()
        }
        
        self.controllerNode.containerLayoutUpdated(layout, navigationBarHeight: self.navigationLayout(layout: layout).navigationFrame.maxY, transition: transition)
    }
    
    @objc private func nextPressed() {
        // OldGram: no Sign in with Apple (Telegram's server accepts it from its own app only), so an email is required.
        if self.controllerNode.currentEmail.isEmpty {
            self.hapticFeedback.error()
            self.controllerNode.animateError()
        } else {
            self.proceedWithEmail?(self.controllerNode.currentEmail)
        }
    }
}
