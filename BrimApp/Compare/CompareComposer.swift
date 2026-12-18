import BrimCore
import Cocoa

/// Builds the Compare window. It's presented as it's shown and on each refresh while it shows, its pickers going to
/// Compare's runs.
@MainActor
enum CompareComposer {
    static func window(tracking: Tracking, dependencies: AppDependencies) -> CompareWindowController {
        let window = CompareWindowController()
        window.orderFront = dependencies.orderFront
        let presenter = ComparePresenter(window: WeakCompareWindowView(window))
        window.onWillShow = { [weak tracking] in
            guard let tracking else { return }
            tracking.compareInWindow()
            presenter.present(tracking.compareState)
        }
        connect(window.content.pickers, to: tracking.compare)
        window.refresh = { [weak tracking, weak window] in
            guard let tracking, window?.isShown == true else { return }
            presenter.present(tracking.compareState)
        }
        return window
    }

    /// The pickers and the swap set Compare's runs, in the popover and the window alike.
    static func connect(_ pickers: ComparePickersView, to compare: CompareModel) {
        pickers.onPickA = { [weak compare] in compare?.setA($0) }
        pickers.onPickB = { [weak compare] in compare?.setB($0) }
        pickers.onSwap = { [weak compare] in compare?.swap() }
    }
}

/// Lets the presenter reach the window without keeping it, since the window keeps the presenter through its actions.
@MainActor
private final class WeakCompareWindowView: CompareWindowView {
    private weak var view: (any CompareWindowView)?

    init(_ view: any CompareWindowView) {
        self.view = view
    }

    func display(_ viewModel: CompareWindowViewModel) {
        view?.display(viewModel)
    }
}
