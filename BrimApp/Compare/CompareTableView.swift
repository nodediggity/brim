import BrimCore
import Cocoa

/// Input tokens per request: a row for each request with A's and B's input as paired bars, their counts and B − A.
final class CompareTableView: RoundedBackgroundView {
    private let stack = NSStackView()
    static let aColor = NSColor.scaled(.labelColor, 0.7)

    init() {
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 14
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        addPinned(stack, insets: NSEdgeInsets(uniform: 20))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ table: ComparisonViewModel.Table) {
        let legend = NSStackView(views: [Self.legend(Self.aColor, table.legendA), Self.legend(.brimBlue, table.legendB)])
        legend.spacing = 14
        let header = NSStackView.inspectorHeader(title: table.title, trailing: legend)
        let headings = [table.numberHeading, "", table.aHeading, table.bHeading, table.deltaHeading]
            .map { NSTextField.label($0, .title3, color: .secondaryLabelColor) }
        let cells = [headings] + table.rows.map { Self.cells($0) }
        let grid = NSGridView(views: cells)
        grid.rowSpacing = 10
        grid.columnSpacing = 16
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .leading
        grid.column(at: 1).xPlacement = .fill
        for index in 2...4 { grid.column(at: index).xPlacement = .trailing }
        // Every column but the bars' is as wide as its widest cell, so the bars' column takes the width left.
        for index in [0, 2, 3, 4] { grid.column(at: index).width = cells.map { ceil($0[index].fittingSize.width) }.max() ?? 0 }
        for index in 0..<grid.numberOfRows {
            let bars = grid.cell(atColumnIndex: 1, rowIndex: index)
            bars.rowAlignment = .none
            bars.yPlacement = .center
        }
        let rows = GridRowsView(grid, accessibilityLabels: table.rows.map(\.accessibilityLabel))
        grid.trailingAnchor.constraint(equalTo: rows.trailingAnchor).isActive = true
        stack.setViews([header, rows], in: .top)
        [header, rows].forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
    }

    private static func cells(_ row: ComparisonViewModel.Row) -> [NSView] {
        let number = NSTextField.label(row.number, .title3)
        number.font = .monospacedDigits(.title3, weight: .semibold)
        let (a, b) = (NSTextField.label(row.a, .title3), NSTextField.label(row.b, .title3))
        a.toolTip = row.aToolTip
        b.toolTip = row.bToolTip
        let deltaColor: NSColor = row.direction.map { .compare($0) } ?? .secondaryLabelColor
        let delta = NSTextField.label(row.delta, .title3, color: deltaColor)
        delta.toolTip = row.deltaToolTip
        for label in [a, b] { label.font = .monospacedDigits(.title3) }
        delta.font = .monospacedDigits(.title3, weight: row.direction == nil ? .regular : .semibold)
        for label in [number, a, b, delta] { label.setContentCompressionResistancePriority(.required, for: .horizontal) }
        return [number, PairedBarsView(a: row.aFraction, b: row.bFraction), a, b, delta]
    }

    private static func legend(_ color: NSColor, _ title: String) -> NSView {
        let item = NSStackView(views: [CapsuleSwatchView(color), NSTextField.label(title, .body, color: .secondaryLabelColor)])
        item.spacing = 5
        item.alignment = .centerY
        return item
    }
}

/// A's input above B's, each a 6-point capsule as a share of the column.
private final class PairedBarsView: NSView {
    private let a: Double
    private let b: Double

    init(a: Double, b: Double) {
        self.a = a
        self.b = b
        super.init(frame: .zero)
        setAccessibilityElement(false)
        setContentHuggingPriority(.init(1), for: .horizontal)
        widthAnchor.constraint(greaterThanOrEqualToConstant: 300).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 18) }

    override func draw(_ dirtyRect: NSRect) {
        let middle = bounds.midY
        for (share, color, y) in [(a, CompareTableView.aColor, middle + 1.5), (b, NSColor.brimBlue, middle - 7.5)] where share > 0 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: bounds.width * share, height: 6), xRadius: 3, yRadius: 3).fill()
        }
    }
}

/// A legend's 14 × 6 capsule.
private final class CapsuleSwatchView: NSView {
    private let color: NSColor

    init(_ color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 14, height: 6) }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3).fill()
    }
}
