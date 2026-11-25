import BrimCore
import Cocoa

/// The popover's header: Brim's name, the host model, each source's status and the pause button, then a line for each
/// source with a problem.
final class PopoverHeaderBar: NSView, PopoverHeaderView {
    var onTogglePause: () -> Void {
        get { pauseButton.onPress }
        set { pauseButton.onPress = newValue }
    }

    let hostModel = NSTextField.label("", .callout, color: .secondaryLabelColor)
    let sources = NSStackView()
    let pauseButton: ActionButton = PauseButton()
    let problems = NSStackView()

    init() {
        super.init(frame: .zero)
        let icon = NSImageView(image: .symbol("rectangle.bottomhalf.filled", pointSize: 15, weight: .semibold) ?? NSImage())
        icon.contentTintColor = .labelColor
        icon.setAccessibilityElement(false)
        let name = NSTextField(labelWithString: String(localized: "Brim", comment: "The app's name in the popover's header."))
        name.font = .preferredFont(forTextStyle: .headline)
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        space.widthAnchor.constraint(greaterThanOrEqualToConstant: 4).isActive = true
        sources.orientation = .horizontal
        sources.spacing = 8
        for view in [icon, name] {
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        pauseButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = NSStackView(views: [icon, name, hostModel, space, sources, pauseButton])
        row.spacing = 8
        // Hiding the host model when it's too narrow keeps its place, so hiding it doesn't change the layout.
        row.detachesHiddenViews = false
        row.edgeInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        problems.orientation = .vertical
        problems.alignment = .leading
        problems.spacing = 2
        problems.edgeInsets = NSEdgeInsets(top: 0, left: 14, bottom: 8, right: 14)
        let column = NSStackView(views: [row, problems])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 0
        for view in [row, problems] { view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true }
        addPinned(column)
        // A row stack doesn't grow to its tallest view, so the pause button's height and padding are kept here.
        row.heightAnchor.constraint(greaterThanOrEqualTo: pauseButton.heightAnchor, constant: 20).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The host model gives way first, and is hidden rather than clipped to a letter or two.
    override func layout() {
        super.layout()
        hostModel.isHidden = hostModel.frame.width < 40
    }

    func display(_ viewModel: PopoverHeaderViewModel) {
        hostModel.stringValue = viewModel.hostModel
        hostModel.toolTip = viewModel.hostModelToolTip
        sources.setViews(viewModel.sources.map { SourceStatusView($0) }, in: .leading)
        let lines = viewModel.problems.map { problem in
            FocusLayout.wrapping(problem.text, .caption1, color: problem.severity == .failed ? .brimRed : .brimAmber)
        }
        problems.setViews(lines, in: .top)
        for line in lines { line.widthAnchor.constraint(equalTo: problems.widthAnchor, constant: -28).isActive = true }
        problems.isHidden = lines.isEmpty
        let symbol = switch viewModel.pauseButton.action {
        case .pause: "pause.fill"
        case .resume: "play.fill"
        }
        pauseButton.image = .symbol(symbol, pointSize: 11, weight: .bold)
        pauseButton.toolTip = viewModel.pauseButton.toolTip
        pauseButton.setAccessibilityLabel(viewModel.pauseButton.accessibilityLabel)
    }
}

/// A source's mark and short label, read as one element with its full status.
private final class SourceStatusView: NSStackView {
    convenience init(_ viewModel: SourceStatusViewModel) {
        let (markColor, textColor): (NSColor, NSColor) = switch viewModel.state {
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
        toolTip = viewModel.accessibilityLabel
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }
}

private final class SourceMarkView: NSView {
    private let state: SourceStatusViewModel.State
    private let color: NSColor

    init(state: SourceStatusViewModel.State, color: NSColor) {
        self.state = state
        self.color = color
        super.init(frame: .zero)
        setAccessibilityElement(false)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 10, height: 10) }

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

/// 24 by 24 on a quaternary rounded square.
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
