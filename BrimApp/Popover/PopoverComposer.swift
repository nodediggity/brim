import BrimCore
import Cocoa

/// Builds the popover in the panel that hangs from the status item. It's presented as the panel opens and while it's
/// shown, and its actions go to the popover's model, the tracking or the system.
@MainActor
enum PopoverComposer {
    static func panel(
        tracking: Tracking, dependencies: AppDependencies, showSettings: @escaping () -> Void = {}, showSourcesSettings: @escaping () -> Void = {},
        showPrivacySettings: @escaping () -> Void = {}, showInspectorWindow: @escaping () -> Void = {},
        showCompareWindow: @escaping () -> Void = {}
    ) -> MenuBarPanelController {
        let popover = PopoverViewController()
        _ = popover.view
        let panel = MenuBarPanelController(content: popover)
        panel.orderFront = dependencies.orderFront
        let presenter = PopoverPresenter(
            header: popover.header, banner: popover.banner, content: popover.content, menu: popover.menuRows, pane: popover,
            host: dependencies.hostModel)

        popover.header.onTogglePause = { [weak tracking] in tracking?.togglePause() }
        popover.banner.onResume = { [weak tracking] in tracking?.setPaused(false) }
        let model = tracking.popover
        popover.content.listActions.onSelect = { [weak model] in model?.select($0) }
        popover.content.onShowEnded = { [weak model] in model?.showEndedSessions() }
        let relaunches = tracking.relaunches
        popover.content.listActions.onRelaunch = { [weak relaunches] in relaunches?.relaunch($0.process, bundleID: $0.bundleID) }
        popover.content.listActions.onDismissRelaunch = { [weak relaunches] in relaunches?.dismiss($0) }
        popover.content.listActions.onAction = { [weak model, weak relaunches] action, key in
            switch action {
            case .rename: model?.startRenaming(key)
            case .clearName: model?.rename(key, to: "")
            case .relaunch(let target): relaunches?.relaunch(target.process, bundleID: target.bundleID)
            }
        }
        popover.content.onCommitRename = { [weak model] in model?.commitRenaming(to: $0) }
        popover.content.onCancelRename = { [weak model] in model?.cancelRenaming() }
        popover.content.onBack = { [weak model] in model?.goBack() }
        popover.content.listActions.onFilter = { [weak model] in model?.filter($0) }
        let inspector = tracking.inspector
        popover.content.onOpenInspector = { [weak inspector] in inspector?.open(preferring: $0) }
        popover.menuRows.onOpenInspector = { [weak tracking] in tracking?.openInspector() }
        popover.inspectorBar.back.onPress = { [weak inspector] in inspector?.closePane() }
        popover.inspectorContent.onOpenPrivacySettings = showPrivacySettings
        popover.inspectorBar.viewSwitch.onView = { [weak inspector] in inspector?.setView($0) }
        popover.inspectorBar.openInWindow.onPress = { [weak inspector] in
            inspector?.closePane()
            showInspectorWindow()
        }
        popover.menuRows.onCompare = { [weak tracking] in tracking?.openCompare() }
        popover.inspectorBar.compare.onPress = { [weak tracking] in tracking?.compareInspected() }
        popover.menuRows.onExport = { [weak tracking] in
            guard let tracking else { return }
            ExportComposer.export({ await tracking.export(view: $0, locale: $1) }, dependencies: dependencies)
        }
        popover.inspectorBar.export.onPress = { [weak tracking] in
            guard let tracking else { return }
            ExportComposer.export({ await tracking.export(inspected: true, view: $0, locale: $1) }, dependencies: dependencies)
        }
        let compare = tracking.compare
        popover.compareBar.back.onPress = { [weak compare] in compare?.closePane() }
        popover.compareBar.openInWindow.onPress = { [weak tracking] in
            tracking?.moveCompareToWindow()
            showCompareWindow()
        }
        CompareComposer.connect(popover.compareContent.pickers, to: compare)
        popover.content.emptyStateActions = EmptyStateActions(
            openSettings: dependencies.openAppleIntelligenceSettings, openSimulator: dependencies.openSimulator,
            openSourcesSettings: showSourcesSettings)
        popover.menuRows.onShowSettings = showSettings
        popover.menuRows.onQuit = { NSApp.terminate(nil) }
        panel.onEscape = { [weak tracking, weak panel] in
            if tracking?.goBack() != true { panel?.close() }
        }

        // The actions are in place before the first presentation builds the views that use them.
        panel.onWillShow = { [weak tracking] room, screenHeight in
            popover.screenHeight = screenHeight
            if let tracking {
                // Each opening lists every session; the panel isn't shown yet, so this change presents nothing.
                tracking.popover.filter(nil)
                presenter.present(tracking.popoverState)
            }
            popover.releaseHeldHeight(within: room)
        }
        panel.refresh = { [weak tracking, weak panel] in
            guard let tracking, let panel, panel.isShown else { return }
            let (shown, wasGrown) = (popover.content.shown, popover.isGrown)
            guard presenter.present(tracking.popoverState) else { return }
            popover.fitContent()
            panel.fitToContent(as: resizing(from: shown, wasGrown: wasGrown, to: popover))
        }
        return panel
    }

    /// Growing into a pane or back expands; a change of screen the user made moves; what live events change is sized
    /// at once.
    private static func resizing(from shown: PopoverContentViewModel?, wasGrown: Bool, to popover: PopoverViewController) -> Motion? {
        if popover.isGrown != wasGrown { return .expand }
        guard let shown, let new = popover.content.shown, case .navigated = PopoverContentChange(from: shown, to: new) else { return nil }
        return .layout
    }
}
