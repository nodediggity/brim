import BrimCore
import Cocoa

/// Compare's bar in the grown popover: Back, its title, and Open in Window.
final class CompareBarView: NSView {
    var onBack: () -> Void = {}
    var onOpenInWindow: () -> Void = {}

    let back = ActionButton.paneBack()
    let openInWindow = ActionButton.openInWindow()
    private let row = NSStackView()

    init() {
        super.init(frame: .zero)
        back.onPress = { [weak self] in self?.onBack() }
        openInWindow.onPress = { [weak self] in self?.onOpenInWindow() }
        row.spacing = 12
        row.alignment = .centerY
        row.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        addPinned(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ bar: CompareBarViewModel) {
        back.toolTip = bar.backToolTip
        back.setAccessibilityLabel(bar.backTitle)
        openInWindow.toolTip = bar.openInWindowToolTip
        openInWindow.setAccessibilityLabel(bar.openInWindowTitle)
        row.setViews([back, .barTitles(bar.title, bar.subtitle), PopoverLayout.flexibleSpace(), openInWindow], in: .leading)
    }
}
