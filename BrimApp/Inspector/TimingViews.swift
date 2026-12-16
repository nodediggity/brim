import BrimCore
import Cocoa

/// The Timing view's chart card: each request's duration, its first token lighter at the foot.
final class TimingChartView: NSView {
    let rise = BarRise()
    private let card = InspectorCardView()
    private var shownBars: [String: Double?]?

    init() {
        super.init(frame: .zero)
        addPinned(card)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Updating what's shown, the bars that arrived rise.
    func display(_ viewModel: TimingChartViewModel, updating: Bool, motion: MotionPlayer) {
        let legend = NSStackView.inspectorLegend([
            (LegendSwatchView(.fill(TimingBarsView.firstTokenColor)), viewModel.firstTokenTitle),
            (LegendSwatchView(.fill(.brimBlue)), viewModel.restTitle),
        ])
        let header = NSStackView.inspectorHeader(title: viewModel.title, trailing: legend)
        switch viewModel.content {
        case let .bars(bars):
            let view = TimingBarsView(bars, title: viewModel.title, rise: rise)
            var rows: [NSView] = [header, view]
            if let note = viewModel.note {
                let label = NSTextField(wrappingLabelWithString: note)
                label.font = .preferredFont(forTextStyle: .callout)
                label.textColor = .secondaryLabelColor
                rows.append(label)
            }
            card.setRows(rows)
            let shown = Dictionary(bars.map { ($0.number, Double?.none) }) { first, _ in first }
            if updating, let shownBars {
                rise.rise(ShownElementsChange(from: shownBars, to: shown).appeared, on: view, with: motion)
            } else {
                rise.reset()
            }
            shownBars = shown
        case let .empty(text):
            let label = NSTextField.label(text, .body, color: .secondaryLabelColor)
            label.heightAnchor.constraint(equalToConstant: 120).isActive = true
            card.setRows([header, label])
            rise.reset()
            shownBars = [:]
        }
    }
}

/// The bars, from the left: each with its duration along the top and its number below. Each bar is its own
/// accessibility element.
final class TimingBarsView: NSView {
    static let firstTokenColor = NSColor.scaled(.brimBlue, 0.45)
    private let bars: [TimingChartViewModel.Bar]
    private let rise: BarRise
    private static let height: CGFloat = 320
    private static let durationsHeight: CGFloat = 20
    private static let numbersHeight: CGFloat = 22
    private static let maximumWidth: CGFloat = 110
    private static let spacing: CGFloat = 10

    init(_ bars: [TimingChartViewModel.Bar], title: String, rise: BarRise? = nil) {
        self.bars = bars
        self.rise = rise ?? BarRise()
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

    /// The bar's column, from the foot of the bars to the line of durations. Many bars close up, so each keeps a width.
    private func column(_ index: Int) -> NSRect {
        let count = CGFloat(bars.count)
        let spacing = min(Self.spacing, bounds.width / count / 4)
        let width = min(Self.maximumWidth, (bounds.width - spacing * (count - 1)) / count)
        return NSRect(
            x: (width + spacing) * CGFloat(index), y: Self.numbersHeight,
            width: width, height: Self.height - Self.numbersHeight - Self.durationsHeight)
    }

    override func draw(_ dirtyRect: NSRect) {
        for (index, bar) in bars.enumerated() {
            let column = column(index)
            let drawn = rise.drawn(bar.number)
            let height = column.height * CGFloat(min(max(bar.height, 0), 1)) * CGFloat(drawn.height)
            let rect = NSRect(x: column.minX, y: column.minY, width: column.width, height: max(1, height))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setAlpha(drawn.opacity)
            NSBezierPath.topRounded(rect, radius: 3).addClip()
            let (foot, rest) = rect.divided(atDistance: rect.height * CGFloat(min(max(bar.firstTokenShare ?? 0, 0), 1)), from: .minYEdge)
            Self.firstTokenColor.setFill()
            foot.fill(using: .sourceOver)
            NSColor.brimBlue.setFill()
            rest.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSAttributedString(
                string: bar.duration, attributes: [.font: NSFont.monospacedDigits(.caption1), .foregroundColor: NSColor.secondaryLabelColor]
            ).draw(centeredAt: NSPoint(x: column.midX, y: column.maxY + Self.durationsHeight / 2))
            NSAttributedString(
                string: bar.number, attributes: [.font: NSFont.monospacedDigits(.callout), .foregroundColor: NSColor.labelColor]
            ).draw(centeredAt: NSPoint(x: column.midX, y: Self.numbersHeight / 2))
        }
    }

    override func accessibilityChildren() -> [Any]? {
        bars.enumerated().map { index, bar in
            let element = NSAccessibilityElement()
            element.setAccessibilityRole(.staticText)
            element.setAccessibilityLabel(bar.accessibilityLabel)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(column(index))
            return element
        }
    }
}

/// The timing card: one row per completed request, newest first, with the cached share of its input as a bar.
final class TimingTableView: NSView {
    private let card = InspectorCardView()

    init() {
        super.init(frame: .zero)
        addPinned(card)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: TimingTableViewModel) {
        let header = [viewModel.numberHeader, viewModel.durationHeader, viewModel.firstTokenHeader, viewModel.cachedHeader, ""]
            .map { NSTextField.label($0, .callout, color: .secondaryLabelColor) }
        let rows: [[NSView]] = viewModel.rows.map { row in
            // A row is its cells, each an element of the row's request, so they fade in together.
            func cell(_ text: String, _ column: Int, color: NSColor = .labelColor) -> NSTextField {
                let label = RollingNumberLabel(text, style: .callout, color: color, value: nil, key: "timing-row \(row.number) \(column)")
                label.font = .monospacedDigits(.callout)
                return label
            }
            let number = cell(row.number, 0)
            number.font = .monospacedDigits(.callout, weight: .semibold)
            let share = CachedShareView(row.cachedShare)
            share.elementKey = "timing-row \(row.number) 3"
            return [number, cell(row.duration, 1), cell(row.firstToken, 2), share, cell(row.cached, 4, color: .secondaryLabelColor)]
        }
        let grid = NSGridView(views: [header] + rows)
        grid.rowSpacing = 8
        grid.columnSpacing = 14
        grid.rowAlignment = .firstBaseline
        for index in 1...4 { grid.column(at: index).xPlacement = .trailing }
        grid.column(at: 0).xPlacement = .leading
        grid.mergeCells(inHorizontalRange: NSRange(location: 3, length: 2), verticalRange: NSRange(location: 0, length: 1))
        grid.cell(atColumnIndex: 3, rowIndex: 0).xPlacement = .trailing
        for index in 1..<grid.numberOfRows {
            let bar = grid.cell(atColumnIndex: 3, rowIndex: index)
            bar.rowAlignment = .none
            bar.yPlacement = .center
        }
        card.setRows([NSTextField.label(viewModel.title, .headline), GridRowsView(grid, accessibilityLabels: viewModel.rows.map(\.accessibilityLabel))])
    }
}

/// A table's grid, each of its rows below the headings one accessibility element, so a row reads as one sentence.
final class GridRowsView: NSView {
    private let grid: NSGridView
    private let accessibilityLabels: [String]

    init(_ grid: NSGridView, accessibilityLabels: [String]) {
        self.grid = grid
        self.accessibilityLabels = accessibilityLabels
        super.init(frame: .zero)
        grid.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grid)
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: leadingAnchor),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            grid.topAnchor.constraint(equalTo: topAnchor),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The header's row comes first in the grid, so a request's row is one below its index.
    override func accessibilityChildren() -> [Any]? {
        accessibilityLabels.enumerated().map { index, label in
            let element = NSAccessibilityElement()
            element.setAccessibilityRole(.staticText)
            element.setAccessibilityLabel(label)
            element.setAccessibilityParent(self)
            let frames = (0..<grid.numberOfColumns).compactMap { grid.cell(atColumnIndex: $0, rowIndex: index + 1).contentView?.frame }
            element.setAccessibilityFrameInParentSpace(convert(frames.reduce(NSRect.null) { $0.union($1) }, from: grid))
            return element
        }
    }
}

/// The cached share of a request's input, as a filled track; an empty track when unknown.
private final class CachedShareView: NSView, ShownElement {
    var elementKey: String?

    private let share: Double?

    init(_ share: Double?) {
        self.share = share
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 136, height: 6) }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.quaternaryFill(0.5).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard let share, share > 0 else { return }
        let filled = NSRect(x: 0, y: 0, width: max(bounds.height, bounds.width * CGFloat(min(share, 1))), height: bounds.height)
        NSColor.brimBlue.setFill()
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }
}
