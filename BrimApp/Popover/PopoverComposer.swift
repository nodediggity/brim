import BrimCore
import Cocoa

/// Builds the popover in the panel that hangs from the status item. The model is presented as the panel opens and
/// while it's shown, and the popover's actions go to the model or the system.
@MainActor
enum PopoverComposer {
    static func panel(model: LiveModel, dependencies: LiveDependencies) -> MenuBarPanelController {
        let popover = PopoverViewController()
        _ = popover.view
        let panel = MenuBarPanelController(content: popover)
        let presenter = PopoverPresenter(
            header: popover.header, banner: popover.banner, content: popover.content, menu: popover.menuRows, host: dependencies.hostModel)

        popover.header.onTogglePause = { [weak model] in model.map { $0.setPaused(!$0.isPaused) } }
        popover.banner.onResume = { [weak model] in model?.setPaused(false) }
        popover.content.onSelect = { [weak model] in model?.select($0) }
        popover.content.onShowEnded = { [weak model] in model?.showEndedSessions() }
        popover.content.onSessionAction = { [weak model] action, key in
            switch action {
            case .rename: model?.startRenaming(key)
            case .clearName: model?.rename(key, to: "")
            }
        }
        popover.content.onCommitRename = { [weak model] in model?.commitRenaming(to: $0) }
        popover.content.onCancelRename = { [weak model] in model?.cancelRenaming() }
        popover.content.onBack = { [weak model] in model?.goBack() }
        popover.content.onFilter = { [weak model] in model?.filter($0) }
        popover.content.emptyStateActions = EmptyStateActions(openSettings: dependencies.openSettings, openSimulator: dependencies.openSimulator)
        popover.menuRows.onStartDemo = { [weak model] in model?.startDemo() }
        popover.menuRows.onStopDemo = { [weak model] in model?.stopDemo() }
        popover.menuRows.onQuit = { NSApp.terminate(nil) }
        panel.onEscape = { [weak model, weak panel] in
            if model?.goBack() != true { panel?.close() }
        }

        // The actions are in place before the first presentation builds the views that use them.
        panel.onWillShow = { [weak model] room in
            if let model {
                // Each opening lists every session; the panel isn't shown yet, so this change presents nothing.
                model.filter(nil)
                presenter.present(model)
            }
            popover.releaseHeldHeight(within: room)
        }
        model.onChange = { [weak model, weak panel] in
            guard let model, let panel, panel.isShown, presenter.present(model) else { return }
            popover.fitContent()
            panel.fitToContent()
        }
        return panel
    }
}
