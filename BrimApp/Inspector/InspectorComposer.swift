import BrimCore
import Cocoa

/// Builds the inspector window. It's presented as it's shown and after each change while it shows, its view switch
/// going to the inspector.
@MainActor
enum InspectorComposer {
    static func window(tracking: Tracking, dependencies: AppDependencies) -> InspectorWindowController {
        let window = InspectorWindowController()
        let presenter = InspectorPresenter(window: WeakInspectorWindowView(window), host: dependencies.hostModel)
        window.onWillShow = { [weak tracking] in
            if let tracking { presenter.present(tracking.inspectorState) }
        }
        window.viewSwitch.onView = { [weak tracking] in tracking?.inspector.setView($0) }
        // The popover already listens for changes; the window listens after it.
        let popover = tracking.onChange
        tracking.onChange = { [weak tracking, weak window] in
            popover?()
            guard let tracking, window?.window?.isVisible == true else { return }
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
