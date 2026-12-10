import BrimCore
import Cocoa

/// Input tokens per request: a row for each request with A's and B's input as paired bars, their counts and B − A.
final class CompareTableView: InspectorCardView {
    init() {
        super.init(padding: 20)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ table: ComparisonViewModel.Table) {
        let legend = NSStackView.inspectorLegend(
            [(LegendSwatchView(.capsule(.runA)), table.legendA), (LegendSwatchView(.capsule(.brimBlue)), table.legendB)], style: .body)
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
        setRows([header, rows])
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
        // Not required, so the popover returns to its own width while the hidden table keeps its rows.
        let minimum = widthAnchor.constraint(greaterThanOrEqualToConstant: 300)
        minimum.priority = .init(999)
        minimum.isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 18) }

    override func draw(_ dirtyRect: NSRect) {
        let middle = bounds.midY
        for (share, color, y) in [(a, NSColor.runA, middle + 1.5), (b, NSColor.brimBlue, middle - 7.5)] where share > 0 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: bounds.width * share, height: 6), xRadius: 3, yRadius: 3).fill()
        }
    }
}
