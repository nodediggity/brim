import BrimCore
import Cocoa

final class PopoverHeaderBar: NSView, PopoverHeaderView {
    var onTogglePause: () -> Void {
        get { pauseButton.onPress }
        set { pauseButton.onPress = newValue }
    }

    let hostModel: NSTextField = GivingWayLabel(labelWithString: "")
    let sources = NSStackView()
    let pauseButton: ActionButton = PauseButton()
    let problems = NSStackView()
    var motion = MotionPlayer()
    var postAccessibility: AccessibilityPost = NSAccessibility.post
    private var shown: PopoverHeaderViewModel?

    init() {
        super.init(frame: .zero)
        let icon = NSImageView(image: .symbol("rectangle.bottomhalf.filled", pointSize: 15, weight: .semibold) ?? NSImage())
        icon.contentTintColor = .labelColor
        icon.hideFromAccessibility()
        let name = NSTextField(labelWithString: String(localized: "Brim", comment: "The app's name in the popover's header."))
        name.font = .preferredFont(forTextStyle: .headline)
        hostModel.styleAsLabel(.callout, color: .secondaryLabelColor)
        sources.orientation = .horizontal
        sources.spacing = 8
        for view in [icon, name] {
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        pauseButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = NSStackView(views: [icon, name, hostModel, PopoverLayout.flexibleSpace(minimumWidth: 4), sources, pauseButton])
        row.spacing = 8
        // Hiding the host model when it's too narrow keeps its place, so hiding it doesn't change the layout.
        row.detachesHiddenViews = false
        row.edgeInsets = NSEdgeInsets(top: 10, left: Self.sideInset, bottom: 10, right: Self.sideInset)
        problems.orientation = .vertical
        problems.alignment = .leading
        problems.spacing = 2
        problems.edgeInsets = NSEdgeInsets(top: 0, left: Self.sideInset, bottom: 8, right: Self.sideInset)
        addPinned(PopoverLayout.column([row, problems], spacing: 0))
        // A row stack doesn't grow to its tallest view, so the pause button's height and padding are kept here.
        row.heightAnchor.constraint(greaterThanOrEqualTo: pauseButton.heightAnchor, constant: 20).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static let sideInset: CGFloat = 14

    func display(_ viewModel: PopoverHeaderViewModel) {
        hostModel.stringValue = viewModel.hostModel
        hostModel.toolTip = viewModel.hostModelToolTip
        let elements = shown != nil ? ShownElementsMotion.read(in: sources, motion: motion) : nil
        sources.setViews(viewModel.sources.map { SourceStatusView($0) }, in: .leading)
        if let elements { ShownElementsMotion.play(from: elements, in: sources, motion: motion) }
        announce(viewModel.announcements(since: shown), with: postAccessibility)
        shown = viewModel
        let lines = viewModel.problems.map { problem in
            PopoverLayout.wrapping(problem.text, .caption1, color: problem.severity == .failed ? .brimRed : .brimAmber)
        }
        problems.setViews(lines, in: .top)
        for line in lines { line.widthAnchor.constraint(equalTo: problems.widthAnchor, constant: -2 * Self.sideInset).isActive = true }
        problems.isHidden = lines.isEmpty
        let symbol =
            switch viewModel.pauseButton.action {
            case .pause: "pause.fill"
            case .resume: "play.fill"
            }
        pauseButton.image = .symbol(symbol, pointSize: 11, weight: .bold)
        pauseButton.toolTip = viewModel.pauseButton.toolTip
        pauseButton.setAccessibilityLabel(viewModel.pauseButton.accessibilityLabel)
    }
}

/// A source's mark and short label, read as one element with its full status. Its state is part of its key, so a
/// change of health fades it in.
private final class SourceStatusView: NSStackView, ShownElement {
    private(set) var elementKey: String?

    convenience init(_ viewModel: SourceStatusViewModel) {
        let (markColor, textColor): (NSColor, NSColor) =
            switch viewModel.state {
            case .running: (.brimBlue, .secondaryLabelColor)
            case .reconnecting: (.brimAmber, .brimAmber)
            case .problem: (.brimRed, .brimRed)
            case .off: (.tertiaryLabelColor, .tertiaryLabelColor)
            }
        let text = NSTextField.label(viewModel.text, .caption1, color: textColor)
        // Gives way only once the host model has.
        text.setContentCompressionResistancePriority(.init(760), for: .horizontal)
        self.init(views: [SourceMarkView(state: viewModel.state, color: markColor), text])
        orientation = .horizontal
        spacing = 3
        elementKey = "source \(viewModel.source.rawValue) \(viewModel.state)"
        toolTip = viewModel.accessibilityLabel
        readAsOne(.staticText, label: viewModel.accessibilityLabel)
    }
}

private final class SourceMarkView: NSView {
    private let state: SourceStatusViewModel.State
    private let color: NSColor
    /// A reconnecting source's ring turns, a turn a second.
    private lazy var idle = IdleMotion(
        start: { [weak self] in self?.layer?.add(Self.turning(around: Self.size), forKey: "brim.motion.rotation") },
        stop: { [weak self] in self?.layer?.removeAnimation(forKey: "brim.motion.rotation") })

    init(state: SourceStatusViewModel.State, color: NSColor) {
        self.state = state
        self.color = color
        super.init(frame: .zero)
        setAccessibilityElement(false)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        if state == .reconnecting { wantsLayer = true }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if state == .reconnecting { idle.follow(window) }
    }

    /// About the mark's centre, as a view's layer turns about its corner. Started as the mark joins a window, before
    /// it's laid out, so from its fixed size.
    private static func turning(around size: NSSize) -> CAAnimation {
        let centre = CATransform3DMakeTranslation(size.width / 2, size.height / 2, 0)
        let back = CATransform3DMakeTranslation(-size.width / 2, -size.height / 2, 0)
        let turn = CAKeyframeAnimation(keyPath: "transform")
        turn.values = (0...4).map { quarter in
            NSValue(
                caTransform3D: CATransform3DConcat(CATransform3DConcat(back, CATransform3DMakeRotation(-CGFloat(quarter) * .pi / 2, 0, 0, 1)), centre)
            )
        }
        turn.calculationMode = .linear
        turn.duration = 1
        turn.repeatCount = .infinity
        return turn
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static let size = NSSize(width: 10, height: 10)

    override var intrinsicContentSize: NSSize { Self.size }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSRect(x: 1.5, y: 1.5, width: 7, height: 7)
        switch state {
        case .running:
            color.setFill()
            NSBezierPath(ovalIn: circle).fill()
        case .off:
            color.setStroke()
            let ring = NSBezierPath(ovalIn: circle.insetBy(dx: 0.5, dy: 0.5))
            ring.lineWidth = 1
            ring.stroke()
        case .reconnecting:
            drawSymbol("circle.dotted", pointSize: 8, weight: .bold)
        case .problem:
            drawSymbol("exclamationmark.circle.fill", pointSize: 9, weight: .regular)
        }
    }

    /// Fits the symbol in the mark and tints it as a template, so its cut-outs stay clear.
    private func drawSymbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight) {
        guard let symbol = NSImage.symbol(name, pointSize: pointSize, weight: weight) else { return }
        let scale = min(bounds.width / symbol.size.width, bounds.height / symbol.size.height, 1)
        let size = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
        let rect = NSRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
        let tinted = NSImage(size: size, flipped: false) { [color] imageRect in
            symbol.draw(in: imageRect)
            color.setFill()
            imageRect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: rect)
    }
}

private final class PauseButton: ActionButton {
    convenience init() {
        self.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        contentTintColor = .labelColor
    }

    /// The symbol alone would size the button to itself.
    override var intrinsicContentSize: NSSize { NSSize(width: 24, height: 24) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.quaternaryFill(1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        super.draw(dirtyRect)
    }
}

/// The host model gives way first, and is hidden rather than clipped to a letter or two. It decides on each resize, as
/// the row moves it without the header being laid out.
private final class GivingWayLabel: NSTextField {
    override var frame: NSRect {
        didSet { isHidden = frame.width < 40 }
    }
}
