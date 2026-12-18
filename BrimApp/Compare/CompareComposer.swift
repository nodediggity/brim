import BrimCore
import Cocoa

/// Builds the Compare window. It's presented as it's shown and on each refresh while it shows, its pickers going to
/// Compare's runs.
@MainActor
enum CompareComposer {
    static func window(tracking: Tracking, dependencies: AppDependencies) -> CompareWindowController {
        let window = CompareWindowController()
        window.orderFront = dependencies.orderFront
        let presenter = ComparePresenter(window: WeakRefVirtualProxy(window))
        // Chooses the runs it shows: those chosen before, else the latest two.
        window.onWillShow = { [weak compare = tracking.compare] in compare?.choose(b: nil) }
        window.present = { [weak tracking] in
            if let tracking { presenter.present(tracking.compareState) }
        }
        connect(window.content.pickers, to: tracking.compare)
        return window
    }

    /// The pickers and the swap set Compare's runs, in the popover and the window alike.
    static func connect(_ pickers: ComparePickersView, to compare: CompareModel) {
        pickers.onPickA = { [weak compare] in compare?.setA($0) }
        pickers.onPickB = { [weak compare] in compare?.setB($0) }
        pickers.onSwap = { [weak compare] in compare?.swap() }
    }
}
