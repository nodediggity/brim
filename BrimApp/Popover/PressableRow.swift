import Cocoa

/// A row that acts as a button: a click or VoiceOver's press runs `onPress`, and hovering highlights it when it has a
/// hover colour.
class PressableRow: RoundedBackgroundView {
    var onPress: () -> Void = {}
    var restingColor: NSColor = .clear { didSet { updateFill() } }
    var hoverColor: NSColor? { didSet { updateFill() } }

    private var isHovered = false { didSet { updateFill() } }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    /// A window that closes or loses key under the pointer doesn't tell the row the pointer left, so the hover would
    /// still show when it next opens.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
        if let newWindow {
            center.addObserver(self, selector: #selector(clearHover), name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    @objc private func clearHover() { isHovered = false }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            press()
        }
    }

    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }

    func press() {
        onPress()
    }

    /// Lays `views` out in a row inside the padding, the flexible space before the first view in `trailing`.
    func setRow(_ leading: [NSView], trailing: [NSView], padding: NSSize) {
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        let row = NSStackView(views: leading + [space] + trailing)
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: padding.height, left: padding.width, bottom: padding.height, right: padding.width)
        row.translatesAutoresizingMaskIntoConstraints = false
        subviews.forEach { $0.removeFromSuperview() }
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func updateFill() {
        fillColor = isHovered ? hoverColor ?? restingColor : restingColor
    }
}

extension NSTextField {
    static func label(_ text: String, _ style: NSFont.TextStyle, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .preferredFont(forTextStyle: style)
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
}

extension NSColor {
    /// The quaternary tone the design fills cards with, at `opacity` of its own: the quaternary label colour, as
    /// SwiftUI's quaternary style is.
    static func quaternaryFill(_ opacity: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            var quaternary = NSColor.clear
            appearance.performAsCurrentDrawingAppearance {
                quaternary = NSColor.quaternaryLabelColor.usingColorSpace(.sRGB) ?? .clear
            }
            return quaternary.withAlphaComponent(quaternary.alphaComponent * opacity)
        }
    }
}
