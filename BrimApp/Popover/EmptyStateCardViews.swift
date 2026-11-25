import BrimCore
import Cocoa

/// What the empty state's cards can ask for.
struct EmptyStateActions {
    var openSettings: () -> Void = {}
    var openSimulator: () -> Void = {}
}

/// Builds the view for each of the empty state's cards: the problem cards lead with their symbol or boxes, the last
/// card is centred.
enum EmptyStateCardViews {
    static func make(_ card: EmptyStateCard, actions: EmptyStateActions) -> NSView {
        switch card {
        case let .modelUnavailable(viewModel): modelUnavailable(viewModel, openSettings: actions.openSettings)
        case let .versionMismatch(viewModel): versionMismatch(viewModel)
        case let .listening(viewModel): listening(viewModel)
        case let .nothingToWatch(viewModel): nothingToWatch(viewModel, openSimulator: actions.openSimulator)
        }
    }

    private static func modelUnavailable(_ viewModel: ModelUnavailableViewModel, openSettings: @escaping () -> Void) -> NSView {
        let icon = NSImageView(image: .symbol("exclamationmark.circle", pointSize: 20, weight: .regular) ?? NSImage())
        icon.contentTintColor = .brimAmber
        icon.setAccessibilityElement(false)
        let link = ActionButton(title: viewModel.settingsLinkTitle, action: openSettings)
        link.isBordered = false
        link.contentTintColor = .linkColor
        link.font = .preferredFont(forTextStyle: .callout)
        let text = stack([label(viewModel.title, .headline), wrapping(viewModel.detail, .callout, color: .secondaryLabelColor), link], spacing: 6)
        let row = NSStackView(views: [icon, text])
        row.alignment = .top
        row.spacing = 10
        return card(row, insets: NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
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
        let content = stack([
            stack([label(viewModel.title, .headline), wrapping(viewModel.subtitle, .callout, color: .secondaryLabelColor)], spacing: 2),
            boxes,
            wrapping(viewModel.advice, .callout),
        ], spacing: 10)
        return card(content, insets: NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
    }

    private static func listening(_ viewModel: ListeningViewModel) -> NSView {
        return card(centred([
            ListeningMark(),
            label(viewModel.title, .headline),
            wrapping(viewModel.detail, .callout, color: .secondaryLabelColor, centred: true),
            wrapping(viewModel.simulators.joined(separator: "\n"), .caption1, color: .secondaryLabelColor, centred: true),
        ]), insets: centredInsets)
    }

    private static func nothingToWatch(_ viewModel: NothingToWatchViewModel, openSimulator: @escaping () -> Void) -> NSView {
        let openButton = ActionButton(title: viewModel.openSimulatorTitle, action: openSimulator)
        openButton.bezelColor = .controlAccentColor
        return card(centred([
            IdleSquare(),
            label(viewModel.title, .headline),
            wrapping(viewModel.detail, .callout, color: .secondaryLabelColor, centred: true),
            openButton,
            wrapping(viewModel.demoHint, .caption1, color: .tertiaryLabelColor, centred: true),
        ]), insets: centredInsets)
    }

    // MARK: - Parts

    /// 18 to the text, as a text field lays its text out 2 inside its edges; the text is centred, so nothing else moves.
    private static let centredInsets = NSEdgeInsets(top: 22, left: 16, bottom: 22, right: 16)

    private static func card(_ content: NSView, insets: NSEdgeInsets) -> NSView {
        let card = RoundedBackgroundView()
        card.fillColor = .quaternaryFill(0.5)
        card.cornerRadius = 12
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: insets.left),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -insets.right),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: insets.top),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -insets.bottom),
        ])
        return card
    }

    /// Stacks views leading, each wrapping label as wide as the stack.
    private static func stack(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        fillWidth(of: stack)
        return stack
    }

    private static func centred(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        fillWidth(of: stack)
        return stack
    }

    private static func fillWidth(of stack: NSStackView) {
        for view in stack.arrangedSubviews where view is NSStackView || (view as? NSTextField)?.cell?.wraps == true {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    private static func label(_ text: String, _ style: NSFont.TextStyle) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .preferredFont(forTextStyle: style)
        return label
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

/// A button that runs a closure.
final class ActionButton: NSButton {
    private var run: () -> Void = {}

    convenience init(title: String, action: @escaping () -> Void) {
        self.init(title: title, target: nil, action: nil)
        run = action
        target = self
        self.action = #selector(runAction)
    }

    @objc private func runAction() {
        run()
    }
}

/// A caption over a value, outlined: solid for the Mac, dashed amber for the mismatched simulator.
private final class VersionBox: NSView {
    private let isMismatched: Bool

    init(caption: String, value: String, isMismatched: Bool) {
        self.isMismatched = isMismatched
        super.init(frame: .zero)
        let captionLabel = NSTextField(labelWithString: caption)
        captionLabel.font = .preferredFont(forTextStyle: .caption1)
        captionLabel.textColor = .secondaryLabelColor
        captionLabel.lineBreakMode = .byTruncatingTail
        captionLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let valueLabel = NSTextField(labelWithString: value)
        valueLabel.font = .preferredFont(forTextStyle: .headline)
        valueLabel.textColor = isMismatched ? .brimAmber : .labelColor
        let stack = NSStackView(views: [captionLabel, valueLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("\(caption), \(value)")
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

/// A 12 dot inside a 28 ring on a 40 disc, all blue.
private final class ListeningMark: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 40, height: 40) }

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

/// The idle glyph, large: an empty 38 rounded square.
private final class IdleSquare: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 38, height: 38) }

    override func draw(_ dirtyRect: NSRect) {
        let square = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.25, dy: 1.25), xRadius: 9, yRadius: 9)
        square.lineWidth = 2.5
        NSColor.secondaryLabelColor.setStroke()
        square.stroke()
    }
}
