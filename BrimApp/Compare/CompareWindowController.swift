import BrimCore
import Cocoa

/// The one Compare window: the pickers and the comparison.
final class CompareWindowController: PaneWindowController, CompareWindowView {
    let content = CompareContentView()

    init() {
        super.init(frameName: "Compare", minimumHeight: 620)
        window?.contentView = PaneScrollView(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: CompareWindowViewModel) {
        window?.title = viewModel.windowTitle
        content.display(viewModel.content)
    }
}
