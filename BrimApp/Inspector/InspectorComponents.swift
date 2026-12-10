import BrimCore
import Cocoa

extension NSBezierPath {
    /// `rect` with its top corners rounded, in an unflipped view.
    static func topRounded(_ rect: NSRect, radius: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        let radius = min(radius, rect.width / 2, rect.height)
        path.move(to: NSPoint(x: rect.minX, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX, y: rect.minY))
        path.line(to: NSPoint(x: rect.maxX, y: rect.maxY - radius))
        path.appendArc(withCenter: NSPoint(x: rect.maxX - radius, y: rect.maxY - radius), radius: radius, startAngle: 0, endAngle: 90)
        path.line(to: NSPoint(x: rect.minX + radius, y: rect.maxY))
        path.appendArc(withCenter: NSPoint(x: rect.minX + radius, y: rect.maxY - radius), radius: radius, startAngle: 90, endAngle: 180)
        path.close()
        return path
    }
}

extension NSAttributedString {
    /// Draws the text with its centre at `center`.
    func draw(centeredAt center: NSPoint) {
        let size = size()
        draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
    }
}

/// The compact exactness mark, 8 points across: filled for exact, outlined for counted, dotted for an estimate or
/// no data. The full wording is its tooltip.
final class ExactnessMarkView: NSView {
    private let exactness: Event.Exactness?

    init(_ exactness: Event.Exactness?, toolTip: String? = nil) {
        self.exactness = exactness
        super.init(frame: .zero)
        self.toolTip = toolTip
        setAccessibilityElement(false)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 8, height: 8) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.secondaryLabelColor.set()
        if exactness == .exact {
            NSBezierPath(ovalIn: bounds).fill()
            return
        }
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 0.6, dy: 0.6))
        circle.lineWidth = 1.2
        if exactness != .counted { circle.setLineDash([1.5, 1.5], count: 2, phase: 0) }
        circle.stroke()
    }
}

/// A horizontal row read as one accessibility element, by its own sentence.
final class InspectorRowView: NSStackView {
    init(_ views: [NSView], accessibilityLabel: String) {
        super.init(frame: .zero)
        setViews(views, in: .leading)
        orientation = .horizontal
        spacing = 8
        // Centred rather than on a baseline, as swatches and marks have none.
        alignment = .centerY
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }
}

extension NSView {
    /// A spacer that takes the room left in a stack.
    static func flexibleSpace() -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        return spacer
    }
}

/// The Tokens/Timing switch, in the popover's bar and the window's toolbar.
final class InspectorViewSwitch: NSSegmentedControl {
    var onView: (InspectorView) -> Void = { _ in }
    private static let views: [InspectorView] = [.tokens, .timing]

    init() {
        super.init(frame: .zero)
        segmentCount = Self.views.count
        trackingMode = .selectOne
        target = self
        action = #selector(switchView)
        setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ header: InspectorHeaderViewModel, view: InspectorView) {
        setLabel(header.tokensTitle, forSegment: 0)
        setLabel(header.timingTitle, forSegment: 1)
        selectedSegment = Self.views.firstIndex(of: view) ?? 0
        setAccessibilityLabel(header.viewTitle)
    }

    @objc private func switchView() {
        onView(Self.views[selectedSegment])
    }
}

/// The session's glyph as the menu bar draws it, then its tokens and size in its level's colour, with their
/// exactness in a tooltip and one spoken sentence.
enum InspectorFillView {
    static func make(_ fill: InspectorHeaderViewModel.Fill) -> NSView {
        let glyph = NSImageView(image: MenuBarGlyphImage.make(fill.glyph))
        let counts = NSTextField.label(fill.counts, .headline, color: .bar(fill.level))
        counts.font = .monospacedDigits(.headline, weight: .bold)
        counts.setContentCompressionResistancePriority(.required, for: .horizontal)
        let view = InspectorRowView([glyph, counts], accessibilityLabel: fill.accessibilityLabel)
        view.spacing = 6
        view.toolTip = fill.toolTip
        return view
    }
}
