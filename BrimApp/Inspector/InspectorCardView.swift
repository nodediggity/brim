import Cocoa

/// The inspector's card: its rows stacked 12 apart inside 18 of padding, on the quaternary tone at half strength.
final class InspectorCardView: RoundedBackgroundView {
    let stack = NSStackView()

    init() {
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 14
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        addPinned(stack, insets: NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setRows(_ rows: [NSView]) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for row in rows {
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }
}

extension NSStackView {
    /// A title on the left and what goes with it on the right, on one baseline.
    static func inspectorHeader(title: String, trailing: NSView) -> NSStackView {
        let label = NSTextField.label(title, .headline)
        label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = NSStackView(views: [label, spacer, trailing])
        row.alignment = .firstBaseline
        return row
    }

    /// Swatches with their titles, 14 apart, in the callout style's secondary colour.
    static func inspectorLegend(_ entries: [(swatch: NSView, title: String)]) -> NSStackView {
        let row = NSStackView(views: entries.map { entry in
            let item = NSStackView(views: [entry.swatch, NSTextField.label(entry.title, .callout, color: .secondaryLabelColor)])
            item.spacing = 5
            item.alignment = .centerY
            return item
        })
        row.spacing = 14
        return row
    }
}

/// A 10-point legend square: filled, or outlined with a dashed line for what's projected.
final class LegendSwatchView: NSView {
    enum Style {
        case fill(NSColor)
        case dashed
    }

    private let style: Style

    init(_ style: Style) {
        self.style = style
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 10, height: 10) }

    override func draw(_ dirtyRect: NSRect) {
        switch style {
        case let .fill(color):
            color.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 2, yRadius: 2).fill()
        case .dashed:
            let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2)
            outline.lineWidth = 1
            outline.setLineDash([2, 2], count: 2, phase: 0)
            NSColor.secondaryLabelColor.setStroke()
            outline.stroke()
        }
    }
}
