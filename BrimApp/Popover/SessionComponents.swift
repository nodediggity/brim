import BrimCore
import Cocoa

extension NSColor {
    /// A level's colour on a bar: the label colour at 55 % while OK, the secondary colour while unknown.
    static func bar(_ level: ContextBudget.Level) -> NSColor {
        switch level {
        case .unknown: .secondaryLabelColor
        case .ok: .scaled(.labelColor, 0.55)
        case .warning: .brimAmber
        case .critical, .exceeded: .brimRed
        }
    }

    /// A level's colour on a number, which stays the label colour while OK or unknown.
    static func number(_ level: ContextBudget.Level) -> NSColor {
        switch level {
        case .unknown, .ok: .labelColor
        case .warning: .brimAmber
        case .critical, .exceeded: .brimRed
        }
    }

    static func part(_ part: SessionInsights.Part) -> NSColor {
        switch part {
        case .instructions: .brimBlue
        case .toolDefinitions: designColor(light: srgb(0.55, 0.36, 0.86), dark: srgb(0.72, 0.56, 1.0))
        case .outputFormat: designColor(light: srgb(0.12, 0.62, 0.56), dark: srgb(0.33, 0.83, 0.76))
        case .earlierTurns: designColor(light: srgb(0.45, 0.49, 0.58), dark: srgb(0.42, 0.46, 0.57))
        case .latestResponse: .labelColor
        case .free: .clear
        }
    }

    /// The avatars' colours, the same in either appearance.
    static let avatars = [(0.25, 0.36, 0.86), (0.20, 0.52, 0.45), (0.55, 0.33, 0.80), (0.78, 0.42, 0.16), (0.70, 0.25, 0.40)]
        .map { srgb($0.0, $0.1, $0.2) }

    private static func srgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }
}

extension NSFont {
    /// The text style's size with digits of one width, so numbers line up and don't jitter.
    static func monospacedDigits(_ style: NSFont.TextStyle, weight: NSFont.Weight = .regular) -> NSFont {
        .monospacedDigitSystemFont(ofSize: NSFont.preferredFont(forTextStyle: style).pointSize, weight: weight)
    }

    static func textStyle(_ style: NSFont.TextStyle, weight: NSFont.Weight) -> NSFont {
        .systemFont(ofSize: NSFont.preferredFont(forTextStyle: style).pointSize, weight: weight)
    }
}

extension NSAttributedString {
    convenience init(_ text: StyledText, font: NSFont, color: NSColor = .labelColor) {
        let string = NSMutableAttributedString(string: text.text, attributes: [.font: font, .foregroundColor: color])
        let manager = NSFontManager.shared
        for (parts, trait) in [(text.bold, NSFontTraitMask.boldFontMask), (text.italic, .italicFontMask)] {
            for part in parts {
                let range = (text.text as NSString).range(of: part)
                guard range.location != NSNotFound else { continue }
                string.addAttribute(.font, value: manager.convert(font, toHaveTrait: trait), range: range)
            }
        }
        self.init(attributedString: string)
    }
}

/// An app's initials on its colour, hidden from accessibility as the app's name is beside it.
final class AvatarView: NSView {
    private let viewModel: AvatarViewModel
    private let size: CGFloat

    init(_ viewModel: AvatarViewModel, size: CGFloat) {
        self.viewModel = viewModel
        self.size = size
        super.init(frame: .zero)
        setAccessibilityElement(false)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: size, height: size) }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.avatars[viewModel.colorIndex % NSColor.avatars.count].setFill()
        NSBezierPath(roundedRect: bounds, xRadius: size * 0.25, yRadius: size * 0.25).fill()
        let text = NSAttributedString(
            string: viewModel.initials, attributes: [.font: NSFont.systemFont(ofSize: size * 0.42, weight: .bold), .foregroundColor: NSColor.white])
        let textSize = text.size()
        text.draw(at: NSPoint(x: bounds.midX - textSize.width / 2, y: bounds.midY - textSize.height / 2))
    }
}

/// How a number was obtained, as a capsule: filled green when exact, outlined blue when counted, dashed otherwise.
final class ExactnessBadgeView: NSView {
    private let exactness: Event.Exactness?

    init(_ viewModel: ExactnessBadgeViewModel) {
        exactness = viewModel.exactness
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: viewModel.text)
        label.font = .systemFont(ofSize: 9, weight: .semibold)
        label.textColor = exactness == .exact ? .white : tint
        addPinned(label, insets: NSEdgeInsets(top: 1, left: 5, bottom: 1, right: 5))
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        toolTip = viewModel.toolTip
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }

    private var tint: NSColor {
        switch exactness {
        case .exact: .systemGreen
        case .counted: .systemBlue
        case .estimated, nil: .secondaryLabelColor
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        if exactness == .exact {
            tint.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            return
        }
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius - 0.5, yRadius: radius - 0.5)
        outline.lineWidth = 1
        if exactness != .counted { outline.setLineDash([2, 2], count: 2, phase: 0) }
        tint.setStroke()
        outline.stroke()
    }
}

enum Stripes {
    static func draw(in rect: NSRect) {
        let color = NSColor.brimRed
        color.withAlphaComponent(0.35).setFill()
        rect.fill()
        color.setFill()
        let height = rect.height
        var x = rect.minX - height
        while x < rect.maxX {
            let stripe = NSBezierPath()
            stripe.move(to: NSPoint(x: x, y: rect.minY))
            stripe.line(to: NSPoint(x: x + height, y: rect.maxY))
            stripe.line(to: NSPoint(x: x + height + 3, y: rect.maxY))
            stripe.line(to: NSPoint(x: x + 3, y: rect.minY))
            stripe.close()
            stripe.fill()
            x += 7
        }
    }
}

final class StripedBarView: NSView, ShownElement {
    let elementKey: String?
    private let height: CGFloat
    private let cornerRadius: CGFloat

    init(height: CGFloat, cornerRadius: CGFloat, key: String? = nil) {
        self.height = height
        self.cornerRadius = cornerRadius
        elementKey = key
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: height) }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).addClip()
        Stripes.draw(in: bounds)
        NSGraphicsContext.restoreGraphicsState()
    }
}

final class SegmentedContextBarView: NSView, ShownElement {
    private let viewModel: SegmentedContextBarViewModel
    private let easing = FillEasing()
    /// A bar of stripes isn't the filled one, so it fades in in its place.
    var elementKey: String? { if case .stripes = viewModel.fill { "focus-bar-stripes" } else { "focus-bar" } }
    var elementValue: Double? {
        switch viewModel.fill {
        case let .parts(parts): parts.reduce(0) { $0 + $1.fraction }
        case let .single(fill): fill
        case .stripes: nil
        }
    }
    /// How much fill the bar draws now.
    var drawnFill: Double { elementValue.map(easing.drawn) ?? 0 }
    /// Drawn while easing down to empty, as an empty bar has no parts of its own.
    private var emptyingParts: [SegmentedContextBarViewModel.Part] = []
    private static let barHeight: CGFloat = 12
    private static let labelHeight: CGFloat = 12

    init(_ viewModel: SegmentedContextBarViewModel) {
        self.viewModel = viewModel
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 3 + Self.barHeight + 2 + Self.labelHeight) }

    func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {
        let old = old as? SegmentedContextBarView
        if value.to == 0 { emptyingParts = old?.drawnParts ?? [] }
        easing.ease(from: old?.drawnFill ?? value.from, on: self, with: motion)
    }

    func carryOn(from old: any ShownElement, with motion: MotionPlayer) {
        guard let old = old as? SegmentedContextBarView else { return }
        emptyingParts = old.emptyingParts
        easing.carryOn(old.easing, on: self)
    }

    /// The parts drawn, in proportion to the fill drawn.
    private var drawnParts: [SegmentedContextBarViewModel.Part] {
        guard case let .parts(own) = viewModel.fill else { return [] }
        return own.isEmpty || elementValue == 0 ? emptyingParts : own
    }

    override func draw(_ dirtyRect: NSRect) {
        let bar = NSRect(x: 0, y: 3, width: bounds.width, height: Self.barHeight)
        let shape = NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3)
        NSColor.quaternaryFill(1).setFill()
        shape.fill()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        switch viewModel.fill {
        case .stripes:
            Stripes.draw(in: bar)
        case .single:
            NSColor.bar(viewModel.level).setFill()
            NSRect(x: bar.minX, y: bar.minY, width: bar.width * min(max(drawnFill, 0), 1), height: bar.height).fill()
        case .parts:
            let parts = drawnParts
            let whole = parts.reduce(0) { $0 + $1.fraction }
            var x = bar.minX
            for part in parts where whole > 0 && drawnFill > 0 {
                let width = max(1, bar.width * part.fraction / whole * drawnFill - 1)
                NSColor.part(part.part).setFill()
                NSRect(x: x, y: bar.minY, width: width, height: bar.height).fill()
                x += width + 1
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        let labelFont = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular)
        for marker in viewModel.markers {
            let x = bar.width * marker.position
            (marker.level == .warning ? NSColor.brimAmber : .brimRed).setFill()
            NSRect(x: x - 1, y: 0, width: 2, height: Self.barHeight + 6).fill()
            let label = NSAttributedString(string: marker.label, attributes: [.font: labelFont, .foregroundColor: NSColor.secondaryLabelColor])
            let size = label.size()
            label.draw(at: NSPoint(x: x - size.width / 2, y: bar.maxY + 2 + (Self.labelHeight - size.height) / 2))
        }
    }
}
