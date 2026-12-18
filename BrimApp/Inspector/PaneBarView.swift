import Cocoa

/// A pane's bar in the grown popover: Back, what the pane shows between, and Open in Window.
class PaneBarView: NSView {
    let back = ActionButton.paneBack()
    let openInWindow = ActionButton.openInWindow()
    let row = NSStackView()

    init() {
        super.init(frame: .zero)
        row.spacing = 12
        row.alignment = .centerY
        row.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        addPinned(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(_ middle: [NSView], backTitle: String, backToolTip: String, openTitle: String, openToolTip: String) {
        back.toolTip = backToolTip
        back.setAccessibilityLabel(backTitle)
        openInWindow.toolTip = openToolTip
        openInWindow.setAccessibilityLabel(openTitle)
        row.setViews([back] + middle + [openInWindow], in: .leading)
    }
}
