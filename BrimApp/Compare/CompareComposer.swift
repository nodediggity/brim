import BrimCore
import Cocoa

/// Builds the Compare window. It's presented as it's shown and on each refresh while it shows, its pickers going to
/// Compare's runs.
@MainActor
enum CompareComposer {
    static func window(tracking: Tracking) -> CompareWindowController {
        let window = CompareWindowController()
        let presenter = ComparePresenter(window: WeakCompareWindowView(window))
        let compare = tracking.compare
        window.onWillShow = { [weak tracking] in
            guard let tracking else { return }
            // Keeps the runs chosen before; without them, the window compares the latest two.
            tracking.compare.choose(b: nil)
            presenter.present(tracking.compareState)
        }
        window.content.pickers.onPickA = { [weak compare] in compare?.setA($0) }
        window.content.pickers.onPickB = { [weak compare] in compare?.setB($0) }
        window.content.pickers.onSwap = { [weak compare] in compare?.swap() }
        window.refresh = { [weak tracking, weak window] in
            guard let tracking, window?.window?.isVisible == true else { return }
            presenter.present(tracking.compareState)
        }
        return window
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
