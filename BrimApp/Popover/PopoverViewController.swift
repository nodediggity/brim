import Cocoa

/// The popover, 360 wide: the header, the content with the paused banner over the screen, a divider and the menu rows.
/// The content scrolls beyond the height `ContentHeight` allows it.
final class PopoverViewController: NSViewController {
    let header = PopoverHeaderBar()
    let banner = PausedBannerBar()
    let content = PopoverContentStack()
    let menuRows = PopoverMenuRows()
    let scrollView = NSScrollView()

    private let body = NSStackView()
    private var height = ContentHeight()
    private lazy var heightConstraint = scrollView.heightAnchor.constraint(equalToConstant: height.value)

    override func loadView() {
        body.setViews([banner, content], in: .top)
        body.orientation = .vertical
        body.spacing = 10
        body.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 10, right: 10)
        body.translatesAutoresizingMaskIntoConstraints = false
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(body)
        scrollView.documentView = document
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.verticalScrollElasticity = .automatic
        let divider = NSBox()
        divider.boxType = .separator
        let stack = NSStackView(views: [header, scrollView, divider, menuRows])
        stack.orientation = .vertical
        stack.spacing = 0
        for view in [header, scrollView, divider, menuRows] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            stack.widthAnchor.constraint(equalToConstant: 360),
            heightConstraint,
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            body.widthAnchor.constraint(equalToConstant: 360),
            body.leadingAnchor.constraint(equalTo: document.leadingAnchor), body.topAnchor.constraint(equalTo: document.topAnchor),
            body.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            banner.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20),
        ])
        view = stack
    }

    /// Fits the content's height to what it now shows.
    func fitContent() {
        guard let shown = content.shown else { return }
        height.fit(measured: measuredHeight(), layout: ContentHeight.Layout(shown))
        heightConstraint.constant = height.value
    }

    /// Lets the content take its natural height again, as when the popover reopens, keeping the whole popover within
    /// `room`.
    func releaseHeldHeight(within room: CGFloat = .greatestFiniteMagnitude) {
        let aroundTheContent = view.fittingSize.height - heightConstraint.constant
        height.release(measured: measuredHeight(), limit: room - aroundTheContent)
        heightConstraint.constant = height.value
    }

    private func measuredHeight() -> CGFloat {
        body.layoutSubtreeIfNeeded()
        return body.fittingSize.height
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
