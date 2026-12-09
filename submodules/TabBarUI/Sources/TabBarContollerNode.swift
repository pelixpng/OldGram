import Foundation
import UIKit
import AsyncDisplayKit
import Display
import TelegramPresentationData
import ComponentFlow
import ComponentDisplayAdapters
import TabBarComponent
import TabBarLayout
import GlassControls

final class TabBarControllerNode: ASDisplayNode {
    private struct Params: Equatable {
        let layout: ContainerViewLayout
        let toolbar: Toolbar?
        let isTabBarHidden: Bool
        let currentControllerSearchState: ViewController.TabBarSearchState?
        /// The side placement depends on it, and with it the bottom inset the tab gets.
        let itemCount: Int
        /// OldGram: the design system's own bar (`customBar`) in place of this one, which the tab's bottom inset follows.
        let customBarId: ObjectIdentifier?
        
        init(
            layout: ContainerViewLayout,
            toolbar: Toolbar?,
            isTabBarHidden: Bool,
            currentControllerSearchState: ViewController.TabBarSearchState?,
            itemCount: Int,
            customBarId: ObjectIdentifier?
        ) {
            self.layout = layout
            self.toolbar = toolbar
            self.isTabBarHidden = isTabBarHidden
            self.currentControllerSearchState = currentControllerSearchState
            self.itemCount = itemCount
            self.customBarId = customBarId
        }
    }
    
    private struct LayoutResult {
        let params: Params
        let bottomInset: CGFloat?
        
        init(params: Params, bottomInset: CGFloat?) {
            self.params = params
            self.bottomInset = bottomInset
        }
    }
    
    private final class View: UIView {
        var onLayout: (() -> Void)?
        
        override func layoutSubviews() {
            super.layoutSubviews()
            
            self.onLayout?()
        }
    }
    
    private var theme: PresentationTheme
    private var strings: PresentationStrings
    private let itemSelected: (Int, Bool, [ASDisplayNode]) -> Void
    private let itemHasDoubleTapAction: (Int) -> Bool
    private let itemDoubleTapped: (Int) -> Void
    private let contextAction: (Int, ContextExtractedContentContainingView, ContextGesture) -> Void
    
    private let tabBarView = ComponentView<Empty>()
    
    private let disabledOverlayNode: ASDisplayNode
    private var toolbar: ComponentView<Empty>?
    private let toolbarActionSelected: (ToolbarActionOption) -> Void
    private let disabledPressed: () -> Void
    private let activateSearch: () -> Void
    private let deactivateSearch: () -> Void
    
    private(set) var tabBarItems: [TabBarNodeItem] = []
    private(set) var selectedIndex: Int = 0

    private weak var currentController: ViewController?
    
    private var layoutResult: LayoutResult?
    /// What the last layout pass applied to the bar; its placement is nil while the bar is horizontal.
    private var appliedPlacement: TabBarAppliedPlacement?
    private var isUpdateRequested: Bool = false
    private var isChangingSelectedIndex: Bool = false
    
    /// OldGram: a design system's own bar (`TabBarControllerImpl.customBar`). While it is set it takes the place of the
    /// floating bar, docked at the bottom across the full width in every layout, with the overlay that disables the bar
    /// (`updateIsTabBarEnabled`) above it; nil brings the floating bar back.
    var customBar: TabBarControllerCustomBar? {
        didSet {
            if self.customBar === oldValue {
                return
            }
            if let oldValue {
                oldValue.itemSelected = nil
                oldValue.view.removeFromSuperview()
            }
            self.customBarHeight = nil
            if let customBar = self.customBar {
                // Taps on it go where the floating bar's go.
                customBar.itemSelected = { [weak self] index, isLongTap in
                    guard let self else {
                        return
                    }
                    if index >= 0 && index < self.tabBarItems.count {
                        self.itemSelected(index, isLongTap, [])
                    }
                }
                self.tabBarView.view?.removeFromSuperview()
            } else {
                // Out of the hierarchy, as it is with the floating bar.
                self.disabledOverlayNode.removeFromSupernode()
            }
        }
    }
    /// OldGram: the custom bar's height in the last layout pass, the bottom inset a tab gets under it; nil while there is
    /// no custom bar, or before it is laid out.
    private(set) var customBarHeight: CGFloat?
    
    /// `isInPlace`: the controller's node is already in the hierarchy beside the previous one's (`insertNeighbourController`,
    /// after a swipe between tabs) and stays there: inserting it again would take its view out and put it back.
    func setCurrentController(_ controller: ViewController?, isInPlace: Bool = false) -> () -> Void {
        guard controller !== self.currentController else {
            return {}
        }
        
        let previousNode = self.currentController?.displayNode
        self.currentController = controller
        if let currentControllerNode = self.currentController?.displayNode {
            if !(isInPlace && currentControllerNode.supernode === self) {
                if let previousNode {
                    self.insertSubnode(currentControllerNode, aboveSubnode: previousNode)
                } else {
                    self.insertSubnode(currentControllerNode, at: 0)
                }
            }
            // OldGram: the design system's own bar instead while it is set.
            if let customBar = self.customBar {
                self.bringCustomBarToFront(customBar)
            } else if let tabBarView = self.tabBarView.view {
                self.view.bringSubviewToFront(tabBarView)
            }
        }
        
        return { [weak self, weak previousNode] in
            if previousNode !== self?.currentController?.displayNode {
                previousNode?.removeFromSupernode()
            }
        }
    }
    
    /// Puts the content of a tab next to the current one into the hierarchy for a swipe between tabs: right above the
    /// current tab's content (the two are side by side), so under the bar.
    func insertNeighbourController(_ controller: ViewController) {
        let neighbourNode = controller.displayNode
        if let currentNode = self.currentController?.displayNode, currentNode !== neighbourNode, currentNode.supernode === self {
            self.insertSubnode(neighbourNode, aboveSubnode: currentNode)
        } else {
            self.insertSubnode(neighbourNode, at: 0)
        }
    }
    
    /// The bottom inset the last layout pass gave the current tab; nil before one, and when the tab keeps its own.
    var currentBottomInset: CGFloat? {
        return self.layoutResult?.bottomInset
    }

    var currentSearchNode: ASDisplayNode? {
        // OldGram: the design system's own bar has no search.
        if self.customBar != nil {
            return nil
        }
        if let tabBarComponentView = self.tabBarView.view as? TabBarComponent.View {
            return tabBarComponentView.currentSearchNode
        }
        return nil
    }
    
    init(theme: PresentationTheme, strings: PresentationStrings, itemSelected: @escaping (Int, Bool, [ASDisplayNode]) -> Void, itemHasDoubleTapAction: @escaping (Int) -> Bool, itemDoubleTapped: @escaping (Int) -> Void, contextAction: @escaping (Int, ContextExtractedContentContainingView, ContextGesture) -> Void, swipeAction: @escaping (Int, TabBarItemSwipeDirection) -> Void, toolbarActionSelected: @escaping (ToolbarActionOption) -> Void, disabledPressed: @escaping () -> Void, activateSearch: @escaping () -> Void, deactivateSearch: @escaping () -> Void) {
        self.theme = theme
        self.strings = strings
        self.itemSelected = itemSelected
        self.itemHasDoubleTapAction = itemHasDoubleTapAction
        self.itemDoubleTapped = itemDoubleTapped
        self.contextAction = contextAction
        self.disabledOverlayNode = ASDisplayNode()
        self.disabledOverlayNode.backgroundColor = theme.rootController.tabBar.backgroundColor.withAlphaComponent(0.5)
        self.disabledOverlayNode.alpha = 0.0
        self.toolbarActionSelected = toolbarActionSelected
        self.disabledPressed = disabledPressed
        self.activateSearch = activateSearch
        self.deactivateSearch = deactivateSearch

        super.init()
        
        self.setViewBlock({
            return View(frame: CGRect())
        })
        
        (self.view as? View)?.onLayout = { [weak self] in
            guard let self else {
                return
            }
            if self.isUpdateRequested {
                self.isUpdateRequested = false
                if let layoutResult = self.layoutResult {
                    let _ = self.updateImpl(params: layoutResult.params, transition: .immediate)
                }
            }
        }
        
        self.backgroundColor = theme.list.plainBackgroundColor
        
        //self.addSubnode(self.tabBarNode)
        //self.addSubnode(self.disabledOverlayNode)
    }
    
    override func didLoad() {
        super.didLoad()
        
        self.disabledOverlayNode.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.disabledTapGesture(_:))))
    }
    
    @objc private func disabledTapGesture(_ recognizer: UITapGestureRecognizer) {
        if case .ended = recognizer.state {
            self.disabledPressed()
        }
    }
    
    func updateTheme(_ theme: PresentationTheme) {
        self.theme = theme
        self.backgroundColor = theme.list.plainBackgroundColor
        
        self.disabledOverlayNode.backgroundColor = theme.rootController.tabBar.backgroundColor.withAlphaComponent(0.5)
        self.requestUpdate()
    }
    
    func updateIsTabBarEnabled(_ value: Bool, transition: ContainedViewLayoutTransition) {
        transition.updateAlpha(node: self.disabledOverlayNode, alpha: value ? 0.0 : 1.0)
    }
    
    var tabBarHidden = false {
        didSet {
            if self.tabBarHidden != oldValue {
                self.requestUpdate()
            }
        }
    }
    
    /// Where the bar goes in `layout` when it is vertical, nil for the horizontal bar. Every path that lays
    /// out a tab asks this, so they agree on whether the bar's inset applies.
    func sidePlacement(for layout: ContainerViewLayout) -> TabBarSidePlacement? {
        // OldGram: the design system's own bar is always docked at the bottom.
        if self.customBar != nil {
            return nil
        }
        return tabBarSidePlacement(layout: layout, itemCount: self.tabBarItems.count)
    }
    
    /// The bottom inset the current tab gets, or nil to leave the tab's own.
    func containerLayoutUpdated(_ layout: ContainerViewLayout, toolbar: Toolbar?, transition: ContainedViewLayoutTransition) -> CGFloat? {
        // OldGram: with the design system's own bar (`customBarId`).
        let params = Params(layout: layout, toolbar: toolbar, isTabBarHidden: self.tabBarHidden, currentControllerSearchState: self.currentController?.tabBarSearchState, itemCount: self.tabBarItems.count, customBarId: self.customBar.map { ObjectIdentifier($0) })
        if let layoutResult = self.layoutResult, layoutResult.params == params {
            return layoutResult.bottomInset
        } else {
            if case .tablet = params.layout.deviceMetrics.type, self.layoutResult?.params.layout.inputHeight != params.layout.inputHeight {
                keyboardFrameLog("TabBar inputHeight=\(String(describing: params.layout.inputHeight)) width=\(params.layout.size.width)")
            }
            let bottomInset = self.updateImpl(params: params, transition: transition)
            self.layoutResult = LayoutResult(params: params, bottomInset: bottomInset)
            return bottomInset
        }
    }
    
    private func requestUpdate() {
        self.isUpdateRequested = true
        self.view.setNeedsLayout()
    }
    
    private func updateImpl(params: Params, transition: ContainedViewLayoutTransition) -> CGFloat? {
        var panelsBottomInset: CGFloat = params.layout.insets(options: []).bottom
        if params.layout.metrics.widthClass == .regular, let inputHeight = params.layout.inputHeight, inputHeight != 0.0 {
            panelsBottomInset = inputHeight + 8.0
        }
        panelsBottomInset = tabBarFloatingBottomInset(bottomInset: panelsBottomInset)

        let sidePlacement = self.sidePlacement(for: params.layout)
        let isCompact = tabBarIsCompact(layout: params.layout, sidePlacement: sidePlacement)
        // Where iOS 27 would switch its tab bar to the wide variant (a vertically compact phone, the bar at least
        // 568pt wide), the bar keeps its own horizontal layout; elsewhere a horizontal bar takes iOS 27's portrait one.
        let isWide = params.layout.size.width > params.layout.size.height && params.layout.size.width >= 568.0
        let isSystemLayout = sidePlacement == nil && !isCompact && !isWide

        var keyboardBottomInset: CGFloat = 0.0
        if let currentController = self.currentController {
            if let tabBarSearchState = currentController.tabBarSearchState, tabBarSearchState.isActive, let inputHeight = params.layout.inputHeight, inputHeight != 0.0 {
                keyboardBottomInset = inputHeight + 8.0
            }
        }

        var sideInset: CGFloat = 12.0
        if max(panelsBottomInset, keyboardBottomInset) <= 28.0 {
            sideInset = 20.0
        }

        // OldGram: the design system's own bar takes this one's place.
        if let customBar = self.customBar {
            return self.updateCustomBar(customBar, params: params, panelsBottomInset: panelsBottomInset, sideInset: sideInset, transition: transition)
        }
        
        let tabBarBottomInset: CGFloat
        let tabBarSideInset: CGFloat
        if isSystemLayout {
            // iOS 27 floats the bar at least 21pt above the bottom edge and from the sides (`minimumPlatterInsets`),
            // and higher by as much as the safe area reaches past the home affordance's 21pt allowance in a 34pt
            // portrait inset.
            tabBarBottomInset = max(max(21.0, params.layout.insets(options: []).bottom - 13.0), keyboardBottomInset)
            tabBarSideInset = 21.0
        } else {
            tabBarBottomInset = max(panelsBottomInset, keyboardBottomInset)
            tabBarSideInset = sideInset
        }

        let previousAppliedPlacement = self.tabBarView.view == nil ? nil : self.appliedPlacement
        let appliedPlacement = TabBarAppliedPlacement(placement: sidePlacement, containerSize: params.layout.size, isHidden: self.tabBarHidden)
        self.appliedPlacement = appliedPlacement
        // Folding or unfolding switches the axis without animation. A rotation that moves the vertical bar
        // fades it from its old place to its new one instead of moving it across the screen.
        var transition = transition
        var tabBarFrameTransition = transition
        var crossfadeDuration: Double?
        switch tabBarPlacementChange(from: previousAppliedPlacement, to: appliedPlacement) {
        case .animate:
            break
        case .immediate:
            transition = .immediate
            tabBarFrameTransition = .immediate
        case .crossfade:
            tabBarFrameTransition = .immediate
            if case let .animated(duration, _) = transition {
                crossfadeDuration = duration
            }
        }
        
        var selectedId: AnyHashable?
        if self.selectedIndex < self.tabBarItems.count {
            selectedId = ObjectIdentifier(self.tabBarItems[self.selectedIndex].item)
        }
        var tabBarTransition = ComponentTransition(transition)
        if self.isChangingSelectedIndex {
            self.isChangingSelectedIndex = false
            tabBarTransition = .spring(duration: 0.4)
        }
        if self.tabBarView.view == nil {
            tabBarTransition = .immediate
        }
        let tabBarSize = self.tabBarView.update(
            transition: tabBarTransition,
            component: AnyComponent(TabBarComponent(
                theme: self.theme,
                strings: self.strings,
                items: self.tabBarItems.map { item in
                    let itemId = AnyHashable(ObjectIdentifier(item.item))
                    
                    let index = self.tabBarItems.firstIndex(where: { AnyHashable(ObjectIdentifier($0.item)) == itemId }) ?? 0
                    
                    return TabBarComponent.Item(
                        content: .tabBarItem(item.item),
                        action: { [weak self] isLongTap in
                            guard let self else {
                                return
                            }
                            if let index = self.tabBarItems.firstIndex(where: { AnyHashable(ObjectIdentifier($0.item)) == itemId }) {
                                self.itemSelected(index, isLongTap, [])
                            }
                        },
                        doubleTapAction: self.itemHasDoubleTapAction(index) ? { [weak self] in
                            guard let self else {
                                return
                            }
                            if let index = self.tabBarItems.firstIndex(where: { AnyHashable(ObjectIdentifier($0.item)) == itemId }) {
                                self.itemDoubleTapped(index)
                            }
                        } : nil,
                        contextAction: { [weak self] gesture, sourceView in
                            guard let self else {
                                return
                            }
                            if let index = self.tabBarItems.firstIndex(where: { AnyHashable(ObjectIdentifier($0.item)) == itemId }) {
                                self.contextAction(index, sourceView, gesture)
                            }
                        }
                    )
                },
                search: sidePlacement != nil ? nil : self.currentController?.tabBarSearchState.flatMap { tabBarSearchState in
                    return TabBarComponent.Search(
                        isActive: tabBarSearchState.isActive,
                        activate: { [weak self] in
                            guard let self else {
                                return
                            }
                            self.activateSearch()
                        },
                        deactivate: { [weak self] in
                            guard let self else {
                                return
                            }
                            self.deactivateSearch()
                        }
                    )
                },
                selectedId: selectedId,
                outerInsets: UIEdgeInsets(top: 0.0, left: tabBarSideInset, bottom: tabBarBottomInset, right: tabBarSideInset),
                axis: sidePlacement == nil ? .horizontal : .vertical,
                isCompact: isCompact,
                usesSystemLayout: !isWide
            )),
            environment: {},
            containerSize: sidePlacement?.frame.size ?? CGSize(width: params.layout.size.width - tabBarSideInset * 2.0, height: 100.0)
        )
        let tabBarFrame: CGRect
        if let sidePlacement {
            tabBarFrame = self.tabBarHidden ? sidePlacement.hiddenFrame(containerWidth: params.layout.size.width) : sidePlacement.frame
        } else {
            let centeredX: CGFloat
            if isSystemLayout {
                // UIKit rounds the centered bar to pixels half away from zero.
                centeredX = floor((params.layout.size.width - tabBarSize.width) * 0.5 * UIScreenScale + 0.5) / UIScreenScale
            } else {
                centeredX = floor((params.layout.size.width - tabBarSize.width) * 0.5)
            }
            tabBarFrame = CGRect(origin: CGPoint(x: centeredX, y: params.layout.size.height - (self.tabBarHidden ? 0.0 : (tabBarSize.height + tabBarBottomInset))), size: tabBarSize)
        }
        
        if let tabBarComponentView = self.tabBarView.view {
            if tabBarComponentView.superview == nil {
                self.view.addSubview(tabBarComponentView)
            }
            let tabBarAlpha: CGFloat = params.toolbar == nil ? 1.0 : 0.0
            if let crossfadeDuration, let previousAppliedPlacement, let previousPlacement = previousAppliedPlacement.placement {
                if !previousAppliedPlacement.isHidden && tabBarComponentView.alpha > 0.0, let snapshotView = tabBarComponentView.snapshotView(afterScreenUpdates: false) {
                    snapshotView.frame = previousPlacement.movedFrame(from: previousAppliedPlacement.containerSize, to: params.layout.size)
                    self.view.insertSubview(snapshotView, aboveSubview: tabBarComponentView)
                    snapshotView.layer.animateAlpha(from: 1.0, to: 0.0, duration: crossfadeDuration * 0.5, removeOnCompletion: false, completion: { [weak snapshotView] _ in
                        snapshotView?.removeFromSuperview()
                    })
                }
                if !self.tabBarHidden && tabBarAlpha > 0.0 {
                    tabBarComponentView.layer.animateAlpha(from: 0.0, to: tabBarAlpha, duration: crossfadeDuration * 0.5, delay: crossfadeDuration * 0.5)
                }
            }
            tabBarFrameTransition.updateFrame(view: tabBarComponentView, frame: tabBarFrame)
            transition.updateAlpha(layer: tabBarComponentView.layer, alpha: tabBarAlpha)
            // A hidden bar is moved below the screen, not removed: VoiceOver must not reach it there.
            tabBarComponentView.accessibilityElementsHidden = self.tabBarHidden
        }
        
        tabBarFrameTransition.updateFrame(node: self.disabledOverlayNode, frame: tabBarFrame)
        
        let toolbarHeight = 44.0
        let toolbarFrame: CGRect
        if sidePlacement != nil {
            toolbarFrame = tabBarSideToolbarFrame(layout: params.layout, sideMargin: sideInset, bottomInset: panelsBottomInset, height: toolbarHeight)
        } else {
            toolbarFrame = CGRect(origin: CGPoint(x: sideInset, y: params.layout.size.height - panelsBottomInset - toolbarHeight), size: CGSize(width: params.layout.size.width - sideInset * 2.0, height: toolbarHeight))
        }
        
        // OldGram: in `updateToolbar`, which the design system's own bar shares.
        self.updateToolbar(params: params, toolbarFrame: toolbarFrame, transition: transition)
        
        if sidePlacement != nil {
            // The content already keeps clear of the strip through the side safe inset; only the edit
            // toolbar at the bottom needs an inset.
            return params.toolbar != nil ? panelsBottomInset + toolbarHeight : nil
        }
        return params.layout.size.height - tabBarFrame.minY
    }
    
    /// OldGram: the design system's own bar (`customBar`), docked at the bottom across the full width, under the
    /// overlay that disables it; while the current tab has an edit toolbar, the toolbar is shown in its place and the
    /// bar fades out. Returns the bottom inset the current tab gets: the bar's height, or the toolbar's if that reaches
    /// higher.
    private func updateCustomBar(_ customBar: TabBarControllerCustomBar, params: Params, panelsBottomInset: CGFloat, sideInset: CGFloat, transition: ContainedViewLayoutTransition) -> CGFloat {
        // What the floating bar's next layout would start from.
        self.appliedPlacement = nil
        self.isChangingSelectedIndex = false
        
        // As Telegram's docked bar was: above the keyboard in a regular-width layout.
        var options: ContainerViewLayoutInsetOptions = []
        if params.layout.metrics.widthClass == .regular {
            options.insert(.input)
        }
        let barHeight = customBar.update(
            items: self.tabBarItems.map { $0.item },
            selectedIndex: self.selectedIndex,
            theme: self.theme,
            width: params.layout.size.width,
            bottomInset: params.layout.insets(options: options).bottom,
            transition: transition
        )
        self.customBarHeight = barHeight
        // A hidden bar is moved below the screen, a little further than its height, so that nothing it draws just
        // above its top edge (a shadow) stays in sight.
        let hiddenOffset: CGFloat = 8.0
        let barFrame = CGRect(origin: CGPoint(x: 0.0, y: params.layout.size.height + (self.tabBarHidden ? hiddenOffset : -barHeight)), size: CGSize(width: params.layout.size.width, height: barHeight))
        let barAlpha: CGFloat = params.toolbar == nil ? 1.0 : 0.0
        
        let barView = customBar.view
        if barView.superview !== self.view {
            barView.frame = barFrame
            barView.alpha = barAlpha
            self.view.addSubview(barView)
            // The overlay that disables the bar stays above it.
            self.disabledOverlayNode.frame = barFrame
            self.addSubnode(self.disabledOverlayNode)
            self.view.bringSubviewToFront(self.disabledOverlayNode.view)
        }
        transition.updateFrame(view: barView, frame: barFrame)
        transition.updateAlpha(layer: barView.layer, alpha: barAlpha)
        // VoiceOver must not reach the bar below the screen or under the toolbar.
        barView.accessibilityElementsHidden = self.tabBarHidden || params.toolbar != nil
        transition.updateFrame(node: self.disabledOverlayNode, frame: barFrame)
        // Nor does the overlay of a disabled bar cover the toolbar shown in the bar's place, or take its taps.
        self.disabledOverlayNode.isHidden = params.toolbar != nil
        
        // Where the floating bar's toolbar is.
        let toolbarHeight: CGFloat = 44.0
        let toolbarFrame = CGRect(origin: CGPoint(x: sideInset, y: params.layout.size.height - panelsBottomInset - toolbarHeight), size: CGSize(width: params.layout.size.width - sideInset * 2.0, height: toolbarHeight))
        self.updateToolbar(params: params, toolbarFrame: toolbarFrame, transition: transition)
        
        if params.toolbar != nil {
            return max(barHeight, panelsBottomInset + toolbarHeight)
        }
        return barHeight
    }
    
    /// OldGram: the custom bar and the overlay that disables it, above the tabs' content.
    private func bringCustomBarToFront(_ customBar: TabBarControllerCustomBar) {
        if customBar.view.superview === self.view {
            self.view.bringSubviewToFront(customBar.view)
        }
        if self.disabledOverlayNode.supernode === self {
            self.view.bringSubviewToFront(self.disabledOverlayNode.view)
        }
    }
    
    /// OldGram: moved out of `updateImpl` unchanged, for the design system's own bar to share. The edit toolbar
    /// (`ViewController.toolbar`) at `toolbarFrame` while the current tab has one; it fades out when it goes.
    private func updateToolbar(params: Params, toolbarFrame: CGRect, transition: ContainedViewLayoutTransition) {
        if let toolbarData = params.toolbar {
            let toolbar: ComponentView<Empty>
            var toolbarTransition = ComponentTransition(transition)
            if let current = self.toolbar {
                toolbar = current
            } else {
                toolbar = ComponentView()
                self.toolbar = toolbar
                toolbarTransition = .immediate
            }
            
            let _ = toolbar.update(
                transition: toolbarTransition,
                component: AnyComponent(GlassControlPanelComponent(
                    theme: self.theme,
                    leftItem: toolbarData.leftAction.flatMap { value in
                        return GlassControlPanelComponent.Item(
                            items: [GlassControlGroupComponent.Item(
                                id: "left_" + value.title,
                                content: .text(value.title),
                                foregroundColor: value.customTitleColor,
                                action: value.isEnabled ? { [weak self] in
                                    guard let self else {
                                        return
                                    }
                                    self.toolbarActionSelected(.left)
                                } : nil
                            )],
                            background: .panel
                        )
                    },
                    centralItem: toolbarData.middleAction.flatMap { value in
                        return GlassControlPanelComponent.Item(
                            items: [GlassControlGroupComponent.Item(
                                id: "right_" + value.title,
                                content: .text(value.title),
                                foregroundColor: value.customTitleColor,
                                action: value.isEnabled ? { [weak self] in
                                    guard let self else {
                                        return
                                    }
                                    self.toolbarActionSelected(.middle)
                                } : nil
                            )],
                            background: .panel
                        )
                    },
                    rightItem: toolbarData.rightAction.flatMap { value in
                        return GlassControlPanelComponent.Item(
                            items: [GlassControlGroupComponent.Item(
                                id: "right_" + value.title,
                                content: .text(value.title),
                                foregroundColor: value.customTitleColor,
                                action: value.isEnabled ? { [weak self] in
                                    guard let self else {
                                        return
                                    }
                                    self.toolbarActionSelected(.right)
                                } : nil
                            )],
                            background: .panel
                        )
                    },
                    centerAlignmentIfPossible: true
                )),
                environment: {},
                containerSize: toolbarFrame.size
            )
            
            if let toolbarView = toolbar.view {
                if toolbarView.superview == nil {
                    self.view.addSubview(toolbarView)
                    toolbarView.alpha = 0.0
                }
                toolbarTransition.setFrame(view: toolbarView, frame: toolbarFrame)
                ComponentTransition(transition).setAlpha(view: toolbarView, alpha: 1.0)
            }
        } else if let toolbar = self.toolbar {
            self.toolbar = nil
            if let toolbarView = toolbar.view {
                ComponentTransition(transition).setAlpha(view: toolbarView, alpha: 0.0, completion: { [weak toolbarView] _ in
                    toolbarView?.removeFromSuperview()
                })
            }
        }
    }
    
    func frameForControllerTab(at index: Int) -> CGRect? {
        // OldGram: the design system's own bar's item while it is set.
        if let customBar = self.customBar {
            guard let itemFrame = customBar.frameForItem(at: index) else {
                return nil
            }
            return self.view.convert(itemFrame, from: customBar.view)
        }
        guard let tabBarView = self.tabBarView.view as? TabBarComponent.View else {
            return nil
        }
        guard let itemFrame = tabBarView.frameForItem(at: index) else {
            return nil
        }
        return self.view.convert(itemFrame, from: tabBarView)
    }
    
    func isPointInsideContentArea(point: CGPoint) -> Bool {
        // OldGram: above the design system's own bar while it is set.
        if let customBar = self.customBar {
            guard customBar.view.superview === self.view else {
                return false
            }
            return point.y < customBar.view.frame.minY
        }
        guard let tabBarView = self.tabBarView.view else {
            return false
        }
        if let sidePlacement = self.appliedPlacement?.placement {
            switch sidePlacement.edge {
            case .left:
                return point.x > tabBarView.frame.maxX
            case .right:
                return point.x < tabBarView.frame.minX
            }
        }
        if point.y < tabBarView.frame.minY {
            return true
        }
        return false
    }
    
    func updateTabBarItems(items: [TabBarNodeItem]) {
        self.tabBarItems = items
        self.requestUpdate()
    }
    
    func updateSelectedIndex(index: Int) {
        self.selectedIndex = index
        self.isChangingSelectedIndex = true
        self.requestUpdate()
    }
}
