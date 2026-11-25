import Cocoa

/// The popover, 360 wide: the header, the content with the paused banner over the screen, a divider and the menu rows.
final class PopoverViewController: NSViewController {
    let header = PopoverHeaderBar()
    let banner = PausedBannerBar()
    let content = PopoverContentStack()
    let menuRows = PopoverMenuRows()

    override func loadView() {
        let body = NSStackView(views: [banner, content])
        body.orientation = .vertical
        body.spacing = 10
        body.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 10, right: 10)
        let divider = NSBox()
        divider.boxType = .separator
        let stack = NSStackView(views: [header, body, divider, menuRows])
        stack.orientation = .vertical
        stack.spacing = 0
        stack.detachesHiddenViews = true
        for view in [header, body, divider, menuRows] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        for view in [banner, content] {
            view.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20).isActive = true
        }
        stack.widthAnchor.constraint(equalToConstant: 360).isActive = true
        view = stack
    }
}
