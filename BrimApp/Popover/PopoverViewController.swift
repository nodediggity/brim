import BrimCore
import Cocoa

/// The content scrolls beyond the height `ContentHeight` allows it. Grown, the popover shows a pane below its header
/// instead of its content and menu.
final class PopoverViewController: NSViewController {
    let header = PopoverHeaderBar()
    let banner = PausedBannerBar()
    let content = PopoverContentStack()
    let menuRows = PopoverMenuRows()
    let scrollView = NSScrollView()
    let inspectorBar = InspectorBarView()
    let inspectorContent = InspectorContentStack()
    /// The visible height of the screen the popover opens on, which the grown pane fits within.
    var screenHeight: CGFloat? {
        didSet { paneHeight.constant = Self.paneHeight(screenHeight: screenHeight) }
    }
    private(set) var isGrown = false

    private static let width: CGFloat = 360
    private static let grownWidth: CGFloat = 900

    private let body = NSStackView()
    private var height = ContentHeight()
    private lazy var heightConstraint = scrollView.heightAnchor.constraint(equalToConstant: height.value)
    private let pane = NSStackView()
    private lazy var paneHeight = pane.heightAnchor.constraint(equalToConstant: 0)
    private lazy var widthConstraint = view.widthAnchor.constraint(equalToConstant: Self.width)
    private var normalViews: [NSView] = []
    /// Measured while the popover is its own size, since the pane hides what's around the content while it has grown.
    private var aroundTheContent: CGFloat?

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
        buildPane()
        let stack = NSStackView(views: [header, scrollView, divider, menuRows, pane])
        stack.orientation = .vertical
        stack.spacing = 0
        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        normalViews = [scrollView, divider, menuRows]
        paneHeight.constant = Self.paneHeight(screenHeight: nil)
        paneHeight.isActive = true
        pane.isHidden = true
        view = stack
        NSLayoutConstraint.activate([
            widthConstraint,
            heightConstraint,
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            body.widthAnchor.constraint(equalToConstant: 360),
            body.leadingAnchor.constraint(equalTo: document.leadingAnchor), body.topAnchor.constraint(equalTo: document.topAnchor),
            body.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            banner.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20),
        ])
    }

    /// A divider, the pane's bar, a divider, then its content, which scrolls.
    private func buildPane() {
        let content = NSScrollView()
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addPinned(inspectorContent)
        content.documentView = document
        content.drawsBackground = false
        content.hasVerticalScroller = true
        content.autohidesScrollers = true
        document.widthAnchor.constraint(equalTo: content.contentView.widthAnchor).isActive = true
        let views = [Self.divider(), inspectorBar, Self.divider(), content]
        pane.setViews(views, in: .top)
        pane.orientation = .vertical
        pane.spacing = 0
        for view in views { view.widthAnchor.constraint(equalTo: pane.widthAnchor).isActive = true }
    }

    private static func divider() -> NSBox {
        let divider = NSBox()
        divider.boxType = .separator
        return divider
    }

    /// The pane's height: 760, or less on a short screen, so the grown popover clears the Dock.
    static func paneHeight(screenHeight: CGFloat?) -> CGFloat {
        min(760, (screenHeight ?? .infinity) - 110)
    }

    func fitContent() {
        guard let shown = content.shown else { return }
        height.fit(measured: measuredHeight(), layout: ContentHeight.Layout(shown))
        heightConstraint.constant = height.value
    }

    /// Lets the content take its natural height again, as when the popover reopens, keeping the whole popover within
    /// `room`.
    func releaseHeldHeight(within room: CGFloat = .greatestFiniteMagnitude) {
        if !isGrown { aroundTheContent = view.fittingSize.height - heightConstraint.constant }
        guard let aroundTheContent else { return }
        height.release(measured: measuredHeight(), limit: room - aroundTheContent)
        heightConstraint.constant = height.value
    }

    private func measuredHeight() -> CGFloat {
        body.layoutSubtreeIfNeeded()
        return body.fittingSize.height
    }
}

extension PopoverViewController: PopoverPaneView {
    func display(_ viewModel: PopoverPaneViewModel?) {
        if case let .inspector(inspector) = viewModel {
            inspectorBar.display(inspector.header, view: inspector.view)
            inspectorContent.display(inspector.content)
        }
        isGrown = viewModel != nil
        normalViews.forEach { $0.isHidden = isGrown }
        pane.isHidden = !isGrown
        widthConstraint.constant = isGrown ? Self.grownWidth : Self.width
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
