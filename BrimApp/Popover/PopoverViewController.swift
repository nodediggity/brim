import BrimCore
import Cocoa

/// The content scrolls beyond the height `ContentHeight` allows it. Grown, the popover shows the inspector's or Compare's
/// pane below its header instead of its content and menu.
final class PopoverViewController: NSViewController {
    let header = PopoverHeaderBar()
    let banner = PausedBannerBar()
    let content = PopoverContentStack()
    let menuRows = PopoverMenuRows()
    let scrollView = NSScrollView()
    let inspectorBar = InspectorBarView()
    let inspectorContent = InspectorContentStack()
    let compareBar = CompareBarView()
    let compareContent = CompareContentView()
    /// The visible height of the screen the popover opens on, which the grown pane fits within.
    var screenHeight: CGFloat? {
        didSet { paneHeight.constant = Self.paneHeight(screenHeight: screenHeight) }
    }
    var isGrown: Bool { !pane.isHidden }
    var motion = MotionPlayer()

    private static let width: CGFloat = 360
    private static let grownWidth: CGFloat = 900

    private let body = NSStackView()
    private var height = ContentHeight()
    private lazy var heightConstraint = scrollView.heightAnchor.constraint(equalToConstant: height.value)
    private let pane = NSStackView()
    private lazy var inspectorScroll = PaneScrollView(inspectorContent)
    private lazy var compareScroll = PaneScrollView(compareContent)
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
            body.widthAnchor.constraint(equalToConstant: Self.width),
            body.leadingAnchor.constraint(equalTo: document.leadingAnchor), body.topAnchor.constraint(equalTo: document.topAnchor),
            body.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            banner.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20),
            content.widthAnchor.constraint(equalTo: body.widthAnchor, constant: -20),
        ])
    }

    private func buildPane() {
        let views = [Self.divider(), inspectorBar, compareBar, Self.divider(), inspectorScroll, compareScroll]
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
        switch viewModel {
        case .inspector(let inspector):
            inspectorBar.display(inspector.header, view: inspector.view, canCompare: inspector.canCompare, session: inspector.content.session)
            inspectorContent.display(inspector.content)
        case .compare(let compare):
            compareBar.display(compare.bar)
            compareContent.display(compare.content)
        case nil: break
        }
        // The inspector, shown again, comes in as it is rather than moving from what it showed before.
        if case .inspector = viewModel {
        } else {
            inspectorBar.forget()
            inspectorContent.forget()
        }
        let isComparing = if case .compare = viewModel { true } else { false }
        let entersCompare = isComparing && compareScroll.isHidden
        let isGrown = viewModel != nil
        let resized = isGrown != self.isGrown
        let picture = resized && motion.animates(view, as: .expand) ? MotionPlayer.picture(of: view) : nil
        let shownPane: [NSView] = isComparing ? [compareBar, compareScroll] : [inspectorBar, inspectorScroll]
        let paneSwitched = isGrown && self.isGrown && shownPane.contains(where: \.isHidden)
        for view in [inspectorBar, inspectorScroll] as [NSView] { view.isHidden = isComparing }
        for view in [compareBar, compareScroll] as [NSView] { view.isHidden = !isComparing }
        for view in normalViews { view.isHidden = isGrown }
        pane.isHidden = !isGrown
        widthConstraint.constant = isGrown ? Self.grownWidth : Self.width
        if resized {
            for arriving in isGrown ? [pane] : normalViews { motion.play(.appear(from: nil), on: arriving, as: .expand) }
            if let picture { motion.playExit(of: picture, over: view, to: nil, as: .expand) }
        } else if paneSwitched {
            for arriving in shownPane { motion.play(.appear(from: nil), on: arriving, as: .layout) }
        }
        // AppKit focuses the first picker as Compare shows; its focus ring should show only once the keyboard moves.
        if entersCompare { view.window?.makeFirstResponder(nil) }
    }
}
