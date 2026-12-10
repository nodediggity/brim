import BrimCore
import Cocoa

extension NSColor {
    /// Blue when B uses less, amber when it uses more.
    static func compare(_ direction: ComparisonViewModel.Direction) -> NSColor {
        direction == .less ? .brimBlue : .brimAmber
    }
}

/// The banner: the relative difference in large type, beside the summary.
final class CompareBannerView: RoundedBackgroundView {
    private let row = NSStackView()

    init() {
        super.init(frame: .zero)
        fillColor = .scaled(.brimBlue, 0.10)
        cornerRadius = 14
        row.spacing = 20
        row.alignment = .centerY
        addPinned(row, insets: NSEdgeInsets(uniform: 22))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }

    func display(_ banner: ComparisonViewModel.Banner) {
        let summary = PopoverLayout.wrapping(banner.summary, .title3)
        row.setViews(banner.headline.map { [Self.headline($0), summary] } ?? [summary], in: .leading)
        setAccessibilityLabel(banner.accessibilityLabel)
    }

    private static func headline(_ headline: ComparisonViewModel.Headline) -> NSView {
        let color = NSColor.compare(headline.direction)
        let arrow = NSImageView(image: .symbol(
            headline.direction == .less ? "arrow.down" : "arrow.up", pointSize: NSFont.preferredFont(forTextStyle: .title2).pointSize, weight: .bold)
            ?? NSImage())
        arrow.contentTintColor = color
        let percent = NSTextField.label(headline.percent, .largeTitle, color: color)
        percent.font = .monospacedDigitSystemFont(ofSize: 44, weight: .bold)
        let word = NSTextField.label(headline.word, .title3, color: color)
        word.font = .textStyle(.title3, weight: .semibold)
        let figure = NSStackView(views: [arrow, percent, word])
        figure.spacing = 4
        figure.alignment = .firstBaseline
        figure.views.forEach { $0.setContentCompressionResistancePriority(.required, for: .horizontal) }
        figure.setContentHuggingPriority(.required, for: .horizontal)
        return figure
    }
}

/// A card of the comparison: its rows 10 apart inside 18 of padding, on the quaternary tone at half strength, read as one
/// accessibility element.
class CompareCardView: RoundedBackgroundView {
    let stack = NSStackView()

    init() {
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 14
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        addPinned(stack, insets: NSEdgeInsets(uniform: 18))
        stack.setHuggingPriority(.required, for: .vertical)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }

    func setRows(_ rows: [NSView]) {
        stack.setViews(rows, in: .top)
        rows.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    }

    static func figure(_ value: String, toolTip: String, detail: String?, color: NSColor, detailColor: NSColor) -> NSView {
        let number = NSTextField.label(value, .largeTitle, color: color)
        number.font = .monospacedDigitSystemFont(ofSize: 34, weight: .bold)
        number.toolTip = toolTip
        number.setContentCompressionResistancePriority(.required, for: .horizontal)
        var views: [NSView] = [number]
        if let detail {
            let label = NSTextField.label(detail, .title3, color: detailColor)
            label.font = .textStyle(.title3, weight: .semibold)
            views.append(label)
        }
        let row = NSStackView(views: views + [PopoverLayout.flexibleSpace()])
        row.spacing = 8
        row.alignment = .firstBaseline
        return row
    }
}

/// One run's context at the compared request: the count, its fill, the bar with the warning threshold, and how many
/// turns are left.
final class RunCardView: CompareCardView {
    private let isChange: Bool

    init(isChange: Bool) {
        self.isChange = isChange
        super.init()
    }

    func display(_ card: ComparisonViewModel.RunCard) {
        let fillColor: NSColor = switch card.level {
        case .unknown, .ok: .secondaryLabelColor
        case .warning: .brimAmber
        case .critical, .exceeded: .brimRed
        }
        let bar = RunFillBarView(fraction: card.barFraction, warning: card.warningFraction, color: isChange ? .brimBlue : .scaled(.labelColor, 0.7))
        let caption = NSTextField.label(card.caption ?? " ", .body, color: card.ranOut ? .brimRed : .secondaryLabelColor)
        let title = NSTextField.label(card.title, .body, color: .secondaryLabelColor)
        let figure = Self.figure(card.context, toolTip: card.contextToolTip, detail: card.fill, color: .labelColor, detailColor: fillColor)
        setRows([title, figure, bar, caption])
        // The warning marker overhangs the 8-point bar by 3 above and below.
        stack.setCustomSpacing(7, after: figure)
        stack.setCustomSpacing(7, after: bar)
        setAccessibilityLabel(card.accessibilityLabel)
    }
}

/// B's context minus A's, then a line for each thing that changed.
final class DifferenceCardView: CompareCardView {
    func display(_ card: ComparisonViewModel.DifferenceCard) {
        let color = card.direction.map { NSColor.compare($0) } ?? .labelColor
        let title = NSTextField.label(card.title, .body, color: .secondaryLabelColor)
        let figure = Self.figure(card.value, toolTip: card.valueToolTip, detail: card.percent, color: color, detailColor: color)
        let lines = PopoverLayout.column(card.lines.map { PopoverLayout.wrapping($0, .body, color: .secondaryLabelColor) }, spacing: 3)
        setRows(card.lines.isEmpty ? [title, figure] : [title, figure, lines])
        setAccessibilityLabel(card.accessibilityLabel)
    }
}

/// A run's fill: the track, the filled share, and the amber warning marker standing 3 above and below it.
final class RunFillBarView: NSView {
    private let fraction: Double
    private let warning: Double
    private let color: NSColor
    private static let barHeight: CGFloat = 8
    private static let markerHeight: CGFloat = 14

    init(fraction: Double, warning: Double, color: NSColor) {
        self.fraction = fraction
        self.warning = warning
        self.color = color
        super.init(frame: .zero)
        setAccessibilityElement(false)
        heightAnchor.constraint(equalToConstant: Self.markerHeight).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let track = NSRect(x: 0, y: (bounds.height - Self.barHeight) / 2, width: bounds.width, height: Self.barHeight)
        let radius = Self.barHeight / 2
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()
        var filled = track
        filled.size.width = track.width * fraction
        color.setFill()
        NSBezierPath(roundedRect: filled, xRadius: min(radius, filled.width / 2), yRadius: radius).fill()
        NSColor.brimAmber.setFill()
        NSRect(x: bounds.width * warning - 1, y: 0, width: 2, height: Self.markerHeight).fill()
    }
}

/// Run A's card, run B's, and the difference, side by side at equal widths.
final class CompareCardsView: NSView {
    let a = RunCardView(isChange: false)
    let b = RunCardView(isChange: true)
    let difference = DifferenceCardView()

    init() {
        super.init(frame: .zero)
        let row = NSStackView(views: [a, b, difference])
        row.spacing = 16
        row.alignment = .top
        row.distribution = .fillEqually
        addPinned(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ comparison: ComparisonViewModel) {
        a.display(comparison.a)
        b.display(comparison.b)
        difference.display(comparison.difference)
    }
}
