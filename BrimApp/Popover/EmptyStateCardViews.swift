import BrimCore
import Cocoa

struct EmptyStateActions {
    var openSettings: () -> Void = {}
    var openSimulator: () -> Void = {}
    var openSourcesSettings: () -> Void = {}
}

enum EmptyStateCardViews {
    /// Each kind of card is its own element, so one fades in as another goes.
    static func make(_ card: EmptyStateCard, actions: EmptyStateActions) -> NSView {
        let view = view(card, actions: actions)
        (view as? CardView)?.elementKey = "empty-state \(card.kind)"
        return view
    }

    private static func view(_ card: EmptyStateCard, actions: EmptyStateActions) -> NSView {
        switch card {
        case .modelUnavailable(let viewModel): modelUnavailable(viewModel, openSettings: actions.openSettings)
        case .versionMismatch(let viewModel): versionMismatch(viewModel)
        case .listening(let viewModel): listening(viewModel)
        case .nothingToWatch(let viewModel):
            idle(title: viewModel.title, detail: viewModel.detail, button: viewModel.openSimulatorTitle, onPress: actions.openSimulator)
        case .sourcesOff(let viewModel):
            idle(title: viewModel.title, detail: viewModel.detail, button: viewModel.openSettingsTitle, onPress: actions.openSourcesSettings)
        }
    }

    private static func modelUnavailable(_ viewModel: ModelUnavailableViewModel, openSettings: @escaping () -> Void) -> NSView {
        let icon = NSImageView(image: .symbol("exclamationmark.circle", pointSize: 20, weight: .regular) ?? NSImage())
        icon.contentTintColor = .brimAmber
        icon.hideFromAccessibility()
        let link = ActionButton(title: viewModel.settingsLinkTitle, onPress: openSettings)
        link.isBordered = false
        link.contentTintColor = .linkColor
        link.font = .preferredFont(forTextStyle: .callout)
        let text = stack(
            [NSTextField.label(viewModel.title, .headline), wrapping(viewModel.detail, .callout, color: .secondaryLabelColor), link], spacing: 6)
        let row = NSStackView(views: [icon, text])
        row.alignment = .top
        row.spacing = 10
        return CardView(row, insets: problemInsets)
    }

    private static func versionMismatch(_ viewModel: VersionMismatchViewModel) -> NSView {
        let host = VersionBox(caption: viewModel.hostCaption, value: viewModel.hostValue, isMismatched: false)
        let simulator = VersionBox(caption: viewModel.simulatorCaption, value: viewModel.simulatorValue, isMismatched: true)
        let mismatch = NSImageView(image: .symbol("xmark", pointSize: 10, weight: .bold) ?? NSImage())
        mismatch.contentTintColor = .brimAmber
        mismatch.setAccessibilityElement(true)
        mismatch.setAccessibilityRole(.image)
        mismatch.setAccessibilityLabel(viewModel.mismatchAccessibilityLabel)
        let boxes = NSStackView(views: [host, mismatch, simulator])
        boxes.spacing = 8
        host.widthAnchor.constraint(equalTo: simulator.widthAnchor).isActive = true
        let content = stack(
            [
                stack(
                    [NSTextField.label(viewModel.title, .headline), wrapping(viewModel.subtitle, .callout, color: .secondaryLabelColor)], spacing: 2),
                boxes,
                wrapping(viewModel.advice, .callout),
            ], spacing: 10)
        return CardView(content, insets: problemInsets)
    }

    private static func listening(_ viewModel: ListeningViewModel) -> NSView {
        return CardView(
            stack(
                [
                    ListeningMark(),
                    NSTextField.label(viewModel.title, .headline),
                    wrapping(viewModel.detail, .callout, color: .secondaryLabelColor, centred: true),
                    wrapping(viewModel.simulators.joined(separator: "\n"), .caption1, color: .secondaryLabelColor, centred: true),
                ], alignment: .centerX, spacing: 10), insets: centredInsets)
    }

    /// The idle glyph over a title, a line and one prominent button.
    private static func idle(title: String, detail: String, button: String, onPress: @escaping () -> Void) -> NSView {
        let openButton = ActionButton(title: button, onPress: onPress)
        openButton.bezelColor = .controlAccentColor
        return CardView(
            stack(
                [
                    IdleSquare(),
                    NSTextField.label(title, .headline),
                    wrapping(detail, .callout, color: .secondaryLabelColor, centred: true),
                    openButton,
                ], alignment: .centerX, spacing: 10), insets: centredInsets)
    }

    // MARK: - Parts

    private static let problemInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
    /// 18 to the text, as a text field lays its text out 2 inside its edges; the text is centred, so nothing else moves.
    private static let centredInsets = NSEdgeInsets(top: 22, left: 16, bottom: 22, right: 16)

    fileprivate static func stack(_ views: [NSView], alignment: NSLayoutConstraint.Attribute = .leading, spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = alignment
        stack.spacing = spacing
        for view in stack.arrangedSubviews where view is NSStackView || (view as? NSTextField)?.cell?.wraps == true {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return stack
    }

    private static func wrapping(_ text: String, _ style: NSFont.TextStyle, color: NSColor = .labelColor, centred: Bool = false) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .preferredFont(forTextStyle: style)
        label.textColor = color
        label.alignment = centred ? .center : .natural
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
}

private final class VersionBox: NSView {
    private let isMismatched: Bool

    init(caption: String, value: String, isMismatched: Bool) {
        self.isMismatched = isMismatched
        super.init(frame: .zero)
        let valueLabel = NSTextField(labelWithString: value)
        valueLabel.font = .preferredFont(forTextStyle: .headline)
        valueLabel.textColor = isMismatched ? .brimAmber : .labelColor
        let stack = EmptyStateCardViews.stack([NSTextField.label(caption, .caption1, color: .secondaryLabelColor), valueLabel], spacing: 2)
        addPinned(stack, insets: NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8))
        readAsOne(.group, label: "\(caption), \(value)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        outline.lineWidth = 1
        if isMismatched {
            outline.setLineDash([3, 2], count: 2, phase: 0)
            NSColor.brimAmber.setStroke()
        } else {
            NSColor.secondaryLabelColor.withAlphaComponent(0.5).setStroke()
        }
        outline.stroke()
    }
}

/// A ring over the mark's pings while it's shown: it grows to 1.5 times while fading, after a pause, again and again.
final class ListeningMark: NSView {
    private let ping = CAShapeLayer()
    private lazy var idle = IdleMotion(
        start: { [weak self] in self?.ping.add(Self.pinging(), forKey: "brim.motion.ping") },
        stop: { [weak self] in self?.ping.removeAnimation(forKey: "brim.motion.ping") })

    override var intrinsicContentSize: NSSize { NSSize(width: 40, height: 40) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        ping.fillColor = nil
        ping.lineWidth = 1.5
        ping.opacity = 0
        layer?.addSublayer(ping)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        atOnce {
            ping.frame = bounds
            ping.path = CGPath(ellipseIn: bounds.insetBy(dx: 6, dy: 6), transform: nil)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            atOnce { ping.strokeColor = NSColor.brimBlue.withAlphaComponent(0.5).cgColor }
        }
    }

    /// A layer of its own animates every change unless told not to.
    private func atOnce(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        viewDidChangeEffectiveAppearance()
        idle.follow(window)
    }

    private static func pinging() -> CAAnimation {
        func part(_ keyPath: String, to value: Double) -> CABasicAnimation {
            let part = CABasicAnimation(keyPath: keyPath)
            part.fromValue = 1.0
            part.toValue = value
            part.beginTime = 1.2
            part.duration = 1.6
            part.timingFunction = CAMediaTimingFunction(name: .easeOut)
            return part
        }
        let group = CAAnimationGroup()
        group.animations = [part("transform.scale", to: 1.5), part("opacity", to: 0)]
        group.duration = 2.8
        group.repeatCount = .infinity
        return group
    }

    override func draw(_ dirtyRect: NSRect) {
        let centre = NSPoint(x: bounds.midX, y: bounds.midY)
        func circle(_ diameter: CGFloat) -> NSBezierPath {
            NSBezierPath(ovalIn: NSRect(x: centre.x - diameter / 2, y: centre.y - diameter / 2, width: diameter, height: diameter))
        }
        NSColor.brimBlue.withAlphaComponent(0.15).setFill()
        circle(40).fill()
        let ring = circle(28)
        ring.lineWidth = 1.5
        NSColor.brimBlue.withAlphaComponent(0.5).setStroke()
        ring.stroke()
        NSColor.brimBlue.setFill()
        circle(12).fill()
    }
}

private final class IdleSquare: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 38, height: 38) }

    override func draw(_ dirtyRect: NSRect) {
        let square = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.25, dy: 1.25), xRadius: 9, yRadius: 9)
        square.lineWidth = 2.5
        NSColor.secondaryLabelColor.setStroke()
        square.stroke()
    }
}

extension EmptyStateCard {
    fileprivate var kind: String {
        switch self {
        case .modelUnavailable: "model-unavailable"
        case .versionMismatch: "version-mismatch"
        case .listening: "listening"
        case .nothingToWatch: "nothing-to-watch"
        case .sourcesOff: "sources-off"
        }
    }
}
