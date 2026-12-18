import BrimCore
import Cocoa

/// Builds the inspector window. It's presented as it's shown and on each refresh while it shows, its view switch going to
/// the inspector, Compare… to the Compare window on the inspected session, and Export to a save panel on the window.
@MainActor
enum InspectorComposer {
    static func window(
        tracking: Tracking, dependencies: AppDependencies, showCompareWindow: @escaping () -> Void, showPrivacySettings: @escaping () -> Void = {}
    ) -> InspectorWindowController {
        let window = InspectorWindowController()
        window.orderFront = dependencies.orderFront
        let presenter = InspectorPresenter(window: WeakInspectorWindowView(window), host: dependencies.hostModel)
        window.onWillShow = { [weak tracking] in
            if let tracking { presenter.present(tracking.inspectorState) }
        }
        window.viewSwitch.onView = { [weak tracking] in tracking?.inspector.setView($0) }
        window.content.onOpenPrivacySettings = showPrivacySettings
        window.compare.onPress = { [weak tracking] in
            tracking?.compareInspectedInWindow()
            showCompareWindow()
        }
        window.export.onPress = { [weak tracking, weak window] in
            guard let tracking else { return }
            ExportComposer.export(tracking.exportInspected, dependencies: dependencies, window: window?.window)
        }
        window.refresh = { [weak tracking, weak window] in
            guard let tracking, window?.isShown == true else { return }
            presenter.present(tracking.inspectorState)
        }
        return window
    }
}

/// Lets the presenter reach the window without keeping it, since the window keeps the presenter through its actions.
@MainActor
private final class WeakInspectorWindowView: InspectorWindowView {
    private weak var view: (any InspectorWindowView)?

    init(_ view: any InspectorWindowView) {
        self.view = view
    }

    func display(_ viewModel: InspectorWindowViewModel) {
        view?.display(viewModel)
    }
}
